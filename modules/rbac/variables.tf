variable "environment" {
  description = "dev or prod"
  type        = string

  validation {
    condition     = contains(["dev", "prod"], lower(var.environment))
    error_message = "environment must be dev or prod."
  }
}

variable "databases" {
  description = "Database key => name, from the platform module (needs RAW and ANALYTICS)"
  type        = map(string)

  validation {
    condition     = contains(keys(var.databases), "RAW") && contains(keys(var.databases), "ANALYTICS")
    error_message = "databases must include RAW and ANALYTICS."
  }
}

variable "warehouses" {
  description = "Warehouse key => name, from the platform module (LOADING, TRANSFORM, REPORTING)"
  type        = map(string)

  validation {
    condition     = length(setsubtract(["LOADING", "TRANSFORM", "REPORTING"], keys(var.warehouses))) == 0
    error_message = "warehouses must include LOADING, TRANSFORM and REPORTING."
  }
}

variable "write_schema_privileges" {
  description = "What a WRITE role may create inside a schema"
  type        = list(string)
  default     = ["CREATE TABLE", "CREATE VIEW", "CREATE STAGE", "CREATE FILE FORMAT", "CREATE PIPE"]
}

variable "service_user_public_keys" {
  description = "RSA public keys for the pipeline service users (LOADER, DBT). Never the private key."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.service_user_public_keys) : contains(["LOADER", "DBT"], k)])
    error_message = "service_user_public_keys keys are LOADER and DBT."
  }
}

variable "user_roles" {
  description = "Existing user name => functional roles (LOADER, TRANSFORMER, ANALYST, CARE_ANALYST, ENGINEER)"
  type        = map(list(string))
  default     = {}

  validation {
    condition = alltrue(flatten([
      for roles in values(var.user_roles) : [for r in roles : contains(["LOADER", "TRANSFORMER", "ANALYST", "CARE_ANALYST", "ENGINEER"], r)]
    ]))
    error_message = "user_roles can only hand out functional roles: LOADER, TRANSFORMER, ANALYST, CARE_ANALYST, ENGINEER."
  }
}
