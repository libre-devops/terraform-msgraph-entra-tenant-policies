# Plan-time tests with a mocked msgraph provider: no cloud, no credentials. They pin what the module
# sends to Graph for each policy, that a policy left out is not touched, and that every problem in
# the inputs fails the plan with a message naming where it was given.

mock_provider "msgraph" {}

override_data {
  target = data.msgraph_resource.authorization_policy
  values = {
    output = {
      default_user_role_permissions = {
        allowedToCreateApps                      = true
        allowedToCreateSecurityGroups            = true
        allowedToCreateTenants                   = true
        allowedToReadBitlockerKeysForOwnedDevice = true
        allowedToReadOtherUsers                  = true
        permissionGrantPoliciesAssigned          = ["ManagePermissionGrantsForSelf.microsoft-user-default-legacy"]
      }
    }
  }
}

run "nothing_by_default" {
  command = plan

  assert {
    condition = (
      length(msgraph_update_resource.authorization_policy) + length(msgraph_update_resource.admin_consent_requests) +
      length(msgraph_update_resource.security_defaults) + length(msgraph_update_resource.default_app_management_policy) +
      length(msgraph_update_resource.cross_tenant_access_default) + length(msgraph_resource.cross_tenant_partner) +
      length(msgraph_resource.app_management_policy) + length(msgraph_resource.permission_grant_policy) +
      length(data.msgraph_resource.authorization_policy)
    ) == 0
    error_message = "With nothing set, nothing should be read or written."
  }
}

run "authorization_policy_sends_only_what_is_given" {
  command = plan

  variables {
    authorization_policy = {
      allow_invites_from    = "adminsAndGuestInviters"
      guest_user_access     = "restricted"
      block_msol_powershell = true
    }
  }

  assert {
    condition     = msgraph_update_resource.authorization_policy[0].body == { allowInvitesFrom = "adminsAndGuestInviters", guestUserRoleId = "2af84b1e-32c8-42b7-82bc-daa82404023b", blockMsolPowerShell = true }
    error_message = "Only the settings given should be sent, with guest access as its role id."
  }

  assert {
    condition     = length(data.msgraph_resource.authorization_policy) == 0
    error_message = "The policy should not be read when no default user permission is given."
  }
}

run "default_user_permissions_keep_the_rest" {
  command = plan

  variables {
    authorization_policy = {
      default_user_role_permissions = {
        allowed_to_create_apps             = false
        permission_grant_policies_assigned = ["ManagePermissionGrantsForSelf.microsoft-user-default-low"]
      }
    }
  }

  assert {
    condition     = msgraph_update_resource.authorization_policy[0].body.defaultUserRolePermissions.allowedToCreateApps == false && msgraph_update_resource.authorization_policy[0].body.defaultUserRolePermissions.permissionGrantPoliciesAssigned == tolist(["ManagePermissionGrantsForSelf.microsoft-user-default-low"])
    error_message = "The permissions given should be sent."
  }

  assert {
    condition     = msgraph_update_resource.authorization_policy[0].body.defaultUserRolePermissions.allowedToCreateTenants == true && msgraph_update_resource.authorization_policy[0].body.defaultUserRolePermissions.allowedToReadOtherUsers == true
    error_message = "The permissions not given should be sent as the tenant has them."
  }
}

run "legacy_user_consent_warns" {
  command = plan

  variables {
    authorization_policy = {
      default_user_role_permissions = { permission_grant_policies_assigned = ["ManagePermissionGrantsForSelf.microsoft-user-default-legacy"] }
    }
  }

  expect_failures = [check.user_consent_is_not_legacy]
}

run "hiding_other_users_warns" {
  command = plan

  variables {
    authorization_policy = {
      default_user_role_permissions = { allowed_to_read_other_users = false }
    }
  }

  expect_failures = [check.users_can_read_other_users]
}

run "risky_app_consent_warns" {
  command = plan
  variables {
    authorization_policy = { allow_user_consent_for_risky_apps = true }
  }
  expect_failures = [check.no_consent_to_risky_apps]
}

run "bad_invite_setting_fails" {
  command = plan
  variables {
    authorization_policy = { allow_invites_from = "admins" }
  }
  expect_failures = [var.authorization_policy]
}

run "admin_consent_is_written_whole" {
  command = plan

  variables {
    admin_consent_requests = {
      enabled                  = true
      reviewer_user_ids        = ["11111111-1111-1111-1111-111111111111"]
      request_duration_in_days = 14
    }
  }

  assert {
    condition     = msgraph_update_resource.admin_consent_requests[0].update_method == "PUT"
    error_message = "Graph takes the admin consent policy only with PUT."
  }

  assert {
    condition = msgraph_update_resource.admin_consent_requests[0].body == {
      isEnabled             = true
      notifyReviewers       = true
      remindersEnabled      = true
      requestDurationInDays = 14
      reviewers             = [{ query = "/users/11111111-1111-1111-1111-111111111111", queryType = "MicrosoftGraph" }]
    }
    error_message = "Every field should be sent, reviewers as user queries."
  }
}

run "admin_consent_needs_a_reviewer" {
  command = plan
  variables {
    admin_consent_requests = { enabled = true }
  }
  expect_failures = [var.admin_consent_requests]
}

run "admin_consent_duration_is_bounded" {
  command = plan
  variables {
    admin_consent_requests = { enabled = false, request_duration_in_days = 31 }
  }
  expect_failures = [var.admin_consent_requests]
}

run "security_defaults_on" {
  command = plan

  variables {
    security_defaults = { enabled = true }
  }

  assert {
    condition     = msgraph_update_resource.security_defaults[0].body == { isEnabled = true } && output.security_defaults.disabled_reason == null
    error_message = "Security defaults should be turned on."
  }
}

run "security_defaults_off_needs_a_reason" {
  command = plan
  variables {
    security_defaults = { enabled = false }
  }
  expect_failures = [var.security_defaults]
}

run "security_defaults_off_with_a_reason" {
  command = plan

  variables {
    security_defaults = { enabled = false, disabled_reason = "Replaced by the conditional access baseline" }
  }

  assert {
    condition     = msgraph_update_resource.security_defaults[0].body == { isEnabled = false } && output.security_defaults.disabled_reason == "Replaced by the conditional access baseline"
    error_message = "Security defaults should be turned off, with the reason recorded."
  }
}

run "default_app_policy_blocks_secrets" {
  command = plan

  variables {
    default_app_management_policy = {
      enabled = true
      application_restrictions = {
        password_credentials = [
          { type = "passwordAddition", applies_to_apps_created_after = "2026-01-01T00:00:00Z" },
          { type = "passwordLifetime", max_lifetime = "P90D", applies_to_apps_created_after = "2024-01-01T00:00:00Z", enabled = false },
        ]
        key_credentials = [
          { type = "asymmetricKeyLifetime", max_lifetime = "P1Y", applies_to_apps_created_after = "2024-01-01T00:00:00Z" },
        ]
      }
    }
  }

  assert {
    condition     = msgraph_update_resource.default_app_management_policy[0].url == "policies/defaultAppManagementPolicy" && msgraph_update_resource.default_app_management_policy[0].body.isEnabled == true
    error_message = "The default policy should be enabled."
  }

  assert {
    condition = msgraph_update_resource.default_app_management_policy[0].body.applicationRestrictions.passwordCredentials == [
      { restrictionType = "passwordAddition", restrictForAppsCreatedAfterDateTime = "2026-01-01T00:00:00Z", state = "enabled" },
      { restrictionType = "passwordLifetime", maxLifetime = "P90D", restrictForAppsCreatedAfterDateTime = "2024-01-01T00:00:00Z", state = "disabled" },
    ]
    error_message = "Password restrictions should be sent in Graph's shape, with no maxLifetime on an addition type."
  }

  assert {
    condition     = !can(msgraph_update_resource.default_app_management_policy[0].body.servicePrincipalRestrictions)
    error_message = "Service principal restrictions not given should not be sent."
  }
}

run "restriction_problems_are_named" {
  command = plan

  variables {
    default_app_management_policy = {
      enabled = true
      application_restrictions = {
        password_credentials = [
          { type = "passwordLifetime", applies_to_apps_created_after = "2024-01-01T00:00:00Z" },
          { type = "passwordAddition", max_lifetime = "P90D", applies_to_apps_created_after = "2024-01-01" },
          { type = "passwordAddition", applies_to_apps_created_after = "2024-01-01T00:00:00Z" },
          { type = "secretAddition", applies_to_apps_created_after = "2024-01-01T00:00:00Z" },
        ]
        key_credentials = [
          { type = "asymmetricKeyLifetime", max_lifetime = "90 days", applies_to_apps_created_after = "2024-01-01T00:00:00Z" },
        ]
      }
    }
  }

  assert {
    condition     = length(local.restriction_problems) == 6
    error_message = "Expected six problems (no lifetime, lifetime on an addition, a bad date, a repeated type, an unknown type, a bad duration); got: ${join(" | ", local.restriction_problems)}"
  }

  expect_failures = [terraform_data.guard]
}

run "disabled_policy_with_restrictions_warns" {
  command = plan

  variables {
    default_app_management_policy = {
      enabled                  = false
      application_restrictions = { password_credentials = [{ type = "passwordAddition", applies_to_apps_created_after = "2026-01-01T00:00:00Z" }] }
    }
  }

  expect_failures = [check.app_restrictions_are_enforced]
}

run "named_app_policy_is_linked_to_its_objects" {
  command = plan

  variables {
    app_management_policies = {
      no-secrets = {
        display_name                 = "No client secrets"
        description                  = "Certificates only"
        restrictions                 = { password_credentials = [{ type = "passwordAddition", applies_to_apps_created_after = "2026-01-01T00:00:00Z" }] }
        application_object_ids       = ["22222222-2222-2222-2222-222222222222", "22222222-2222-2222-2222-222222222222"]
        service_principal_object_ids = ["33333333-3333-3333-3333-333333333333"]
      }
    }
  }

  assert {
    condition     = msgraph_resource.app_management_policy["no-secrets"].body.displayName == "No client secrets" && msgraph_resource.app_management_policy["no-secrets"].body.isEnabled == true
    error_message = "The named policy should be created as given."
  }

  assert {
    condition     = length(msgraph_resource.app_management_policy_assignment) == 2
    error_message = "A repeated object id should be linked once."
  }

  assert {
    condition     = msgraph_resource.app_management_policy_assignment["no-secrets|applications|22222222-2222-2222-2222-222222222222"].url == "applications/22222222-2222-2222-2222-222222222222/appManagementPolicies/$ref"
    error_message = "An application should be linked through its appManagementPolicies reference."
  }

  assert {
    condition     = msgraph_resource.app_management_policy_assignment["no-secrets|servicePrincipals|33333333-3333-3333-3333-333333333333"].url == "servicePrincipals/33333333-3333-3333-3333-333333333333/appManagementPolicies/$ref"
    error_message = "A service principal should be linked through its appManagementPolicies reference."
  }
}

run "an_object_takes_one_app_policy" {
  command = plan

  variables {
    app_management_policies = {
      a = {
        display_name           = "A"
        description            = "A"
        restrictions           = {}
        application_object_ids = ["22222222-2222-2222-2222-222222222222"]
      }
      b = {
        display_name           = "B"
        description            = "B"
        restrictions           = {}
        application_object_ids = ["22222222-2222-2222-2222-222222222222"]
      }
    }
  }

  expect_failures = [terraform_data.guard]
}

run "cross_tenant_default_sends_given_sections" {
  command = plan

  variables {
    cross_tenant_access_default = {
      b2b_direct_connect_inbound = {
        users_and_groups = { access = "blocked", users = ["AllUsers"] }
        applications     = { access = "blocked", applications = ["AllApplications"] }
      }
      inbound_trust = { mfa_accepted = true }
    }
  }

  assert {
    condition = msgraph_update_resource.cross_tenant_access_default[0].body == {
      b2bDirectConnectInbound = {
        usersAndGroups = { accessType = "blocked", targets = [{ target = "AllUsers", targetType = "user" }] }
        applications   = { accessType = "blocked", targets = [{ target = "AllApplications", targetType = "application" }] }
      }
      inboundTrust = { isMfaAccepted = true, isCompliantDeviceAccepted = false, isHybridAzureADJoinedDeviceAccepted = false }
    }
    error_message = "Only the sections given should be sent, in Graph's shape."
  }
}

run "cross_tenant_partner_is_created_by_tenant_id" {
  command = plan

  variables {
    cross_tenant_partners = {
      "44444444-4444-4444-4444-444444444444" = {
        b2b_collaboration_inbound = {
          users_and_groups = { access = "allowed", groups = ["55555555-5555-5555-5555-555555555555"] }
          applications     = { access = "allowed", applications = ["Office365"] }
        }
        automatic_user_consent = { inbound_allowed = true }
      }
    }
  }

  assert {
    condition     = msgraph_resource.cross_tenant_partner["44444444-4444-4444-4444-444444444444"].url == "policies/crossTenantAccessPolicy/partners" && msgraph_resource.cross_tenant_partner["44444444-4444-4444-4444-444444444444"].body.tenantId == "44444444-4444-4444-4444-444444444444"
    error_message = "The partner should be created with its tenant id."
  }

  assert {
    condition     = msgraph_resource.cross_tenant_partner["44444444-4444-4444-4444-444444444444"].body.b2bCollaborationInbound.usersAndGroups.targets == [{ target = "55555555-5555-5555-5555-555555555555", targetType = "group" }]
    error_message = "A group should be sent as a group target."
  }

  assert {
    condition     = msgraph_resource.cross_tenant_partner["44444444-4444-4444-4444-444444444444"].body.automaticUserConsentSettings == { inboundAllowed = true, outboundAllowed = false }
    error_message = "Automatic user consent should be sent."
  }

  assert {
    condition     = !can(msgraph_resource.cross_tenant_partner["44444444-4444-4444-4444-444444444444"].body.inboundTrust)
    error_message = "A section left out should not be sent, so it inherits the default."
  }
}

run "cross_tenant_problems_are_named" {
  command = plan

  variables {
    cross_tenant_access_default = {
      b2b_collaboration_outbound = {
        users_and_groups = { access = "allow", users = ["AllUsers", "66666666-6666-6666-6666-666666666666"] }
        applications     = { access = "allowed", applications = ["AllApplications", "Teams"] }
      }
    }
    cross_tenant_partners = {
      "44444444-4444-4444-4444-444444444444" = {
        b2b_direct_connect_outbound = {
          users_and_groups = { access = "allowed" }
          applications     = { access = "allowed", applications = [] }
        }
      }
    }
  }

  assert {
    condition     = length(local.b2b_problems) == 6
    error_message = "Expected six problems (a bad access, AllUsers not alone, AllApplications not alone, an unknown application, no users, no applications); got: ${join(" | ", local.b2b_problems)}"
  }

  expect_failures = [terraform_data.guard]
}

run "partner_must_be_a_tenant_id" {
  command = plan
  variables {
    cross_tenant_partners = { "contoso.com" = {} }
  }
  expect_failures = [var.cross_tenant_partners]
}

run "permission_grant_policy_and_condition_sets" {
  command = plan

  variables {
    permission_grant_policies = {
      verified-low-graph = {
        display_name = "Low-impact Graph permissions from verified publishers"
        includes = {
          graph-low = {
            permission_type                                  = "delegated"
            permission_classification                        = "low"
            resource_application                             = "00000003-0000-0000-c000-000000000000"
            client_applications_from_verified_publisher_only = true
          }
        }
        excludes = {
          one-tenant = {
            permission_type               = "delegated"
            client_application_tenant_ids = ["77777777-7777-7777-7777-777777777777"]
          }
        }
      }
    }
  }

  assert {
    condition     = msgraph_resource.permission_grant_policy["verified-low-graph"].body == { id = "verified-low-graph", displayName = "Low-impact Graph permissions from verified publishers", description = "" }
    error_message = "The policy should be created under its key."
  }

  assert {
    condition     = msgraph_resource.permission_grant_condition_set["verified-low-graph|includes|graph-low"].body.permissionClassification == "low" && msgraph_resource.permission_grant_condition_set["verified-low-graph|includes|graph-low"].body.clientApplicationIds == tolist(["all"])
    error_message = "An include should be sent with the unset conditions as all."
  }

  assert {
    condition     = msgraph_resource.permission_grant_condition_set["verified-low-graph|excludes|one-tenant"].body.resourceApplication == "any"
    error_message = "An exclude should be sent with resource_application any when unset."
  }
}

run "permission_grant_problems_are_named" {
  command = plan

  variables {
    permission_grant_policies = {
      bad = {
        display_name = "Bad"
        includes = {
          one = {
            permission_type                  = "app"
            permission_classification        = "critical"
            resource_application             = "graph"
            permissions                      = ["all", "88888888-8888-8888-8888-888888888888"]
            client_application_publisher_ids = ["contoso"]
          }
        }
      }
    }
  }

  assert {
    condition     = length(local.condition_problems) == 5
    error_message = "Expected five problems; got: ${join(" | ", local.condition_problems)}"
  }

  expect_failures = [terraform_data.guard]
}

run "microsoft_policy_ids_are_reserved" {
  command = plan
  variables {
    permission_grant_policies = {
      microsoft-mine = { display_name = "x", includes = { a = { permission_type = "delegated" } } }
    }
  }
  expect_failures = [var.permission_grant_policies]
}

run "a_policy_needs_an_include" {
  command = plan
  variables {
    permission_grant_policies = {
      empty = { display_name = "x", includes = {} }
    }
  }
  expect_failures = [var.permission_grant_policies]
}
