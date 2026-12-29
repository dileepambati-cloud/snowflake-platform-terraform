# Access rules, checked without a Snowflake account (mocked provider).
# The point of these tests is least privilege: what each role must NOT get.

mock_provider "snowflake" {}

variables {
  environment = "dev"
  databases   = { RAW = "DEV_RAW", ANALYTICS = "DEV_ANALYTICS" }
  warehouses  = { LOADING = "DEV_LOADING_WH", TRANSFORM = "DEV_TRANSFORM_WH", REPORTING = "DEV_REPORTING_WH" }
}

run "role_names" {
  command = plan

  assert {
    condition     = output.functional_roles["ANALYST"] == "DEV_ANALYST" && output.functional_roles["TRANSFORMER"] == "DEV_TRANSFORMER"
    error_message = "Functional roles should be <ENV>_<JOB>."
  }

  assert {
    condition = output.access_roles == sort([
      "DEV_RAW_READ", "DEV_RAW_WRITE", "DEV_ANALYTICS_READ", "DEV_ANALYTICS_WRITE", "DEV_ANALYTICS_MARTS_READ",
      "DEV_LOADING_WH_USAGE", "DEV_TRANSFORM_WH_USAGE", "DEV_REPORTING_WH_USAGE",
      "DEV_PHI_READER",
    ])
    error_message = "Unexpected set of access roles."
  }
}

run "analyst_sees_marts_only" {
  command = plan

  assert {
    condition     = toset(output.role_tree["DEV_ANALYST"]) == toset(["DEV_ANALYTICS_MARTS_READ", "DEV_REPORTING_WH_USAGE"])
    error_message = "Analysts get the marts and the reporting warehouse - nothing else."
  }

  assert {
    condition     = alltrue([for a in output.role_tree["DEV_ANALYST"] : !endswith(a, "_WRITE") && !startswith(a, "DEV_RAW")])
    error_message = "Analysts must never write, and never see RAW (patient-level source data)."
  }
}

run "pipelines_only_touch_their_own_layer" {
  command = plan

  assert {
    condition     = toset(output.role_tree["DEV_LOADER"]) == toset(["DEV_RAW_WRITE", "DEV_LOADING_WH_USAGE"])
    error_message = "The loader writes RAW on the loading warehouse, and that's all."
  }

  assert {
    condition     = !contains(output.role_tree["DEV_TRANSFORMER"], "DEV_RAW_WRITE")
    error_message = "dbt reads RAW but must not be able to change it."
  }

  assert {
    condition     = contains(output.role_tree["DEV_TRANSFORMER"], "DEV_ANALYTICS_WRITE")
    error_message = "dbt needs to build ANALYTICS."
  }
}

run "phi_is_need_to_know" {
  command = plan

  assert {
    condition = toset([for f, access in output.role_tree : f if contains(access, "DEV_PHI_READER")]) == toset([
      "DEV_TRANSFORMER", "DEV_CARE_ANALYST",
    ])
    error_message = "Only dbt and care management may see unmasked PHI."
  }

  assert {
    condition     = toset(output.role_tree["DEV_CARE_ANALYST"]) == toset(["DEV_ANALYTICS_MARTS_READ", "DEV_REPORTING_WH_USAGE", "DEV_PHI_READER"])
    error_message = "Care analysts get the same marts as analysts, plus PHI - still no RAW."
  }

  assert {
    condition     = output.phi_reader_role == "DEV_PHI_READER"
    error_message = "The masking policies look for <ENV>_PHI_READER."
  }
}

run "marts_keeps_database_wide_access" {
  command = plan

  assert {
    condition = alltrue([
      for g in snowflake_grant_privileges_to_account_role.marts_future_objects_read : g.account_role_name == "DEV_ANALYTICS_READ"
    ]) && length(snowflake_grant_privileges_to_account_role.marts_future_objects_read) == 2
    error_message = "MARTS has schema-level future grants, so ANALYTICS_READ needs its own there (tables and views)."
  }

  assert {
    condition     = snowflake_grant_privileges_to_account_role.marts_future_tables_write.account_role_name == "DEV_ANALYTICS_WRITE"
    error_message = "Same for ANALYTICS_WRITE on future MARTS tables."
  }
}

run "write_includes_read" {
  command = plan

  assert {
    condition = (
      snowflake_grant_account_role.write_includes_read["RAW"].role_name == "DEV_RAW_READ" &&
      snowflake_grant_account_role.write_includes_read["RAW"].parent_role_name == "DEV_RAW_WRITE"
    )
    error_message = "A WRITE role should inherit its READ role."
  }
}

run "everything_rolls_up_to_sysadmin" {
  command = plan

  assert {
    condition     = length(snowflake_grant_account_role.functional_to_sysadmin) == 5
    error_message = "Every functional role should be granted to SYSADMIN."
  }

  assert {
    condition     = alltrue([for g in snowflake_grant_account_role.functional_to_sysadmin : g.parent_role_name == "SYSADMIN"])
    error_message = "Functional roles roll up to SYSADMIN."
  }
}

run "service_users" {
  command = plan

  variables {
    service_user_public_keys = { DBT = "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAtest" }
  }

  assert {
    condition     = output.service_users["DBT"].name == "DEV_DBT_SVC" && output.service_users["DBT"].default_role == "DEV_TRANSFORMER"
    error_message = "dbt's service user should default to the TRANSFORMER role."
  }

  assert {
    condition     = output.service_users["LOADER"].default_role == "DEV_LOADER"
    error_message = "The loader service user should default to the LOADER role."
  }
}

run "people_get_functional_roles" {
  command = plan

  variables {
    user_roles = { "JANE.DOE" = ["ANALYST"], "RAVI.K" = ["ENGINEER", "ANALYST"] }
  }

  assert {
    condition     = snowflake_grant_account_role.people["JANE.DOE/ANALYST"].role_name == "DEV_ANALYST"
    error_message = "Users should be granted functional roles."
  }

  assert {
    condition     = length(snowflake_grant_account_role.people) == 3
    error_message = "One grant per user/role pair."
  }
}

run "cannot_hand_out_admin_roles" {
  command = plan

  variables {
    user_roles = { "SOMEONE" = ["ACCOUNTADMIN"] }
  }

  expect_failures = [var.user_roles]
}

run "prod_prefix" {
  command = plan

  variables {
    environment = "prod"
    databases   = { RAW = "PROD_RAW", ANALYTICS = "PROD_ANALYTICS" }
    warehouses  = { LOADING = "PROD_LOADING_WH", TRANSFORM = "PROD_TRANSFORM_WH", REPORTING = "PROD_REPORTING_WH" }
  }

  assert {
    condition     = output.functional_roles["ENGINEER"] == "PROD_ENGINEER" && contains(output.access_roles, "PROD_RAW_WRITE")
    error_message = "Prod roles should be PROD_ prefixed."
  }
}
