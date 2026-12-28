output "functional_roles" {
  value = { for k, r in snowflake_account_role.functional : k => r.name }
}

output "access_roles" {
  value = sort(keys(snowflake_account_role.access))
}

output "role_tree" {
  description = "Functional role => access roles it holds"
  value       = local.role_tree
}

output "service_users" {
  value = { for k, u in snowflake_service_user.pipeline : k => { name = u.name, default_role = u.default_role } }
}

output "phi_reader_role" {
  description = "Role the masking policies check for"
  value       = snowflake_account_role.access[local.phi_role].name
}
