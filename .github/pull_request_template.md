## What

<!-- One or two sentences: what this PR changes. -->

Closes #

## Why

<!-- The requirement / variant item this implements. -->

## How verified

- [ ] `make lint test` green locally
- [ ] CI gates green (lint-test, gitleaks, pip-audit, iac-scan, image-scan, password-policy, terraform)
- [ ] `terraform plan` reviewed (infra changes only)
- [ ] Deployed / tested on the k3s node (ops changes only)
- [ ] Docs / CHANGELOG updated

## Security checklist

- [ ] No secrets, keys or tfstate in the diff
- [ ] No new port opened in the security group (80/443 only)
- [ ] Images referenced by immutable tag (SHA / semver), never `latest`

## Screenshots / evidence

<!-- Paste output or attach screenshots (see docs/evidence/SCREENSHOTS.md). -->
