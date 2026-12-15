output "databases" {
  value = { for k, d in module.database : k => d.name }
}

output "schemas" {
  value = merge([for d in module.database : d.schemas]...)
}

output "warehouses" {
  value = { for k, w in module.warehouse : k => w.name }
}

output "warehouse_sizes" {
  value = { for k, w in module.warehouse : k => w.size }
}
