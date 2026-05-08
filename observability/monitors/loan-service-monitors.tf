################################################################################
# Datadog monitors (alerts) as code. Routes to email by default; replace
# `@candidate@example.com` with a Slack channel mention (e.g. `@slack-yl-alerts`)
# once a Slack integration is added.
#
# Concrete thresholds inlined per planning correction (R16) — the monitor
# stands alone if R20's SLO target is cut.
################################################################################

locals {
  alert_recipient = "@${replace(var.alert_email, "@", "@@")}" # Datadog convention; supports @user@domain
}

variable "alert_email" {
  description = "Email address to receive Datadog alerts. Replace with Slack channel mention if Slack is wired up."
  type        = string
  default     = "candidate@example.com"
}

resource "datadog_monitor" "loan_api_high_5xx_rate" {
  count = var.datadog_api_key != "" ? 1 : 0

  name    = "[loan-api] 5xx error rate > 1% (5m)"
  type    = "metric alert"
  message = <<-EOT
    Loan API is returning >1% 5xx responses sustained over 5 minutes.

    **Runbook:** https://github.com/${var.github_org}/${var.github_repo}/blob/main/RUNBOOK.md#loan-api-high-5xx-rate

    **Likely causes:**
    1. Pod crash loop — check `kubernetes.containers.restarts`.
    2. Downstream dependency (none currently — flag if introduced).
    3. Recent deploy regression — check `version:` tag at time of error spike.

    **Mitigation:**
    1. Roll back the most recent deploy: `helm rollback youlend-loan`.
    2. If pod restarts climbing, scale up: `kubectl scale deploy/youlend-loan-api --replicas=4`.

    Notify: ${local.alert_recipient}
  EOT

  query = "sum(last_5m):( sum:trace.aspnet_core_mvc.request.errors{service:youlend-loan-api,env:prod}.as_count() / sum:trace.aspnet_core_mvc.request.hits{service:youlend-loan-api,env:prod}.as_count() ) > 0.01"

  monitor_thresholds {
    critical = 0.01
    warning  = 0.005
  }

  notify_no_data    = false
  no_data_timeframe = 30
  evaluation_delay  = 60
  renotify_interval = 60

  tags = [
    "service:youlend-loan-api",
    "env:prod",
    "team:platform",
    "managed-by:terraform",
  ]
}

resource "datadog_monitor" "loan_api_p95_latency" {
  count = var.datadog_api_key != "" ? 1 : 0

  name    = "[loan-api] p95 latency > 500ms (10m)"
  type    = "metric alert"
  message = <<-EOT
    Loan API p95 latency is above 500ms sustained over 10 minutes.

    **Runbook:** https://github.com/${var.github_org}/${var.github_repo}/blob/main/RUNBOOK.md#loan-api-p95-latency-high

    **Likely causes:**
    1. Resource starvation (CPU throttling) — check pod CPU vs limits.
    2. Pod restart cascade affecting healthy replicas — check `kubernetes.containers.restarts`.

    **Mitigation:**
    1. Scale up: `kubectl scale deploy/youlend-loan-api --replicas=4`.
    2. Investigate slow trace: open APM and filter by service:youlend-loan-api duration:>500ms.

    Notify: ${local.alert_recipient}
  EOT

  query = "avg(last_10m):p95:trace.aspnet_core_mvc.request{service:youlend-loan-api,env:prod} > 0.5"

  monitor_thresholds {
    critical = 0.5
    warning  = 0.3
  }

  notify_no_data    = false
  evaluation_delay  = 60
  renotify_interval = 60

  tags = [
    "service:youlend-loan-api",
    "env:prod",
    "team:platform",
    "managed-by:terraform",
  ]
}

output "monitor_urls" {
  description = "Datadog monitor URLs — paste into RUNBOOK.md."
  value = var.datadog_api_key != "" ? {
    high_5xx_rate  = "https://app.${var.datadog_site}/monitors/${datadog_monitor.loan_api_high_5xx_rate[0].id}"
    p95_latency    = "https://app.${var.datadog_site}/monitors/${datadog_monitor.loan_api_p95_latency[0].id}"
  } : { high_5xx_rate = "<datadog trial not signed up yet>", p95_latency = "<datadog trial not signed up yet>" }
}
