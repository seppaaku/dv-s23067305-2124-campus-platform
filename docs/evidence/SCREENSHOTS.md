# Evidence checklist — screenshots for the report

Save files in `docs/evidence/img/` with the exact names below (`SS-NN-name.png`, SS =
report section). Terminal shots: show the **prompt** (user@host), the **command** and
the **output**; include `date -u` in the frame when timing matters.
Variables used below: `NS=dv-s23067305-2124`, `EIP=$(terraform -chdir=infra/envs/prod output -raw public_ip)`.
"VM$" = run in the SSM session as `ubuntu` in the repo clone; "Laptop$" = your machine.

## 0 · Variant

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `00-01-info.png` | Laptop$ `curl -s http://$EIP/info \| jq` | `"app": "Coding Challenges"`, owner "Zharaskhan Miramuly (s23067305)", version, git_sha |
| ☐ | `00-02-home.png` | Browser `http://<EIP>/` | name, owner, version, pod hostname |
| ☐ | `00-03-variant-table.png` | README.md "Variant" table on GitHub | prefix, region, VPC, policy 14+symbol, HPA 50 %, alerts, backup schedule |

## 1 · Architecture

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `01-01-diagram.png` | README.md on GitHub (Mermaid rendered) | VPC/subnets, EC2+k3s, namespaces, ECR, Secrets Manager, S3 buckets, runner |

## 2 · Linux ops

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `02-01-vm-check.png` | VM$ `ops/bootstrap-vm-check.sh` | all `[ OK ]`: k3s, docker, LabRole, no keys, IMDSv1 blocked, sshd disabled, ecr timer |
| ☐ | `02-02-systemd.png` | VM$ `systemctl status k3s --no-pager \| head -5; systemctl list-timers ecr-refresh*` | k3s `active (running)` + `enabled`, timer next run |
| ☐ | `02-03-bootstrap-log.png` | VM$ `sudo tail -n 15 /var/log/bootstrap.log` | `bootstrap done <date>` |
| ☐ | `02-04-healthcheck.png` | VM$ `ops/healthcheck.sh; echo "exit=$?"` | all checks OK, `RESULT: HEALTHY`, `exit=0` |
| ☐ | `02-05-shellcheck.png` | Laptop$ `make shellcheck` | no findings on every `*.sh` |

## 3 · Git

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `03-01-branch-protection.png` | GitHub → Settings → Branches → `main` rule (or `gh api repos/<owner>/<repo>/branches/main/protection --jq .`) | require PR, 7 required checks, linear history, no force push, include admins |
| ☐ | `03-02-merged-prs.png` | `gh pr list --state merged --limit 20` (or Pull requests → Closed) | the 10 PRs with conventional titles |
| ☐ | `03-03-pr-detail.png` | one PR page, "Checks" tab | all 7 CI jobs green, linked issue |
| ☐ | `03-04-tags.png` | `git tag -n` and GitHub → Releases | v0.1.0, v0.2.0, v1.0.0, final; releases with CHANGELOG notes |
| ☐ | `03-05-log-graph.png` | `git log --oneline --graph --decorate -20 main` | linear history, tags on commits |
| ☐ | `03-06-gitleaks.png` | Laptop$ `gitleaks git . --config .gitleaks.toml --redact` (or CI job log) | `no leaks found`, commits scanned = full history |

## 4 · Cloud & network

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `04-01-vpc.png` | AWS console → VPC → Your VPCs + Subnets | `dv-s23067305-2124-vpc` 10.205.0.0/16, public 10.205.1.0/24, private 10.205.11.0/24 |
| ☐ | `04-02-route-tables.png` | VPC → Route tables | public: 0.0.0.0/0 → igw; private: **only** `local` |
| ☐ | `04-03-sg-inbound.png` | EC2 → Security Groups → `dv-s23067305-2124-node-sg` → Inbound | **only** TCP 80 and 443; no 22, no 3306 |
| ☐ | `04-04-db-not-reachable.png` | Laptop$ `nc -vz -w 5 $EIP 3306; nc -vz -w 5 $EIP 22; nc -vz -w 5 $EIP 80` | 3306 and 22 **time out**, 80 succeeds |
| ☐ | `04-05-sts-labrole.png` | VM$ `aws sts get-caller-identity; ls -la ~/.aws; env \| grep -c AWS_ACCESS_KEY` | Arn `assumed-role/LabRole/i-…`, no `credentials` file, `0` |
| ☐ | `04-06-imdsv2.png` | EC2 → instance → Details (Metadata) or `aws ec2 describe-instances --instance-ids <id> --query 'Reservations[0].Instances[0].MetadataOptions'` | `HttpTokens: required`, hop limit 2 |
| ☐ | `04-07-ssm.png` | Laptop$ `aws ssm start-session --target <id>` | session started without SSH/key pair |

## 5 · Docker & registry

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `05-01-ecr-tags.png` | ECR console → `dv-s23067305-2124/app` → Images (or `aws ecr describe-images --repository-name dv-s23067305-2124/app --query 'imageDetails[].imageTags'`) | SHA tags and semver tags on the **same digest**, no `latest`, scan status |
| ☐ | `05-02-ecr-settings.png` | ECR repo → General settings / Lifecycle policy | tag immutability **Immutable**, scan on push, "keep last 20" rule |
| ☐ | `05-03-image-size.png` | Laptop$ `make build && docker image ls campus-app` | `campus-app:<sha7>` size |
| ☐ | `05-04-nonroot.png` | Laptop$ `docker run --rm --entrypoint id campus-app:<sha7>` | `uid=10001(app)` |
| ☐ | `05-05-image-scan.png` | CI `image-scan` job log (or local trivy) | 0 HIGH/CRITICAL (fixable) |

## 6 · Orchestration

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `06-01-get-all.png` | VM$ `kubectl -n $NS get all,ingress,pvc,hpa,pdb` | app ×2, mysql-0, exporter, CronJob, HPA 50 %/2-6, Ingress, PVC Bound |
| ☐ | `06-02-probes-security.png` | VM$ `kubectl -n $NS get deploy app -o yaml \| grep -A3 -E 'readinessProbe\|livenessProbe\|securityContext'` | /readyz, /healthz, runAsNonRoot, readOnlyRootFilesystem, drop ALL |
| ☐ | `06-03-hpa-k6.png` | Laptop$ `k6 run -e BASE_URL=http://$EIP monitoring/k6-load.js` + VM$ `kubectl -n $NS get hpa app -w` side by side | TARGETS > 50 %, REPLICAS growing 2 → up to 6, then back |
| ☐ | `06-04-rolling-zero-fail.png` | Laptop$ `while true; do curl -s -o /dev/null -w '%{http_code}\n' http://$EIP/healthz; sleep 0.2; done \| uniq -c` during a deploy; VM$ `kubectl -n $NS rollout status deploy/app` | only `200` lines during the rollout |
| ☐ | `06-05-rollback.png` | Actions → rollback (or VM$ `ops/rollback.sh`) + `kubectl -n $NS rollout history deploy/app` | previous image back, change-cause history |
| ☐ | `06-06-reboot-survives.png` | after a lab stop/start: VM$ `uptime; kubectl get pods -A` | short uptime, all pods Running again |

## 7 · Database: roles, policy, backups

Helper on the VM: `myq(){ kubectl -n $NS exec -i mysql-0 -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -t'; }`

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `07-01-policy-vars.png` | VM$ `echo "SHOW VARIABLES LIKE 'validate_password.%';" \| myq` | length 14, special_char_count 1, policy MEDIUM |
| ☐ | `07-02-weak-rejected-mysql.png` | VM$ `echo "CREATE USER weak@'%' IDENTIFIED BY 'NoSymbolPassw0rd';" \| myq` | `ERROR 1819 … does not satisfy the current policy requirements` |
| ☐ | `07-03-grants.png` | VM$ `printf "SHOW GRANTS FOR %s;\n" "'admin'@'%'" "'app_rw'@'%'" "'app_ro'@'%'" "'exporter'@'%'" \| myq` | least-privilege grants per user |
| ☐ | `07-04-app-ro-insert-denied.png` | VM$ `kubectl -n $NS exec -it mysql-0 -- sh -c 'MYSQL_PWD="$MYSQL_APP_RO_PASSWORD" mysql -h127.0.0.1 -uapp_ro campus -e "INSERT INTO items(title,description) VALUES (\"x\",\"y\")"'` | `ERROR 1142 … INSERT command denied to user 'app_ro'` |
| ☐ | `07-05-app-rw-drop-denied.png` | same with `MYSQL_APP_RW_PASSWORD`, `-uapp_rw`, `-e "DROP TABLE items"` | `ERROR 1142 … DROP command denied to user 'app_rw'` |
| ☐ | `07-06-weak-rejected-api.png` | Laptop$ `curl -s -X POST http://$EIP/api/admin/check-password -H 'content-type: application/json' -d '{"password":"CodingChallenge2026"}' \| jq` | `"ok": false`, `has_symbol: false`, `min_length: 14` |
| ☐ | `07-07-backup-s3.png` | VM$ `make backup && aws s3 ls s3://dv-s23067305-2124-backups-<ACCOUNT_ID>/mysql/ --recursive \| tail -3` | `mysql/YYYY/MM/DD/campus-<ts>.sql.gz` |
| ☐ | `07-08-cronjob.png` | VM$ `kubectl -n $NS get cronjob mysql-backup; kubectl -n $NS get jobs` | schedule `8 1 * * *`, timezone Etc/UTC, completed jobs |
| ☐ | `07-09-lifecycle.png` | S3 console → backups bucket → Management → Lifecycle (or `aws s3api get-bucket-lifecycle-configuration --bucket …`) | expire after 14 days on `mysql/` |
| ☐ | `07-10-restore-test.png` | VM$ `ops/restore.sh -l` | key restored, row-count table RESTORED vs LIVE, `restore test OK` |

## 8 · Secrets

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `08-01-secrets-manager.png` | AWS console → Secrets Manager → `dv-s23067305-2124/app` (values hidden!) | secret exists, keys listed, **values not revealed** |
| ☐ | `08-02-eso-synced.png` | VM$ `kubectl get externalsecret -A` | all `SecretSynced` / `Ready=True`, refresh 1m |
| ☐ | `08-03-secret-files.png` | VM$ `kubectl -n $NS exec deploy/app -- ls -l /run/secrets/app` and `env \| grep -E '_FILE'` | secrets as files, env holds only `*_FILE` paths |
| ☐ | `08-04-rotation.png` | VM$ `ops/rotate-secret.sh` | steps 1/6…6/6, rollout complete, `/readyz` 200, no password printed |
| ☐ | `08-05-rotation-after.png` | VM$ `aws secretsmanager describe-secret --secret-id dv-s23067305-2124/app --query LastChangedDate; kubectl -n $NS get pods -l app.kubernetes.io/name=app` | new LastChangedDate, freshly restarted pods |

## 9 · CI security gates

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `09-01-ci-green.png` | Actions → ci run on a PR | 7 jobs green: lint-test, gitleaks, pip-audit, iac-scan, image-scan, password-policy, terraform |
| ☐ | `09-02-blocked-pr.png` | the demo PR (PR_PLAN.md "Intentionally blocked PR") | red check + "Merging is blocked" |
| ☐ | `09-03-blocked-log.png` | failing job log | `[FAIL] … expected true` / `PASSWORD POLICY CHECK FAILED` (or pip-audit CVE) |
| ☐ | `09-04-fixed-pr.png` | same PR after the revert commit | all checks green |
| ☐ | `09-05-trivyignore.png` | `.trivyignore` on GitHub | each ignore with justification |

## 10 · Monitoring

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `10-01-targets-up.png` | VM$ `kubectl -n monitoring port-forward svc/kps-kube-prometheus-stack-prometheus 9090` + SSM port forwarding, or Grafana Explore `up{namespace="dv-s23067305-2124"}` | app (×2+) and mysqld-exporter **UP** |
| ☐ | `10-02-dashboard.png` | Grafana `http://<EIP>/grafana/` → "Coding Challenges — RED / Pods / Node / MySQL" | request rate, error %, p50/p95, pods CPU/mem, node, MySQL |
| ☐ | `10-03-rules.png` | Grafana → Alerting → Alert rules (or Prometheus /rules) | HighErrorRate (> 4 %), HighLatencyP95 (> 0.3 s), AppDown, MySQLDown |
| ☐ | `10-04-alert-firing.png` | trigger: VM$ `kubectl -n $NS scale deploy/mysqld-exporter --replicas=0` (wait 1-2 min) → Alertmanager / Grafana alerts | `MySQLDown` **firing**; then scale back to 1 and show it resolved |
| ☐ | `10-05-hpa-dashboard.png` | dashboard during k6 | HPA replicas panel rising, CPU per pod |

## 11 · Logging

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `11-01-trace.png` | Laptop/VM$ `ops/trace-request.sh -u http://$EIP -q` | `x-request-id: trace-…` header, LogQL printed, matching log line |
| ☐ | `11-02-loki-request-id.png` | Grafana Explore → Loki: `{namespace="dv-s23067305-2124", app="app"} \| request_id="<id>"` | exactly that request's JSON line, labels namespace/app/level |
| ☐ | `11-03-loki-retention.png` | VM$ `kubectl -n monitoring get cm loki -o yaml \| grep -E 'retention_period\|retention_enabled'` | `336h`, `true` |
| ☐ | `11-04-errors-by-level.png` | Explore: `sum by (level) (count_over_time({namespace="dv-s23067305-2124"}[5m]))` | level label works |

## 12 · CI/CD

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `12-01-runner.png` | GitHub → Settings → Actions → Runners | `dv-s23067305-2124-k3s` Idle, labels self-hosted, k3s |
| ☐ | `12-02-cd-run.png` | Actions → cd run on main | build/push (SHA tag), deploy, smoke test green |
| ☐ | `12-03-cd-summary.png` | the run summary | rollout history + pods |
| ☐ | `12-04-release-waiting.png` | Actions → release run for `v1.0.0` | "Waiting for review: production" with reviewer = you |
| ☐ | `12-05-release-done.png` | after approval + Releases page | re-tag step, deploy, GitHub Release with CHANGELOG notes |
| ☐ | `12-06-rollback-run.png` | Actions → rollback (workflow_dispatch, tag input) | job green, `/info` shows the rolled-back version |

## 13 · IaC

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `13-01-bootstrap-state.png` | Laptop$ `infra/bootstrap-state.sh` | 3 buckets created/hardened, backend.hcl written |
| ☐ | `13-02-tf-output.png` | Laptop$ `terraform -chdir=infra/envs/prod output` | public_ip, app_url, ecr_url, instance_id, backups_bucket |
| ☐ | `13-03-clean-plan.png` | Laptop$ `terraform -chdir=infra/envs/prod plan` | **No changes. Your infrastructure matches the configuration.** |
| ☐ | `13-04-remote-state.png` | `aws s3 ls s3://dv-s23067305-2124-tfstate-<ACCOUNT_ID>/dv-s23067305-2124/prod/` | `terraform.tfstate` (+ `.tflock` while running), nothing in git |
| ☐ | `13-05-destroy.png` | Laptop$ `terraform -chdir=infra/envs/prod destroy` | `Destroy complete! Resources: N destroyed.` |
| ☐ | `13-06-reapply.png` | Laptop$ `terraform … apply` + `ops/bootstrap-cluster.sh` + `ops/deploy.sh <tag>` + `curl /info` | rebuilt from zero, same version running |

## 14 · ADRs

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `14-01-adrs.png` | GitHub → `docs/adr/` | 0001-0005 listed |

## 15 · Cost & teardown

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `15-01-cost.png` | `docs/cost.md` on GitHub + Learner Lab budget panel | ≈ 1.3 USD/day estimate, remaining credit |
| ☐ | `15-02-teardown.png` | Laptop$ `terraform destroy` + `aws ec2 describe-instances --filters Name=tag:Project,Values=dv-s23067305-2124 --query 'Reservations[].Instances[].State.Name'` | `terminated`, no running resources |

## 16 · Reflection

| ☐ | File | Command / page | Must be visible |
|---|---|---|---|
| ☐ | `16-01-final-tag.png` | `git show final --stat \| head` + GitHub tags page | `final` tag on the last main commit |
| ☐ | `16-02-incident.png` | (optional) the alert/rollback you handled, with timestamps | what broke, how detected, how fixed |
