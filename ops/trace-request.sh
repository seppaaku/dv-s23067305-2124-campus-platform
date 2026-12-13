#!/usr/bin/env bash
# Sends one request with a known x-request-id and prints the LogQL query that
# finds its log line in Loki (optionally runs the query through a port-forward).
set -Eeuo pipefail
# shellcheck source=ops/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

REQ_PATH="/info"
QUERY=false

usage() {
  cat <<USAGE
Usage: $(basename "$0") [-u base_url] [-p path] [-q] [-h]

  -u URL   app base URL (default $APP_URL)
  -p PATH  request path (default $REQ_PATH)
  -q       also query Loki via kubectl port-forward (needs kubectl access)

Exit codes: 0 ok, 1 request or query failed, 2 usage error.
USAGE
}

while getopts ":u:p:qh" opt; do
  case "$opt" in
    u) APP_URL="$OPTARG" ;;
    p) REQ_PATH="$OPTARG" ;;
    q) QUERY=true ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
require curl

RID="trace-$(date -u +%Y%m%d%H%M%S)-${RANDOM}"
log "GET $APP_URL$REQ_PATH with x-request-id: $RID"
curl -sS -D - -o /dev/null --max-time 10 -H "x-request-id: $RID" "$APP_URL$REQ_PATH" |
  grep -iE '^(HTTP|x-request-id)' || die 1 "request failed"

LOGQL="{namespace=\"$NAMESPACE\", app=\"app\"} | request_id=\"$RID\""
cat <<OUT

Grafana -> Explore -> Loki, paste:
  $LOGQL
or, to see the parsed fields:
  {namespace="$NAMESPACE", app="app"} | request_id="$RID" | json
OUT

if $QUERY; then
  require kubectl jq
  sleep 5 # let Alloy ship the line
  kubectl -n monitoring port-forward svc/loki 3100:3100 >/dev/null 2>&1 &
  pf=$!
  trap 'kill "$pf" 2>/dev/null || true' EXIT
  sleep 3
  curl -sS -G "http://127.0.0.1:3100/loki/api/v1/query_range" \
    --data-urlencode "query=$LOGQL" --data-urlencode "since=15m" --data-urlencode "limit=20" |
    jq -r '.data.result[].values[][1]' | grep . || die 1 "no log line found for $RID yet (retry in a few seconds)"
fi
