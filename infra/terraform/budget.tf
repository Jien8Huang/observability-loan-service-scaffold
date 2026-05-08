resource "aws_budgets_budget" "demo_cap" {
  name              = "${var.project}-monthly"
  budget_type       = "COST"
  limit_amount      = tostring(var.monthly_budget_gbp)
  limit_unit        = "GBP"
  time_unit         = "MONTHLY"
  time_period_start = "2026-05-01_00:00"

  # No notification subscriber configured — set BUDGET_ALERT_EMAIL via Terraform var
  # if you want email notifications. Console alarm in the AWS Billing UI is enough
  # for the take-home demo window.
}
