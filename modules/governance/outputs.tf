output "schema" {
  value = "${local.db}.${local.schema}"
}

output "phi_tag" {
  description = "Tag dbt sets on sensitive columns"
  value       = local.phi_tag
}

output "row_access_policy" {
  value = "${local.db}.${local.schema}.${snowflake_row_access_policy.line_of_business.name}"
}

output "row_access_rules" {
  description = "The OR-ed conditions in the row access policy, one per role"
  value       = local.row_rules
}
