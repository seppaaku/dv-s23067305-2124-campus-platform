# PR plan — `dv-s23067305-2124` (10 PRs, dependency order)

Everything is already built on the local branch **`staging/all`**. Each PR below
moves a slice of it onto a fresh branch from `main`, so `main` grows in reviewable,
CI-gated steps and the git history tells the project story.

Replace `<owner>` with your GitHub user. Run from the repo root.

## 0. One-time setup

```bash
git checkout staging/all
git push -u origin staging/all        # optional backup of the staging branch (never merged)
gh auth status
```

### Branch protection on `main` (after PR 5 adds the CI jobs; enable at least "require PR" now)

```bash
REPO=<owner>/dv-s23067305-2124-campus-platform
gh api -X PUT "repos/$REPO/branches/main/protection" \
  -H "Accept: application/vnd.github+json" --input - <<'JSON'
{
  "required_status_checks": {
    "strict": true,
    "contexts": ["lint-test", "gitleaks", "pip-audit", "iac-scan", "image-scan", "password-policy", "terraform"]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": { "required_approving_review_count": 0, "dismiss_stale_reviews": true },
  "required_linear_history": true,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "required_conversation_resolution": true,
  "restrictions": null
}
JSON
gh api "repos/$REPO/branches/main/protection" --jq '.required_status_checks.contexts'
```

Before PR 5 is merged, the CI contexts do not exist yet: run the command first with
`"contexts": ["test"]` (template job) or `"required_status_checks": null`, then re-run
it with the full list right after PR 5 merges.

### `production` environment (needed by release.yml, PR 6)

```bash
MY_ID=$(gh api user --jq .id)
gh api -X PUT "repos/$REPO/environments/production" --input - <<JSON
{ "reviewers": [ { "type": "User", "id": $MY_ID } ], "prevent_self_review": false,
  "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true } }
JSON
gh api -X POST "repos/$REPO/environments/production/deployment-branch-policies" \
  -f name='v*' -f type=tag
```

### Generic recipe for every PR

```bash
git checkout main && git pull
git checkout -b <branch>
git checkout staging/all -- <files...>
git commit -m "<conventional commit message>"
git push -u origin <branch>
gh pr create --fill
# wait for green checks → review → "Squash and merge" (or: gh pr merge --squash --delete-branch)
```

Optional: open the issue first with `gh issue create --title "<issue title>" --template task.md`
and add `Closes #<n>` to the PR body.

---

## PR 1 — chore: variant config + password policy

- **Issue**: `Variant setup: Coding Challenges, password policy min 14 + symbol`
- **Branch**: `chore/variant-password-policy`
- **Commit**: `feat(app): variant config and password policy (min 14, symbol required)`
- **Files**: `app/config.py app/security.py app/main.py tests/test_policy.py .env.example compose.yaml app/sql/mysql_roles.sql .gitignore .github/pull_request_template.md .github/ISSUE_TEMPLATE/task.md CHANGELOG.md`

```bash
git checkout main && git pull && git checkout -b chore/variant-password-policy && \
git checkout staging/all -- app/config.py app/security.py app/main.py tests/test_policy.py .env.example compose.yaml app/sql/mysql_roles.sql .gitignore .github/pull_request_template.md .github/ISSUE_TEMPLATE/task.md CHANGELOG.md && \
git commit -m "feat(app): variant config and password policy (min 14, symbol required)" && \
git push -u origin chore/variant-password-policy && gh pr create --fill
```

**Verify before merge**: template CI `test` green; locally `make venv test lint`;
`cp .env.example .env && docker compose --profile mysql up --build` →
`curl localhost:8000/info` shows "Coding Challenges"; `scripts/` gate comes in PR 5.

## PR 2 — infra: Terraform (network, compute, registry, storage, secrets)

- **Issue**: `IaC: VPC 10.205.0.0/16, k3s node, ECR, Secrets Manager, S3 lifecycle`
- **Branch**: `feat/infra-terraform`
- **Commit**: `feat(infra): terraform modules and prod env with S3 remote state`
- **Files**: `infra/`

```bash
git checkout main && git pull && git checkout -b feat/infra-terraform && \
git checkout staging/all -- infra && \
git commit -m "feat(infra): terraform modules and prod env with S3 remote state" && \
git push -u origin feat/infra-terraform && gh pr create --fill
```

**Verify before merge**: `terraform fmt -check -recursive infra`,
`terraform -chdir=infra/envs/prod init -backend=false && terraform -chdir=infra/envs/prod validate`;
then the real thing (section "First deploy from zero", steps 1-3): `terraform plan` shows
only expected resources; after apply, a second `plan` says **No changes**; paste the plan
summary in the PR. Confirm no `*.tfstate` / `backend.hcl` is staged (`git status`).

## PR 3 — build: Docker image tagging + ECR

- **Issue**: `Container: immutable SHA/semver tags, ECR push, slim context`
- **Branch**: `build/docker-ecr`
- **Commit**: `build(docker): tag images by git SHA, slim build context, make targets`
- **Files**: `.dockerignore Makefile`

```bash
git checkout main && git pull && git checkout -b build/docker-ecr && \
git checkout staging/all -- .dockerignore Makefile && \
git commit -m "build(docker): tag images by git SHA, slim build context, make targets" && \
git push -u origin build/docker-ecr && gh pr create --fill
```

**Verify before merge**: `make build` → `campus-app:<sha7>` (never `latest`),
`docker image ls` size, `docker run --rm campus-app:<sha7> id` → uid 10001;
ECR repo exists with IMMUTABLE + scan on push (`aws ecr describe-repositories`).
Dockerfile is the template's multi-stage non-root file, unchanged.

**After merge → tag `v0.1.0`**:
```bash
git checkout main && git pull && git tag -a v0.1.0 -m "v0.1.0: variant + infra + image" && git push origin v0.1.0
```
(release.yml does not exist yet, so this tag only marks the milestone.)

## PR 4 — feat: Kubernetes app + MySQL + External Secrets

- **Issue**: `k8s: MySQL 8.4 StatefulSet with roles/policy, app Deployment/HPA, ESO`
- **Branch**: `feat/k8s-app-mysql-eso`
- **Commit**: `feat(k8s): mysql statefulset, app deployment with HPA, external secrets`
- **Files**: `k8s/00-namespace.yaml k8s/10-external-secrets.yaml k8s/20-config.yaml k8s/30-mysql.yaml k8s/40-app.yaml deploy/app-deployment.yaml ops/lib.sh ops/bootstrap-cluster.sh ops/bootstrap-vm-check.sh`

```bash
git checkout main && git pull && git checkout -b feat/k8s-app-mysql-eso && \
git checkout staging/all -- k8s/00-namespace.yaml k8s/10-external-secrets.yaml k8s/20-config.yaml k8s/30-mysql.yaml k8s/40-app.yaml deploy/app-deployment.yaml ops/lib.sh ops/bootstrap-cluster.sh ops/bootstrap-vm-check.sh && \
git commit -m "feat(k8s): mysql statefulset, app deployment with HPA, external secrets" && \
git push -u origin feat/k8s-app-mysql-eso && gh pr create --fill
```

**Verify before merge** (on the VM, branch checked out): `ops/bootstrap-vm-check.sh` exit 0;
`ops/bootstrap-cluster.sh --skip-monitoring` → ExternalSecrets `SecretSynced`, `mysql-0` Ready;
MySQL checks from SCREENSHOTS 07-xx (policy vars, app_ro INSERT denied, app_rw DROP denied).

## PR 5 — ci: security gates

- **Issue**: `CI gates: gitleaks, pip-audit, trivy IaC/image, password policy, terraform`
- **Branch**: `ci/security-gates`
- **Commit**: `ci: add blocking security gates (gitleaks, pip-audit, trivy, password policy, terraform)`
- **Files**: `.github/workflows/ci.yml .gitleaks.toml .trivyignore scripts/check_password_policy.sh`

```bash
git checkout main && git pull && git checkout -b ci/security-gates && \
git checkout staging/all -- .github/workflows/ci.yml .gitleaks.toml .trivyignore scripts/check_password_policy.sh && \
git commit -m "ci: add blocking security gates (gitleaks, pip-audit, trivy, password policy, terraform)" && \
git push -u origin ci/security-gates && gh pr create --fill
```

**Verify before merge**: all 7 jobs green (`gh pr checks --watch`). After merge, re-run the
branch protection command with the full `contexts` list.

### Intentionally blocked PR (evidence for "gates block merges")

```bash
git checkout main && git pull && git checkout -b demo/blocked-weak-policy
# Option A: add a WEAK example to the "must be accepted" list → password-policy job goes red
sed -i 's/^STRONG=($/STRONG=(\n  "Short1!"  # 7 chars: demo, must make CI fail/' scripts/check_password_policy.sh
# Option B: vulnerable pin → pip-audit job goes red
# sed -i 's/^PyMySQL==.*/PyMySQL==1.1.0/' requirements.txt     # CVE-2024-36039, fixed in 1.1.1
git commit -am "demo: weak password accepted by the policy gate (must be blocked by CI)"
git push -u origin demo/blocked-weak-policy
gh pr create --title "demo: blocked PR (weak password policy)" --body "Shows the CI gate blocking a merge."
gh pr checks --watch            # → password-policy (or pip-audit) FAILS, merge button blocked
# screenshot 09-xx, then fix:
git revert --no-edit HEAD && git push
gh pr checks --watch            # → all green
gh pr close --delete-branch     # nothing to merge after the revert
```

Option A output: `[FAIL] Shor*** (7 chars) ok=false, expected true` → `PASSWORD POLICY CHECK FAILED`, exit 1.

## PR 6 — ci/cd: delivery, release, rollback

- **Issue**: `CD: self-hosted runner deploy, semver release with approval, rollback`
- **Branch**: `feat/cicd-release-rollback`
- **Commit**: `ci(cd): deploy to k3s via self-hosted runner, release and rollback workflows`
- **Files**: `.github/workflows/cd.yml .github/workflows/release.yml .github/workflows/rollback.yml ops/deploy.sh ops/rollback.sh ops/install-runner.sh`

```bash
git checkout main && git pull && git checkout -b feat/cicd-release-rollback && \
git checkout staging/all -- .github/workflows/cd.yml .github/workflows/release.yml .github/workflows/rollback.yml ops/deploy.sh ops/rollback.sh ops/install-runner.sh && \
git commit -m "ci(cd): deploy to k3s via self-hosted runner, release and rollback workflows" && \
git push -u origin feat/cicd-release-rollback && gh pr create --fill
```

**Verify before merge**: runner online (`gh api repos/$REPO/actions/runners --jq '.runners[]|{name,status,labels:[.labels[].name]}'`);
`production` environment exists with you as reviewer. After merge: `cd` run green,
`curl http://<EIP>/info` shows the merge SHA.

**After merge → tag `v0.2.0`** (on the merge commit that `cd` already built):
```bash
git checkout main && git pull && git tag -a v0.2.0 -m "v0.2.0: k8s + gates + CD" && git push origin v0.2.0
gh run watch   # release waits for approval → approve in the UI → deploy → GitHub Release
```

## PR 7 — feat: monitoring + alerts

- **Issue**: `Monitoring: kube-prometheus-stack, ServiceMonitors, alerts, RED dashboard`
- **Branch**: `feat/monitoring-alerts`
- **Commit**: `feat(monitoring): prometheus stack, service monitors, alert rules, RED dashboard`
- **Files**: `monitoring/kps-values.yaml monitoring/dashboards/app-red.json monitoring/k6-load.js k8s/60-monitoring.yaml`

```bash
git checkout main && git pull && git checkout -b feat/monitoring-alerts && \
git checkout staging/all -- monitoring/kps-values.yaml monitoring/dashboards/app-red.json monitoring/k6-load.js k8s/60-monitoring.yaml && \
git commit -m "feat(monitoring): prometheus stack, service monitors, alert rules, RED dashboard" && \
git push -u origin feat/monitoring-alerts && gh pr create --fill
```

**Verify before merge**: on the VM `ops/bootstrap-cluster.sh` (installs kps, applies 60);
Prometheus targets `app` ×2 and `mysqld-exporter` UP; Grafana `/grafana` dashboard renders;
rules loaded (`kubectl -n dv-s23067305-2124 get prometheusrule`).

## PR 8 — feat: logging (Loki + Alloy)

- **Issue**: `Logging: Loki 14d retention, Alloy JSON parsing, request_id tracing`
- **Branch**: `feat/logging-loki-alloy`
- **Commit**: `feat(logging): loki with 14d retention and alloy json pipeline`
- **Files**: `monitoring/loki-values.yaml monitoring/alloy-values.yaml ops/trace-request.sh`

```bash
git checkout main && git pull && git checkout -b feat/logging-loki-alloy && \
git checkout staging/all -- monitoring/loki-values.yaml monitoring/alloy-values.yaml ops/trace-request.sh && \
git commit -m "feat(logging): loki with 14d retention and alloy json pipeline" && \
git push -u origin feat/logging-loki-alloy && gh pr create --fill
```

**Verify before merge**: `ops/bootstrap-cluster.sh` (installs loki/alloy);
`ops/trace-request.sh -u http://<EIP> -q` prints the log line; Grafana Explore shows it.

## PR 9 — feat: ops scripts + backup CronJob

- **Issue**: `Ops: daily S3 backup, restore test, healthcheck, secret rotation`
- **Branch**: `feat/ops-backup`
- **Commit**: `feat(ops): mysql backup cronjob, restore, healthcheck and secret rotation`
- **Files**: `k8s/50-backup.yaml ops/backup.sh ops/restore.sh ops/healthcheck.sh ops/rotate-secret.sh`

```bash
git checkout main && git pull && git checkout -b feat/ops-backup && \
git checkout staging/all -- k8s/50-backup.yaml ops/backup.sh ops/restore.sh ops/healthcheck.sh ops/rotate-secret.sh && \
git commit -m "feat(ops): mysql backup cronjob, restore, healthcheck and secret rotation" && \
git push -u origin feat/ops-backup && gh pr create --fill
```

**Verify before merge**: `ops/bootstrap-cluster.sh` (creates CronJob), `make backup` → object in
`s3://…-backups-…/mysql/YYYY/MM/DD/`; `ops/restore.sh -l` row counts; `ops/healthcheck.sh` exit 0;
`ops/rotate-secret.sh` completes and `/readyz` stays 200.

## PR 10 — docs: README, ADRs, runbook, cost, evidence, CHANGELOG

- **Issue**: `Docs: README, ADR 0001-0005, runbook, cost, evidence checklist`
- **Branch**: `docs/final-docs`
- **Commit**: `docs: readme, ADRs, runbook, cost estimate and evidence checklist`
- **Files**: `README.md docs PR_PLAN.md CHANGELOG.md`

```bash
git checkout main && git pull && git checkout -b docs/final-docs && \
git checkout staging/all -- README.md docs PR_PLAN.md CHANGELOG.md && \
git commit -m "docs: readme, ADRs, runbook, cost estimate and evidence checklist" && \
git push -u origin docs/final-docs && gh pr create --fill
```

(Fill the `YYYY-MM-DD` dates in CHANGELOG.md and the ADRs, and the dashboard / video links
in README.md before opening this PR. If `git checkout` reports CHANGELOG.md has no change,
drop it from the list.)

**Verify before merge**: Mermaid renders on GitHub, links work, `git diff main...staging/all --stat`
is empty afterwards (everything from staging is on main).

**After merge → tag `v1.0.0`, then `final`**:
```bash
git checkout main && git pull
git diff staging/all --stat          # must be empty
git tag -a v1.0.0 -m "v1.0.0: monitoring, logging, ops, docs" && git push origin v1.0.0
# approve the release run, wait for the GitHub Release
git tag -a final -m "final submission" && git push origin final
```

---

## First deploy from zero (exact commands)

Laptop, with fresh Learner Lab credentials in `~/.aws/credentials` (never committed):

```bash
# 1. buckets + backend config (state, backups, uploads)
infra/bootstrap-state.sh
cat infra/envs/prod/backend.hcl

# 2. infrastructure
cd infra/envs/prod
terraform init -backend-config=backend.hcl
terraform plan -out=tfplan
terraform apply tfplan
terraform output
terraform plan                       # → "No changes."
cd -

# 3. shell on the VM without SSH (user_data needs ~5 min; tail -f /var/log/bootstrap.log)
aws ssm start-session --target "$(terraform -chdir=infra/envs/prod output -raw instance_id)"
```

On the VM (SSM session):

```bash
sudo -iu ubuntu
git clone https://github.com/<owner>/dv-s23067305-2124-campus-platform.git
cd dv-s23067305-2124-campus-platform
ops/bootstrap-vm-check.sh

# 4. runner (token from your laptop: gh api -X POST repos/<owner>/dv-s23067305-2124-campus-platform/actions/runners/registration-token --jq .token)
ops/install-runner.sh -u https://github.com/<owner>/dv-s23067305-2124-campus-platform -t <TOKEN>

# 5. platform: ESO, kube-prometheus-stack, Loki, Alloy, MySQL, CronJob, monitors, dashboards
ops/bootstrap-cluster.sh

# 6. first deploy: push/merge to main (cd.yml) — or by hand once an image exists:
ops/deploy.sh <sha7>
ops/healthcheck.sh --skip-backup
```

From the laptop: `curl http://<EIP>/info`, Grafana at `http://<EIP>/grafana/`
(user `admin`, password: `aws secretsmanager get-secret-value --secret-id dv-s23067305-2124/app --query SecretString --output text | jq -r .grafana_admin_password`).

## Destroy + re-apply (evidence 13-xx)

```bash
terraform -chdir=infra/envs/prod destroy
terraform -chdir=infra/envs/prod apply      # new VM and a NEW Elastic IP → update README links
# the S3 buckets (state, backups, uploads) are not managed by Terraform and survive.
# then steps 3-6 again (runner: re-register), restore data:
ops/restore.sh -l -d campus --allow-prod
```
