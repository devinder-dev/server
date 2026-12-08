mock_provider "oci" {
  override_during = plan
}

variables {
  tenancy_ocid       = "ocid1.tenancy.oc1..zzt"
  compartment_ocid   = "ocid1.compartment.oc1..zzt000000000000000000000000000000000000000000000000000000000"
  region             = "eu-stockholm-1"
  photos_app_email   = "zzt+photos-app@zzt.test"
  backups_app_email  = "zzt+backups-app@zzt.test"
  budget_alert_email = "zzt+budget@zzt.test"
  vms                = {}
}

run "budget_tracks_the_whole_tenancy" {
  command = plan

  assert {
    condition = (
      oci_budget_budget.tenancy.compartment_id == var.tenancy_ocid &&
      oci_budget_budget.tenancy.target_type == "COMPARTMENT" &&
      length(oci_budget_budget.tenancy.targets) == 1 &&
      oci_budget_budget.tenancy.targets[0] == var.tenancy_ocid
    )
    error_message = "The budget must live in the root compartment and track the root compartment, which includes every child."
  }

  assert {
    condition     = oci_budget_budget.tenancy.reset_period == "MONTHLY"
    error_message = "The budget must start again every month."
  }
}

run "alert_emails_on_the_first_real_spend" {
  command = plan

  assert {
    condition = (
      oci_budget_alert_rule.any_spend.type == "ACTUAL" &&
      oci_budget_alert_rule.any_spend.threshold_type == "ABSOLUTE" &&
      oci_budget_alert_rule.any_spend.threshold <= 1
    )
    error_message = "The alert must fire on actual spend of at most 1 unit of the account's currency."
  }

  assert {
    condition     = nonsensitive(oci_budget_alert_rule.any_spend.recipients == var.budget_alert_email)
    error_message = "The alert must go to budget_alert_email."
  }
}

run "placeholder_budget_email_is_refused" {
  command = plan

  variables {
    budget_alert_email = "replace+budget@example.com"
  }

  expect_failures = [var.budget_alert_email]
}
