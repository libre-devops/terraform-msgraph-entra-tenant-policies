# check blocks run after every plan and apply and warn, without blocking, when a setting goes
# against Microsoft's own advice. Each can be the right call; the warning makes it a visible one.

# The legacy user consent policy lets any user consent to any delegated permission for any app,
# which is how consent phishing works.
check "user_consent_is_not_legacy" {
  assert {
    condition     = !try(contains(var.authorization_policy.default_user_role_permissions.permission_grant_policies_assigned, "ManagePermissionGrantsForSelf.microsoft-user-default-legacy"), false)
    error_message = "authorization_policy lets users consent to any app (ManagePermissionGrantsForSelf.microsoft-user-default-legacy). Microsoft advises microsoft-user-default-low, or no user consent with admin_consent_requests on."
  }
}

# Microsoft says not to stop the default user role reading other users: Teams, Outlook and many apps
# rely on it.
check "users_can_read_other_users" {
  assert {
    condition     = try(var.authorization_policy.default_user_role_permissions.allowed_to_read_other_users, null) != false
    error_message = "authorization_policy stops users reading other users. Microsoft's reference says not to set this to false: Microsoft 365 apps rely on it."
  }
}

# Consent to apps Entra marks risky is off by default, and Microsoft recommends it stays off.
check "no_consent_to_risky_apps" {
  assert {
    condition     = try(var.authorization_policy.allow_user_consent_for_risky_apps, null) != true
    error_message = "authorization_policy lets users consent to apps Entra marks as risky. Microsoft recommends keeping allow_user_consent_for_risky_apps false."
  }
}

# Restrictions on a disabled default policy are stored but not enforced, which is easy to miss.
check "app_restrictions_are_enforced" {
  assert {
    condition     = try(var.default_app_management_policy.enabled, true) || (try(var.default_app_management_policy.application_restrictions, null) == null && try(var.default_app_management_policy.service_principal_restrictions, null) == null)
    error_message = "default_app_management_policy sets restrictions but enabled is false, so none of them is enforced."
  }
}
