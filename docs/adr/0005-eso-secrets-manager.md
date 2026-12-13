# ADR 0005 — AWS Secrets Manager + External Secrets Operator

- Status: accepted
- Date: YYYY-MM-DD

## Context

Secrets (MySQL root/admin/app_rw/app_ro/exporter, SECRET_KEY, Grafana admin) must
never be in git, images or Terraform variables, and must be rotatable.

## Decision

- Terraform generates every password with `random_password` (length 24 ≥ 14,
  ≥ 2 symbols, mixed case, digits) and stores them in ONE JSON secret
  `dv-s23067305-2124/app` (`recovery_window_in_days = 0` for Learner Lab re-creates,
  `ignore_changes = [secret_string]` so rotations are not reverted).
- ESO `ClusterSecretStore` uses the node's instance role (default AWS credential chain
  through IMDSv2, hop limit 2) — no keys.
- Each consumer gets only its keys: app (`SECRET_KEY`, `DB_PASSWORD`), MySQL, exporter,
  Grafana. The app reads them as **files** (`*_FILE`), not env values.
- `refreshInterval: 1m`; `ops/rotate-secret.sh` performs a zero-downtime rotation using
  MySQL dual passwords (`RETAIN CURRENT PASSWORD` → sync → restart → `DISCARD OLD PASSWORD`).

## Consequences

- ✅ Single source of truth, audit trail in CloudTrail, rotation in minutes.
- ❌ Secret values are in Terraform state → state bucket is encrypted, versioned,
  private, TLS-only, never in git.
- ❌ Any pod on the node could use the instance role (single-node trade-off, documented).

## Alternatives considered

- **SSM Parameter Store**: fine too; Secrets Manager chosen for JSON secrets and rotation semantics.
- **Sealed Secrets / SOPS**: secrets would live (encrypted) in git; key management on the node.
