# Static website on S3 and CloudFront

> **Status:** Validated, 30 Dec 2026. This version passes every static check but has not been deployed. An earlier version of the module serves live sites.

Terraform for a static site, such as a Next.js export: a private S3 bucket, a CloudFront CDN with HTTPS, and a role that lets GitHub Actions publish without stored AWS keys. There's no server to run or patch.

## Architecture

```mermaid
flowchart LR
    visitor([Visitor]) -->|HTTPS| cdn[CloudFront<br/>+ index rewrite function]
    cdn -->|signed requests only| s3[(Private S3 bucket)]
    acm[Certificate<br/>us-east-1] -.-> cdn
    gha[GitHub Actions] -->|OIDC, short-lived token| role[Deploy role]
    role -->|upload| s3
    role -->|clear cache| cdn
```

| Path | |
|---|---|
| [`module/`](module/) | The reusable part: bucket, CDN, certificate, deploy role |
| [`example/`](example/) | One site that uses it. Copy this folder for each site. |
| [`github-workflows/deploy.yml`](github-workflows/deploy.yml) | The workflow for the site's own repository |

## Why it's built this way

- **The bucket is private, and only this distribution can read it.** S3's own website hosting needs a public bucket and has no HTTPS on a custom domain. The cost is a small function to find `index.html` in folders ([`index-rewrite.js`](module/functions/index-rewrite.js)).
- **GitHub Actions gets a role, not keys.** Only one repository's `production` environment can assume it, and it can only update this bucket and clear this cache.
- **Files upload in a set order.** Assets go first, then pages, and old assets are deleted last. Visitors never get a page whose scripts are missing.
- **The bucket and distribution refuse to be destroyed.** For a live site that's worth the extra step when you do want to remove it.
- **DNS stays manual,** so this works with any DNS provider. In return, Terraform can't notice if someone deletes a record.

## Run it

You need Terraform 1.10 or newer, AWS credentials, a domain, and an S3 bucket for Terraform state.

```bash
cd example
cp terraform.tfvars.example terraform.tfvars   # then edit both files
cp backend.hcl.example backend.hcl
terraform init -backend-config=backend.hcl
```

1. Create the certificate, and look up the DNS record that proves you own the domain:

   ```bash
   terraform apply -target=module.site.aws_acm_certificate.site
   terraform state show module.site.aws_acm_certificate.site   # see domain_validation_options
   ```

2. Add that record at your DNS provider, then create the rest. This waits until AWS has issued the certificate.

   ```bash
   terraform apply
   terraform output
   ```

3. Add the `site_record` from the output at your DNS provider. If the provider offers its own proxy or CDN, turn it off for both records.
4. In the site's repository, create the environment `production`, add the variables from `github_actions_variables` plus `AWS_REGION`, and copy in the workflow. The next push to `main` publishes the site.

## Cost

There's no hourly charge. You pay for storage and traffic, which for a small site is usually cents a month or nothing. The certificate is free.

## Remove it

1. Delete the two `prevent_destroy` blocks in `module/`.
2. Empty the bucket, **including old versions**: S3 console → the bucket → Empty.
3. Run `terraform destroy`, then delete both DNS records.

If this site created the GitHub OIDC provider, check that no other project uses it first.

## Known limits

- The site must be fully static: no server rendering or API routes.
- No access logs or firewall. Add them if the site grows a form or a login.
- There is no Content-Security-Policy until you set `content_security_policy`, because it depends on what the site loads.
