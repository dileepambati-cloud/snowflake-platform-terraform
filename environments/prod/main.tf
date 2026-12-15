terraform {
  required_version = ">= 1.7"

  required_providers {
    snowflake = {
      source  = "snowflakedb/snowflake"
      version = "~> 2.20"
    }
  }

  # Local state while getting started. For a team, move this to a remote backend
  # (S3 + DynamoDB lock, or HCP Terraform) so state is shared and locked.
  # backend "s3" {}
}

# Connection comes from environment variables, never from files in the repo:
#   SNOWFLAKE_ORGANIZATION_NAME, SNOWFLAKE_ACCOUNT_NAME, SNOWFLAKE_USER,
#   SNOWFLAKE_AUTHENTICATOR=SNOWFLAKE_JWT, SNOWFLAKE_PRIVATE_KEY (key-pair auth)
provider "snowflake" {
  role = "SYSADMIN" # owns databases and warehouses
}

module "platform" {
  source = "../../modules/platform"

  environment          = "prod"
  warehouse_sizes      = { LOADING = "SMALL", TRANSFORM = "MEDIUM", REPORTING = "SMALL" }
  auto_suspend_seconds = 60
  time_travel_days     = 7
}

output "databases" {
  value = module.platform.databases
}

output "warehouses" {
  value = module.platform.warehouses
}
