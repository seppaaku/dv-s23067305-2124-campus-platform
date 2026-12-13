# ADR 0001 — Single-node k3s on EC2 as the orchestration platform

- Status: accepted
- Date: YYYY-MM-DD
- Deciders: Zharaskhan Miramuly (s23067305)

## Context

The variant requires Kubernetes as a single-node k3s cluster. Constraints of AWS
Learner Lab: no EKS-friendly IAM (only `LabRole`/`LabInstanceProfile`), a session
that stops every 4 hours, a small budget, and no ability to create service-linked
roles for managed services.

## Decision

Run k3s (pinned version) on one `t3.medium` Ubuntu 24.04 instance created by
Terraform. k3s brings Traefik (ingress on 80/443), the local-path provisioner
(PVCs on the root gp3 volume), metrics-server (HPA) and a NetworkPolicy controller.
It is installed by `user_data` as a systemd service so it survives every
stop/start of the lab.

## Consequences

- ✅ Real Kubernetes API (Deployments, HPA, CronJobs, ServiceMonitors) at the cost of one VM.
- ✅ Survives the 4 h stop/start: systemd + PVCs on EBS + Elastic IP.
- ❌ Single point of failure: node loss = outage. Mitigated by daily S3 backups and
  a fully reproducible rebuild (`terraform apply` + `ops/bootstrap-cluster.sh`).
- ❌ "High availability" of the app is only pod-level (2+ replicas, PDB, rolling updates).
- ❌ 4 GiB RAM limits the monitoring stack; resources are tuned in `monitoring/*.yaml`.

## Alternatives considered

- **EKS**: needs IAM roles we cannot create; control plane ~2.4 USD/day.
- **Docker Compose on EC2**: no HPA, probes-driven rollouts, or CronJobs; weaker story.
- **Multi-node k3s**: doubles cost; not required by the variant.
