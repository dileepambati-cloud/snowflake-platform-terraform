terraform {
  required_version = ">= 1.7"

  required_providers {
    snowflake = {
      source  = "snowflakedb/snowflake"
      version = ">= 2.0"
    }
  }
}

# One environment of the healthcare data platform.
#
#   <ENV>_RAW        landing area, one schema per source feed (loaded by Snowpipe / COPY)
#   <ENV>_ANALYTICS  dbt output: STAGING -> INTERMEDIATE -> MARTS
#
#   <ENV>_LOADING_WH    ingestion only
#   <ENV>_TRANSFORM_WH  dbt runs
#   <ENV>_REPORTING_WH  BI / analysts
#
# Separate warehouses per workload so a heavy dbt run never slows a dashboard, and the
# bill shows who spent what.

locals {
  env = upper(var.environment)

  databases = {
    RAW = {
      comment = "Source data as delivered. Loaders write here; nobody else does."
      schemas = {
        CLAIMS      = "Medical claims and claim lines"
        ELIGIBILITY = "Member enrollment spans"
        PHARMACY    = "Pharmacy (Rx) claims"
        PROVIDERS   = "Provider directory"
      }
    }
    ANALYTICS = {
      comment = "Modelled data built by dbt."
      schemas = {
        STAGING      = "One cleaned view per source table"
        INTERMEDIATE = "Joins and business logic"
        MARTS        = "Facts and dimensions for reporting"
      }
    }
  }

  warehouses = {
    LOADING   = "Ingestion (COPY / Snowpipe)"
    TRANSFORM = "dbt builds"
    REPORTING = "BI tools and ad-hoc analysis"
  }
}

module "database" {
  source   = "../database"
  for_each = local.databases

  name             = "${local.env}_${each.key}"
  comment          = each.value.comment
  schemas          = each.value.schemas
  time_travel_days = var.time_travel_days
}

module "warehouse" {
  source   = "../warehouse"
  for_each = local.warehouses

  name                 = "${local.env}_${each.key}_WH"
  size                 = lookup(var.warehouse_sizes, each.key, "XSMALL")
  auto_suspend_seconds = var.auto_suspend_seconds
  resource_monitor     = lookup(var.resource_monitors, each.key, null)
  comment              = each.value
}
