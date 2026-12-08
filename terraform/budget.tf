# A safety net for a tenancy with a card on file. Oracle emails once the
# month's actual spend reaches the amount below, in the account's currency.
# Budgets only warn: nothing here stops or limits spending. Oracle checks
# alert rules once every 24 hours, so a charge can run for up to a day first.

locals {
  # Whole units of the account's currency. The plan is to spend nothing, so
  # the first unit of real cost is already worth an email.
  budget_alert_at = 1
}

resource "oci_budget_budget" "tenancy" {
  # Budgets always live in the root compartment, whatever they track.
  compartment_id = var.tenancy_ocid
  display_name   = "${var.name_prefix}-no-spend"
  description    = "Tracks all spending in the tenancy. The goal is zero."

  # The root compartment and every compartment under it.
  target_type = "COMPARTMENT"
  targets     = [var.tenancy_ocid]

  amount       = local.budget_alert_at
  reset_period = "MONTHLY"
}

resource "oci_budget_alert_rule" "any_spend" {
  budget_id      = oci_budget_budget.tenancy.id
  display_name   = "${var.name_prefix}-any-spend"
  description    = "Emails when real spending this month reaches the budget."
  type           = "ACTUAL"
  threshold_type = "ABSOLUTE"
  threshold      = local.budget_alert_at
  recipients     = var.budget_alert_email
  message        = "Oracle Cloud has started charging this tenancy. Open Billing & Cost Management > Cost Analysis, find what costs money, and remove it or bring it back inside the Always Free limits."
}
