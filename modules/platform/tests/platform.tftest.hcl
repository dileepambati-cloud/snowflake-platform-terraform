# Runs with `terraform test` - no Snowflake account needed: the provider is mocked,
# so this checks what Terraform *would* create, not a live account.

mock_provider "snowflake" {}

variables {
  environment = "dev"
}

run "dev_naming" {
  command = plan

  assert {
    condition     = module.database["RAW"].name == "DEV_RAW" && module.database["ANALYTICS"].name == "DEV_ANALYTICS"
    error_message = "Databases should be prefixed with the environment."
  }

  assert {
    condition     = toset(keys(module.database["RAW"].schemas)) == toset(["CLAIMS", "ELIGIBILITY", "PHARMACY", "PROVIDERS"])
    error_message = "RAW should have one schema per source feed."
  }

  assert {
    condition     = module.warehouse["TRANSFORM"].name == "DEV_TRANSFORM_WH"
    error_message = "Warehouses should be <ENV>_<WORKLOAD>_WH."
  }
}

run "dev_defaults_are_cheap" {
  command = plan

  assert {
    condition     = length(module.warehouse) == 3
    error_message = "Expected three warehouses: LOADING, TRANSFORM, REPORTING."
  }

  assert {
    condition     = alltrue([for w in module.warehouse : w.size == "XSMALL" && w.auto_suspend_seconds == 60])
    error_message = "Dev warehouses should default to XSMALL and suspend after 60 seconds."
  }
}

run "prod_sizes_and_retention" {
  command = plan

  variables {
    environment      = "prod"
    warehouse_sizes  = { TRANSFORM = "MEDIUM" }
    time_travel_days = 7
  }

  assert {
    condition     = module.database["RAW"].name == "PROD_RAW"
    error_message = "Prod databases should be PROD_ prefixed."
  }

  assert {
    condition     = module.warehouse["TRANSFORM"].size == "MEDIUM" && module.warehouse["REPORTING"].size == "XSMALL"
    error_message = "Only the sizes asked for should change."
  }
}

run "warehouses_get_their_budget" {
  command = plan

  variables {
    resource_monitors = { LOADING = "DEV_LOADING_MONITOR", TRANSFORM = "DEV_TRANSFORM_MONITOR" }
  }

  assert {
    condition     = module.warehouse["TRANSFORM"].resource_monitor == "DEV_TRANSFORM_MONITOR"
    error_message = "A warehouse should be attached to the monitor passed in for it."
  }
}

run "rejects_unknown_environment" {
  command = plan

  variables {
    environment = "staging"
  }

  expect_failures = [var.environment]
}

run "rejects_huge_warehouse" {
  command = plan

  variables {
    warehouse_sizes = { TRANSFORM = "X4LARGE" }
  }

  expect_failures = [var.warehouse_sizes]
}
