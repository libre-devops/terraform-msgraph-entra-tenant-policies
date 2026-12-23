# Custom permission grant policies. The id is the key, which consent settings refer to.
#
# Graph has three rules that shape this file. It cannot change a condition set, only add and remove
# one. Sets written to one policy before the last has settled overwrite each other, though Graph
# accepts them all. And it will not delete a policy's last include, though it deletes a policy with
# one still in it. So a policy's sets are written one after another, the includes and then the
# excludes, each waiting until the one before it can be read; and a policy whose sets change is
# deleted and created again with all of them. A policy assigned to users stays assigned.
resource "terraform_data" "condition_sets" {
  for_each = var.permission_grant_policies

  input = jsonencode(local.condition_set_turns[each.key])
}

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

  lifecycle {
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [terraform_data.guard]
}

# The first include, the last to go. Its delete waits for the include that the action below adds.
resource "msgraph_resource" "permission_grant_condition_set_1" {
  for_each = { for k, t in local.condition_set_turns : k => t[0] if length(t) > 0 }

  url                     = "policies/permissionGrantPolicies/${each.key}/${each.value.kind}"
  api_version             = var.api_version
  body                    = each.value.body
  create_method           = "POST"
  update_method           = "PATCH"
  ignore_missing_property = true

  response_export_values = {
    id = "id"
  }

  retry = {
    error_message_regex = concat(coalesce(var.retry_error_message_regex, []), ["should contain an Includes PermissionGrantConditionSet"])
  }

  timeouts {
    create = var.timeouts.create
    delete = coalesce(var.timeouts.delete, "5m")
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  lifecycle {
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [msgraph_resource.permission_grant_policy]
}

# Terraform deletes the sets before their policy, and Graph refuses to delete the last include. So when
# a policy goes, this first adds an include that matches no application, and the real one can then be
# deleted. It runs only on destroy.
resource "msgraph_resource_action" "permission_grant_policy_destroy" {
  for_each = var.permission_grant_policies

  resource_url = "policies/permissionGrantPolicies/${each.key}"
  action       = "includes"
  method       = "POST"
  when         = "destroy"
  api_version  = var.api_version
  body = {
    permissionType                              = "delegated"
    permissionClassification                    = "low"
    clientApplicationIds                        = [local.no_application_id]
    clientApplicationsFromVerifiedPublisherOnly = true
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
  }

  lifecycle {
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [msgraph_resource.permission_grant_condition_set_1]
}

# The rest, each after the one before it.
resource "msgraph_resource" "permission_grant_condition_set_2" {
  for_each = { for k, t in local.condition_set_turns : k => t[1] if length(t) > 1 }

  url                     = "policies/permissionGrantPolicies/${each.key}/${each.value.kind}"
  api_version             = var.api_version
  body                    = each.value.body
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
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [msgraph_resource_action.permission_grant_policy_destroy]
}

resource "msgraph_resource" "permission_grant_condition_set_3" {
  for_each = { for k, t in local.condition_set_turns : k => t[2] if length(t) > 2 }

  url                     = "policies/permissionGrantPolicies/${each.key}/${each.value.kind}"
  api_version             = var.api_version
  body                    = each.value.body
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
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [msgraph_resource.permission_grant_condition_set_2]
}

resource "msgraph_resource" "permission_grant_condition_set_4" {
  for_each = { for k, t in local.condition_set_turns : k => t[3] if length(t) > 3 }

  url                     = "policies/permissionGrantPolicies/${each.key}/${each.value.kind}"
  api_version             = var.api_version
  body                    = each.value.body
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
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [msgraph_resource.permission_grant_condition_set_3]
}

resource "msgraph_resource" "permission_grant_condition_set_5" {
  for_each = { for k, t in local.condition_set_turns : k => t[4] if length(t) > 4 }

  url                     = "policies/permissionGrantPolicies/${each.key}/${each.value.kind}"
  api_version             = var.api_version
  body                    = each.value.body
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
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [msgraph_resource.permission_grant_condition_set_4]
}

resource "msgraph_resource" "permission_grant_condition_set_6" {
  for_each = { for k, t in local.condition_set_turns : k => t[5] if length(t) > 5 }

  url                     = "policies/permissionGrantPolicies/${each.key}/${each.value.kind}"
  api_version             = var.api_version
  body                    = each.value.body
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
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [msgraph_resource.permission_grant_condition_set_5]
}

resource "msgraph_resource" "permission_grant_condition_set_7" {
  for_each = { for k, t in local.condition_set_turns : k => t[6] if length(t) > 6 }

  url                     = "policies/permissionGrantPolicies/${each.key}/${each.value.kind}"
  api_version             = var.api_version
  body                    = each.value.body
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
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [msgraph_resource.permission_grant_condition_set_6]
}

resource "msgraph_resource" "permission_grant_condition_set_8" {
  for_each = { for k, t in local.condition_set_turns : k => t[7] if length(t) > 7 }

  url                     = "policies/permissionGrantPolicies/${each.key}/${each.value.kind}"
  api_version             = var.api_version
  body                    = each.value.body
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
    replace_triggered_by = [terraform_data.condition_sets[each.key]]
  }

  depends_on = [msgraph_resource.permission_grant_condition_set_7]
}
