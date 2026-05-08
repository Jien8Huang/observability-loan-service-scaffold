#!/usr/bin/env bash
# Orchestrates the full chaos experiment end-to-end:
#   1. Start k6 load Job in-cluster
#   2. Steady-state warmup (60s)
#   3. Loop 5x: apply pod-kill chaos, sleep 60s, delete chaos
#   4. Recovery wait (60s)
#   5. Capture k6 logs to load/last-run.log
#   6. Cleanup
#
# Total runtime ~ 8 minutes. The orchestration lives in bash rather than in YAML
# (chaos-mesh's Schedule CRD) because:
#   (a) one moving part fewer to debug at chaos-experiment time
#   (b) the loop boundaries are more legible in bash than in CRD spec
#   (c) easy to abort with Ctrl-C — `trap` cleans up

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NS="${NAMESPACE:-default}"
LOG="${ROOT}/load/last-run.log"

cleanup() {
  echo "[chaos] cleanup — removing chaos and load resources"
  kubectl -n "${NS}" delete -f "${ROOT}/chaos/pod-chaos-api-kill.yaml" --ignore-not-found
  kubectl -n "${NS}" delete job/k6-loan-load --ignore-not-found
  kubectl -n "${NS}" delete configmap/k6-loan-load-script --ignore-not-found
}
trap cleanup INT TERM

echo "[chaos] preflight — confirming target pods exist"
kubectl -n "${NS}" get deploy youlend-loan-api -o name >/dev/null

echo "[chaos] preflight — confirming chaos-mesh CRD is installed"
kubectl get crd podchaos.chaos-mesh.org >/dev/null

echo "[chaos] step 1/6 — creating load configmap from load/k6-loan-load.js"
kubectl -n "${NS}" create configmap k6-loan-load-script \
  --from-file=loan-load.js="${ROOT}/load/k6-loan-load.js" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "[chaos] step 2/6 — applying load Job"
kubectl -n "${NS}" apply -f "${ROOT}/load/k6-job.yaml"
kubectl -n "${NS}" wait --for=condition=ready pod -l app.kubernetes.io/name=k6-loan-load --timeout=60s

echo "[chaos] step 3/6 — steady-state baseline (60s)"
sleep 60

echo "[chaos] step 4/6 — chaos loop (5 × 60s pod-kill)"
for i in 1 2 3 4 5; do
  echo "  iteration ${i}/5 — applying pod-chaos at $(date -u +%T)"
  kubectl -n "${NS}" apply -f "${ROOT}/chaos/pod-chaos-api-kill.yaml"
  sleep 60
  kubectl -n "${NS}" delete -f "${ROOT}/chaos/pod-chaos-api-kill.yaml" --ignore-not-found
done

echo "[chaos] step 5/6 — recovery wait (60s)"
sleep 60

echo "[chaos] step 6/6 — capturing k6 logs"
kubectl -n "${NS}" logs job/k6-loan-load > "${LOG}"
echo "[chaos] k6 summary saved to ${LOG}"

cleanup
trap - INT TERM

echo ""
echo "[chaos] experiment complete. Capture screenshots from the Datadog dashboard"
echo "        and update docs/chaos-report.md with the observed numbers."
