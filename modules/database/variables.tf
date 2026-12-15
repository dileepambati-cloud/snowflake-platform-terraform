variable "name" {
  description = "Database name, e.g. DEV_RAW"
  type        = string

  validation {
    condition     = can(regex("^[A-Z][A-Z0-9_]*$", var.name))
    error_message = "Database names are upper case letters, digits and underscores."
  }
}

variable "schemas" {
  description = "Schema name => comment"
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for s in keys(var.schemas) : can(regex("^[A-Z][A-Z0-9_]*$", s))])
    error_message = "Schema names are upper case letters, digits and underscores."
  }
}

variable "time_travel_days" {
  description = "Time Travel retention. 1 in dev keeps storage cheap; prod gets more."
  type        = number
  default     = 1
}

variable "comment" {
  type    = string
  default = null
}
