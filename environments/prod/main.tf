terraform {
  required_version = ">= 1.9"

  required_providers {
    snowflake = {
      source  = "snowflakedb/snowflake"
      version = "~> 2.20"
    }
  }

  # State lives in HCP Terraform (free tier): shared, locked and versioned. The workspace
  # uses "Local" execution mode, so plan/apply run in GitHub Actions (or on a laptop) and
  # HCP only keeps the state. The organization comes from TF_CLOUD_ORGANIZATION.
  cloud {
    workspaces {
      name = "snowflake-platform-prod"
    }
  }
}

# Connection comes from environment variables, never from files in the repo:
#   SNOWFLAKE_ORGANIZATION_NAME, SNOWFLAKE_ACCOUNT_NAME, SNOWFLAKE_USER,
#   SNOWFLAKE_AUTHENTICATOR=SNOWFLAKE_JWT, SNOWFLAKE_PRIVATE_KEY (key-pair auth)
# TERRAFORM_WH is the provider's own XSMALL warehouse (bootstrap/terraform_ci_user.sql).
provider "snowflake" {
  role      = "SYSADMIN" # owns databases and warehouses
  warehouse = "TERRAFORM_WH"
}

provider "snowflake" {
  alias     = "security"
  role      = "SECURITYADMIN" # creates roles and users, manages grants
  warehouse = "TERRAFORM_WH"
}

provider "snowflake" {
  alias     = "account"
  role      = "ACCOUNTADMIN" # resource monitors only - nothing else runs as ACCOUNTADMIN
  warehouse = "TERRAFORM_WH"
}

module "cost_controls" {
  source    = "../../modules/cost_controls"
  providers = { snowflake = snowflake.account }

  environment     = "prod"
  monthly_credits = { LOADING = 30, TRANSFORM = 60, REPORTING = 40 }
}

module "platform" {
  source = "../../modules/platform"

  environment          = "prod"
  warehouse_sizes      = { LOADING = "SMALL", TRANSFORM = "MEDIUM", REPORTING = "SMALL" }
  auto_suspend_seconds = 60
  time_travel_days     = 7
  resource_monitors    = module.cost_controls.monitors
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

module "governance" {
  source = "../../modules/governance"

  providers = {
    snowflake          = snowflake
    snowflake.security = snowflake.security
  }

  database         = module.platform.databases["ANALYTICS"]
  warehouses       = module.platform.warehouses
  functional_roles = module.rbac.functional_roles
  phi_reader_role  = module.rbac.phi_reader_role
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

output "phi_tag" {
  value = module.governance.phi_tag
}

output "resource_monitors" {
  value = module.cost_controls.monitors
}
