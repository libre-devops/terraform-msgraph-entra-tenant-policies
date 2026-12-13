variable "app_object_ids" {
  description = "Object ids of applications to put under the example's named app management policy. Empty applies it to none."
  type        = list(string)
  default     = []
}

variable "consent_reviewer_id" {
  description = "Object id of a user who reviews admin consent requests. Null leaves the workflow off."
  type        = string
  default     = null
}

variable "partner_tenant_id" {
  description = "Tenant id of an organisation to add as a partner. Null adds none."
  type        = string
  default     = null
}
