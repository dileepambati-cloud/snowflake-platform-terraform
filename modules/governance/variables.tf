variable "database" {
  description = "The ANALYTICS database name, e.g. DEV_ANALYTICS"
  type        = string
}

variable "warehouses" {
  description = "Warehouse key => name, from the platform module"
  type        = map(string)

  validation {
    condition     = length(setsubtract(keys(var.warehouses), ["LOADING", "TRANSFORM", "REPORTING"])) == 0
    error_message = "Warehouse keys are LOADING, TRANSFORM and REPORTING."
  }
}

variable "functional_roles" {
  description = "Functional role key => name, from the rbac module"
  type        = map(string)

  validation {
    condition     = contains(keys(var.functional_roles), "TRANSFORMER") && contains(keys(var.functional_roles), "ENGINEER")
    error_message = "functional_roles must include TRANSFORMER and ENGINEER."
  }
}

variable "phi_reader_role" {
  description = "Role that sees unmasked PHI, from the rbac module"
  type        = string
}

variable "phi_categories" {
  description = "Allowed values of the PHI tag"
  type        = list(string)
  default     = ["NAME", "DOB", "ADDRESS", "PHONE", "EMAIL", "SSN"]
}

variable "phi_id_categories" {
  description = "Allowed values of the PHI_ID tag (identifiers that get hashed, not hidden)"
  type        = list(string)
  default     = ["MEMBER_ID", "SUBSCRIBER_ID", "MRN"]
}

variable "lob_access" {
  description = "Functional role key => lines of business it may see. Roles not listed see no rows."
  type        = map(list(string))

  default = {
    ANALYST      = ["COMMERCIAL", "MEDICARE", "MEDICAID"]
    CARE_ANALYST = ["COMMERCIAL", "MEDICARE", "MEDICAID"]
  }

  validation {
    condition     = alltrue(flatten([for lobs in values(var.lob_access) : [for l in lobs : contains(["COMMERCIAL", "MEDICARE", "MEDICAID"], l)]]))
    error_message = "Lines of business are COMMERCIAL, MEDICARE and MEDICAID."
  }

  validation {
    condition     = length(setintersection(keys(var.lob_access), ["TRANSFORMER", "ENGINEER"])) == 0
    error_message = "TRANSFORMER and ENGINEER always see every row - leave them out of lob_access."
  }
}
