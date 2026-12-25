locals {
  guid_pattern     = "^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$"
  duration_pattern = "^P(\\d+Y)?(\\d+M)?(\\d+D)?(T(\\d+H)?(\\d+M)?(\\d+(\\.\\d+)?S)?)?$"

  # Role template ids Graph takes for guest access, from Microsoft's authorizationPolicy reference.
  guest_role_ids = {
    same_as_members = "a0b1b346-4d3e-4e8b-98f8-753987be4970"
    limited         = "10dae51f-b6af-4016-8d66-8c2a99b929b3"
    restricted      = "2af84b1e-32c8-42b7-82bc-daa82404023b"
  }

  # No application has this id, so a consent condition naming only it allows nothing.
  no_application_id = "00000000-0000-0000-0000-000000000001"

  password_restriction_types = ["passwordAddition", "passwordLifetime", "symmetricKeyAddition", "symmetricKeyLifetime", "customPasswordAddition"]
  key_restriction_types      = ["asymmetricKeyLifetime"]
  lifetime_restriction_types = ["passwordLifetime", "symmetricKeyLifetime", "asymmetricKeyLifetime"]

  b2b_section_names = ["b2b_collaboration_inbound", "b2b_collaboration_outbound", "b2b_direct_connect_inbound", "b2b_direct_connect_outbound"]
  b2b_graph_names = {
    b2b_collaboration_inbound   = "b2bCollaborationInbound"
    b2b_collaboration_outbound  = "b2bCollaborationOutbound"
    b2b_direct_connect_inbound  = "b2bDirectConnectInbound"
    b2b_direct_connect_outbound = "b2bDirectConnectOutbound"
  }
  application_symbols = ["AllApplications", "Office365", "AllMicrosoftApps"]

  # ---------------------------------------------------------------------------------------------
  # Authorization policy. default_user_role_permissions is laid over what the tenant has now, read
  # in main.tf, so a setting not named keeps its value.
  # ---------------------------------------------------------------------------------------------
  user_consent_given = try(var.authorization_policy.default_user_role_permissions.permission_grant_policies_assigned, null)
  user_consent_now   = try(tolist(data.msgraph_resource.authorization_policy[0].output.default_user_role_permissions.permissionGrantPoliciesAssigned), [])
  user_consent_wanted = local.user_consent_given == null ? null : distinct(concat(
    local.user_consent_given,
    [for p in local.user_consent_now : p if var.authorization_policy.default_user_role_permissions.keep_team_and_chat_consent && startswith(lower(p), "managepermissiongrantsforownedresource.")],
  ))

  # Graph returns this list in an order of its own, so when the tenant already has these policies
  # they are sent in the order it gave, and the plan stays clean.
  user_consent = local.user_consent_wanted == null ? null : (
    toset([for p in local.user_consent_wanted : lower(p)]) == toset([for p in local.user_consent_now : lower(p)]) ? local.user_consent_now : sort(local.user_consent_wanted)
  )

  default_user_role_permissions_given = try(var.authorization_policy.default_user_role_permissions, null) == null ? null : {
    for k, v in {
      allowedToCreateApps                      = try(var.authorization_policy.default_user_role_permissions.allowed_to_create_apps, null)
      allowedToCreateSecurityGroups            = try(var.authorization_policy.default_user_role_permissions.allowed_to_create_security_groups, null)
      allowedToCreateTenants                   = try(var.authorization_policy.default_user_role_permissions.allowed_to_create_tenants, null)
      allowedToReadBitlockerKeysForOwnedDevice = try(var.authorization_policy.default_user_role_permissions.allowed_to_read_bitlocker_keys_for_owned_device, null)
      allowedToReadOtherUsers                  = try(var.authorization_policy.default_user_role_permissions.allowed_to_read_other_users, null)
      permissionGrantPoliciesAssigned          = local.user_consent
    } : k => v if v != null
  }

  # Who may invite guests is not here: it goes in a request of its own (main.tf says why).
  authorization_policy_body = {
    for k, v in {
      allowEmailVerifiedUsersToJoinOrganization = try(var.authorization_policy.allow_email_verified_users_to_join_organization, null)
      allowedToSignUpEmailBasedSubscriptions    = try(var.authorization_policy.allowed_to_sign_up_email_based_subscriptions, null)
      allowedToUseSSPR                          = try(var.authorization_policy.allowed_to_use_sspr, null)
      allowUserConsentForRiskyApps              = try(var.authorization_policy.allow_user_consent_for_risky_apps, null)
      blockMsolPowerShell                       = try(var.authorization_policy.block_msol_powershell, null)
      guestUserRoleId                           = try(local.guest_role_ids[var.authorization_policy.guest_user_access], null)
      defaultUserRolePermissions = local.default_user_role_permissions_given == null ? null : merge(
        try(data.msgraph_resource.authorization_policy[0].output.default_user_role_permissions, {}),
        local.default_user_role_permissions_given,
      )
    } : k => v if v != null
  }

  guest_invites = try(var.authorization_policy.allow_invites_from, null)

  admin_consent_body = var.admin_consent_requests == null ? null : {
    isEnabled             = var.admin_consent_requests.enabled
    notifyReviewers       = var.admin_consent_requests.notify_reviewers
    remindersEnabled      = var.admin_consent_requests.reminders
    requestDurationInDays = var.admin_consent_requests.request_duration_in_days
    reviewers             = [for id in var.admin_consent_requests.reviewer_user_ids : { query = "/v1.0/users/${lower(id)}", queryType = "MicrosoftGraph" }]
  }

  # ---------------------------------------------------------------------------------------------
  # Credential restrictions, from the default app management policy and each named policy, keyed by
  # where they were given so a problem names its place.
  # ---------------------------------------------------------------------------------------------
  restriction_sets = merge(
    {
      for k, r in {
        "default_app_management_policy.application_restrictions"       = try(var.default_app_management_policy.application_restrictions, null)
        "default_app_management_policy.service_principal_restrictions" = try(var.default_app_management_policy.service_principal_restrictions, null)
      } : k => r if r != null
    },
    { for k, p in var.app_management_policies : "app_management_policies[\"${k}\"].restrictions" => p.restrictions },
  )

  restriction_problems = flatten([
    for where, r in local.restriction_sets : concat(
      [for c in r.password_credentials : "${where}: password_credentials type ${c.type} is not one of ${join(", ", local.password_restriction_types)}." if !contains(local.password_restriction_types, c.type)],
      [for c in r.key_credentials : "${where}: key_credentials type ${c.type} is not one of ${join(", ", local.key_restriction_types)}." if !contains(local.key_restriction_types, c.type)],
      [for c in concat(r.password_credentials, r.key_credentials) : "${where}: ${c.type} limits a lifetime, so it needs a max_lifetime." if contains(local.lifetime_restriction_types, c.type) && c.max_lifetime == null],
      [for c in concat(r.password_credentials, r.key_credentials) : "${where}: ${c.type} takes no max_lifetime; only the lifetime types do." if !contains(local.lifetime_restriction_types, c.type) && c.max_lifetime != null],
      [for c in concat(r.password_credentials, r.key_credentials) : "${where}: max_lifetime ${coalesce(c.max_lifetime, "-")} is not an ISO 8601 duration Graph takes, such as P90D or P1Y; it refuses weeks." if c.max_lifetime != null && !(can(regex(local.duration_pattern, coalesce(c.max_lifetime, "-"))) && !contains(["P", "PT"], coalesce(c.max_lifetime, "-")) && !endswith(coalesce(c.max_lifetime, "-"), "T"))],
      [for c in concat(r.password_credentials, r.key_credentials) : "${where}: applies_to_apps_created_after ${c.applies_to_apps_created_after} is not an RFC 3339 time, such as 2026-01-01T00:00:00Z." if !can(formatdate("YYYY", c.applies_to_apps_created_after))],
      [for t in distinct([for c in concat(r.password_credentials, r.key_credentials) : c.type]) : "${where}: ${t} is listed more than once; Graph takes each type once." if length([for c in concat(r.password_credentials, r.key_credentials) : c if c.type == t]) > 1],
    )
  ])

  # Graph keeps a lifetime in days, a year as 365 and a month as 30, so it is sent that way: P1Y sent as
  # given would come back as P365D and show as a change.
  lifetime_parts = {
    for l in distinct([for c in flatten([for r in local.restriction_sets : concat(r.password_credentials, r.key_credentials)]) : c.max_lifetime if c.max_lifetime != null]) :
    l => try(regex("^P(?:(\\d+)Y)?(?:(\\d+)M)?(?:(\\d+)D)?(T.+)?$", l), null)
  }
  lifetimes = {
    for l, p in local.lifetime_parts : l => p == null ? l : format("P%s%s",
      p[0] == null && p[1] == null && p[2] == null ? "" : "${365 * coalesce(p[0], 0) + 30 * coalesce(p[1], 0) + coalesce(p[2], 0)}D",
      p[3] == null ? "" : p[3],
    )
  }

  restriction_bodies = {
    for where, r in local.restriction_sets : where => {
      passwordCredentials = [
        for c in r.password_credentials : {
          for k, v in {
            restrictionType                     = c.type
            maxLifetime                         = c.max_lifetime == null ? null : local.lifetimes[c.max_lifetime]
            restrictForAppsCreatedAfterDateTime = c.applies_to_apps_created_after
            state                               = c.enabled ? "enabled" : "disabled"
          } : k => v if v != null
        }
      ]
      keyCredentials = [
        for c in r.key_credentials : {
          for k, v in {
            restrictionType                     = c.type
            maxLifetime                         = c.max_lifetime == null ? null : local.lifetimes[c.max_lifetime]
            restrictForAppsCreatedAfterDateTime = c.applies_to_apps_created_after
            state                               = c.enabled ? "enabled" : "disabled"
          } : k => v if v != null
        }
      ]
    }
  }

  default_app_management_body = var.default_app_management_policy == null ? null : {
    for k, v in {
      isEnabled                    = var.default_app_management_policy.enabled
      applicationRestrictions      = try(local.restriction_bodies["default_app_management_policy.application_restrictions"], null)
      servicePrincipalRestrictions = try(local.restriction_bodies["default_app_management_policy.service_principal_restrictions"], null)
    } : k => v if v != null
  }

  # Each object a named policy is applied to. An object takes at most one policy.
  app_policy_targets = flatten([
    for k, p in var.app_management_policies : concat(
      [for id in distinct([for i in p.application_object_ids : lower(i)]) : { policy = k, collection = "applications", object_id = id }],
      [for id in distinct([for i in p.service_principal_object_ids : lower(i)]) : { policy = k, collection = "servicePrincipals", object_id = id }],
    )
  ])
  app_policy_assignments = { for t in local.app_policy_targets : "${t.policy}|${t.collection}|${t.object_id}" => t }

  assignment_problems = [
    for id in distinct([for t in local.app_policy_targets : t.object_id]) :
    "Object ${id} is given more than one app management policy (${join(", ", sort([for t in local.app_policy_targets : t.policy if t.object_id == id]))}); an object takes one."
    if length([for t in local.app_policy_targets : t if t.object_id == id]) > 1
  ]

  # ---------------------------------------------------------------------------------------------
  # Cross-tenant access: every B2B section, from the default and each partner, keyed by where it was
  # given, checked once and turned into Graph's shape once.
  # ---------------------------------------------------------------------------------------------
  b2b_sections = merge(
    { for s in local.b2b_section_names : "cross_tenant_access_default.${s}" => var.cross_tenant_access_default[s] if try(var.cross_tenant_access_default[s], null) != null },
    merge([for t, p in var.cross_tenant_partners : { for s in local.b2b_section_names : "cross_tenant_partners[\"${t}\"].${s}" => p[s] if p[s] != null }]...),
  )

  b2b_problems = flatten([
    for where, s in local.b2b_sections : concat(
      [for a in [s.users_and_groups.access, s.applications.access] : "${where}: access ${a} must be allowed or blocked." if !contains(["allowed", "blocked"], a)],
      length(s.users_and_groups.users) + length(s.users_and_groups.groups) == 0 ? ["${where}: users_and_groups names no users or groups; use AllUsers for everyone."] : [],
      contains(s.users_and_groups.users, "AllUsers") && length(s.users_and_groups.users) + length(s.users_and_groups.groups) > 1 ? ["${where}: AllUsers stands alone; name it with no other users or groups."] : [],
      [for u in s.users_and_groups.users : "${where}: user ${u} is not AllUsers or a user object id." if u != "AllUsers" && !can(regex(local.guid_pattern, u))],
      [for g in s.users_and_groups.groups : "${where}: group ${g} is not a group object id." if !can(regex(local.guid_pattern, g))],
      length(s.applications.applications) == 0 ? ["${where}: applications names none; use AllApplications for every application."] : [],
      contains(s.applications.applications, "AllApplications") && length(s.applications.applications) > 1 ? ["${where}: AllApplications stands alone; name it with no other applications."] : [],
      [for a in s.applications.applications : "${where}: application ${a} is not ${join(", ", local.application_symbols)} or an application id." if !contains(local.application_symbols, a) && !can(regex(local.guid_pattern, a))],
    )
  ])

  b2b_bodies = {
    for where, s in local.b2b_sections : where => {
      usersAndGroups = {
        accessType = s.users_and_groups.access
        targets = concat(
          [for u in s.users_and_groups.users : { target = u, targetType = "user" }],
          [for g in s.users_and_groups.groups : { target = g, targetType = "group" }],
        )
      }
      applications = {
        accessType = s.applications.access
        targets    = [for a in s.applications.applications : { target = a, targetType = "application" }]
      }
    }
  }

  cross_tenant_default_body = var.cross_tenant_access_default == null ? null : {
    for k, v in merge(
      { for s in local.b2b_section_names : local.b2b_graph_names[s] => try(local.b2b_bodies["cross_tenant_access_default.${s}"], null) },
      {
        inboundTrust = try(var.cross_tenant_access_default.inbound_trust, null) == null ? null : {
          isMfaAccepted                       = var.cross_tenant_access_default.inbound_trust.mfa_accepted
          isCompliantDeviceAccepted           = var.cross_tenant_access_default.inbound_trust.compliant_device_accepted
          isHybridAzureADJoinedDeviceAccepted = var.cross_tenant_access_default.inbound_trust.hybrid_joined_device_accepted
        }
      },
    ) : k => v if v != null
  }

  cross_tenant_partner_bodies = {
    for t, p in var.cross_tenant_partners : t => {
      for k, v in merge(
        { tenantId = lower(t) },
        { for s in local.b2b_section_names : local.b2b_graph_names[s] => try(local.b2b_bodies["cross_tenant_partners[\"${t}\"].${s}"], null) },
        {
          inboundTrust = p.inbound_trust == null ? null : {
            isMfaAccepted                       = p.inbound_trust.mfa_accepted
            isCompliantDeviceAccepted           = p.inbound_trust.compliant_device_accepted
            isHybridAzureADJoinedDeviceAccepted = p.inbound_trust.hybrid_joined_device_accepted
          }
          automaticUserConsentSettings = p.automatic_user_consent == null ? null : {
            inboundAllowed  = p.automatic_user_consent.inbound_allowed
            outboundAllowed = p.automatic_user_consent.outbound_allowed
          }
        },
      ) : k => v if v != null
    }
  }

  # ---------------------------------------------------------------------------------------------
  # Permission grant policies and their condition sets.
  # ---------------------------------------------------------------------------------------------
  condition_sets = merge(
    [
      for k, p in var.permission_grant_policies : merge(
        { for n, c in p.includes : "${k}|includes|${n}" => { policy = k, kind = "includes", name = n, condition = c } },
        { for n, c in p.excludes : "${k}|excludes|${n}" => { policy = k, kind = "excludes", name = n, condition = c } },
      )
    ]...
  )

  # The condition sets of each policy in the order they are written: the includes, then the excludes.
  condition_set_turns = {
    for k, p in var.permission_grant_policies : k => [
      for key in concat([for n in keys(p.includes) : "${k}|includes|${n}"], [for n in keys(p.excludes) : "${k}|excludes|${n}"]) :
      { kind = local.condition_sets[key].kind, body = local.condition_set_bodies[key] }
    ]
  }

  condition_count_problems = [
    for k, t in local.condition_set_turns : "permission_grant_policies[\"${k}\"]: ${length(t)} includes and excludes; the module writes up to 8 for a policy. Split it into two policies: users can be assigned both." if length(t) > 8
  ]

  condition_problems = flatten([
    for key, s in local.condition_sets : concat(
      contains(["delegated", "application", "delegatedUserConsentable"], s.condition.permission_type) ? [] : ["permission_grant_policies[\"${s.policy}\"].${s.kind}[\"${s.name}\"]: permission_type ${s.condition.permission_type} must be delegated, application or delegatedUserConsentable."],
      contains(["all", "low", "medium", "high"], s.condition.permission_classification) ? [] : ["permission_grant_policies[\"${s.policy}\"].${s.kind}[\"${s.name}\"]: permission_classification ${s.condition.permission_classification} must be all, low, medium or high."],
      s.condition.resource_application == "any" || can(regex(local.guid_pattern, s.condition.resource_application)) ? [] : ["permission_grant_policies[\"${s.policy}\"].${s.kind}[\"${s.name}\"]: resource_application must be any or an application id."],
      [
        for field, values in {
          permissions                   = s.condition.permissions
          client_application_ids        = s.condition.client_application_ids
          client_application_tenant_ids = s.condition.client_application_tenant_ids
        } : "permission_grant_policies[\"${s.policy}\"].${s.kind}[\"${s.name}\"]: ${field} must be [\"all\"] or a list of GUIDs."
        if !(values == tolist(["all"]) || (length(values) > 0 && alltrue([for v in values : can(regex(local.guid_pattern, v))])))
      ],
      s.condition.client_application_publisher_ids == tolist(["all"]) || (length(s.condition.client_application_publisher_ids) > 0 && alltrue([for v in s.condition.client_application_publisher_ids : can(regex("^[0-9]+$", v))])) ? [] : ["permission_grant_policies[\"${s.policy}\"].${s.kind}[\"${s.name}\"]: client_application_publisher_ids must be [\"all\"] or a list of Microsoft Partner Network ids, which are numbers."],
    )
  ])

  condition_set_bodies = {
    for key, s in local.condition_sets : key => {
      permissionType                              = s.condition.permission_type
      permissionClassification                    = s.condition.permission_classification
      resourceApplication                         = s.condition.resource_application
      permissions                                 = s.condition.permissions
      clientApplicationIds                        = s.condition.client_application_ids
      clientApplicationTenantIds                  = s.condition.client_application_tenant_ids
      clientApplicationPublisherIds               = s.condition.client_application_publisher_ids
      clientApplicationsFromVerifiedPublisherOnly = s.condition.client_applications_from_verified_publisher_only
    }
  }

  violations = concat(local.restriction_problems, local.assignment_problems, local.b2b_problems, local.condition_problems, local.condition_count_problems)
}

# The provider looks for these in every answer from Graph. An expression that also fits one that worked
# would send the call again, so each has to come after a status of 400 or more. One that names the
# RESPONSE itself is used as it is.
locals {
  retry_expressions = [
    for expression in coalesce(var.retry_error_message_regex, []) :
    strcontains(expression, "RESPONSE") ? expression : "(?s)RESPONSE [45][0-9]{2}: .*(?:${expression})"
  ]
  retry = length(local.retry_expressions) == 0 ? null : { error_message_regex = local.retry_expressions }
}
