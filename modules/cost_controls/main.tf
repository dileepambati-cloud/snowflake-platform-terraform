terraform {
  required_version = ">= 1.9" # validations below compare one variable with another

  required_providers {
    snowflake = {
      source  = "snowflakedb/snowflake"
      version = ">= 2.0"
    }
  }
}

# A monthly credit budget per warehouse. Email at 75% and 90%, stop new queries at 100%,
# kill running ones at 110%. One runaway dbt model or a dashboard stuck refreshing can't
# eat the whole month's budget.
#
# Only ACCOUNTADMIN can create resource monitors, so run this module with a provider
# that uses that role - and keep it to this module.

locals {
  env = upper(var.environment)
}

resource "snowflake_resource_monitor" "warehouse" {
  for_each = var.monthly_credits

  name         = "${local.env}_${each.key}_MONITOR"
  credit_quota = each.value

  notify_triggers           = var.notify_at_percent
  suspend_trigger           = var.suspend_at_percent
  suspend_immediate_trigger = var.suspend_immediately_at_percent
  notify_users              = var.notify_users
}

# SYSADMIN owns the warehouses and attaches the monitors to them.
resource "snowflake_grant_privileges_to_account_role" "sysadmin_on_monitor" {
  for_each = snowflake_resource_monitor.warehouse

  account_role_name = "SYSADMIN"
  privileges        = ["MONITOR", "MODIFY"]
  on_account_object {
    object_type = "RESOURCE MONITOR"
    object_name = each.value.name
  }
}
