output "name" {
  value = snowflake_database.this.name
}

output "schemas" {
  description = "Fully qualified schema names, e.g. DEV_RAW.CLAIMS"
  value       = { for k, s in snowflake_schema.this : k => "${snowflake_database.this.name}.${s.name}" }
}
