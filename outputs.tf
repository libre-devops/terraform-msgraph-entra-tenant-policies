output "admin_consent_requests_enabled" {
  description = "Whether the admin consent workflow is on, as Graph returned it after the apply. Null when the module does not manage it."
  value       = try(msgraph_update_resource.admin_consent_requests[0].output.is_enabled, null)
}

output "app_management_policy_ids" {
  description = "Each named app management policy's key to its id."
  value       = { for k, p in msgraph_resource.app_management_policy : k => p.id }
}

output "authorization_policy" {
  description = "The authorization policy settings sent, in Graph's names. Null when the module does not manage it."
  value       = var.authorization_policy == null ? null : merge(local.authorization_policy_body, local.guest_invites == null ? {} : { allowInvitesFrom = local.guest_invites })
}

output "cross_tenant_partners" {
  description = "The tenant ids of the partner organisations the module manages."
  value       = sort(keys(msgraph_resource.cross_tenant_partner))
}

output "permission_grant_policy_ids" {
  description = "The ids of the custom permission grant policies, as consent settings refer to them."
  value       = sort(keys(msgraph_resource.permission_grant_policy))
}

output "security_defaults" {
  description = "Whether security defaults are on, and the recorded reason when they are off. Null when the module does not manage them."
  value = var.security_defaults == null ? null : {
    enabled         = var.security_defaults.enabled
    disabled_reason = var.security_defaults.enabled ? null : var.security_defaults.disabled_reason
  }
}
