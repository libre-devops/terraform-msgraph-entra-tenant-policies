module "tenant_policies" {
  source = "../.."

  # The smallest valid call: one authorization policy setting, at Microsoft's own default and
  # recommendation, so applying it to a tenant left at the defaults changes nothing.
  authorization_policy = {
    allow_user_consent_for_risky_apps = false
  }
}
