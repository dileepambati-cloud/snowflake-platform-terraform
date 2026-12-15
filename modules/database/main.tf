terraform {
  required_version = ">= 1.7"

  required_providers {
    snowflake = {
      source  = "snowflakedb/snowflake"
      version = ">= 2.0"
    }
  }
}

# A database and its schemas. Tables are not managed here - dbt and SQL migrations own
# those; Terraform owns the containers and who can use them.
resource "snowflake_database" "this" {
  name                        = var.name
  comment                     = var.comment
  data_retention_time_in_days = var.time_travel_days
}

resource "snowflake_schema" "this" {
  for_each = var.schemas

  database = snowflake_database.this.name
  name     = each.key
  comment  = each.value
}
