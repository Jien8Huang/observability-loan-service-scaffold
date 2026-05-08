################################################################################
# RED metrics dashboard — Rate, Errors, Duration — plus K8s pod health.
# Authored as `datadog_dashboard` HCL (not JSON) for cleaner diffs and to avoid
# the round-trip churn of editing-in-UI then re-exporting.
#
# Gated on var.datadog_api_key being non-empty (provider noop otherwise).
################################################################################

resource "datadog_dashboard" "loan_service_red" {
  count       = var.datadog_api_key != "" ? 1 : 0
  title       = "YouLend Loan Service — RED + K8s Health"
  description = "Rate / Errors / Duration for the loan-api service plus pod-level K8s health. Updated by Terraform from observability/dashboards/loan-service-red.tf."
  layout_type = "ordered"
  reflow_type = "auto"

  template_variable {
    name             = "env"
    prefix           = "env"
    available_values = ["prod", "local"]
    defaults         = ["prod"]
  }

  template_variable {
    name             = "service"
    prefix           = "service"
    available_values = ["youlend-loan-api", "youlend-loan-web"]
    defaults         = ["youlend-loan-api"]
  }

  widget {
    note_definition {
      content          = "**RED metrics** — Rate, Errors, Duration. The chaos experiment in `chaos/pod-chaos-api-kill.yaml` exercises these widgets; alert thresholds in `observability/monitors/loan-service-monitors.tf` fire against the same series."
      background_color = "vivid_blue"
      font_size        = "14"
      text_align       = "left"
      show_tick        = false
    }
  }

  widget {
    timeseries_definition {
      title       = "Request rate (req/s)"
      title_align = "left"
      show_legend = true
      legend_layout = "horizontal"

      request {
        formula {
          formula_expression = "query1"
          alias              = "req/s"
        }
        query {
          metric_query {
            name        = "query1"
            data_source = "metrics"
            query       = "sum:trace.aspnet_core_mvc.request.hits{$service,$env}.as_rate()"
            aggregator  = "sum"
          }
        }
        display_type = "line"
        style {
          palette = "dog_classic"
        }
      }
    }
  }

  widget {
    timeseries_definition {
      title       = "Error rate (5xx %)"
      show_legend = true

      request {
        formula {
          formula_expression = "(errors / hits) * 100"
          alias              = "5xx %"
        }
        query {
          metric_query {
            name        = "errors"
            data_source = "metrics"
            query       = "sum:trace.aspnet_core_mvc.request.errors{$service,$env}.as_count()"
          }
        }
        query {
          metric_query {
            name        = "hits"
            data_source = "metrics"
            query       = "sum:trace.aspnet_core_mvc.request.hits{$service,$env}.as_count()"
          }
        }
        display_type = "line"
        style {
          palette = "warm"
        }
      }

      yaxis {
        min   = "0"
        scale = "linear"
      }
    }
  }

  widget {
    timeseries_definition {
      title       = "Latency p50 / p95 / p99 (ms)"
      show_legend = true

      request {
        formula {
          formula_expression = "p50"
          alias              = "p50"
        }
        formula {
          formula_expression = "p95"
          alias              = "p95"
        }
        formula {
          formula_expression = "p99"
          alias              = "p99"
        }
        query {
          metric_query {
            name        = "p50"
            data_source = "metrics"
            query       = "p50:trace.aspnet_core_mvc.request{$service,$env}"
          }
        }
        query {
          metric_query {
            name        = "p95"
            data_source = "metrics"
            query       = "p95:trace.aspnet_core_mvc.request{$service,$env}"
          }
        }
        query {
          metric_query {
            name        = "p99"
            data_source = "metrics"
            query       = "p99:trace.aspnet_core_mvc.request{$service,$env}"
          }
        }
        display_type = "line"
      }
    }
  }

  widget {
    timeseries_definition {
      title       = "Pod restart count"
      show_legend = true

      request {
        formula {
          formula_expression = "restarts"
        }
        query {
          metric_query {
            name        = "restarts"
            data_source = "metrics"
            query       = "sum:kubernetes.containers.restarts{$service,$env} by {pod_name}.as_count()"
          }
        }
        display_type = "bars"
        style {
          palette = "warm"
        }
      }
    }
  }

  widget {
    timeseries_definition {
      title       = "Pod CPU + memory"
      show_legend = true

      request {
        formula {
          formula_expression = "cpu"
          alias              = "CPU %"
        }
        query {
          metric_query {
            name        = "cpu"
            data_source = "metrics"
            query       = "avg:kubernetes.cpu.usage.total{$service,$env} by {pod_name}"
          }
        }
        display_type = "line"
      }

      request {
        formula {
          formula_expression = "mem"
          alias              = "Mem (MiB)"
        }
        query {
          metric_query {
            name        = "mem"
            data_source = "metrics"
            query       = "avg:kubernetes.memory.usage{$service,$env} by {pod_name}"
          }
        }
        display_type = "line"
      }
    }
  }

  widget {
    log_stream_definition {
      title          = "Recent ERROR logs (correlated with traces above)"
      title_align    = "left"
      indexes        = ["main"]
      query          = "service:youlend-loan-api status:error"
      message_display = "expanded-md"
      show_date_column = true
      show_message_column = true
      sort {
        column = "time"
        order  = "desc"
      }
    }
  }
}

output "dashboard_url" {
  description = "Datadog dashboard URL — paste into RUNBOOK.md and README."
  value       = var.datadog_api_key != "" ? "https://app.${var.datadog_site}/dashboard/${datadog_dashboard.loan_service_red[0].id}" : "<datadog trial not signed up yet>"
}
