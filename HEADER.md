<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform MSGraph Entra Tenant Policies

Microsoft Entra **tenant-wide policies as code**: the authorization policy (guest invitations and
access, default user permissions, user consent), the admin consent workflow, security defaults, app
credential restrictions, cross-tenant access, and custom consent policies, set through Microsoft
Graph with the [Microsoft/msgraph](https://registry.terraform.io/providers/Microsoft/msgraph/latest)
provider.

[![CI](https://github.com/libre-devops/terraform-msgraph-entra-tenant-policies/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-msgraph-entra-tenant-policies/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-msgraph-entra-tenant-policies?sort=semver&label=release)](https://github.com/libre-devops/terraform-msgraph-entra-tenant-policies/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-msgraph-entra-tenant-policies)](./LICENSE)

---

The `azuread` provider has none of these policies. Each is optional, so the module can take over one
policy, or one setting, at a time.

## Usage

```hcl
module "tenant_policies" {
  source  = "libre-devops/entra-tenant-policies/msgraph"
  version = "~> 1.0"

  authorization_policy = {
    allow_invites_from = "adminsAndGuestInviters"
    guest_user_access  = "restricted"
    default_user_role_permissions = {
      allowed_to_create_tenants          = false
      permission_grant_policies_assigned = ["ManagePermissionGrantsForSelf.microsoft-user-default-low"]
    }
  }

  admin_consent_requests = {
    enabled           = true
    reviewer_user_ids = ["00000000-0000-0000-0000-000000000000"]
  }

  security_defaults = {
    enabled         = false
    disabled_reason = "Replaced by the conditional access baseline"
  }

  default_app_management_policy = {
    enabled = true
    application_restrictions = {
      password_credentials = [
        { type = "passwordAddition", applies_to_apps_created_after = "2026-01-01T00:00:00Z" },
      ]
    }
  }
}
```

| Input | Admin center | Graph |
| ----- | ------------ | ----- |
| `authorization_policy` | External collaboration settings, user settings, consent and permissions | `PATCH policies/authorizationPolicy` |
| `admin_consent_requests` | Enterprise applications, admin consent settings | `PUT policies/adminConsentRequestPolicy` |
| `security_defaults` | Properties, security defaults | `PATCH policies/identitySecurityDefaultsEnforcementPolicy` |
| `default_app_management_policy` | Application method policies (tenant default) | `PATCH policies/defaultAppManagementPolicy` |
| `app_management_policies` | Application method policies (custom) | `policies/appManagementPolicies`, linked per object |
| `cross_tenant_access_default` | Cross-tenant access settings, default settings | `PATCH policies/crossTenantAccessPolicy/default` |
| `cross_tenant_partners` | Cross-tenant access settings, organisational settings | `policies/crossTenantAccessPolicy/partners` |
| `permission_grant_policies` | Consent and permissions (custom app consent policies) | `policies/permissionGrantPolicies` and their includes and excludes |

User consent is `default_user_role_permissions.permission_grant_policies_assigned`: an empty list
turns it off, `ManagePermissionGrantsForSelf.microsoft-user-default-low` allows low-impact
permissions for apps from verified publishers, and a policy of your own from
`permission_grant_policies` goes in as `ManagePermissionGrantsForSelf.<its id>`.

## Left out means left alone

A policy left null is left as it is in the tenant. In the authorization policy, each setting left
null is left alone too, and `default_user_role_permissions` is read first, so naming one permission
keeps the others. A cross-tenant section left out of the default is left alone, and one left out of
a partner inherits the default. Within a section or a restrictions block you give, everything is
written: it is the unit the admin center saves.

## What the plan refuses

All problems in the inputs are reported together, each naming where it was given:

- turning security defaults off without a `disabled_reason`, recorded in the outputs
- the admin consent workflow on with no reviewer, or a request duration outside 1 to 30 days
- a credential restriction of an unknown type, a lifetime type with no `max_lifetime`, an addition
  type with one, a duration that is not ISO 8601, a date that is not RFC 3339, and a type listed twice
- an application or service principal given two named app management policies
- a cross-tenant access type that is not `allowed` or `blocked`, a section that names no users or no
  applications, `AllUsers` or `AllApplications` beside anything else, and a target that is not an id
- a partner not keyed by its tenant id
- a consent policy id starting with `microsoft-` (kept for Microsoft's own), a policy with no
  include, and a condition set with an unknown permission type or classification, or ids of the
  wrong kind

It warns, without failing, when users may consent to any app (the legacy policy) or to risky apps,
when users cannot read other users (Microsoft says not to), and when the default app management
policy has restrictions but is disabled.

## Before you use it

- **Destroy leaves the tenant settings.** The authorization policy, admin consent, security
  defaults, the default app management policy and the default cross-tenant settings belong to the
  tenant, so destroying the stack leaves them as last written. Partners, named app management
  policies and their links, and consent policies are removed.
- **A partner section removed is not reset.** The provider does not send a value changed to null
  ([microsoft/terraform-provider-msgraph#170](https://github.com/microsoft/terraform-provider-msgraph/issues/170)),
  so a section taken out of a partner keeps its last value instead of inheriting the default. To
  make it inherit, replace the partner with `-replace`.
- **Security defaults and conditional access do not mix.** Entra will not turn security defaults on
  while conditional access policies are enabled.
- **Not yet applied to a real tenant.** The plan-time tests prove what the module sends; they cannot
  prove what Graph accepts. Run the minimal example against a test tenant first, and open an issue
  with anything Graph refuses.
- **Permissions:** Microsoft Graph's `Policy.ReadWrite.Authorization` (authorization policy),
  `Policy.ReadWrite.ConsentRequest` (admin consent), `Policy.Read.All` with
  `Policy.ReadWrite.ConditionalAccess` (security defaults, as Microsoft's reference lists them),
  `Policy.ReadWrite.ApplicationConfiguration` (app management policies, with
  `Application.ReadWrite.All` to link one to an object), `Policy.ReadWrite.CrossTenantAccess`
  (cross-tenant access) and `Policy.ReadWrite.PermissionGrant` (consent policies). Each is needed
  only for the policies you manage.
- **Changes in the admin center are overwritten.** The next plan shows a change made by hand to a
  setting the module writes, and the apply undoes it.

## Examples

- [`examples/minimal`](./examples/minimal) - one authorization setting at Microsoft's default, so
  applying it to a tenant at the defaults changes nothing.
- [`examples/complete`](./examples/complete) - every policy a shared test tenant can take safely,
  with an optional consent reviewer, partner and applications.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, and `just docs`. Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
