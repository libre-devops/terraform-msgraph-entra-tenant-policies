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
`permission_grant_policies` goes in as `ManagePermissionGrantsForSelf.<its id>`. The same list in
Graph holds what team owners and chat members may let apps do in their own team or chat. The module
keeps those entries as the tenant has them; set `keep_team_and_chat_consent = false` to send your
list as it is.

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
  include or with more than eight includes and excludes, and a condition set with an unknown
  permission type or classification, or ids of the wrong kind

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
- **A changed consent policy is created again.** Graph cannot change an include or exclude, so the
  policy is deleted and created with all of them, one after another, at about ten seconds each. Users
  it is assigned to keep the assignment, and can consent to less until it is complete.
- **Changing the default app management policy takes over Microsoft's identifier URI rule.** The rule
  stays on, but Graph marks it as set by your tenant (`isStateSetByMicrosoft` turns false), so a later
  change by Microsoft no longer reaches it. To hand it back, run:

  ```bash
  az rest --method patch --url https://graph.microsoft.com/v1.0/policies/defaultAppManagementPolicy \
    --body '{"applicationRestrictions":{"identifierUris":{"uriAdditionWithoutUniqueTenantIdentifier":null}}}'
  ```

- **Give changes a few seconds.** Graph can return the old authorization policy for several seconds
  after a change, so a plan run at once may show a difference that is gone on the next.
- **Permissions:** Microsoft Graph's `Policy.Read.All`, and for the policies you manage
  `Policy.ReadWrite.Authorization` (authorization policy), `Policy.ReadWrite.ConsentRequest` (admin
  consent), `Policy.ReadWrite.SecurityDefaults` (security defaults),
  `Policy.ReadWrite.ApplicationConfiguration` (app management policies, with
  `Application.ReadWrite.All` to link one to an object), `Policy.ReadWrite.CrossTenantAccess`
  (cross-tenant access) and `Policy.ReadWrite.PermissionGrant` (consent policies).
- **Changes in the admin center are overwritten.** The next plan shows a change made by hand to a
  setting the module writes, and the apply undoes it.

## Faults in the Graph API

Found on a live tenant in December 2026. The module works round all of them.

| What Graph does | What you see | What the module does |
| --------------- | ------------ | -------------------- |
| Sets `adminsGuestInvitersAndAllMembers` when `adminsAndGuestInviters` arrives in the same request as `allowedToCreateTenants` false | 204, and every member can invite guests | Sends the invite setting in a request of its own |
| Lets a second change to the authorization policy undo one made just before it | Both answer 204, and the first is lost | Waits 20 seconds between the two |
| Loses includes and excludes added to one policy in quick succession | Each answers 201, and as few as one is kept | Writes them in turn, waiting until each can be read |
| Will not delete a consent policy's last include | 400, `should contain an Includes PermissionGrantConditionSet` | On destroy, adds an include that matches no application, then deletes the real ones |
| Returns the user consent list in more than one order | A change on some plans | Compares it by content |
| Rewrites a lifetime in days, and a reviewer's address with `/v1.0` | A change on every plan | Sends both as Graph keeps them |

## Examples

- [`examples/minimal`](./examples/minimal) - one authorization setting at Microsoft's default, so
  applying it to a tenant at the defaults changes nothing.
- [`examples/complete`](./examples/complete) - every policy a shared test tenant can take safely,
  with an optional consent reviewer, partner and applications.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `entra_no_consent_to_risky_apps` | `msgraph_update_resource` | Set `allowUserConsentForRiskyApps` to false, so that users cannot give an app that Entra marks as risky access to their data. |
| `entra_no_legacy_user_consent` | `msgraph_update_resource` | Replace microsoft-user-default-legacy in `permissionGrantPoliciesAssigned` with microsoft-user-default-low, or take it out, so that users cannot let any app into their data. |
| `entra_guest_invites_limited` | `msgraph_update_resource` | Set `allowInvitesFrom` to `adminsAndGuestInviters` or none, so that only people given the task can let guests in. Ignore this if every member is meant to invite guests. |
| `entra_guests_see_less_than_members` | `msgraph_update_resource` | Set `guestUserRoleId` to the Restricted Guest User or Guest User role (`guest_user_access` restricted or limited in the Libre DevOps module), so that guests cannot read the directory as members do. |
| `entra_users_cannot_create_tenants` | `msgraph_update_resource` | Set `allowedToCreateTenants` to false, so that users cannot start tenants that nobody looks after. People with the Tenant Creator role still can. |
| `entra_security_defaults_on` | `msgraph_update_resource` | Set `isEnabled` to true, so that the tenant asks for MFA and blocks legacy authentication. Ignore this if Conditional Access policies do that instead, because the two cannot run together. |
| `entra_app_restrictions_enforced` | `msgraph_update_resource` | Set `isEnabled` to true, because the restrictions on app credentials are kept but not enforced while the policy is off. |
| `entra_no_trust_in_every_tenant` | `msgraph_update_resource` | Set `isMfaAccepted`, `isCompliantDeviceAccepted` and `isHybridAzureADJoinedDeviceAccepted` to false in the default `inboundTrust`, so that you do not take every other tenant's word for them. Trust the partners you know one by one. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs`. Releasing is also `just`:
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
