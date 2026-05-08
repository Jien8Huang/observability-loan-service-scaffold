# RUNBOOK — YouLend Loan Service

> **Audience.** A first responder paged at 3am who has never seen this service before. Every section should give them a concrete first action within 60 seconds of opening the page.

## At a glance

| Item | Value |
|---|---|
| Service | `youlend-loan-api` (.NET 8) + `youlend-loan-web` (Angular/nginx) |
| Cluster | EKS `youlend-takehome` in `eu-west-2` |
| Datadog org / site | `datadoghq.eu` |
| Live URL | `https://${live_domain}/` (filled in README + here at deploy time) |
| Dashboard | [`YouLend Loan Service — RED + K8s Health`](#) — link from `terraform output dashboard_url` |
| Monitors | [High 5xx rate](#monitor-loan-api-high-5xx-rate), [p95 latency](#monitor-loan-api-p95-latency-high) |
| Source repo | `https://github.com/${gh_org}/${gh_repo}` |

## How to access things

```bash
# Cluster
aws eks update-kubeconfig --region eu-west-2 --name youlend-takehome
kubectl get pods -n default
kubectl logs -n default -l app.kubernetes.io/component=api --tail=50 -f

# Datadog
open "https://app.datadoghq.eu/dashboard/<id-from-terraform-output>"

# Tear-down (run after submission review window)
make destroy
```

---

## Monitor: `loan-api-high-5xx-rate`

**Condition.** `5xx_count / total_count > 1%` over a 5-minute window.

**Most likely causes (ranked):**

1. **Pod crash loop after deploy** — the API container fails to start (missing env, bad image). Check `kubectl get pods -l app.kubernetes.io/component=api`. If `RESTARTS` > 3 within 10 minutes, this is the cause.
2. **OTel exporter blocked the startup probe** — if the Datadog Agent's OTLP receiver is unreachable, the OTel SDK still runs but exporter calls back-off. Symptom: traces stop appearing in APM ~2 min before 5xx rate climbs. Check that the Datadog Agent DaemonSet is `Ready` on every node.
3. **Recent deploy regression** — open the dashboard, filter the error rate widget by `version:` tag — if a single version dominates the errors, that's the culprit.
4. **In-memory store overflow** (unlikely; intentional non-goal but possible under sustained load) — pod CPU at limits, GC pauses driving p95.

**Diagnostic Datadog queries.** Open these saved views in order; each takes <30 seconds:

- *Failing requests, last 15 min:* `service:youlend-loan-api status:error @http.status_code:>=500`
- *Traces with their correlated logs:* APM → service `youlend-loan-api` → filter `Errors`. Click a trace, the log panel populates if R19 (trace↔log correlation) is healthy.
- *Pod restart counter:* `sum:kubernetes.containers.restarts{service:youlend-loan-api}.as_count()` — bars going up = pod crashes.

**Mitigation (try in order):**

1. **Roll back the deploy.**
   ```bash
   helm history youlend-loan -n default
   helm rollback youlend-loan <previous-revision> -n default
   ```
   This is safe — the chart uses `--atomic`, so rollback completes in <60s and rolling-updates pods back to the prior image.

2. **Scale up if pods are healthy but starved.** If errors are caused by latency timeout cascades (not crashes), scale:
   ```bash
   kubectl scale deploy/youlend-loan-api -n default --replicas=4
   ```

3. **If the OTel exporter is blocking startup**, remove the OTLP env vars from the Deployment as an emergency switch:
   ```bash
   kubectl set env deploy/youlend-loan-api -n default OTEL_EXPORTER_OTLP_ENDPOINT-
   kubectl rollout restart deploy/youlend-loan-api -n default
   ```
   This removes telemetry export but keeps the API serving traffic. Re-enable after the Datadog Agent is healthy.

**When to declare resolved.** Monitor returns to OK and stays there for 15 minutes; one full chaos-experiment cycle (`make chaos-experiment`) passes without re-firing.

---

## Monitor: `loan-api-p95-latency-high`

**Condition.** `p95(loan-api request duration) > 500ms` over a 10-minute window.

**Most likely causes:**

1. **CPU throttling** — pod CPU at limit. Check `avg:kubernetes.cpu.usage.total{service:youlend-loan-api} by {pod_name}` against the 500m limit set in `values.prod.yaml`.
2. **Pod restart cascade** — chaos experiment running unintentionally, or a node-level disruption.
3. **Cold-start spike from a fresh deploy** — usually self-resolves within 2 minutes; if not, treat as #1 or #2.

**Diagnostic queries:**
- *Latency by route:* `p95:trace.aspnet_core_mvc.request{service:youlend-loan-api} by {resource_name}` — tells you which endpoint is slow.
- *CPU throttling:* `avg:kubernetes.cpu.cfs.throttled.seconds.total{service:youlend-loan-api}` — non-zero means the pod is being throttled.

**Mitigation:**
1. Bump CPU limits in `values.prod.yaml` (e.g., `500m → 1000m`) and `helm upgrade`. Document the change.
2. Scale horizontally as a quick mitigation: `kubectl scale deploy/youlend-loan-api --replicas=4`.

---

## Trace ↔ Log correlation troubleshooting

If clicking a trace in Datadog APM and selecting "View related logs" returns *no logs* even though logs are visible elsewhere in Datadog, the trace_id format mismatched between the OTel SDK and the log enricher.

**Decision tree:**

1. **Confirm both surfaces are receiving data.** APM must show the trace; Logs must show the log line. If either is missing, fix that first (this section assumes both are present, just unlinked).

2. **Check the log shape.** In Datadog Logs, find a log line for the request. Confirm it has:
   - `dd.trace_id` (32 chars hex)
   - `dd.span_id` (16 chars hex)
   - `dd.service` matching the APM service name
   - `dd.env` matching the APM env tag
   If `dd.service` doesn't match (e.g., log says `youlend-loan-api` but APM says `youlend-loan`), the Datadog Agent's `clusterName` or pod label `tags.datadoghq.com/service` is wrong. Reconcile in `infra/helm/youlend-loan/templates/_helpers.tpl`.

3. **If shape looks right but linking still fails**, the trace_id encoding is wrong. Datadog accepts 128-bit hex *only* if log indexing is configured for it. Toggle:
   - In `api/src/Logging/DatadogTraceEnricher.cs`, the enricher uses `Activity.Current?.TraceId.ToHexString()` which yields 128-bit hex.
   - As a fallback, format as the lower-64-bit decimal: `BitConverter.ToInt64(activity.TraceId.ToByteArray(), 8).ToString()`.
   - Redeploy and retest.

4. **If still failing**, run a packet trace on the Datadog Agent's logs intake to confirm the `dd.trace_id` field is reaching Datadog with the expected key name (Fluent Bit `modify` filters can silently rename fields).

This is captured in detail because it is the single most-likely thing to consume a half-day during implementation.

---

## Chaos experiments — running safely

**Pre-flight:** confirm the live URL is healthy (`make smoke-prod`), the Datadog dashboard is open, and you have a baseline of ~5 minutes of clean data.

**Run:**
```bash
make chaos-experiment
```
This runs `scripts/chaos-experiment.sh` end-to-end: starts a k6 load Job, waits 60s for steady-state, applies and removes `chaos/pod-chaos-api-kill.yaml` five times at 60s intervals, then collects the k6 log to `load/last-run.log`.

**Stop the experiment manually if anything goes wrong:**
```bash
kubectl delete -f chaos/pod-chaos-api-kill.yaml
kubectl delete job/k6-loan-load
```

**Post-run:** capture screenshots of the dashboard for `docs/chaos-report.md`. The MTTR (alert fire → alert recover) is read from the Datadog event timeline for the monitor.

---

## Tear-down

Triggered automatically by the takedown date in the README. To do it manually:

```bash
make destroy
```

This runs `helm uninstall` then `terraform destroy`. Datadog org and Auth0 application persist; archive them via the Datadog and Auth0 dashboards if no longer needed.

The ECR images can be deleted via `aws ecr batch-delete-image` or left to the lifecycle policy (10 most recent retained).

---

## Production hardening — what I'd do next

This RUNBOOK was written for a take-home. For real production, the items I would add before pager-duty rotation:

- **Real authn on the API** — currently Auth0 protects the SPA only. Add JWT bearer validation middleware on the API.
- **Multi-AZ EKS** — currently single-AZ for cost. Cluster-autoscaler + spot fallback for cost-effective multi-AZ.
- **Secrets via External Secrets Operator** — Datadog API key currently lives in a Kubernetes Secret directly populated from Terraform. Production: AWS Secrets Manager backing.
- **PagerDuty / Opsgenie integration** — the monitors here route to email; production would route via Datadog → PagerDuty with on-call rotation.
- **DORA scorecard + Backstage `catalog-info.yaml`** — service health surface for engineers other than the on-call.
- **Synthetic monitors** — Datadog synthetics for the live URL, alongside the metric-based monitors.
- **Burn-rate alerts** — formal SLO with 1h + 6h burn-rate windows (Google SRE workbook chapter 5).
