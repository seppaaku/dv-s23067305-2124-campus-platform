# ADR 0004 — Loki + Alloy for logs, 14-day retention

- Status: accepted
- Date: YYYY-MM-DD

## Context

The variant requires central logging with Loki + Alloy. The app already writes one
JSON object per line with `level` and `request_id`. Backups and logs both keep 14 days.

## Decision

- Loki chart in **SingleBinary** mode, filesystem storage on a 5 Gi local-path PVC,
  TSDB schema v13, `retention_period: 336h` enforced by the compactor
  (`retention_enabled: true`).
- Alloy DaemonSet discovers pods via the Kubernetes API, parses JSON, promotes only
  low-cardinality fields to labels (`namespace`, `app`, `pod`, `container`, `level`)
  and stores `request_id` as **structured metadata** (queryable, not indexed).
- Grafana gets Loki as an additional datasource; `ops/trace-request.sh` prints the LogQL.

## Consequences

- ✅ Request tracing: `{namespace="dv-s23067305-2124", app="app"} | request_id="..."`.
- ✅ No label-cardinality explosion from request IDs.
- ❌ Logs on the node's disk: lost with the node (acceptable for a 14-day window).

## Alternatives considered

- **CloudWatch Logs**: needs agent permissions and costs per GB; variant asks for Loki.
- **Promtail**: deprecated in favour of Alloy.
- **request_id as a label**: unbounded cardinality, slow Loki.
