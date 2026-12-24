# What a tenant's authorization, security defaults, app management and cross-tenant policies should say. In an HCP
# Terraform or Terraform Enterprise policy set they check each of these policies written with msgraph_update_resource,
# whichever module or resource block it comes from. A setting a plan does not write stays as the tenant has it and is
# not checked, apart from isEnabled beside restrictions on apps.
policy {
  required_providers {
    msgraph = {
      source  = "Microsoft/msgraph"
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}

resource_policy "msgraph_update_resource" "entra_no_consent_to_risky_apps" {
  enforcement_level = "advisory"

  # Graph takes the address in any case, with a slash in front or not.
  filter = core::lower(core::trimprefix(attrs.url, "/")) == "policies/authorizationpolicy" && core::try(attrs.body.allowUserConsentForRiskyApps, null) != null

  enforce {
    condition     = attrs.body.allowUserConsentForRiskyApps == false
    error_message = "Set allowUserConsentForRiskyApps to false, so that users cannot give an app that Entra marks as risky access to their data."
  }
}

resource_policy "msgraph_update_resource" "entra_no_legacy_user_consent" {
  enforcement_level = "advisory"

  filter = core::lower(core::trimprefix(attrs.url, "/")) == "policies/authorizationpolicy" && core::try(core::length(attrs.body.defaultUserRolePermissions.permissionGrantPoliciesAssigned), 0) > 0

  enforce {
    condition = core::alltrue([
      for policy in attrs.body.defaultUserRolePermissions.permissionGrantPoliciesAssigned :
      core::lower(policy) != "managepermissiongrantsforself.microsoft-user-default-legacy"
    ])
    error_message = "Replace microsoft-user-default-legacy in permissionGrantPoliciesAssigned with microsoft-user-default-low, or take it out, so that users cannot let any app into their data."
  }
}

resource_policy "msgraph_update_resource" "entra_guest_invites_limited" {
  enforcement_level = "advisory"

  filter = core::lower(core::trimprefix(attrs.url, "/")) == "policies/authorizationpolicy" && core::try(attrs.body.allowInvitesFrom, null) != null

  enforce {
    condition     = attrs.body.allowInvitesFrom == "adminsAndGuestInviters" || attrs.body.allowInvitesFrom == "none"
    error_message = "Set allowInvitesFrom to adminsAndGuestInviters or none, so that only people given the task can let guests in. Ignore this if every member is meant to invite guests."
  }
}

resource_policy "msgraph_update_resource" "entra_guests_see_less_than_members" {
  enforcement_level = "advisory"

  filter = core::lower(core::trimprefix(attrs.url, "/")) == "policies/authorizationpolicy" && core::try(attrs.body.guestUserRoleId, null) != null

  locals {
    role       = core::lower(attrs.body.guestUserRoleId)
    restricted = local.role == "2af84b1e-32c8-42b7-82bc-daa82404023b"
    limited    = local.role == "10dae51f-b6af-4016-8d66-8c2a99b929b3"
  }

  enforce {
    condition     = local.restricted || local.limited
    error_message = "Set guestUserRoleId to the Restricted Guest User or Guest User role (guest_user_access restricted or limited in the Libre DevOps module), so that guests cannot read the directory as members do."
  }
}

resource_policy "msgraph_update_resource" "entra_users_cannot_create_tenants" {
  enforcement_level = "advisory"

  filter = core::lower(core::trimprefix(attrs.url, "/")) == "policies/authorizationpolicy" && core::try(attrs.body.defaultUserRolePermissions.allowedToCreateTenants, null) != null

  enforce {
    condition     = attrs.body.defaultUserRolePermissions.allowedToCreateTenants == false
    error_message = "Set allowedToCreateTenants to false, so that users cannot start tenants that nobody looks after. People with the Tenant Creator role still can."
  }
}

resource_policy "msgraph_update_resource" "entra_security_defaults_on" {
  enforcement_level = "advisory"

  filter = core::lower(core::trimprefix(attrs.url, "/")) == "policies/identitysecuritydefaultsenforcementpolicy"

  enforce {
    condition     = core::try(attrs.body.isEnabled, null) == true
    error_message = "Set isEnabled to true, so that the tenant asks for MFA and blocks legacy authentication. Ignore this if Conditional Access policies do that instead, because the two cannot run together."
  }
}

resource_policy "msgraph_update_resource" "entra_app_restrictions_enforced" {
  enforcement_level = "advisory"

  # The policy is off until somebody turns it on, so restrictions without isEnabled fail as well.
  filter = core::lower(core::trimprefix(attrs.url, "/")) == "policies/defaultappmanagementpolicy" && (
    core::try(attrs.body.applicationRestrictions != null, false) ||
    core::try(attrs.body.servicePrincipalRestrictions != null, false)
  )

  enforce {
    condition     = core::try(attrs.body.isEnabled, null) == true
    error_message = "Set isEnabled to true, because the restrictions on app credentials are kept but not enforced while the policy is off."
  }
}

resource_policy "msgraph_update_resource" "entra_no_trust_in_every_tenant" {
  enforcement_level = "advisory"

  filter = core::lower(core::trimprefix(attrs.url, "/")) == "policies/crosstenantaccesspolicy/default"

  locals {
    # Entra trusts none of these until they are set to true, so one that is left out passes.
    trusts_mfa            = core::try(attrs.body.inboundTrust.isMfaAccepted, null) == true
    trusts_compliance     = core::try(attrs.body.inboundTrust.isCompliantDeviceAccepted, null) == true
    trusts_hybrid_devices = core::try(attrs.body.inboundTrust.isHybridAzureADJoinedDeviceAccepted, null) == true
  }

  enforce {
    condition     = !core::anytrue([local.trusts_mfa, local.trusts_compliance, local.trusts_hybrid_devices])
    error_message = "Set isMfaAccepted, isCompliantDeviceAccepted and isHybridAzureADJoinedDeviceAccepted to false in the default inboundTrust, so that you do not take every other tenant's word for them. Trust the partners you know one by one."
  }
}
