variable "service_user_public_keys" {
  description = "Public keys for the LOADER and DBT service users (set via TF_VAR_service_user_public_keys)"
  type        = map(string)
  default     = {}
}

variable "user_roles" {
  description = "Existing Snowflake user => functional roles, e.g. { \"JANE.DOE\" = [\"ANALYST\"] }"
  type        = map(list(string))
  default     = {}
}
