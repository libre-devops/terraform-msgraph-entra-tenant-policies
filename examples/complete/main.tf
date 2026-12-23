module "tenant_policies" {
  source = "../.."

  # Common hardening: only admins and guest inviters invite, guests see only their own objects,
  # users cannot create tenants, and users consent only to low-impact permissions for apps from
  # verified publishers. Microsoft's own advice for each. What team owners and chat members may let
  # apps do in their own team or chat is kept as the tenant has it.
  authorization_policy = {
    allow_invites_from                = "adminsAndGuestInviters"
    guest_user_access                 = "restricted"
    allow_user_consent_for_risky_apps = false
    default_user_role_permissions = {
      allowed_to_create_tenants          = false
      permission_grant_policies_assigned = ["ManagePermissionGrantsForSelf.microsoft-user-default-low"]
    }
  }

  # Security defaults kept on, when asked: Entra refuses this in a tenant with conditional access on.
  security_defaults = var.security_defaults_on ? { enabled = true } : null

  # Users ask for what they cannot consent to. On only when a reviewer is given.
  admin_consent_requests = {
    enabled                  = var.consent_reviewer_id != null
    reviewer_user_ids        = var.consent_reviewer_id == null ? [] : [var.consent_reviewer_id]
    request_duration_in_days = 14
  }

  # Trust no other organisation's MFA or devices by default, the service's own default.
  cross_tenant_access_default = {
    inbound_trust = {
      mfa_accepted                  = false
      compliant_device_accepted     = false
      hybrid_joined_device_accepted = false
    }
  }

  # One partner, when a tenant id is given: trust its MFA, and let its users in as guests.
  cross_tenant_partners = var.partner_tenant_id == null ? {} : {
    (var.partner_tenant_id) = {
      inbound_trust = { mfa_accepted = true }
      b2b_collaboration_inbound = {
        users_and_groups = { access = "allowed", users = ["AllUsers"] }
        applications     = { access = "allowed", applications = ["AllApplications"] }
      }
    }
  }

  # A consent policy of your own: low-impact Microsoft Graph and SharePoint permissions, for apps from verified
  # publishers. Assign it to users as ManagePermissionGrantsForSelf.ldo-verified-low-graph.
  permission_grant_policies = {
    ldo-verified-low-graph = {
      display_name = "Low-impact Microsoft Graph and SharePoint permissions from verified publishers"
      description  = "Example from the terraform-msgraph-entra-tenant-policies module."
      includes = {
        graph-low = {
          permission_type                                  = "delegated"
          permission_classification                        = "low"
          resource_application                             = "00000003-0000-0000-c000-000000000000"
          client_applications_from_verified_publisher_only = true
        }
        sharepoint-low = {
          permission_type                                  = "delegated"
          permission_classification                        = "low"
          resource_application                             = "00000003-0000-0ff1-ce00-000000000000"
          client_applications_from_verified_publisher_only = true
        }
      }
      # Never a permission classed as high impact, whatever an include allows.
      excludes = {
        high = { permission_type = "delegated", permission_classification = "high" }
      }
    }
  }

  # The tenant default for every application, when a date is given: no client secrets on applications
  # created after it. A date to come changes nothing yet.
  default_app_management_policy = var.no_client_secrets_after == null ? null : {
    enabled = true
    application_restrictions = {
      password_credentials = [{ type = "passwordAddition", applies_to_apps_created_after = var.no_client_secrets_after }]
    }
  }

  # A named app management policy, applied only to the applications given, so the tenant default
  # and every other application are left alone.
  app_management_policies = {
    no-client-secrets = {
      display_name = "ldo example: no client secrets"
      description  = "Applications under this policy use certificates, not secrets."
      restrictions = {
        password_credentials = [
          { type = "passwordAddition", applies_to_apps_created_after = "2026-01-01T00:00:00Z" },
        ]
        key_credentials = [
          { type = "asymmetricKeyLifetime", max_lifetime = "P1Y", applies_to_apps_created_after = "2026-01-01T00:00:00Z" },
        ]
      }
      application_object_ids = var.app_object_ids
    }
  }

  retry_error_message_regex = ["TooManyRequests"]
}
