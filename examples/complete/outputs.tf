output "app_management_policy_ids" {
  description = "The named app management policies' ids."
  value       = module.tenant_policies.app_management_policy_ids
}

output "authorization_policy" {
  description = "The authorization policy settings sent."
  value       = module.tenant_policies.authorization_policy
}

output "permission_grant_policy_ids" {
  description = "The custom permission grant policies' ids."
  value       = module.tenant_policies.permission_grant_policy_ids
}
