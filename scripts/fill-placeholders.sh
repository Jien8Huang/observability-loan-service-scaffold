#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

LIVE_DOMAIN="${LIVE_DOMAIN:-}"
TAKEDOWN_DATE="${TAKEDOWN_DATE:-}"
LOOM_URL="${LOOM_URL:-}"
DASHBOARD_URL="${DASHBOARD_URL:-}"

if [[ -z "${LIVE_DOMAIN}" || -z "${TAKEDOWN_DATE}" || -z "${LOOM_URL}" || -z "${DASHBOARD_URL}" ]]; then
  echo "Missing required env vars. Provide:"
  echo "  LIVE_DOMAIN, TAKEDOWN_DATE, LOOM_URL, DASHBOARD_URL"
  echo ""
  echo "Example:"
  echo "  LIVE_DOMAIN=example.com TAKEDOWN_DATE=2026-05-20 LOOM_URL=https://loom.com/... DASHBOARD_URL=https://app.datadoghq.eu/... \\"
  echo "    ./scripts/fill-placeholders.sh"
  exit 2
fi

files=(
  "${ROOT_DIR}/README.md"
  "${ROOT_DIR}/RUNBOOK.md"
)

for f in "${files[@]}"; do
  if [[ ! -f "${f}" ]]; then
    echo "File not found: ${f}"
    exit 1
  fi
done

perl -0777 -i -pe "s#https://<live_domain>/#https://${LIVE_DOMAIN}/#g; s#<live_domain>#${LIVE_DOMAIN}#g" "${files[@]}"
perl -0777 -i -pe "s#<takedown_date>#${TAKEDOWN_DATE}#g" "${files[@]}"
perl -0777 -i -pe "s#<loom-url>#${LOOM_URL}#g" "${files[@]}"
perl -0777 -i -pe "s#https://app\\.datadoghq\\.eu/dashboard/<id>#${DASHBOARD_URL}#g; s#<dashboard-url>#${DASHBOARD_URL}#g" "${files[@]}"

echo "Updated placeholders in:"
printf -- "- %s\n" "${files[@]#${ROOT_DIR}/}"

