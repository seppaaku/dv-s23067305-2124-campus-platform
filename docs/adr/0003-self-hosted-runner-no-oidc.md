# ADR 0003 — Deploy with a self-hosted GitHub runner on the node (no OIDC, no keys)

- Status: accepted
- Date: YYYY-MM-DD

## Context

The standard way for GitHub Actions to reach AWS is OIDC + an IAM role. Learner Lab
forbids creating IAM roles and identity providers, and its session credentials
expire every few hours, so storing them as GitHub secrets would be both insecure
and broken.

## Decision

Install a GitHub Actions runner (v2.338.2, label `k3s`) on the k3s node as a
systemd service (`ops/install-runner.sh`). CD, release and rollback jobs run there
with `runs-on: [self-hosted, k3s]` and use the **instance profile** credentials
(IMDSv2) for ECR/S3/Secrets Manager and the local kubeconfig for kubectl.
CI gates that need no AWS access run on GitHub-hosted `ubuntu-latest`.

## Consequences

- ✅ Zero long-lived AWS keys anywhere (repo, GitHub secrets, laptop config).
- ✅ Deploy needs no inbound port (the runner polls GitHub over HTTPS) → SG stays 80/443.
- ❌ The runner shares the node with production: only trusted workflows on `main`/tags
  use it; the repo must not run untrusted fork PRs on self-hosted runners.
- ❌ When the lab is stopped, CD jobs queue until the VM is back.

## Alternatives considered

- **OIDC role**: impossible in Learner Lab.
- **Session keys in GitHub secrets**: expire every session, violate "no long-lived keys".
- **Pull-based GitOps (Argo CD/Flux)**: heavier on a 4 GiB node; image push still needs AWS creds.
