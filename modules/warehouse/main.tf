terraform {
  required_version = ">= 1.7"

  required_providers {
    snowflake = {
      source  = "snowflakedb/snowflake"
      version = ">= 2.0"
    }
  }
}

# One virtual warehouse. Defaults are the cheap ones: smallest size, suspend after a
# minute idle, created suspended so nothing bills until a query actually runs.
resource "snowflake_warehouse" "this" {
  name                = var.name
  warehouse_size      = var.size
  auto_suspend        = var.auto_suspend_seconds
  auto_resume         = true
  initially_suspended = true
  comment             = var.comment
  resource_monitor    = var.resource_monitor
}
