# Coding Challenges — campus platform (`dv-s23067305-2124`)

> CSS4003 DevOps 2 — final project · **Zharaskhan Miramuly (s23067305)**
>
> 📊 Dashboard: `<GRAFANA_URL_PLACEHOLDER>` · 🎬 Demo video: `<DEMO_VIDEO_URL_PLACEHOLDER>` ·
> 📄 Report: `<REPORT_URL_PLACEHOLDER>`

A small FastAPI service ("Coding Challenges": items = challenges, attachments in S3)
that is **built, shipped, secured and operated** on AWS Learner Lab:
Terraform → single-node k3s on EC2 → MySQL 8.4 StatefulSet → GitHub Actions
(self-hosted runner) → Prometheus/Grafana/Alertmanager → Loki/Alloy.

## Variant

| Item | Value |
|---|---|
| Owner | Zharaskhan Miramuly (s23067305) |
| Theme / `APP_NAME` | Coding challenges / `Coding Challenges` |
| Prefix (namespace, AWS names, secret path) | `dv-s23067305-2124` |
| Region / VPC | `us-east-1` / `10.205.0.0/16` (public `10.205.1.0/24`, private `10.205.11.0/24`) |
| Database | MySQL 8.4, self-hosted (StatefulSet, local-path PVC) |
| ClickHouse | no |
| Cluster | k3s, single node (t3.medium, Ubuntu 24.04) |
| Logging | Loki + Alloy, 14-day retention |
| Password policy | min length **14**, symbol **required** (app + MySQL `validate_password`) |
| HPA | CPU 50 %, min 2, max 6 |
| Alerts | 5xx rate > 4 % (5m), p95 > 300 ms, AppDown, MySQLDown |
| Backups | CronJob `8 1 * * *` UTC → S3, 14-day lifecycle |

## Architecture

```mermaid
flowchart LR
  dev[Developer] -->|PR| gh[GitHub repo]
  gh -->|pull_request| ci[CI gates<br/>ubuntu-latest]
  gh -->|push main / tag v*| runner[Self-hosted runner<br/>label k3s]

  subgraph aws[AWS us-east-1 · Learner Lab]
    subgraph vpc[VPC 10.205.0.0/16]
      subgraph pub[Public subnet 10.205.1.0/24]
        subgraph ec2[EC2 t3.medium · EIP · IMDSv2 · LabInstanceProfile]
          runner
          traefik[Traefik ingress :80/:443]
          subgraph ns[ns dv-s23067305-2124]
            app[app Deployment<br/>HPA 2-6]
            mysql[(MySQL 8.4<br/>StatefulSet + PVC)]
            exp[mysqld-exporter]
            cron[backup CronJob]
          end
          subgraph mon[ns monitoring]
            prom[Prometheus + Alertmanager]
            graf[Grafana /grafana]
            loki[Loki]
            alloy[Alloy]
          end
          eso[External Secrets Operator]
        end
      end
      priv[Private subnet 10.205.11.0/24<br/>no internet route]
    end
    ecr[(ECR dv-s23067305-2124/app<br/>immutable, scan on push)]
    sm[(Secrets Manager<br/>dv-s23067305-2124/app)]
    s3b[(S3 backups<br/>14d lifecycle)]
    s3u[(S3 uploads)]
    s3s[(S3 tfstate<br/>use_lockfile)]
  end

  user[Users] -->|HTTP 80/443 only| traefik
  traefik --> app
  traefik --> graf
  app -->|3306 ClusterIP| mysql
  exp --> mysql
  cron -->|mysqldump| mysql
  cron -->|aws s3 cp| s3b
  app --> s3u
  eso -->|instance role| sm
  runner -->|push SHA tag| ecr
  ec2 -->|pull ecr-cred| ecr
  prom --> app
  prom --> exp
  alloy --> loki
  graf --> prom
  graf --> loki
```

Key decisions are recorded as ADRs in [`docs/adr/`](docs/adr/):
k3s single node (0001), MySQL StatefulSet vs VM (0002), self-hosted runner without
OIDC (0003), Loki + Alloy with 14-day retention (0004), ESO + Secrets Manager (0005).

## Repository layout

```
app/                     FastAPI service (password policy: min 14 + symbol)
tests/                   pytest (SQLite, no services needed)
Dockerfile               multi-stage, non-root (uid 10001), HEALTHCHECK
infra/bootstrap-state.sh creates tfstate/backups/uploads buckets (Learner Lab SCP workaround)
infra/modules/           network, compute (+ user_data), registry, storage, secrets
infra/envs/prod/         root module, terraform.tfvars, backend.hcl.example
k8s/                     00 namespace … 60 monitoring (applied by ops scripts)
deploy/app-deployment.yaml  app Deployment template (APP_IMAGE etc. rendered by ops/deploy.sh)
monitoring/              Helm values (kps, loki, alloy), dashboards/, k6-load.js
ops/                     deploy, rollback, backup, restore, healthcheck, rotate-secret, ...
scripts/                 CI password-policy gate
.github/workflows/       ci.yml, cd.yml, release.yml, rollback.yml
docs/                    ADRs, runbook, cost, evidence checklist
PR_PLAN.md               the 10 PRs that build this repo, in order
```

## Run locally

```bash
cp .env.example .env                       # edit values; never commit .env
docker compose --profile mysql up --build  # app + MySQL 8.4 on :8000
curl localhost:8000/readyz
scripts/check_password_policy.sh http://localhost:8000
make venv test lint                        # pytest + ruff + shellcheck
```

## Deploy from zero (step by step)

Prerequisites on your laptop: AWS CLI v2 with the **Learner Lab session credentials**
(copied from "AWS Details", they expire with the session and are never committed),
Terraform ≥ 1.10, the Session Manager plugin, `gh`.

1. **State + buckets** (once per account):
   ```bash
   infra/bootstrap-state.sh            # tfstate, backups, uploads buckets; writes backend.hcl
   ```
2. **Infrastructure**:
   ```bash
   cd infra/envs/prod
   terraform init -backend-config=backend.hcl
   terraform plan -out=tfplan && terraform apply tfplan
   terraform output                    # public_ip, app_url, ecr_url, instance_id, backups_bucket
   ```
3. **Wait for user_data** (~5 min), then open a shell **without SSH**:
   ```bash
   aws ssm start-session --target "$(terraform output -raw instance_id)"
   sudo -iu ubuntu
   git clone https://github.com/<you>/dv-s23067305-2124-campus-platform.git && cd dv-s23067305-2124-campus-platform
   ops/bootstrap-vm-check.sh           # k3s, docker, helm, LabRole, IMDSv2, ssh off
   ```
4. **Self-hosted runner** (token from GitHub → Settings → Actions → Runners, or `gh api`):
   ```bash
   ops/install-runner.sh -u https://github.com/<you>/dv-s23067305-2124-campus-platform -t <TOKEN>
   ```
5. **Platform** (ESO, monitoring, logging, MySQL, backups):
   ```bash
   ops/bootstrap-cluster.sh
   ```
6. **First deploy**: merge to `main` (the `cd` workflow builds `SHA7`, pushes to ECR,
   runs `ops/deploy.sh`) — or manually on the VM after a first push:
   ```bash
   ops/deploy.sh <sha7>
   curl http://<EIP>/info
   ```
7. **Release**: `git tag v1.0.0 && git push origin v1.0.0` → approve the `production`
   environment → semver image re-tagged, deployed, GitHub Release created.

The detailed, copy-paste version (with branch protection) is in [PR_PLAN.md](PR_PLAN.md).

## Rollback

| Situation | Command |
|---|---|
| Bad deploy, go to previous revision | GitHub → Actions → **rollback** → Run (empty tag) · or `ops/rollback.sh` |
| Go to a known version | **rollback** with `tag=v0.2.0` (or a SHA) · or `ops/rollback.sh v0.2.0` |
| Failed rollout during deploy | automatic: `ops/deploy.sh` runs `rollout undo` when not Ready within 180 s |
| Bad data | `ops/restore.sh -l -d campus_restore_test`, inspect, then `--allow-prod` (see runbook) |

## Operations

| Task | Command |
|---|---|
| Health | `ops/healthcheck.sh` (exit 0 healthy / 1 failed / 2 usage) |
| Backup now | `make backup` |
| Restore test | `ops/restore.sh -l` (into `campus_restore_test`, row-count check) |
| Rotate DB password | `ops/rotate-secret.sh` (dual password, zero downtime) |
| Trace a request | `ops/trace-request.sh -u http://<EIP> -q` |
| HPA demo | `k6 run -e BASE_URL=http://<EIP> monitoring/k6-load.js` |

Full procedures and alert responses: [docs/runbook.md](docs/runbook.md).

## Troubleshooting (top 8)

1. **`ExpiredToken` / everything AWS fails after a while** — the Learner Lab session
   ended (4 h). Start the lab again, re-copy credentials to `~/.aws/credentials` on the
   laptop. The VM itself uses the instance role and recovers by itself.
2. **VM was stopped by the lab** — just start the lab: the EIP stays, k3s/ESO/MySQL
   come back by systemd + PVCs. Check `ops/healthcheck.sh`. A backup missed at 01:08
   runs on start (`startingDeadlineSeconds: 3600`) or with `make backup`.
3. **`ImagePullBackOff` from ECR** — the `ecr-cred` token (12 h) expired while the VM was
   off: `sudo systemctl start ecr-refresh.service` (the deploy script also refreshes it).
4. **ExternalSecret `SecretSyncedError`** — pods reach IMDS through one extra hop:
   `http_put_response_hop_limit` must be 2 (Terraform sets it); the secret must exist:
   `aws secretsmanager describe-secret --secret-id dv-s23067305-2124/app`.
5. **`terraform apply` fails with `AccessDenied ... GetBucketObjectLockConfiguration`** —
   never manage `aws_s3_bucket` in Terraform in Learner Lab; buckets come from
   `infra/bootstrap-state.sh`, Terraform only uses data sources.
6. **`iam:CreateRole` denied** — Learner Lab has only `LabRole`/`LabInstanceProfile`;
   do not add IAM roles or GitHub OIDC; CD uses the self-hosted runner.
7. **Secret "scheduled for deletion" on re-apply** — `recovery_window_in_days = 0` avoids it;
   if an old secret lingers: `aws secretsmanager delete-secret --secret-id dv-s23067305-2124/app --force-delete-without-recovery`.
8. **Node under memory pressure / pods Pending** — t3.medium (4 GiB) is tight:
   `kubectl top pods -A`; lower Prometheus retention or stop k6; HPA max is 6 small pods.

## Cost and teardown

≈ **1.3 USD/day** if the node ran 24 h (t3.medium ≈ 1.00, public IPv4/EIP 0.12,
gp3 30 GB 0.08, Secrets Manager/ECR/S3 ≈ 0.05). Details: [docs/cost.md](docs/cost.md).

Teardown (keeps nothing billable except the state bucket):

```bash
terraform -chdir=infra/envs/prod destroy
# optional, deletes backups and state too:
for b in backups uploads tfstate; do aws s3 rb "s3://dv-s23067305-2124-$b-<ACCOUNT_ID>" --force; done
```

## App reference

Endpoints: `/` · `/info` · `/healthz` · `/readyz` · `/metrics` · `/api/items` CRUD ·
`/api/items/{id}/attachment` · `POST /api/admin/check-password`.
Every request is logged as JSON with `request_id` (taken from `x-request-id` or generated)
and echoed back in the `x-request-id` header.

| Variable | Default | Meaning |
|---|---|---|
| `SECRET_KEY` / `SECRET_KEY_FILE` | — (required, ≥ 32) | app secret |
| `DB_URL` | — | `mysql+pymysql://app_rw:${DB_PASSWORD}@mysql:3306/campus` |
| `DB_PASSWORD` / `DB_PASSWORD_FILE` | — | substituted into `DB_URL` |
| `STORAGE_BACKEND`, `BUCKET` | `local` | `s3` + uploads bucket in k8s |
| `PASSWORD_MIN_LENGTH` | `14` | policy minimum length |
| `PASSWORD_REQUIRE_SYMBOL` | `true` | symbol required |
| `LOG_FORMAT`, `LOG_LEVEL` | `json`, `INFO` | logging |
| `APP_VERSION`, `GIT_SHA` | set by `ops/deploy.sh` | shown on `/info` |
