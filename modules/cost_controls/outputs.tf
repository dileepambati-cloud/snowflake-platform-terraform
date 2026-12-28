output "monitors" {
  description = "Warehouse key => resource monitor name"
  value       = { for k, m in snowflake_resource_monitor.warehouse : k => m.name }
}
