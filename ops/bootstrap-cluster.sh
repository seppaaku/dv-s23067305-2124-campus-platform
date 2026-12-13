#!/usr/bin/env bash
# Installs the platform on the k3s node (run once, as ubuntu, from a repo clone):
#   External Secrets Operator -> namespaces + secrets -> kube-prometheus-stack
#   -> Loki -> Alloy -> MySQL -> app service/ingress/HPA -> backup CronJob
#   -> ServiceMonitors/PrometheusRule -> Grafana dashboards ConfigMap.
# Idempotent: helm upgrade --install and kubectl apply everywhere.
# Incremental: a step whose files are not in the repo yet (PRs merged one by
# one) is skipped with a message, so the script can be re-run after each PR.
set -Eeuo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

ESO_VERSION="${ESO_VERSION:-2.15.0}"
KPS_VERSION="${KPS_VERSION:-96.2.1}"
LOKI_VERSION="${LOKI_VERSION:-7.7.0}"
ALLOY_VERSION="${ALLOY_VERSION:-1.16.1}"
SKIP_MONITORING=false

usage() {
  cat <<USAGE
Usage: $(basename "$0") [--skip-monitoring] [-h]

Pinned charts: external-secrets $ESO_VERSION, kube-prometheus-stack $KPS_VERSION,
loki $LOKI_VERSION, alloy $ALLOY_VERSION (override with *_VERSION env vars).

Exit codes: 0 ok, 1 a step failed, 2 missing prerequisite.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-monitoring) SKIP_MONITORING=true; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

require kubectl helm aws
cd "$REPO_ROOT"
kubectl get nodes >/dev/null || die 2 "kubectl cannot reach the cluster (KUBECONFIG=$KUBECONFIG)"
aws secretsmanager describe-secret --secret-id "$SECRET_ID" >/dev/null ||
  die 2 "secret $SECRET_ID not found: run terraform apply first"

have() { [[ -e "$REPO_ROOT/$1" ]] || { log "   skip: $1 not in this revision yet"; return 1; }; }

log "1/9 helm repositories"
helm repo add external-secrets https://charts.external-secrets.io --force-update >/dev/null
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts --force-update >/dev/null
helm repo update >/dev/null

log "2/9 External Secrets Operator $ESO_VERSION"
helm upgrade --install external-secrets external-secrets/external-secrets \
  --version "$ESO_VERSION" -n external-secrets --create-namespace \
  --set installCRDs=true --wait --timeout 10m

log "3/9 namespaces, ClusterSecretStore, ExternalSecrets"
kubectl apply -f k8s/00-namespace.yaml
kubectl apply -f k8s/10-external-secrets.yaml
ensure_ecr_secret
for es in app-secrets mysql-secrets mysqld-exporter; do
  kc wait --for=condition=Ready "externalsecret/$es" --timeout=180s ||
    die 1 "ExternalSecret $es not synced (check: kubectl -n $NAMESPACE describe externalsecret $es)"
done
kubectl -n monitoring wait --for=condition=Ready externalsecret/grafana-admin --timeout=180s

if ! $SKIP_MONITORING; then
  log "4/9 kube-prometheus-stack $KPS_VERSION"
  if have monitoring/kps-values.yaml; then
    helm upgrade --install kps prometheus-community/kube-prometheus-stack \
      --version "$KPS_VERSION" -n monitoring -f monitoring/kps-values.yaml --wait --timeout 15m
  fi

  log "5/9 Loki $LOKI_VERSION (retention 14d)"
  if have monitoring/loki-values.yaml; then
    helm upgrade --install loki grafana/loki \
      --version "$LOKI_VERSION" -n monitoring -f monitoring/loki-values.yaml --wait --timeout 10m
  fi

  log "6/9 Alloy $ALLOY_VERSION"
  if have monitoring/alloy-values.yaml; then
    helm upgrade --install alloy grafana/alloy \
      --version "$ALLOY_VERSION" -n monitoring -f monitoring/alloy-values.yaml --wait --timeout 10m
  fi
fi

log "7/9 config + MySQL"
render_manifest k8s/20-config.yaml | kubectl apply -f -
kubectl apply -f k8s/30-mysql.yaml
kc rollout status statefulset/mysql --timeout=10m || die 1 "MySQL did not become ready"

log "8/9 app service/ingress/HPA + backup CronJob"
kubectl apply -f k8s/40-app.yaml
if have k8s/50-backup.yaml && have ops/backup.sh; then
  apply_backup_script
  render_manifest k8s/50-backup.yaml | kubectl apply -f -
fi

if ! $SKIP_MONITORING && have k8s/60-monitoring.yaml && kubectl get crd servicemonitors.monitoring.coreos.com >/dev/null 2>&1; then
  log "9/9 ServiceMonitors, alerts, dashboards"
  kubectl apply -f k8s/60-monitoring.yaml
  kubectl -n monitoring create configmap grafana-dashboards \
    --from-file=monitoring/dashboards/ --dry-run=client -o yaml |
    kubectl label --local -f - grafana_dashboard=1 -o yaml |
    kubectl apply -f -
fi

log "platform ready. First app deploy: ops/deploy.sh <sha7> (or push to main)."
kubectl get pods -A
