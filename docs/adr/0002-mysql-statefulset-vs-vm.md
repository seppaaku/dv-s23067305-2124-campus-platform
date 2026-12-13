# ADR 0002 — MySQL 8.4 as a StatefulSet inside k3s (not a separate VM, not RDS)

- Status: accepted
- Date: YYYY-MM-DD

## Context

The variant requires self-hosted MySQL 8.4 with separate roles, a password policy
(min 14, symbol), backups with 14-day retention, and a database that is never
reachable from the internet. Options: RDS, a dedicated EC2 VM in the private
subnet, or a StatefulSet in the cluster.

## Decision

Run `mysql:8.4.6` as a 1-replica StatefulSet with a 5 Gi `local-path` PVC.

- Exposed only as ClusterIP + headless Service; NetworkPolicy allows 3306 only from
  pods labelled `mysql-client=true` (app, exporter, backup job).
- `validate_password` component installed on first init; settings `SET PERSIST`
  and in `my.cnf` (`loose-` prefixed) so they survive restarts.
- Users `admin`, `app_rw`, `app_ro`, `exporter` with least privilege; passwords from
  Secrets Manager via ESO, never literals.
- Backups: CronJob `mysqldump --single-transaction` → gzip → S3 (14-day lifecycle).

## Consequences

- ✅ No extra VM (cost), same tooling (kubectl, probes, monitoring) as the app.
- ✅ DB has no network path from outside: no NodePort/LB, SG allows only 80/443.
- ❌ Data lives on the node's EBS volume: node loss = restore from S3 (RPO ≤ 24 h).
- ❌ Not using the private subnet for the DB; it is reserved for a future dedicated DB VM.

## Alternatives considered

- **RDS**: not "self-hosted" as required; extra cost.
- **EC2 VM in the private subnet**: needs NAT or VPC endpoints for packages/SSM (no
  internet route by design), a second VM (cost), and separate config management.
