# Governance rules, checked on a mocked provider (no Snowflake account).

mock_provider "snowflake" {}

mock_provider "snowflake" {
  alias = "security"
}

variables {
  database        = "DEV_ANALYTICS"
  warehouses      = { LOADING = "DEV_LOADING_WH", TRANSFORM = "DEV_TRANSFORM_WH", REPORTING = "DEV_REPORTING_WH" }
  phi_reader_role = "DEV_PHI_READER"

  functional_roles = {
    LOADER       = "DEV_LOADER"
    TRANSFORMER  = "DEV_TRANSFORMER"
    ANALYST      = "DEV_ANALYST"
    CARE_ANALYST = "DEV_CARE_ANALYST"
    ENGINEER     = "DEV_ENGINEER"
  }
}

run "policies_live_in_governance_schema" {
  command = plan

  assert {
    condition     = output.schema == "DEV_ANALYTICS.GOVERNANCE" && output.phi_tag == "DEV_ANALYTICS.GOVERNANCE.PHI"
    error_message = "Tags and policies belong in <ANALYTICS>.GOVERNANCE."
  }
}

run "masking_checks_the_phi_role" {
  command = plan

  assert {
    condition     = strcontains(snowflake_masking_policy.phi_string.body, "IS_ROLE_IN_SESSION('DEV_PHI_READER') THEN val")
    error_message = "Only the PHI reader role should get the real value."
  }

  assert {
    condition     = strcontains(snowflake_masking_policy.phi_id.body, "ELSE SHA2(val, 256)")
    error_message = "Member IDs should be hashed so analysts can still count and join on them."
  }

  assert {
    condition     = !strcontains(snowflake_masking_policy.phi_string.body, "GET_TAG")
    error_message = "A policy must not look up its own tag - Snowflake can't create that pair."
  }

  assert {
    condition     = strcontains(snowflake_masking_policy.phi_date.body, "DATE_TRUNC('YEAR', val)")
    error_message = "Dates of birth should be cut to the year for everyone else."
  }

  assert {
    condition     = snowflake_masking_policy.phi_string.return_data_type == "VARCHAR" && snowflake_masking_policy.phi_date.return_data_type == "DATE"
    error_message = "A masking policy has to return the type it masks."
  }
}

run "phi_tag_values" {
  command = plan

  assert {
    condition     = contains(snowflake_tag.phi.ordered_allowed_values, "DOB") && contains(snowflake_tag.phi_id.ordered_allowed_values, "MEMBER_ID")
    error_message = "DOB is PHI; MEMBER_ID is a PHI_ID (hashed)."
  }
}

run "rows_are_deny_by_default" {
  command = plan

  variables {
    lob_access = { ANALYST = ["MEDICARE"], CARE_ANALYST = [] }
  }

  assert {
    condition = output.row_access_rules == [
      "IS_ROLE_IN_SESSION('DEV_TRANSFORMER')",
      "IS_ROLE_IN_SESSION('DEV_ENGINEER')",
      "(IS_ROLE_IN_SESSION('DEV_ANALYST') AND line_of_business IN ('MEDICARE'))",
    ]
    error_message = "dbt and engineers see everything, analysts only their lines, and an empty list means no rows."
  }

  assert {
    condition     = !strcontains(snowflake_row_access_policy.line_of_business.body, "DEV_LOADER")
    error_message = "The loader has no business reading marts rows."
  }
}

run "warehouses_are_tagged_for_cost" {
  command = plan

  assert {
    condition     = snowflake_tag_association.warehouse_cost_center["TRANSFORM"].tag_value == "TRANSFORMATION"
    error_message = "Each warehouse should carry its COST_CENTER."
  }

  assert {
    condition     = length(snowflake_tag_association.warehouse_cost_center) == 3
    error_message = "All three warehouses should be tagged."
  }
}

run "dbt_can_apply_but_nobody_else_is_granted" {
  command = plan

  assert {
    condition = alltrue([
      snowflake_grant_privileges_to_account_role.dbt_apply_phi_tag.account_role_name == "DEV_TRANSFORMER",
      snowflake_grant_privileges_to_account_role.dbt_apply_phi_id_tag.account_role_name == "DEV_TRANSFORMER",
      snowflake_grant_privileges_to_account_role.dbt_apply_row_policy.account_role_name == "DEV_TRANSFORMER",
    ])
    error_message = "APPLY goes to dbt's role only."
  }
}

run "rejects_unknown_line_of_business" {
  command = plan

  variables {
    lob_access = { ANALYST = ["DENTAL"] }
  }

  expect_failures = [var.lob_access]
}

run "rejects_listing_full_access_roles" {
  command = plan

  variables {
    lob_access = { ENGINEER = ["MEDICARE"] }
  }

  expect_failures = [var.lob_access]
}
