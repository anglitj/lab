# lab

[![Checks](https://github.com/anglitj/lab/actions/workflows/checks.yml/badge.svg)](https://github.com/anglitj/lab/actions/workflows/checks.yml)

I'm Jem Mar Anglit, a senior full-stack engineer with 10 years of experience, moving into cloud and platform engineering. This repo holds my reference templates for running an app on AWS: working code with placeholders, and the reasons behind each design.

## Start here

**[`eks-queue-platform`](eks-queue-platform/)** is the most complete one. It runs a web app and its background workers on Kubernetes: Terraform builds the platform, Argo CD deploys from Git, and GitHub Actions releases every merge without stored AWS keys.

## Templates

| Template | What it shows | Status |
|---|---|---|
| [`eks-queue-platform`](eks-queue-platform/) | Amazon EKS with Terraform, Helm and Argo CD. Workers run on cheaper spot nodes and hand their job back when a node is taken away. | Validated |
| [`ecs-fargate`](ecs-fargate/) | The same app without servers to manage: two zones, autoscaling, automatic rollback and alarms. | Validated |
| [`ecs-ec2`](ecs-ec2/) | The same app on instances you run yourself, with a comparison and the capacity sums. | Validated |
| [`static-website`](static-website/) | A private S3 bucket behind CloudFront, with a deploy role for GitHub Actions. | Validated |

The first three all run [`sample-app`](sample-app/), a small Next.js frontend with a Node.js API, a worker and Postgres. To try it, you only need Docker:

```bash
git clone https://github.com/anglitj/lab.git
cd lab/sample-app
docker compose up --build -d --wait
```

Then open <http://localhost:8080>. `docker compose down` removes it.

## What the status means

It describes the exact version in this repo.

| Status | Meaning |
|---|---|
| **Deployed** | Applied to a real AWS account, tested and removed. The README shows the date. |
| **Validated** | Passes every automated check, but this version has not been deployed. |
| **In progress** | Incomplete. The README says what's missing. |

Where an earlier version was deployed, the template's README says so.

## Using a template

Each README has the architecture, the trade-offs, the commands to create and remove it, and what to change for production. The AWS templates cost money while they run, so check the cost first and remove them when you're done.

[`scripts/check.sh`](scripts/check.sh) checks formatting, configuration, security and secrets, and builds and tests the app. GitHub Actions runs the same script on every change.

## How it was built

AI coding agents helped write the code and the docs here, working from a spec that I approved. The templates are cleaned-up versions of my private projects, with real names and settings replaced by placeholders.

[MIT licence](LICENSE)
