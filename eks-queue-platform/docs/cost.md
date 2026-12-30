# Cost

Singapore (`ap-southeast-1`) prices in US dollars, checked on 23 Dec 2026.

| Item | Per hour |
|---|---|
| EKS control plane | 0.100 |
| 2 × t3.large, on-demand | 0.211 |
| 1 Spot worker node | about 0.05 |
| NAT gateway | 0.059, plus 0.059 per GB |
| RDS db.t4g.micro with 20 GB | 0.029 |
| Load balancer, with its two public addresses | about 0.035 |
| **Total** | **about 0.49** |

Disks and the NAT gateway's public address add about a cent. Left running for a month, this
would be roughly US$360. The HTTPS certificate is free.
Between sessions, only the images in ECR and the state files in S3 cost anything: a few cents a
month.

## Measured

From the earlier version, before the frontend was added. The frontend runs on the same nodes, so it adds
no hourly cost.

| Date | `make up` | `make down` | Time running |
|---|---|---|---|
| 23 Dec 2026, without the app | 12 min | 12 min | 28 min |
| 24 Dec 2026, with the app | 12 min | 14 min | 30 min |
