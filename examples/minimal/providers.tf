# The msgraph provider signs in from the environment (the Azure CLI locally, or the ARM_* and OIDC
# variables in CI), as the azuread provider does. No explicit configuration is needed.
provider "msgraph" {}
