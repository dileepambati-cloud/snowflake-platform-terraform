variable "environment" {
  description = "dev or prod"
  type        = string

  validation {
    condition     = contains(["dev", "prod"], lower(var.environment))
    error_message = "environment must be dev or prod."
  }
}

variable "monthly_credits" {
  description = "Warehouse key => credits per month"
  type        = map(number)

  default = {
    LOADING   = 10
    TRANSFORM = 20
    REPORTING = 10
  }

  validation {
    condition     = length(setsubtract(["LOADING", "TRANSFORM", "REPORTING"], keys(var.monthly_credits))) == 0
    error_message = "Every warehouse needs a budget: LOADING, TRANSFORM and REPORTING."
  }

  validation {
    condition     = alltrue([for c in values(var.monthly_credits) : c > 0])
    error_message = "Credit quotas must be above zero."
  }
}

variable "notify_at_percent" {
  description = "Send a notification at these percentages of the quota"
  type        = set(number)
  default     = [75, 90]

  validation {
    condition     = alltrue([for p in var.notify_at_percent : p > 0 && p < var.suspend_at_percent])
    error_message = "Notifications should come before the warehouse is suspended."
  }
}

variable "suspend_at_percent" {
  description = "Suspend the warehouse once running queries finish"
  type        = number
  default     = 100

  validation {
    condition     = var.suspend_at_percent >= 50 && var.suspend_at_percent <= 100
    error_message = "suspend_at_percent should be between 50 and 100."
  }
}

variable "suspend_immediately_at_percent" {
  description = "Suspend and cancel running queries"
  type        = number
  default     = 110

  validation {
    condition     = var.suspend_immediately_at_percent > var.suspend_at_percent
    error_message = "The hard stop has to come after the soft stop."
  }
}

variable "notify_users" {
  description = "Users who get the email alerts (they need a verified email in Snowflake)"
  type        = set(string)
  default     = []
}
