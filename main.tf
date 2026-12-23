# Every problem in the inputs that a variable validation cannot see on its own, reported together
# and naming where each was given, before anything is written.
resource "terraform_data" "guard" {
  input = length(local.violations)

  lifecycle {
    precondition {
      condition     = length(local.violations) == 0
      error_message = "The tenant policy inputs have ${length(local.violations)} problem(s):\n- ${join("\n- ", local.violations)}"
    }
  }
}

# The authorization policy as it is now, read only when default_user_role_permissions is given, so
# the settings it does not name keep their values.
data "msgraph_resource" "authorization_policy" {
  count = try(var.authorization_policy.default_user_role_permissions, null) == null ? 0 : 1

  url         = "policies/authorizationPolicy"
  api_version = var.api_version

  response_export_values = {
    default_user_role_permissions = "defaultUserRolePermissions"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    read = var.timeouts.read
  }
}

# The tenant's one authorization policy. Only the settings given are sent. Written after the consent
# policies, since Graph refuses to assign one that does not exist yet.
resource "msgraph_update_resource" "authorization_policy" {
  count = length(local.authorization_policy_body) == 0 ? 0 : 1

  url                     = "policies/authorizationPolicy"
  api_version             = var.api_version
  body                    = local.authorization_policy_body
  update_method           = "PATCH"
  ignore_missing_property = true

  response_export_values = {
    id = "id"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  depends_on = [terraform_data.guard, msgraph_resource.permission_grant_condition_set_8]
}

# Graph takes a few seconds to settle a change to this policy, and a second change made at once undoes
# the first though both are accepted. So the invite setting waits, whenever the rest has changed.
resource "time_sleep" "authorization_policy_settles" {
  count = length(local.authorization_policy_body) > 0 && local.guest_invites != null ? 1 : 0

  create_duration = "20s"

  lifecycle {
    replace_triggered_by = [msgraph_update_resource.authorization_policy]
  }

  depends_on = [msgraph_update_resource.authorization_policy]
}

# Who may invite guests, in a request of its own. Sent together with allowedToCreateTenants false,
# Graph accepts adminsAndGuestInviters and sets adminsGuestInvitersAndAllMembers, which lets every
# member invite.
resource "msgraph_update_resource" "guest_invites" {
  count = local.guest_invites == null ? 0 : 1

  url                     = "policies/authorizationPolicy"
  api_version             = var.api_version
  body                    = { allowInvitesFrom = local.guest_invites }
  update_method           = "PATCH"
  ignore_missing_property = true

  response_export_values = {
    allow_invites_from = "allowInvitesFrom"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  depends_on = [terraform_data.guard, time_sleep.authorization_policy_settles]
}

# The admin consent workflow. Graph takes this policy only whole, with PUT.
resource "msgraph_update_resource" "admin_consent_requests" {
  count = var.admin_consent_requests == null ? 0 : 1

  url                     = "policies/adminConsentRequestPolicy"
  api_version             = var.api_version
  body                    = local.admin_consent_body
  update_method           = "PUT"
  ignore_missing_property = true

  response_export_values = {
    is_enabled = "isEnabled"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  depends_on = [terraform_data.guard]
}

# Security defaults. Turning them off needs a reason, checked on the variable.
resource "msgraph_update_resource" "security_defaults" {
  count = var.security_defaults == null ? 0 : 1

  url                     = "policies/identitySecurityDefaultsEnforcementPolicy"
  api_version             = var.api_version
  body                    = { isEnabled = try(var.security_defaults.enabled, true) }
  update_method           = "PATCH"
  ignore_missing_property = true

  response_export_values = {
    is_enabled = "isEnabled"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  depends_on = [terraform_data.guard]
}

# The tenant default app management policy: credential restrictions for every application and
# service principal without a named policy.
resource "msgraph_update_resource" "default_app_management_policy" {
  count = var.default_app_management_policy == null ? 0 : 1

  url                     = "policies/defaultAppManagementPolicy"
  api_version             = var.api_version
  body                    = local.default_app_management_body
  update_method           = "PATCH"
  ignore_missing_property = true

  response_export_values = {
    id = "id"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  depends_on = [terraform_data.guard]
}

# The default cross-tenant access settings. Only the sections given are sent.
resource "msgraph_update_resource" "cross_tenant_access_default" {
  count = var.cross_tenant_access_default == null ? 0 : 1

  url                     = "policies/crossTenantAccessPolicy/default"
  api_version             = var.api_version
  body                    = local.cross_tenant_default_body
  update_method           = "PATCH"
  ignore_missing_property = true

  response_export_values = {
    is_service_default = "isServiceDefault"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  depends_on = [terraform_data.guard]
}

# Partner organisations. A partner is keyed by its tenant id, which Graph returns in the Location
# header rather than as an id, and which the provider reads from there. Written after the default,
# since both change the tenant's one cross-tenant access policy.
resource "msgraph_resource" "cross_tenant_partner" {
  for_each = local.cross_tenant_partner_bodies

  url                     = "policies/crossTenantAccessPolicy/partners"
  api_version             = var.api_version
  body                    = each.value
  create_method           = "POST"
  update_method           = "PATCH"
  ignore_missing_property = true

  response_export_values = {
    tenant_id = "tenantId"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  depends_on = [terraform_data.guard, msgraph_update_resource.cross_tenant_access_default]
}

# Named app management policies, applied to objects below.
resource "msgraph_resource" "app_management_policy" {
  for_each = var.app_management_policies

  url         = "policies/appManagementPolicies"
  api_version = var.api_version
  body = {
    displayName  = each.value.display_name
    description  = each.value.description
    isEnabled    = each.value.enabled
    restrictions = local.restriction_bodies["app_management_policies[\"${each.key}\"].restrictions"]
  }
  create_method           = "POST"
  update_method           = "PATCH"
  ignore_missing_property = true

  response_export_values = {
    id = "id"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  depends_on = [terraform_data.guard]
}

# Each application or service principal a named policy is applied to, through the object's
# appManagementPolicies link. Removing it from the list unlinks the policy.
resource "msgraph_resource" "app_management_policy_assignment" {
  for_each = local.app_policy_assignments

  url         = "${each.value.collection}/${each.value.object_id}/appManagementPolicies/$ref"
  api_version = var.api_version
  body = {
    "@odata.id" = "${var.graph_endpoint}/${var.api_version}/policies/appManagementPolicies/${msgraph_resource.app_management_policy[each.value.policy].id}"
  }
  create_method           = "POST"
  update_method           = "PATCH"
  ignore_missing_property = true
  response_export_values  = {}

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}
