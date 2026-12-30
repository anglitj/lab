# EKS queue platform

> **Status:** Validated, 30 Dec 2026. This version passes every static check, and its app chart runs on a local cluster, but it has not been deployed to AWS. An earlier version, without the frontend, was deployed and removed in December 2026.

A web app and its background workers on Amazon EKS. Terraform builds the platform, Argo CD deploys from Git, and GitHub Actions releases every merge.

**The problem it solves:** CPU-heavy work inside a web server slows down every user. Here the API only queues the work. Workers do it on separate nodes, so they can't starve the site.

## Architecture

```mermaid
flowchart LR
    user([Allowed IP]) -->|HTTPS| alb[Load balancer]

    subgraph vpc[VPC, two zones]
        subgraph ondemand[On-demand nodes]
            frontend[Frontend pods]
            backend[Backend pods]
            addons[Argo CD and add-ons]
        end
        subgraph spot[Spot nodes]
            worker[Worker pods]
        end
        alb -->|everything else| frontend
        alb -->|/api| backend
        backend -->|add job| db[(RDS Postgres)]
        worker -->|claim job| db
    end

    sm[Secrets Manager] -->|database password| addons
```

A release is a Git commit:

```mermaid
flowchart LR
    pr[Pull request] -->|tests, image scan| merge[Merge to main]
    merge --> ci[GitHub Actions]
    ci -->|push images| ecr[(ECR)]
    ci -->|commit new tag| git[gitops/values.yaml]
    git -->|read by| argo[Argo CD]
    argo -->|migrate, then update| cluster[Cluster]
```

CI has no access to the cluster. Going back is a `git revert` of the tag commit, with nothing to rebuild.

## Why it's built this way

- **Workers run on their own spot nodes.** That's about half the price, and heavy jobs can't take CPU from the site. AWS can take a spot node back at short notice, so a worker hands its job back when told to stop ([decision 5](docs/decisions/0005-run-workers-on-separate-spot-nodes.md)).
- **Terraform installs Argo CD, and Argo CD installs the rest.** Releases don't need Terraform or cluster access. In return, the order has to be managed: secret, then migration, then pods ([decision 3](docs/decisions/0003-terraform-installs-argo-cd-and-nothing-else-in-the-cluster.md)).
- **No stored cloud keys.** GitHub Actions signs in with OIDC, and pods use Pod Identity ([decision 4](docs/decisions/0004-give-pods-aws-access-with-pod-identity.md)).
- **The database password never enters Git or Terraform state.** AWS creates it, and External Secrets copies it into the cluster ([`database-secret.yaml`](charts/app/templates/database-secret.yaml)).
- **Removing it cleans up after Kubernetes.** The load balancer isn't in Terraform, so [`remove-app.sh`](scripts/remove-app.sh) deletes it first. Otherwise it would block deleting the network and keep costing money.

More: [all decisions](docs/decisions/) · [build notes](docs/notes.md) · [cost](docs/cost.md)

## Run it

**This costs about US$0.49 an hour while it's up.** Creating or removing the cluster takes 12 to 14 minutes.

You need Terraform 1.10 or newer, Docker, the AWS CLI, `make`, a domain, and admin access to an AWS account. `scripts/install-tools.sh` installs the other tools on Linux.

1. Copy this folder **and** [`sample-app/`](../sample-app/) into a repository of your own, side by side. Argo CD deploys from that repository, and it needs to be public unless you give Argo CD credentials.
2. Copy `.env.example` to `.env` and fill it in. Every script reads its settings from there.
3. Create the parts that stay: state bucket, image registry, certificate, GitHub roles and a budget alert. Then add the `certificate_validation_record` from the output at your DNS provider.

   ```bash
   make bootstrap
   ```

4. Build the images, and commit their tag so Argo CD knows what to run:

   ```bash
   make image
   make deploy
   ```

5. Create the cluster, and get the load balancer's address:

   ```bash
   make up
   make kubeconfig
   make status
   ```

6. Point your hostname at that address with a CNAME record, then open it. The address is new each time you create the cluster.

`make help` lists every command.

### Releasing from GitHub Actions

Copy the files in [`github-workflows/`](github-workflows/) to `.github/workflows/` in your repository, and add these repository variables:

| Variables | Value |
|---|---|
| `AWS_REGION`, `AWS_ACCOUNT_ID`, `PROJECT`, `APP_HOSTNAME`, `ADMIN_PRINCIPAL_ARN`, `GIT_REPO_URL`, `GIT_PATH` | The same as in `.env` |
| `CI_PLAN_ROLE_ARN`, `CI_DEPLOY_ROLE_ARN` | `ci_role_arns` from the `make bootstrap` output |

## Remove it

```bash
make down
```

It removes the app, then the cluster, then lists anything left that still costs money. What `make bootstrap` created stays, for a few cents a month. To remove that too, delete the images and state files, remove `prevent_destroy` from `infra/bootstrap/state.tf`, and run `scripts/terraform.sh bootstrap destroy`.

## Known limits

It's meant to be created, tried and removed. For real production use, change these:

| Here | Production |
|---|---|
| One NAT gateway | One per zone |
| Single-zone database, no backups | Multi-AZ, backups, deletion protection |
| The app uses the database's main user | Its own user with fewer rights |
| No login, only one IP address allowed | Authentication, rate limits and a firewall |
| A fixed number of pods and nodes | Autoscaling, with workers following the queue length |
| `/metrics` exists, but nothing collects it | Prometheus, dashboards and alerts |
| No network policies | Deny by default |
| One environment, one AWS account | Separate staging and production accounts |
