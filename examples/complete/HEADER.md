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
