# Chaos Engineering — Loan API

## Hypothesis

Under sustained 10 RPS load, killing one API pod every 60 seconds for 5 minutes should produce:

- **Error rate** below 0.5% (each kill drains a few in-flight requests; the rolling-update plus `terminationGracePeriodSeconds: 30` should drain gracefully).
- **p95 latency degradation** less than 2× baseline during the experiment window.
- **Full recovery** within 30 seconds of the chaos resource being removed.
- **Monitor `loan-api-high-5xx-rate`** transitions through ALERT → OK in fewer than 10 minutes.

## Documented SLO target (R20)

> 99% of POST /loans requests succeed with p95 latency < 200ms over a 30-minute steady-state window.

The chaos experiment measures recovery against this target. If the error rate exceeds 1% sustained for >5 minutes, the SLO budget is consumed for the day.

## Blast radius

- API pods only (`app.kubernetes.io/component=api` label selector).
- No impact on the SPA (`web` Deployment), Datadog, Fluent Bit, or other namespaces.
- No persistent state lost (in-memory store; loss-on-restart is intentional per the brief).
- ALB target group fails over automatically (10s health-check interval).

## Running the experiment

```bash
# From repo root:
make chaos-experiment
```

This runs `scripts/chaos-experiment.sh` end-to-end:

1. Apply `load/k6-job.yaml` (k6 load Job in-cluster).
2. Wait 60 seconds for steady-state baseline.
3. Loop 5 times:
   - `kubectl apply -f chaos/pod-chaos-api-kill.yaml`
   - Sleep 60 seconds (the chaos resource has `duration: 60s`, then completes).
   - `kubectl delete -f chaos/pod-chaos-api-kill.yaml`
4. Sleep 60 seconds for recovery.
5. Capture `kubectl logs job/k6-loan-load > load/last-run.log`.
6. Cleanup the load Job.

## Stopping the experiment manually

```bash
kubectl delete -f chaos/pod-chaos-api-kill.yaml
kubectl delete job/k6-loan-load
```

## Capturing the chaos report

After the experiment completes (~7 min total), capture screenshots of the Datadog dashboard at:

- T-2 min: baseline RED metrics, monitor in OK.
- T+1 min: load running, monitor still OK.
- T+2 min: first chaos kill, error rate visibly spiked.
- T+5 min: monitor in ALERT.
- T+8 min: chaos cleared, error rate back to baseline.
- T+10 min: monitor returns to OK.

Then update `docs/chaos-report.md` (skeleton in repo) with the actual numbers and screenshot links.
