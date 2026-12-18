# Service users for the pipelines and role grants for people.
#
# Service users can't log in with a password at all - only with a key pair. The private
# key lives in the CI / orchestrator secret store; only the public half is in Terraform.

locals {
  service_users = {
    LOADER = { role = "LOADER", warehouse = "LOADING", comment = "Snowpipe / COPY loads" }
    DBT    = { role = "TRANSFORMER", warehouse = "TRANSFORM", comment = "dbt runs" }
  }

  user_role_pairs = merge([
    for user, roles in var.user_roles : { for r in roles : "${user}/${r}" => { user = user, role = r } }
  ]...)
}

resource "snowflake_service_user" "pipeline" {
  for_each = local.service_users

  name              = "${local.env}_${each.key}_SVC"
  comment           = each.value.comment
  default_role      = snowflake_account_role.functional[each.value.role].name
  default_warehouse = var.warehouses[each.value.warehouse]
  rsa_public_key    = lookup(var.service_user_public_keys, each.key, null)
}

resource "snowflake_grant_account_role" "service_user_role" {
  for_each = local.service_users

  role_name = snowflake_account_role.functional[each.value.role].name
  user_name = snowflake_service_user.pipeline[each.key].name
}

# People: existing users (created by SSO / SCIM) get functional roles from one map.
resource "snowflake_grant_account_role" "people" {
  for_each = local.user_role_pairs

  role_name = snowflake_account_role.functional[each.value.role].name
  user_name = each.value.user
}
