# Containers on ECS with EC2 instances

> **Status:** Validated, 30 Dec 2026. This version passes every static check, and its containers run locally with the same settings, but it has not been deployed to AWS.

The same app as [`ecs-fargate`](../ecs-fargate/), on instances you manage yourself. It shows what Fargate normally hides: how instances join a cluster, how tasks are placed on them, and how the group grows when they don't fit.

## Architecture

```mermaid
flowchart LR
    user([Allowed IP]) -->|HTTPS| alb[Load balancer]

    subgraph vpc[VPC, two zones]
        subgraph asg[Auto Scaling group, 2 to 4 instances, private]
            subgraph one[Instance in zone A]
                f1[Frontend]
                b1[Backend]
                w1[Worker]
            end
            subgraph two[Instance in zone B]
                f2[Frontend]
                b2[Backend]
                w2[Worker]
            end
        end
        alb -->|everything else| f1 & f2
        alb -->|/api| b1 & b2
        b1 & b2 -->|add job| db[(RDS Postgres)]
        w1 & w2 -->|claim job| db
    end
```

| Path | |
|---|---|
| [`infra/bootstrap/`](infra/bootstrap/) | What stays: image registries and the certificate |
| [`infra/app/`](infra/app/) | Everything else. Start with [`instances.tf`](infra/app/instances.tf), the part that Fargate doesn't have. |
| [`scripts/`](scripts/) | Build and push the images, run Terraform, test the result |
| [`../sample-app/`](../sample-app/) | The app it runs |

## Fargate or EC2?

| | [Fargate](../ecs-fargate/) | EC2, this folder |
|---|---|---|
| Servers | None to manage | You choose, patch and replace them |
| Scaling | Tasks only | Tasks, and the instances under them |
| Isolation | Each task has its own network and security group | Tasks share the instance's, so the database can't tell them apart |
| You pay for | What each task asks for | Whole instances, used or not |
| Good fit | Most web apps and small teams | Steady heavy load, GPUs, or special instance types |

This folder also uses one NAT gateway and a single database, so it's cheaper for reasons that have nothing to do with EC2. Compare the compute lines, not the totals: two instances with their disks cost about US$0.061 an hour here, and five Fargate tasks about US$0.077.

## Does it fit?

Each task asks for 256 CPU units (a quarter of a CPU) and 256 MB of memory. A `t3.small` offers 2,048 units and roughly 1,900 MB.

| | Tasks | CPU units | Memory |
|---|---|---|---|
| Normal: 2 of each part | 6 | 1,536 | 1,536 MB |
| During a release: old and new together | 12 | 3,072 | 3,072 MB |
| Two instances offer | | 4,096 | about 3,800 MB |

So a release fits without waiting for another instance. If one instance fails, the other can hold all six tasks. With more tasks than that, ECS adds instances, up to four.

## Why it's built this way

- **Tasks get a random port on their instance.** Two copies can then share one instance. The load balancer learns each port from ECS.
- **Containers can't use the instance's AWS permissions.** They're one network hop further from the credentials service than the instance is, and the limit is one hop ([`instances.tf`](infra/app/instances.tf)).
- **ECS moves tasks away before it removes an instance.** It doesn't block removal while an instance is busy, because that would also block `make down`.
- **Migrations, automatic rollback and the database password** work as in [`ecs-fargate`](../ecs-fargate/README.md#why-its-built-this-way).

## Run it

**This costs about US$0.19 an hour while it's up**, or about US$140 for a full month.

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

This deletes the database too. The registries and the certificate stay, for a few cents a month. To remove those as well:

```bash
scripts/terraform.sh bootstrap destroy
```

## Cost

Singapore (`ap-southeast-1`) prices in US dollars, checked on 30 Dec 2026. Traffic is extra.

| Item | Per hour |
|---|---|
| NAT gateway, with its public address | 0.064 |
| 2 × t3.small, with 30 GB disks | 0.061 |
| Load balancer, with its two public addresses | 0.035 |
| RDS db.t4g.micro with 20 GB | 0.029 |
| **Total** | **about 0.19** |

## Known limits

| Here | Production |
|---|---|
| Terraform state is a file on your machine | An S3 bucket with locking, as in [`eks-queue-platform`](../eks-queue-platform/) |
| You release from your own machine | GitHub Actions, as in [`eks-queue-platform`](../eks-queue-platform/) |
| One NAT gateway, and one database without backups | One gateway per zone, a standby and backups, as in [`ecs-fargate`](../ecs-fargate/) |
| A fixed number of tasks, and no alarms | Autoscaling and alarms, as in [`ecs-fargate`](../ecs-fargate/) |
| New machine images only reach new instances | Replace the instances regularly, for example with an instance refresh |
| No login, only one IP address allowed | Authentication, rate limits and a firewall |
| The app uses the database's main user | Its own user with fewer rights |
