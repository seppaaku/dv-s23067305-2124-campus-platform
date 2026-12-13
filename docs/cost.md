# Cost estimate (us-east-1, on-demand prices)

| Resource | Unit price | Per day (24 h) | Notes |
|---|---|---|---|
| EC2 t3.medium | 0.0416 USD/h | 1.00 | stopped by the lab after 4 h → ~0.17 per session |
| Public IPv4 (EIP) | 0.005 USD/h | 0.12 | billed attached or not |
| EBS gp3 30 GB | 0.08 USD/GB-month | 0.08 | billed while stopped too |
| Secrets Manager | 0.40 USD/secret-month | 0.013 | one JSON secret |
| ECR storage | 0.10 USD/GB-month | ~0.007 | ≤ 20 images (lifecycle) |
| S3 (state, backups ≤ 14 d, uploads) | 0.023 USD/GB-month | < 0.01 | small gzip dumps |
| Data transfer out | 0.09 USD/GB | ~0.02 | demo traffic |
| **Total** | | **≈ 1.25-1.3 USD/day** | **≈ 38 USD/month** if left running 24/7 |

Not used on purpose (cost): NAT gateway (~1.08 USD/day), EKS control plane
(~2.40 USD/day), RDS, ALB (~0.55 USD/day), VPC interface endpoints.

## Saving money

- The lab stops the VM after 4 h: compute is only billed while running.
- `terraform destroy` when not working on the project; everything is re-creatable
  (`terraform apply` + `ops/bootstrap-cluster.sh` + `ops/deploy.sh <tag>`).
- Keep the backups bucket (cents) so data survives a destroy.
