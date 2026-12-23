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
policy and a named app management policy applied only to the applications given. Two policies that
reach the whole tenant are left alone unless you ask: `security_defaults_on = true` keeps security
defaults on, and `no_client_secrets_after` takes a date after which new applications get no client
secrets. Destroying it removes the partner, the consent policy and the named app policy, and leaves
the tenant settings as applied: run it in a test tenant.

To see how it behaves:

1. Note your tenant's external collaboration and user settings, since destroying does not put them back.
2. Apply it, wait half a minute, and plan again: no changes.
3. Change `permission_classification` in `graph-low` to `medium`: the plan creates the consent policy
   again with all three of its conditions, and the apply writes them one after another.
4. Set guest invites back to everyone in the admin center, and plan: Terraform shows it and puts it back.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
