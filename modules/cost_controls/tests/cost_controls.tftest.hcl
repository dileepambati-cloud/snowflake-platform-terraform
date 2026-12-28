# Budget guard rails, checked on a mocked provider (no Snowflake account).

mock_provider "snowflake" {}

variables {
  environment = "dev"
}

run "one_monitor_per_warehouse" {
  command = plan

  assert {
    condition = output.monitors == {
      LOADING   = "DEV_LOADING_MONITOR"
      TRANSFORM = "DEV_TRANSFORM_MONITOR"
      REPORTING = "DEV_REPORTING_MONITOR"
    }
    error_message = "Each warehouse gets its own <ENV>_<WORKLOAD>_MONITOR."
  }
}

run "defaults_warn_then_stop" {
  command = plan

  assert {
    condition     = snowflake_resource_monitor.warehouse["TRANSFORM"].credit_quota == 20
    error_message = "dbt gets the biggest default budget."
  }

  assert {
    condition = alltrue([
      for m in snowflake_resource_monitor.warehouse :
      m.notify_triggers == toset([75, 90]) && m.suspend_trigger == 100 && m.suspend_immediate_trigger == 110
    ])
    error_message = "Warn at 75/90%, suspend at 100%, hard stop at 110%."
  }
}

run "sysadmin_can_attach_monitors" {
  command = plan

  assert {
    condition     = alltrue([for g in snowflake_grant_privileges_to_account_role.sysadmin_on_monitor : g.account_role_name == "SYSADMIN"])
    error_message = "SYSADMIN owns the warehouses, so it needs the monitors too."
  }
}

run "every_warehouse_needs_a_budget" {
  command = plan

  variables {
    monthly_credits = { LOADING = 5, TRANSFORM = 10 }
  }

  expect_failures = [var.monthly_credits]
}

run "rejects_hard_stop_before_soft_stop" {
  command = plan

  variables {
    suspend_at_percent             = 100
    suspend_immediately_at_percent = 90
  }

  expect_failures = [var.suspend_immediately_at_percent]
}

run "rejects_warning_after_suspend" {
  command = plan

  variables {
    notify_at_percent = [80, 120]
  }

  expect_failures = [var.notify_at_percent]
}
