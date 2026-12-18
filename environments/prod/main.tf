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

provider "snowflake" {
  alias = "security"
  role  = "SECURITYADMIN" # creates roles and users, manages grants
}

module "platform" {
  source = "../../modules/platform"

  environment          = "prod"
  warehouse_sizes      = { LOADING = "SMALL", TRANSFORM = "MEDIUM", REPORTING = "SMALL" }
  auto_suspend_seconds = 60
  time_travel_days     = 7
}

module "rbac" {
  source    = "../../modules/rbac"
  providers = { snowflake = snowflake.security }

  environment              = "prod"
  databases                = module.platform.databases
  warehouses               = module.platform.warehouses
  service_user_public_keys = var.service_user_public_keys
  user_roles               = var.user_roles
}

output "databases" {
  value = module.platform.databases
}

output "warehouses" {
  value = module.platform.warehouses
}

output "functional_roles" {
  value = module.rbac.functional_roles
}
