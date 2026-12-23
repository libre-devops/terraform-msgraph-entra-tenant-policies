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

variable "no_client_secrets_after" {
  description = "Stop client secrets on applications created after this date, for the whole tenant, such as 2030-01-01T00:00:00Z. Null leaves the tenant default policy as it is."
  type        = string
  default     = null
}

variable "partner_tenant_id" {
  description = "Tenant id of an organisation to add as a partner. Null adds none."
  type        = string
  default     = null
}

variable "security_defaults_on" {
  description = "Whether to keep Entra security defaults on. False leaves the tenant's setting as it is."
  type        = bool
  default     = false
}
