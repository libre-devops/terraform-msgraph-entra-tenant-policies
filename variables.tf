variable "admin_consent_requests" {
  description = <<DESC
The admin consent workflow: whether users can ask for an app they cannot consent to, and who
reviews the requests. Graph replaces this policy whole, so every field is written. Reviewers are
users, by object id: the admin center can also name groups and roles, but Graph documents only the
user form. Null leaves the policy as it is.
DESC
  type = object({
    enabled                  = bool
    reviewer_user_ids        = optional(list(string), [])
    notify_reviewers         = optional(bool, true)
    reminders                = optional(bool, true)
    request_duration_in_days = optional(number, 30)
  })
  default = null

  validation {
    condition     = var.admin_consent_requests == null || !try(var.admin_consent_requests.enabled, false) || length(try(var.admin_consent_requests.reviewer_user_ids, [])) > 0
    error_message = "admin_consent_requests needs at least one reviewer when enabled: a request nobody reviews is never answered."
  }

  validation {
    condition     = alltrue([for id in try(var.admin_consent_requests.reviewer_user_ids, []) : can(regex("^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$", id))])
    error_message = "Each admin_consent_requests reviewer must be a user object id GUID."
  }

  validation {
    condition     = var.admin_consent_requests == null || (try(var.admin_consent_requests.request_duration_in_days, 30) >= 1 && try(var.admin_consent_requests.request_duration_in_days, 30) <= 30 && floor(try(var.admin_consent_requests.request_duration_in_days, 30)) == try(var.admin_consent_requests.request_duration_in_days, 30))
    error_message = "admin_consent_requests request_duration_in_days must be a whole number from 1 to 30, the admin center's range."
  }
}

variable "api_version" {
  description = "Microsoft Graph API version for every call. Every policy this module manages is in v1.0."
  type        = string
  default     = "v1.0"

  validation {
    condition     = contains(["beta", "v1.0"], var.api_version)
    error_message = "api_version must be beta or v1.0."
  }
}

variable "app_management_policies" {
  description = <<DESC
Named app management policies, keyed by a stable name of your choosing, each applied to the
applications and service principals listed by object id. A named policy takes the place of the
tenant default for the objects it is applied to, and an object takes at most one. restrictions take
the same entries as default_app_management_policy.
DESC
  type = map(object({
    display_name = string
    description  = string
    enabled      = optional(bool, true)
    restrictions = object({
      password_credentials = optional(list(object({
        type                          = string
        max_lifetime                  = optional(string)
        applies_to_apps_created_after = string
        enabled                       = optional(bool, true)
      })), [])
      key_credentials = optional(list(object({
        type                          = string
        max_lifetime                  = optional(string)
        applies_to_apps_created_after = string
        enabled                       = optional(bool, true)
      })), [])
    })
    application_object_ids       = optional(list(string), [])
    service_principal_object_ids = optional(list(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for k, p in var.app_management_policies : length(trimspace(p.display_name)) > 0 && length(trimspace(p.description)) > 0])
    error_message = "Each app_management_policies entry needs a display_name and a description: Graph requires both."
  }

  validation {
    condition = alltrue(flatten([
      for k, p in var.app_management_policies : [
        for id in concat(p.application_object_ids, p.service_principal_object_ids) : can(regex("^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$", id))
      ]
    ]))
    error_message = "app_management_policies application_object_ids and service_principal_object_ids must be object id GUIDs (the object id, not the application id)."
  }
}

variable "authorization_policy" {
  description = <<DESC
The tenant's authorization policy: who can invite guests, what guests can see, what every user may
do by default, and which consent policies users are given. Each setting left null is left as it is
in the tenant. default_user_role_permissions is read first and the settings given are laid over it,
so naming one of them leaves the others alone. Null leaves the whole policy as it is.

permission_grant_policies_assigned decides user consent: an empty list turns it off,
ManagePermissionGrantsForSelf.microsoft-user-default-low lets users consent to low-impact
permissions for apps from verified publishers, and a custom policy from permission_grant_policies
goes in as ManagePermissionGrantsForSelf.<its id>. Graph keeps in the same list whether team owners
and chat members may let apps into their own team or chat (ManagePermissionGrantsForOwnedResource).
Those entries are kept as the tenant has them; keep_team_and_chat_consent false sends your list as it
is, which removes any of them it does not name.
DESC
  type = object({
    allow_invites_from                              = optional(string)
    allow_email_verified_users_to_join_organization = optional(bool)
    allowed_to_sign_up_email_based_subscriptions    = optional(bool)
    allowed_to_use_sspr                             = optional(bool)
    allow_user_consent_for_risky_apps               = optional(bool)
    block_msol_powershell                           = optional(bool)
    guest_user_access                               = optional(string)
    default_user_role_permissions = optional(object({
      allowed_to_create_apps                          = optional(bool)
      allowed_to_create_security_groups               = optional(bool)
      allowed_to_create_tenants                       = optional(bool)
      allowed_to_read_bitlocker_keys_for_owned_device = optional(bool)
      allowed_to_read_other_users                     = optional(bool)
      permission_grant_policies_assigned              = optional(list(string))
      keep_team_and_chat_consent                      = optional(bool, true)
    }))
  })
  default = null

  validation {
    condition     = try(var.authorization_policy.allow_invites_from, null) == null || contains(["none", "adminsAndGuestInviters", "adminsGuestInvitersAndAllMembers", "everyone"], try(var.authorization_policy.allow_invites_from, ""))
    error_message = "authorization_policy allow_invites_from must be none, adminsAndGuestInviters, adminsGuestInvitersAndAllMembers or everyone."
  }

  validation {
    condition     = try(var.authorization_policy.guest_user_access, null) == null || contains(["same_as_members", "limited", "restricted"], try(var.authorization_policy.guest_user_access, ""))
    error_message = "authorization_policy guest_user_access must be same_as_members, limited (the default) or restricted."
  }
}

variable "cross_tenant_access_default" {
  description = <<DESC
The default cross-tenant access settings, which apply to every organisation without a partner entry
in cross_tenant_partners. Each section is optional, and one left out is left as it is in the
tenant. A B2B section is written whole and takes:

- users_and_groups: access (allowed or blocked) and the users and groups it applies to. users takes
  AllUsers or user object ids, groups takes group object ids. Inbound, these are the other
  organisation's; outbound, your own.
- applications: access (allowed or blocked) and the applications it applies to: AllApplications,
  Office365, AllMicrosoftApps or application ids.

inbound_trust says which of another organisation's MFA, compliant devices and hybrid joined devices
your conditional access accepts.
DESC
  type = object({
    b2b_collaboration_inbound = optional(object({
      users_and_groups = object({ access = string, users = optional(list(string), []), groups = optional(list(string), []) })
      applications     = object({ access = string, applications = list(string) })
    }))
    b2b_collaboration_outbound = optional(object({
      users_and_groups = object({ access = string, users = optional(list(string), []), groups = optional(list(string), []) })
      applications     = object({ access = string, applications = list(string) })
    }))
    b2b_direct_connect_inbound = optional(object({
      users_and_groups = object({ access = string, users = optional(list(string), []), groups = optional(list(string), []) })
      applications     = object({ access = string, applications = list(string) })
    }))
    b2b_direct_connect_outbound = optional(object({
      users_and_groups = object({ access = string, users = optional(list(string), []), groups = optional(list(string), []) })
      applications     = object({ access = string, applications = list(string) })
    }))
    inbound_trust = optional(object({
      mfa_accepted                  = optional(bool, false)
      compliant_device_accepted     = optional(bool, false)
      hybrid_joined_device_accepted = optional(bool, false)
    }))
  })
  default = null
}

variable "cross_tenant_partners" {
  description = <<DESC
Cross-tenant access settings for named organisations, keyed by the partner's tenant id. Each takes
the sections cross_tenant_access_default takes, and automatic_user_consent, which suppresses the
consent prompt when users move between the tenants (set it in both). A section left out inherits
the default. Destroying a partner entry returns that organisation to the default settings.
DESC
  type = map(object({
    b2b_collaboration_inbound = optional(object({
      users_and_groups = object({ access = string, users = optional(list(string), []), groups = optional(list(string), []) })
      applications     = object({ access = string, applications = list(string) })
    }))
    b2b_collaboration_outbound = optional(object({
      users_and_groups = object({ access = string, users = optional(list(string), []), groups = optional(list(string), []) })
      applications     = object({ access = string, applications = list(string) })
    }))
    b2b_direct_connect_inbound = optional(object({
      users_and_groups = object({ access = string, users = optional(list(string), []), groups = optional(list(string), []) })
      applications     = object({ access = string, applications = list(string) })
    }))
    b2b_direct_connect_outbound = optional(object({
      users_and_groups = object({ access = string, users = optional(list(string), []), groups = optional(list(string), []) })
      applications     = object({ access = string, applications = list(string) })
    }))
    inbound_trust = optional(object({
      mfa_accepted                  = optional(bool, false)
      compliant_device_accepted     = optional(bool, false)
      hybrid_joined_device_accepted = optional(bool, false)
    }))
    automatic_user_consent = optional(object({
      inbound_allowed  = optional(bool, false)
      outbound_allowed = optional(bool, false)
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.cross_tenant_partners) : can(regex("^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$", k))])
    error_message = "cross_tenant_partners must be keyed by the partner's tenant id GUID."
  }
}

variable "default_app_management_policy" {
  description = <<DESC
The tenant default app management policy: which credentials applications (application_restrictions)
and service principals (service_principal_restrictions) may be given, applied to objects created
after each entry's date. Each entry takes a type, applies_to_apps_created_after (an RFC 3339 time),
max_lifetime (an ISO 8601 duration such as P90D or P1Y, for the lifetime types only; Graph keeps it in
days and refuses weeks) and enabled.

- password_credentials types: passwordAddition (no client secrets), passwordLifetime,
  symmetricKeyAddition, symmetricKeyLifetime and customPasswordAddition.
- key_credentials types: asymmetricKeyLifetime.

A restrictions block given is written whole. enabled = false keeps the restrictions but stops them
being enforced. Null leaves the policy as it is.
DESC
  type = object({
    enabled = bool
    application_restrictions = optional(object({
      password_credentials = optional(list(object({
        type                          = string
        max_lifetime                  = optional(string)
        applies_to_apps_created_after = string
        enabled                       = optional(bool, true)
      })), [])
      key_credentials = optional(list(object({
        type                          = string
        max_lifetime                  = optional(string)
        applies_to_apps_created_after = string
        enabled                       = optional(bool, true)
      })), [])
    }))
    service_principal_restrictions = optional(object({
      password_credentials = optional(list(object({
        type                          = string
        max_lifetime                  = optional(string)
        applies_to_apps_created_after = string
        enabled                       = optional(bool, true)
      })), [])
      key_credentials = optional(list(object({
        type                          = string
        max_lifetime                  = optional(string)
        applies_to_apps_created_after = string
        enabled                       = optional(bool, true)
      })), [])
    }))
  })
  default = null
}

variable "graph_endpoint" {
  description = "The Microsoft Graph endpoint used in the links that apply a named app management policy to an object. Change it only for a national cloud."
  type        = string
  default     = "https://graph.microsoft.com"

  validation {
    condition     = can(regex("^https://[A-Za-z0-9.-]+$", var.graph_endpoint))
    error_message = "graph_endpoint must be an https:// host with no path, such as https://graph.microsoft.com."
  }
}

variable "permission_grant_policies" {
  description = <<DESC
Custom permission grant (app consent) policies, keyed by the policy id, which is what
authorization_policy and admin consent refer to. Each includes and excludes condition sets, keyed by
a name of your choosing; a permission matches the policy when it matches an include and no exclude. A
policy takes up to eight includes and excludes in all.
A condition set takes permission_type (delegated, application or delegatedUserConsentable) and
narrows by classification (all, low, medium or high), resource application id, permission ids and
client application ids, tenants and publishers, each "all" or "any" when left out. Graph cannot
change a condition set, so a policy whose sets change is created again with all of them.
DESC
  type = map(object({
    display_name = string
    description  = optional(string, "")
    includes = map(object({
      permission_type                                  = string
      permission_classification                        = optional(string, "all")
      resource_application                             = optional(string, "any")
      permissions                                      = optional(list(string), ["all"])
      client_application_ids                           = optional(list(string), ["all"])
      client_application_tenant_ids                    = optional(list(string), ["all"])
      client_application_publisher_ids                 = optional(list(string), ["all"])
      client_applications_from_verified_publisher_only = optional(bool, false)
    }))
    excludes = optional(map(object({
      permission_type                                  = string
      permission_classification                        = optional(string, "all")
      resource_application                             = optional(string, "any")
      permissions                                      = optional(list(string), ["all"])
      client_application_ids                           = optional(list(string), ["all"])
      client_application_tenant_ids                    = optional(list(string), ["all"])
      client_application_publisher_ids                 = optional(list(string), ["all"])
      client_applications_from_verified_publisher_only = optional(bool, false)
    })), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.permission_grant_policies) : can(regex("^[A-Za-z0-9_-]{1,64}$", k)) && !startswith(lower(k), "microsoft-")])
    error_message = "permission_grant_policies keys are the policy ids: letters, numbers, hyphens and underscores, and never starting with microsoft-, which is kept for Microsoft's own policies."
  }

  validation {
    condition     = alltrue([for k, p in var.permission_grant_policies : length(p.includes) > 0 && length(trimspace(p.display_name)) > 0])
    error_message = "Each permission_grant_policies entry needs a display_name and at least one include: a policy with none matches nothing."
  }
}

variable "retry_error_message_regex" {
  description = <<DESC
Regular expressions for errors from Graph to retry on, beyond the ones the provider always retries
(408, 429 and 5xx). Null or an empty list retries only those. Each is looked for in the status, the
error code and the message of an answer that failed, such as "does not exist". One that fits a 404
makes a refresh of something deleted outside Terraform wait until the read timeout.
DESC
  type        = list(string)
  default     = null
}

variable "security_defaults" {
  description = <<DESC
Entra security defaults. Turning them off is a recorded decision: disabled_reason is required, and
should say what protects the tenant instead (usually conditional access policies, which cannot run
alongside security defaults). Null leaves the setting as it is.
DESC
  type = object({
    enabled         = bool
    disabled_reason = optional(string)
  })
  default = null

  validation {
    condition     = var.security_defaults == null || try(var.security_defaults.enabled, true) || length(try(trimspace(var.security_defaults.disabled_reason), "")) > 0
    error_message = "Turning security defaults off needs a disabled_reason: say what protects the tenant instead, such as the conditional access policies that replace them."
  }
}

variable "timeouts" {
  description = "Timeouts for each call's create, read, update and delete, as Go durations such as 5m. Unset keys use the provider's defaults."
  type = object({
    create = optional(string)
    delete = optional(string)
    read   = optional(string)
    update = optional(string)
  })
  default = {}
}
