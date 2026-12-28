variable "name" {
  description = "Warehouse name, e.g. DEV_TRANSFORM_WH"
  type        = string

  validation {
    condition     = can(regex("^[A-Z][A-Z0-9_]*_WH$", var.name))
    error_message = "Warehouse names are upper case and end in _WH (e.g. DEV_LOADING_WH)."
  }
}

variable "size" {
  description = "XSMALL, SMALL, MEDIUM, LARGE, ..."
  type        = string
  default     = "XSMALL"

  validation {
    condition     = contains(["XSMALL", "SMALL", "MEDIUM", "LARGE", "XLARGE"], var.size)
    error_message = "Size must be XSMALL, SMALL, MEDIUM, LARGE or XLARGE. Bigger needs a conversation first."
  }
}

variable "auto_suspend_seconds" {
  description = "Idle seconds before the warehouse suspends (and stops billing)"
  type        = number
  default     = 60

  validation {
    condition     = var.auto_suspend_seconds >= 60 && var.auto_suspend_seconds <= 600
    error_message = "Keep auto_suspend between 60 and 600 seconds - longer idles just burn credits."
  }
}

variable "resource_monitor" {
  description = "Resource monitor that caps this warehouse's credits (null = none)"
  type        = string
  default     = null
}

variable "comment" {
  type    = string
  default = null
}
