<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Common hardening of the authorization policy, the admin consent workflow (with a reviewer given),
the default cross-tenant trust at the service's own default, an optional partner, a custom consent
policy and a named app management policy applied only to the applications given. It leaves out
security defaults and the tenant default app management policy, which would reach every app in a
shared test tenant: see the module README for those. Destroying it removes the partner and the two
policies, and leaves the tenant settings as applied: run it in a test tenant.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
module "tenant_policies" {
  source = "../.."

  # Common hardening: only admins and guest inviters invite, guests see only their own objects,
  # users cannot create tenants, and users consent only to low-impact permissions for apps from
  # verified publishers. Microsoft's own advice for each.
  authorization_policy = {
    allow_invites_from                = "adminsAndGuestInviters"
    guest_user_access                 = "restricted"
    allow_user_consent_for_risky_apps = false
    default_user_role_permissions = {
      allowed_to_create_tenants          = false
      permission_grant_policies_assigned = ["ManagePermissionGrantsForSelf.microsoft-user-default-low"]
    }
  }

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

  # A consent policy of your own: low-impact Microsoft Graph permissions, for apps from verified
  # publishers. Assign it to users as ManagePermissionGrantsForSelf.ldo-verified-low-graph.
  permission_grant_policies = {
    ldo-verified-low-graph = {
      display_name = "Low-impact Microsoft Graph permissions from verified publishers"
      description  = "Example from the terraform-msgraph-entra-tenant-policies module."
      includes = {
        graph-low = {
          permission_type                                  = "delegated"
          permission_classification                        = "low"
          resource_application                             = "00000003-0000-0000-c000-000000000000"
          client_applications_from_verified_publisher_only = true
        }
      }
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_tenant_policies"></a> [tenant\_policies](#module\_tenant\_policies) | ../.. | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_app_object_ids"></a> [app\_object\_ids](#input\_app\_object\_ids) | Object ids of applications to put under the example's named app management policy. Empty applies it to none. | `list(string)` | `[]` | no |
| <a name="input_consent_reviewer_id"></a> [consent\_reviewer\_id](#input\_consent\_reviewer\_id) | Object id of a user who reviews admin consent requests. Null leaves the workflow off. | `string` | `null` | no |
| <a name="input_partner_tenant_id"></a> [partner\_tenant\_id](#input\_partner\_tenant\_id) | Tenant id of an organisation to add as a partner. Null adds none. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_app_management_policy_ids"></a> [app\_management\_policy\_ids](#output\_app\_management\_policy\_ids) | The named app management policies' ids. |
| <a name="output_authorization_policy"></a> [authorization\_policy](#output\_authorization\_policy) | The authorization policy settings sent. |
| <a name="output_permission_grant_policy_ids"></a> [permission\_grant\_policy\_ids](#output\_permission\_grant\_policy\_ids) | The custom permission grant policies' ids. |
<!-- END_TF_DOCS -->
