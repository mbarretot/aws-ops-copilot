# Cost guardrail (ADR-0005). Created on real AWS only: skipped on Floci.
# Teardown of everything in this stack: `make floci-destroy` (Floci) or
# `terraform destroy` (real AWS, explicit go-ahead required).
resource "aws_budgets_budget" "lab" {
  count        = var.use_floci ? 0 : 1
  name         = "${local.name}-monthly"
  budget_type  = "COST"
  time_unit    = "MONTHLY"
  limit_amount = tostring(var.budget_limit_usd)
  limit_unit   = "USD"

  dynamic "notification" {
    for_each = [80, 100]
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.alert_email]
    }
  }

  lifecycle {
    precondition {
      condition     = var.alert_email != ""
      error_message = "alert_email is required on real AWS: the budget must alert at 80% and 100%."
    }
  }
}
