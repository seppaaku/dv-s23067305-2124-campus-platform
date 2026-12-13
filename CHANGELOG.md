# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions follow
[Semantic Versioning](https://semver.org/). Each `## [x.y.z]` section is used
verbatim as the GitHub Release notes by `.github/workflows/release.yml`.

## [Unreleased]

## [1.0.0] - YYYY-MM-DD

### Added
- Monitoring: kube-prometheus-stack (Prometheus, Alertmanager, Grafana at `/grafana`),
  ServiceMonitors for the app and mysqld-exporter, RED dashboard.
- Alerts: `HighErrorRate` (5xx > 4 % over 5m), `HighLatencyP95` (> 300 ms), `AppDown`, `MySQLDown`.
- Logging: Loki (single binary, 14-day retention) + Alloy; JSON logs parsed, `request_id`
  as structured metadata; `ops/trace-request.sh`.
- Ops scripts: backup / restore / healthcheck / rotate-secret / bootstrap checks.
- Daily MySQL backup CronJob (`8 1 * * *` UTC) to S3 with a 14-day lifecycle.
- Docs: README, ADRs 0001-0005, runbook, cost estimate, evidence checklist.

### Changed
- MySQL users' passwords can be rotated with zero downtime (dual password).

## [0.2.0] - YYYY-MM-DD

### Added
- Kubernetes manifests: MySQL 8.4 StatefulSet with validate_password (length 14,
  1 special char, MEDIUM), least-privilege users, NetworkPolicy; app Deployment,
  Service, Ingress, HPA (CPU 50 %, 2-6), PDB.
- External Secrets Operator syncing AWS Secrets Manager `dv-s23067305-2124/app`.
- CI security gates: gitleaks (full history), pip-audit, Trivy IaC + image scan,
  password-policy gate, Terraform validate.
- CD to k3s via self-hosted runner, semver release with approval, manual rollback.

## [0.1.0] - YYYY-MM-DD

### Added
- Variant configuration: "Coding Challenges", owner Zharaskhan Miramuly (s23067305).
- Password policy: minimum length 14, symbol required (`PASSWORD_REQUIRE_SYMBOL`).
- Terraform: VPC 10.205.0.0/16, public/private subnets, SG 80/443 only, k3s node
  (t3.medium, IMDSv2, LabInstanceProfile, EIP), ECR (immutable, scan on push),
  Secrets Manager, S3 backup lifecycle; S3 remote state with lock file.
- Container image tagged by git SHA and semver, never `latest`.
