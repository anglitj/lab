# Containers on ECS Fargate

> **Status:** Validated, 30 Dec 2026. This version passes every static check, and its containers run locally with the same settings, but it has not been deployed to AWS.

A web app and its background worker on Amazon ECS, without servers to manage. It's spread over two zones, scales with load, and undoes a release that doesn't start.

## Architecture

```mermaid
flowchart LR
    user([Allowed IP]) -->|HTTPS| alb[Load balancer]

    subgraph vpc[VPC, two zones]
        subgraph fargate[Fargate tasks, private]
            frontend[Frontend<br/>2 to 4]
            backend[Backend<br/>2 to 4]
            worker[Worker<br/>1 to 4]
        end
        alb -->|everything else| frontend
        alb -->|/api| backend
        backend -->|add job| db[(RDS Postgres<br/>+ standby)]
        worker -->|claim job| db
    end

    ecr[(ECR)] -.->|images| fargate
    sm[Secrets Manager] -.->|database address| fargate
```

| Path | |
|---|---|
| [`infra/bootstrap/`](infra/bootstrap/) | What stays: image registries and the certificate |
| [`infra/app/`](infra/app/) | Everything else. Start with [`services.tf`](infra/app/services.tf). |
| [`scripts/`](scripts/) | Build and push the images, run Terraform, test the result |
| [`../sample-app/`](../sample-app/) | The app it runs |

## Why it's built this way

- **Migrations run before the app, in the same task.** The app's container only starts once the `migrate` container has succeeded, so there's no manual step to forget. A database lock makes tasks that start together take turns.
- **A bad release undoes itself.** If new tasks keep failing, ECS puts the previous version back. That can look like success from outside, so [`smoke-test.sh`](scripts/smoke-test.sh) also checks which version is running.
- **The database password is never in the Terraform state file.** Write-only arguments pass it straight to Secrets Manager and RDS ([`database.tf`](infra/app/database.tf)). It does mean Terraform 1.11 or newer.
- **Each part has its own security group.** The database accepts the backend and the worker, but not the frontend.
- **The worker scales on CPU.** A busy worker uses all of it. If one is stopped in the middle of a job, it hands the job back.

[`ecs-ec2`](../ecs-ec2/) runs the same app on EC2 instances, with a [comparison](../ecs-ec2/README.md#fargate-or-ec2).

## Run it

**This costs about US$0.30 an hour while it's up**, or about US$220 for a full month.

You need Terraform 1.11 or newer, Docker, the AWS CLI, `make`, `jq`, [Trivy](https://trivy.dev), a domain, and admin access to an AWS account.

1. Clone this repository, and in this folder copy `.env.example` to `.env` and fill it in.
2. Create the image registries and the certificate. Then add the `certificate_validation_record` from the output at your DNS provider, and wait until AWS shows the certificate as issued.

   ```bash
   make bootstrap
   ```

3. Build the images and create the app:

   ```bash
   make up
   ```

4. Check it, from the page to the worker. This works before your DNS record does.

   ```bash
   make test
   ```

5. Point your hostname at the `load_balancer_address` from the output with a CNAME record, then open it.

**To release a change,** commit it and run `make up` and `make test` again. Images are tagged with the commit that last changed the app.

**If you can't open the app any more,** your IP address may have changed. `make up` lets the new one in.

`make help` lists every command, including `make status` and `make logs`.

## Remove it

```bash
make down
```

This deletes the database and its backups too. The registries and the certificate stay, for a few cents a month. To remove those as well:

```bash
scripts/terraform.sh bootstrap destroy
```

## Cost

Singapore (`ap-southeast-1`) prices in US dollars, checked on 30 Dec 2026. Traffic is extra.

| Item | Per hour |
|---|---|
| 2 NAT gateways, with their public addresses | 0.128 |
| 5 tasks, each with a quarter CPU and 512 MB | 0.077 |
| RDS db.t4g.micro with a standby and 20 GB | 0.059 |
| Load balancer, with its two public addresses | 0.035 |
| **Total** | **about 0.30** |

## Known limits

| Here | Production |
|---|---|
| Terraform state is a file on your machine | An S3 bucket with locking, as in [`eks-queue-platform`](../eks-queue-platform/) |
| You release from your own machine | GitHub Actions, as in [`eks-queue-platform`](../eks-queue-platform/) |
| Alarms notify nobody | An SNS topic that emails or pages someone |
| No login, only one IP address allowed | Authentication, rate limits and a firewall |
| The app uses the database's main user | Its own user with fewer rights |
| `make down` deletes the data | Deletion protection and a final snapshot |
