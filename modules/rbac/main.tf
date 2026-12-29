terraform {
  required_version = ">= 1.7"

  required_providers {
    snowflake = {
      source  = "snowflakedb/snowflake"
      version = ">= 2.0"
    }
  }
}

# Role-based access, the access-role / functional-role pattern.
#
#   access roles      one narrow permission each        DEV_RAW_READ, DEV_ANALYTICS_WRITE,
#                                                       DEV_ANALYTICS_MARTS_READ, DEV_LOADING_WH_USAGE
#   functional roles  what a job needs, built from      DEV_LOADER, DEV_TRANSFORMER,
#                     access roles                      DEV_ANALYST, DEV_CARE_ANALYST, DEV_ENGINEER
#   users             get functional roles only
#
# Privileges are only ever granted to access roles; people and services only ever get
# functional roles. "Who can read RAW?" is then a question about one role, not fifty users.
# Every functional role rolls up to SYSADMIN so admins can manage what they own.
#
# Run this module with a provider that uses SECURITYADMIN (creates roles, manages grants).

locals {
  env = upper(var.environment)

  # job -> which access roles it gets. WRITE roles inherit READ, so they aren't repeated.
  functional_roles = {
    LOADER = {
      comment    = "Loads source files into RAW"
      db_read    = []
      db_write   = ["RAW"]
      marts_only = false
      phi        = false
      warehouses = ["LOADING"]
    }
    TRANSFORMER = {
      comment    = "dbt: reads RAW, builds ANALYTICS"
      db_read    = ["RAW"]
      db_write   = ["ANALYTICS"]
      marts_only = false
      phi        = true # builds models from real values; masked input would bake "***" into marts
      warehouses = ["TRANSFORM"]
    }
    ANALYST = {
      comment    = "Reporting on finished marts only - no raw, patient-level source data"
      db_read    = []
      db_write   = []
      marts_only = true
      phi        = false
      warehouses = ["REPORTING"]
    }
    CARE_ANALYST = {
      comment    = "Care management: marts with real member details, for outreach work"
      db_read    = []
      db_write   = []
      marts_only = true
      phi        = true
      warehouses = ["REPORTING"]
    }
    ENGINEER = {
      comment    = "Data engineers: build and fix everything in this environment"
      db_read    = []
      db_write   = ["RAW", "ANALYTICS"]
      marts_only = false
      phi        = false # minimum necessary: building pipelines doesn't need real names
      warehouses = ["LOADING", "TRANSFORM", "REPORTING"]
    }
  }

  read_roles  = { for k, db in var.databases : k => "${db}_READ" }
  write_roles = { for k, db in var.databases : k => "${db}_WRITE" }
  wh_roles    = { for k, wh in var.warehouses : k => "${wh}_USAGE" }
  marts_role  = "${var.databases["ANALYTICS"]}_MARTS_READ"

  # No privileges of its own. Masking policies check IS_ROLE_IN_SESSION() for it, so
  # holding this role is what "allowed to see PHI" means.
  phi_role = "${local.env}_PHI_READER"

  access_roles = merge(
    { for k, r in local.read_roles : r => "Read everything in ${var.databases[k]}" },
    { for k, r in local.write_roles : r => "Read and write in ${var.databases[k]}" },
    { for k, r in local.wh_roles : r => "Use warehouse ${var.warehouses[k]}" },
    { (local.marts_role) = "Read ${var.databases["ANALYTICS"]}.MARTS only" },
    { (local.phi_role) = "Sees unmasked PHI (names, member IDs, dates of birth)" },
  )

  # functional role -> list of access roles it is granted
  role_tree = {
    for f, cfg in local.functional_roles : "${local.env}_${f}" => concat(
      [for d in cfg.db_read : local.read_roles[d]],
      [for d in cfg.db_write : local.write_roles[d]],
      cfg.marts_only ? [local.marts_role] : [],
      cfg.phi ? [local.phi_role] : [],
      [for w in cfg.warehouses : local.wh_roles[w]],
    )
  }

  role_edges = merge([
    for f, access in local.role_tree : { for a in access : "${f}/${a}" => { parent = f, child = a } }
  ]...)

  # what each kind of access role may do, at database level (all + future objects)
  read_object_types = ["TABLES", "VIEWS"]
}

# ---------------------------------------------------------------- roles

resource "snowflake_account_role" "access" {
  for_each = local.access_roles

  name    = each.key
  comment = each.value
}

resource "snowflake_account_role" "functional" {
  for_each = local.functional_roles

  name    = "${local.env}_${each.key}"
  comment = each.value.comment
}

# WRITE includes READ
resource "snowflake_grant_account_role" "write_includes_read" {
  for_each = local.write_roles

  role_name        = snowflake_account_role.access[local.read_roles[each.key]].name
  parent_role_name = snowflake_account_role.access[each.value].name
}

resource "snowflake_grant_account_role" "functional_gets_access" {
  for_each = local.role_edges

  role_name        = snowflake_account_role.access[each.value.child].name
  parent_role_name = snowflake_account_role.functional[trimprefix(each.value.parent, "${local.env}_")].name
}

resource "snowflake_grant_account_role" "functional_to_sysadmin" {
  for_each = local.functional_roles

  role_name        = snowflake_account_role.functional[each.key].name
  parent_role_name = "SYSADMIN"
}

# ---------------------------------------------------------------- read access

resource "snowflake_grant_privileges_to_account_role" "db_usage" {
  for_each = merge(local.read_roles, { MARTS = local.marts_role })

  account_role_name = snowflake_account_role.access[each.value].name
  privileges        = ["USAGE"]
  on_account_object {
    object_type = "DATABASE"
    object_name = each.key == "MARTS" ? var.databases["ANALYTICS"] : var.databases[each.key]
  }
}

resource "snowflake_grant_privileges_to_account_role" "read_schemas" {
  for_each = local.read_roles

  account_role_name = snowflake_account_role.access[each.value].name
  privileges        = ["USAGE"]
  on_schema {
    all_schemas_in_database = var.databases[each.key]
  }
}

resource "snowflake_grant_privileges_to_account_role" "read_future_schemas" {
  for_each = local.read_roles

  account_role_name = snowflake_account_role.access[each.value].name
  privileges        = ["USAGE"]
  on_schema {
    future_schemas_in_database = var.databases[each.key]
  }
}

resource "snowflake_grant_privileges_to_account_role" "read_objects" {
  for_each = { for p in setproduct(keys(local.read_roles), local.read_object_types) : "${p[0]}/${p[1]}" => p }

  account_role_name = snowflake_account_role.access[local.read_roles[each.value[0]]].name
  privileges        = ["SELECT"]
  on_schema_object {
    all {
      object_type_plural = each.value[1]
      in_database        = var.databases[each.value[0]]
    }
  }
}

resource "snowflake_grant_privileges_to_account_role" "read_future_objects" {
  for_each = { for p in setproduct(keys(local.read_roles), local.read_object_types) : "${p[0]}/${p[1]}" => p }

  account_role_name = snowflake_account_role.access[local.read_roles[each.value[0]]].name
  privileges        = ["SELECT"]
  on_schema_object {
    future {
      object_type_plural = each.value[1]
      in_database        = var.databases[each.value[0]]
    }
  }
}

# ---------------------------------------------------------------- marts-only access

resource "snowflake_grant_privileges_to_account_role" "marts_schema" {
  account_role_name = snowflake_account_role.access[local.marts_role].name
  privileges        = ["USAGE"]
  on_schema {
    schema_name = "${var.databases["ANALYTICS"]}.MARTS"
  }
}

resource "snowflake_grant_privileges_to_account_role" "marts_objects" {
  for_each = toset(local.read_object_types)

  account_role_name = snowflake_account_role.access[local.marts_role].name
  privileges        = ["SELECT"]
  on_schema_object {
    all {
      object_type_plural = each.key
      in_schema          = "${var.databases["ANALYTICS"]}.MARTS"
    }
  }
}

resource "snowflake_grant_privileges_to_account_role" "marts_future_objects" {
  for_each = toset(local.read_object_types)

  account_role_name = snowflake_account_role.access[local.marts_role].name
  privileges        = ["SELECT"]
  on_schema_object {
    future {
      object_type_plural = each.key
      in_schema          = "${var.databases["ANALYTICS"]}.MARTS"
    }
  }
}

# Snowflake ignores database-level future grants in a schema that has schema-level future
# grants of its own. MARTS has them (for the marts-only role), so the ANALYTICS READ and
# WRITE roles need theirs repeated here or they lose access to every new mart table.
resource "snowflake_grant_privileges_to_account_role" "marts_future_objects_read" {
  for_each = toset(local.read_object_types)

  account_role_name = snowflake_account_role.access[local.read_roles["ANALYTICS"]].name
  privileges        = ["SELECT"]
  on_schema_object {
    future {
      object_type_plural = each.key
      in_schema          = "${var.databases["ANALYTICS"]}.MARTS"
    }
  }
}

resource "snowflake_grant_privileges_to_account_role" "marts_future_tables_write" {
  account_role_name = snowflake_account_role.access[local.write_roles["ANALYTICS"]].name
  privileges        = ["INSERT", "UPDATE", "DELETE", "TRUNCATE"]
  on_schema_object {
    future {
      object_type_plural = "TABLES"
      in_schema          = "${var.databases["ANALYTICS"]}.MARTS"
    }
  }
}

# ---------------------------------------------------------------- write access

resource "snowflake_grant_privileges_to_account_role" "write_schemas" {
  for_each = local.write_roles

  account_role_name = snowflake_account_role.access[each.value].name
  privileges        = var.write_schema_privileges
  on_schema {
    all_schemas_in_database = var.databases[each.key]
  }
}

resource "snowflake_grant_privileges_to_account_role" "write_future_schemas" {
  for_each = local.write_roles

  account_role_name = snowflake_account_role.access[each.value].name
  privileges        = var.write_schema_privileges
  on_schema {
    future_schemas_in_database = var.databases[each.key]
  }
}

resource "snowflake_grant_privileges_to_account_role" "write_tables" {
  for_each = local.write_roles

  account_role_name = snowflake_account_role.access[each.value].name
  privileges        = ["INSERT", "UPDATE", "DELETE", "TRUNCATE"]
  on_schema_object {
    all {
      object_type_plural = "TABLES"
      in_database        = var.databases[each.key]
    }
  }
}

resource "snowflake_grant_privileges_to_account_role" "write_future_tables" {
  for_each = local.write_roles

  account_role_name = snowflake_account_role.access[each.value].name
  privileges        = ["INSERT", "UPDATE", "DELETE", "TRUNCATE"]
  on_schema_object {
    future {
      object_type_plural = "TABLES"
      in_database        = var.databases[each.key]
    }
  }
}

# ---------------------------------------------------------------- compute

resource "snowflake_grant_privileges_to_account_role" "warehouse_usage" {
  for_each = local.wh_roles

  account_role_name = snowflake_account_role.access[each.value].name
  privileges        = ["USAGE"]
  on_account_object {
    object_type = "WAREHOUSE"
    object_name = var.warehouses[each.key]
  }
}
