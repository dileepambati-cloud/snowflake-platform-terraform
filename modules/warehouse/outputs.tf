output "name" {
  value = snowflake_warehouse.this.name
}

output "size" {
  value = snowflake_warehouse.this.warehouse_size
}

output "resource_monitor" {
  value = snowflake_warehouse.this.resource_monitor
}

output "auto_suspend_seconds" {
  value = snowflake_warehouse.this.auto_suspend
}
