policytest {
  targets = ["msgraph_entra_tenant_policies.policy.hcl"]
}

locals {
  authorization     = "policies/authorizationPolicy"
  security_defaults = "policies/identitySecurityDefaultsEnforcementPolicy"
  app_management    = "policies/defaultAppManagementPolicy"
  cross_tenant      = "policies/crossTenantAccessPolicy/default"

  no_new_secrets = {
    passwordCredentials = [
      { restrictionType = "passwordAddition", restrictForAppsCreatedAfterDateTime = "2026-01-01T00:00:00Z", state = "enabled" },
    ]
    keyCredentials = []
  }
}

# What the module's complete example builds. The module writes nothing until a policy is given.
resource "msgraph_update_resource" "authorization_policy" {
  attrs = {
    url = local.authorization
    body = {
      allowUserConsentForRiskyApps = false
      guestUserRoleId              = "2af84b1e-32c8-42b7-82bc-daa82404023b"
      defaultUserRolePermissions = {
        allowedToCreateTenants = false
        permissionGrantPoliciesAssigned = [
          "ManagePermissionGrantsForOwnedResource.microsoft-dynamically-managed-permissions-for-team",
          "ManagePermissionGrantsForSelf.microsoft-user-default-low",
        ]
      }
    }
  }
}

# A setting the plan does not write stays as the tenant has it.
resource "msgraph_update_resource" "authorization_policy_without_these_settings" {
  attrs = {
    url  = local.authorization
    body = { allowedToUseSSPR = false }
  }
}

resource "msgraph_update_resource" "consent_to_risky_apps" {
  expect_failure = true
  attrs = {
    url  = local.authorization
    body = { allowUserConsentForRiskyApps = true }
  }
}

# Graph takes the address in any case, with a slash in front or not, and so does the policy.
resource "msgraph_update_resource" "address_in_lower_case" {
  expect_failure = true
  attrs = {
    url  = "/policies/authorizationpolicy"
    body = { allowUserConsentForRiskyApps = true }
  }
}

resource "msgraph_update_resource" "legacy_user_consent" {
  expect_failure = true
  attrs = {
    url = local.authorization
    body = {
      defaultUserRolePermissions = {
        permissionGrantPoliciesAssigned = [
          "ManagePermissionGrantsForSelf.microsoft-user-default-low",
          "ManagePermissionGrantsForSelf.microsoft-user-default-legacy",
        ]
      }
    }
  }
}

# An empty list turns user consent off.
resource "msgraph_update_resource" "no_user_consent" {
  attrs = {
    url  = local.authorization
    body = { defaultUserRolePermissions = { permissionGrantPoliciesAssigned = [] } }
  }
}

resource "msgraph_update_resource" "guest_inviters_only" {
  attrs = {
    url  = local.authorization
    body = { allowInvitesFrom = "adminsAndGuestInviters" }
  }
}

resource "msgraph_update_resource" "nobody_invites" {
  attrs = {
    url  = local.authorization
    body = { allowInvitesFrom = "none" }
  }
}

resource "msgraph_update_resource" "every_member_invites" {
  expect_failure = true
  attrs = {
    url  = local.authorization
    body = { allowInvitesFrom = "adminsGuestInvitersAndAllMembers" }
  }
}

resource "msgraph_update_resource" "guests_limited" {
  attrs = {
    url  = local.authorization
    body = { guestUserRoleId = "10dae51f-b6af-4016-8d66-8c2a99b929b3" }
  }
}

resource "msgraph_update_resource" "guests_same_as_members" {
  expect_failure = true
  attrs = {
    url  = local.authorization
    body = { guestUserRoleId = "a0b1b346-4d3e-4e8b-98f8-753987be4970" }
  }
}

resource "msgraph_update_resource" "users_create_tenants" {
  expect_failure = true
  attrs = {
    url  = local.authorization
    body = { defaultUserRolePermissions = { allowedToCreateTenants = true } }
  }
}

resource "msgraph_update_resource" "security_defaults_on" {
  attrs = {
    url  = local.security_defaults
    body = { isEnabled = true }
  }
}

resource "msgraph_update_resource" "security_defaults_off" {
  expect_failure = true
  attrs = {
    url  = local.security_defaults
    body = { isEnabled = false }
  }
}

resource "msgraph_update_resource" "app_restrictions_on" {
  attrs = {
    url  = local.app_management
    body = { isEnabled = true, applicationRestrictions = local.no_new_secrets }
  }
}

resource "msgraph_update_resource" "app_restrictions_off" {
  expect_failure = true
  attrs = {
    url  = local.app_management
    body = { isEnabled = false, applicationRestrictions = local.no_new_secrets }
  }
}

resource "msgraph_update_resource" "service_principal_restrictions_off" {
  expect_failure = true
  attrs = {
    url  = local.app_management
    body = { isEnabled = false, servicePrincipalRestrictions = local.no_new_secrets }
  }
}

# The policy is off until it is turned on.
resource "msgraph_update_resource" "app_restrictions_without_is_enabled" {
  expect_failure = true
  attrs = {
    url  = local.app_management
    body = { applicationRestrictions = local.no_new_secrets }
  }
}

# With no restrictions there is nothing to enforce.
resource "msgraph_update_resource" "app_management_without_restrictions" {
  attrs = {
    url  = local.app_management
    body = { isEnabled = false }
  }
}

resource "msgraph_update_resource" "no_trust_by_default" {
  attrs = {
    url = local.cross_tenant
    body = {
      inboundTrust = {
        isMfaAccepted                       = false
        isCompliantDeviceAccepted           = false
        isHybridAzureADJoinedDeviceAccepted = false
      }
    }
  }
}

# Trust that is left out stays as the tenant has it, and Entra's own default is to trust nobody.
resource "msgraph_update_resource" "only_mfa_trust_written" {
  attrs = {
    url  = local.cross_tenant
    body = { inboundTrust = { isMfaAccepted = false } }
  }
}

resource "msgraph_update_resource" "every_tenants_mfa_trusted" {
  expect_failure = true
  attrs = {
    url = local.cross_tenant
    body = {
      inboundTrust = {
        isMfaAccepted                       = true
        isCompliantDeviceAccepted           = false
        isHybridAzureADJoinedDeviceAccepted = false
      }
    }
  }
}

resource "msgraph_update_resource" "every_tenants_compliant_devices_trusted" {
  expect_failure = true
  attrs = {
    url = local.cross_tenant
    body = {
      inboundTrust = {
        isMfaAccepted                       = false
        isCompliantDeviceAccepted           = true
        isHybridAzureADJoinedDeviceAccepted = false
      }
    }
  }
}

resource "msgraph_update_resource" "every_tenants_hybrid_devices_trusted" {
  expect_failure = true
  attrs = {
    url = local.cross_tenant
    body = {
      inboundTrust = {
        isMfaAccepted                       = false
        isCompliantDeviceAccepted           = false
        isHybridAzureADJoinedDeviceAccepted = true
      }
    }
  }
}

# Trust is not written here, so it stays as the tenant has it.
resource "msgraph_update_resource" "cross_tenant_without_trust" {
  attrs = {
    url = local.cross_tenant
    body = {
      b2bDirectConnectInbound = {
        usersAndGroups = { accessType = "blocked", targets = [{ target = "AllUsers", targetType = "user" }] }
      }
    }
  }
}

# Other Graph resources are left alone, whatever their body says.
resource "msgraph_update_resource" "something_else" {
  attrs = {
    url = "policies/adminConsentRequestPolicy"
    body = {
      isEnabled                    = false
      allowUserConsentForRiskyApps = true
      allowInvitesFrom             = "everyone"
      guestUserRoleId              = "a0b1b346-4d3e-4e8b-98f8-753987be4970"
      applicationRestrictions      = local.no_new_secrets
      inboundTrust                 = { isMfaAccepted = true }
      defaultUserRolePermissions = {
        allowedToCreateTenants          = true
        permissionGrantPoliciesAssigned = ["ManagePermissionGrantsForSelf.microsoft-user-default-legacy"]
      }
    }
  }
}
