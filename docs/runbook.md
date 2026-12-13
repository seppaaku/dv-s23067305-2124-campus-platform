# Runbook — Coding Challenges (`dv-s23067305-2124`)

All commands run on the k3s node (`aws ssm start-session --target <instance_id>`,
then `sudo -iu ubuntu && cd ~/dv-s23067305-2124-campus-platform`) unless noted.
`NS=dv-s23067305-2124`.

## Daily / after every lab start

```bash
ops/healthcheck.sh                     # 0 = healthy, 1 = check failed, 2 = usage
kubectl get pods -A | grep -v Running  # anything stuck?
```

If the backup is older than 26 h (lab was off at 01:08 UTC): `make backup`.

## Alerts

### HighErrorRate
5xx > 4 % of requests over 5 minutes.
1. Grafana → "Coding Challenges — RED" → which route? `kubectl -n $NS logs -l app.kubernetes.io/name=app --tail=100 | grep '"status": 5'`
2. Loki: `{namespace="dv-s23067305-2124", app="app", level="ERROR"}`.
3. `/readyz` failing → DB? see MySQLDown. Started after a deploy → `ops/rollback.sh`.

### HighLatencyP95
p95 > 300 ms for 5 minutes.
1. `kubectl -n $NS get hpa app` — at max (6)? `kubectl top pods -n $NS`, `kubectl top node`.
2. MySQL panel: connections / queries per second spike? Slow queries?
3. Node memory pressure → stop load test; temporarily reduce Prometheus retention.

### AppDown
No app target is up for 1 minute.
1. `kubectl -n $NS get pods -l app.kubernetes.io/name=app`; `describe pod` for `ImagePullBackOff`
   → `sudo systemctl start ecr-refresh.service`; `CrashLoopBackOff` → logs (`CONFIG ERROR`?).
2. Secrets missing → `kubectl -n $NS get externalsecret` (see "ESO not syncing").
3. Roll back: `ops/rollback.sh`.

### MySQLDown
`mysql_up == 0`, exporter absent, or app `db_up == 0`.
1. `kubectl -n $NS get pod mysql-0`, `kubectl -n $NS logs mysql-0 --tail=100`.
2. PVC: `kubectl -n $NS get pvc`, node disk: `df -h /`.
3. If data is corrupted → restore (below).

## Deploy / rollback

```bash
ops/deploy.sh <sha7|vX.Y.Z>          # refuses "latest", verifies the tag in ECR, auto-undo on failure
kubectl -n $NS rollout history deployment/app
ops/rollback.sh                      # previous revision
ops/rollback.sh v0.2.0               # specific version
```

Zero-downtime check during a rollout (from the laptop):
`while true; do curl -s -o /dev/null -w '%{http_code}\n' http://<EIP>/healthz; sleep 0.2; done | sort | uniq -c`

## Backup and restore

```bash
make backup                                            # run the CronJob now
aws s3 ls s3://dv-s23067305-2124-backups-<ACCOUNT_ID>/mysql/ --recursive | tail
ops/restore.sh -l                                      # latest → campus_restore_test + row counts
ops/restore.sh -k mysql/2026/12/13/campus-20261213T010800Z.sql.gz -d campus_restore_test
```

Real disaster recovery into `campus` (asks for confirmation):
1. Stop writes: `kubectl -n $NS delete hpa app && kubectl -n $NS scale deployment/app --replicas=0`
   (the HPA would otherwise scale back to its minimum of 2).
2. `ops/restore.sh -l -d campus --allow-prod`
3. `kubectl apply -f k8s/40-app.yaml && kubectl -n $NS scale deployment/app --replicas=2`

## Secret rotation

```bash
ops/rotate-secret.sh        # app_rw: new password → MySQL (dual) → Secrets Manager → ESO → restart → discard old
kubectl -n $NS get externalsecret app-secrets -o wide
```

## ESO not syncing

```bash
kubectl -n $NS describe externalsecret app-secrets | tail -20
kubectl -n external-secrets logs deploy/external-secrets --tail=50
aws secretsmanager describe-secret --secret-id dv-s23067305-2124/app
# pods need IMDSv2 hop limit 2:
aws ec2 describe-instances --instance-ids <id> --query 'Reservations[0].Instances[0].MetadataOptions'
```

## Tracing one request

```bash
ops/trace-request.sh -u http://<EIP> -q
```
Grafana → Explore → Loki: `{namespace="dv-s23067305-2124", app="app"} | request_id="<id>" | json`

## Rebuild from scratch (node lost)

`terraform apply` (new node) → `ops/bootstrap-cluster.sh` → `ops/deploy.sh <last tag>` →
`ops/restore.sh -l -d campus --allow-prod`. RPO ≤ 24 h, RTO ≈ 30 min.
