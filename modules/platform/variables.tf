variable "environment" {
  description = "dev or prod - becomes the name prefix (DEV_RAW, PROD_RAW, ...)"
  type        = string

  validation {
    condition     = contains(["dev", "prod"], lower(var.environment))
    error_message = "environment must be dev or prod."
  }
}

variable "warehouse_sizes" {
  description = "Size per workload (LOADING, TRANSFORM, REPORTING). Missing ones default to XSMALL."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.warehouse_sizes) : contains(["LOADING", "TRANSFORM", "REPORTING"], k)])
    error_message = "warehouse_sizes keys are LOADING, TRANSFORM and REPORTING."
  }

  validation {
    condition     = alltrue([for s in values(var.warehouse_sizes) : contains(["XSMALL", "SMALL", "MEDIUM", "LARGE", "XLARGE"], s)])
    error_message = "Sizes are XSMALL to XLARGE. Anything bigger needs a cost conversation first."
  }
}

variable "resource_monitors" {
  description = "Warehouse key => resource monitor name, from the cost_controls module"
  type        = map(string)
  default     = {}
}

variable "auto_suspend_seconds" {
  type    = number
  default = 60
}

variable "time_travel_days" {
  type    = number
  default = 1
}
