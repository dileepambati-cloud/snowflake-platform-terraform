terraform {
  required_version = ">= 1.7"

  required_providers {
    snowflake = {
      source                = "snowflakedb/snowflake"
      version               = ">= 2.0"
      configuration_aliases = [snowflake.security]
    }
  }
}

# Data governance for the ANALYTICS database.
#
#   PHI tag            dbt tags each sensitive column (PHI = 'NAME', 'DOB', 'ADDRESS', ...)
#   PHI_ID tag         identifiers analysts still need to count and join on (MEMBER_ID, ...)
#   masking policies   attached to the tags, not to columns - a newly tagged column is masked
#                      the moment it is tagged, nobody has to remember a second step
#   row access policy  analysts only see the lines of business they work on
#   COST_CENTER tag    on every warehouse, so the bill can be split by workload
#
# Policies live in their own GOVERNANCE schema. The default provider (SYSADMIN) owns them;
# snowflake.security (SECURITYADMIN) grants dbt the right to apply them.

locals {
  db     = var.database
  schema = snowflake_schema.governance.name

  cost_centers = {
    LOADING   = "INGESTION"
    TRANSFORM = "TRANSFORMATION"
    REPORTING = "REPORTING"
  }

  # roles that always see every row: dbt has to build from all of it, engineers debug it
  all_rows_roles = [var.functional_roles["TRANSFORMER"], var.functional_roles["ENGINEER"]]

  row_rules = concat(
    [for r in local.all_rows_roles : "IS_ROLE_IN_SESSION('${r}')"],
    [
      for role, lobs in var.lob_access :
      "(IS_ROLE_IN_SESSION('${var.functional_roles[role]}') AND line_of_business IN (${join(", ", [for l in lobs : "'${l}'"])}))"
      if length(lobs) > 0
    ],
  )
}

resource "snowflake_schema" "governance" {
  database = local.db
  name     = "GOVERNANCE"
  comment  = "Tags and policies. No data lives here."
}

# ---------------------------------------------------------------- PHI masking

resource "snowflake_masking_policy" "phi_string" {
  database = local.db
  schema   = local.schema
  name     = "PHI_STRING"

  argument {
    name = "val"
    type = "VARCHAR"
  }

  return_data_type = "VARCHAR"

  body = <<-SQL
    CASE
      WHEN IS_ROLE_IN_SESSION('${var.phi_reader_role}') THEN val
      ELSE '***MASKED***'
    END
  SQL

  comment = "PHI text columns. Real value for ${var.phi_reader_role} only."
}

# Identifiers are hashed rather than hidden, so analysts can still count members and join
# on them without ever seeing the real ID. This is a separate tag on purpose: a policy that
# looked up its own tag's value would need the tag to exist before itself, and the tag
# needs the policy - Snowflake rejects that loop.
resource "snowflake_masking_policy" "phi_id" {
  database = local.db
  schema   = local.schema
  name     = "PHI_ID_STRING"

  argument {
    name = "val"
    type = "VARCHAR"
  }

  return_data_type = "VARCHAR"

  body = <<-SQL
    CASE
      WHEN IS_ROLE_IN_SESSION('${var.phi_reader_role}') THEN val
      ELSE SHA2(val, 256)
    END
  SQL

  comment = "PHI identifiers. Hashed unless ${var.phi_reader_role}."
}

resource "snowflake_masking_policy" "phi_date" {
  database = local.db
  schema   = local.schema
  name     = "PHI_DATE"

  argument {
    name = "val"
    type = "DATE"
  }

  return_data_type = "DATE"

  # Dates of birth become Jan 1 of the birth year: age bands still work, the person can't
  # be picked out by birthday.
  body = <<-SQL
    CASE
      WHEN IS_ROLE_IN_SESSION('${var.phi_reader_role}') THEN val
      ELSE DATE_TRUNC('YEAR', val)
    END
  SQL

  comment = "PHI date columns (DOB). Year only unless ${var.phi_reader_role}."
}

resource "snowflake_tag" "phi" {
  database               = local.db
  schema                 = local.schema
  name                   = "PHI"
  comment                = "Protected health information. The value says what kind."
  ordered_allowed_values = var.phi_categories

  masking_policies = [
    snowflake_masking_policy.phi_string.fully_qualified_name,
    snowflake_masking_policy.phi_date.fully_qualified_name,
  ]
}

resource "snowflake_tag" "phi_id" {
  database               = local.db
  schema                 = local.schema
  name                   = "PHI_ID"
  comment                = "Identifiers of a person (member, subscriber, medical record)"
  ordered_allowed_values = var.phi_id_categories

  masking_policies = [snowflake_masking_policy.phi_id.fully_qualified_name]
}

# ---------------------------------------------------------------- row access

resource "snowflake_row_access_policy" "line_of_business" {
  database = local.db
  schema   = local.schema
  name     = "LINE_OF_BUSINESS_ACCESS"

  argument {
    name = "line_of_business"
    type = "VARCHAR"
  }

  # Deny by default: a role that isn't listed sees no rows at all.
  body = join("\nOR ", local.row_rules)

  comment = "Attach to marts on their line_of_business column."
}

# ---------------------------------------------------------------- cost attribution

resource "snowflake_tag" "cost_center" {
  database               = local.db
  schema                 = local.schema
  name                   = "COST_CENTER"
  comment                = "Which workload a warehouse bills to"
  ordered_allowed_values = ["INGESTION", "TRANSFORMATION", "REPORTING"]
}

resource "snowflake_tag_association" "warehouse_cost_center" {
  for_each = var.warehouses

  object_type        = "WAREHOUSE"
  object_identifiers = [each.value]
  tag_id             = snowflake_tag.cost_center.fully_qualified_name
  tag_value          = local.cost_centers[each.key]
}

# ---------------------------------------------------------------- who may apply them

# dbt owns the tables it builds, so it is the one that tags columns and attaches the row
# policy (in model post-hooks). It gets APPLY on exactly these objects, nothing account-wide.
resource "snowflake_grant_privileges_to_account_role" "dbt_apply_phi_tag" {
  provider = snowflake.security

  account_role_name = var.functional_roles["TRANSFORMER"]
  privileges        = ["APPLY"]
  on_schema_object {
    object_type = "TAG"
    object_name = snowflake_tag.phi.fully_qualified_name
  }
}

resource "snowflake_grant_privileges_to_account_role" "dbt_apply_phi_id_tag" {
  provider = snowflake.security

  account_role_name = var.functional_roles["TRANSFORMER"]
  privileges        = ["APPLY"]
  on_schema_object {
    object_type = "TAG"
    object_name = snowflake_tag.phi_id.fully_qualified_name
  }
}

resource "snowflake_grant_privileges_to_account_role" "dbt_apply_row_policy" {
  provider = snowflake.security

  account_role_name = var.functional_roles["TRANSFORMER"]
  privileges        = ["APPLY"]
  on_schema_object {
    object_type = "ROW ACCESS POLICY"
    object_name = snowflake_row_access_policy.line_of_business.fully_qualified_name
  }
}

resource "snowflake_grant_privileges_to_account_role" "dbt_uses_governance_schema" {
  provider = snowflake.security

  account_role_name = var.functional_roles["TRANSFORMER"]
  privileges        = ["USAGE"]
  on_schema {
    schema_name = "${local.db}.${local.schema}"
  }
}
