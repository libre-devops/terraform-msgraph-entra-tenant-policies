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
  count = local.default_user_role_permissions_given == null ? 0 : 1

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

# The tenant's one authorization policy. Only the settings given are sent.
resource "msgraph_update_resource" "authorization_policy" {
  count = var.authorization_policy == null ? 0 : 1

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

  depends_on = [terraform_data.guard]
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
# header rather than as an id, and which the provider reads from there.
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

  depends_on = [terraform_data.guard]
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

# Custom permission grant policies. The id is the key, which consent settings refer to.
resource "msgraph_resource" "permission_grant_policy" {
  for_each = var.permission_grant_policies

  url         = "policies/permissionGrantPolicies"
  api_version = var.api_version
  body = {
    id          = each.key
    displayName = each.value.display_name
    description = each.value.description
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

# Graph cannot change a condition set, only add and remove one, so each one's body is held here and
# a change replaces the condition set below.
resource "terraform_data" "condition_set" {
  for_each = local.condition_set_bodies

  input = each.value
}

# Each include and exclude of a permission grant policy.
resource "msgraph_resource" "permission_grant_condition_set" {
  for_each = local.condition_set_bodies

  url                     = "policies/permissionGrantPolicies/${msgraph_resource.permission_grant_policy[local.condition_sets[each.key].policy].id}/${local.condition_sets[each.key].kind}"
  api_version             = var.api_version
  body                    = each.value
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

  lifecycle {
    replace_triggered_by = [terraform_data.condition_set[each.key]]
  }

  depends_on = [terraform_data.guard]
}
