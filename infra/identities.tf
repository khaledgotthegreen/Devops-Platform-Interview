# ============================================================================
# Azure DevOps Workload Identity Federation
# ============================================================================
#
# Creates the Entra ID identity used by Azure DevOps pipelines.
#
# Authentication flow:
#
# Azure DevOps Pipeline
#        |
#        | OIDC token
#        v
# Microsoft Entra ID
#        |
#        | Federated Identity Credential
#        v
# Azure DevOps Service Principal
#
# No client secret is stored in Azure DevOps.
# ============================================================================


# ----------------------------------------------------------------------------
# Azure AD Application
# ----------------------------------------------------------------------------
#
# Represents the Azure DevOps workload in Microsoft Entra ID.
#
# The application itself does not grant permissions.
# Azure RBAC permissions are assigned to its service principal below.
# ----------------------------------------------------------------------------

resource "azuread_application" "ado_wif" {
  display_name = "${local.base_name}-ado-wif"
}


# ----------------------------------------------------------------------------
# Service Principal
# ----------------------------------------------------------------------------
#
# Creates the service principal associated with the application.
#
# Azure RBAC role assignments use this service principal as the principal.
# ----------------------------------------------------------------------------

resource "azuread_service_principal" "ado_wif" {
  client_id = azuread_application.ado_wif.client_id
}


# ----------------------------------------------------------------------------
# Federated Identity Credential
# ----------------------------------------------------------------------------
#
# Establishes trust between Azure DevOps OIDC tokens and this Entra ID
# application.
#
# Azure will only accept tokens that match the configured:
#
#   issuer
#   subject
#   audience
#
# This provides passwordless authentication for Azure DevOps.
# ----------------------------------------------------------------------------

resource "azuread_application_federated_identity_credential" "ado_wif" {
  application_id = azuread_application.ado_wif.id

  display_name = "${local.base_name}-ado-federated-credential"

  description = "OIDC trust for Azure DevOps pipeline execution"

  issuer = var.ado_oidc_issuer

  subject = var.ado_oidc_subject

  audiences = [
    "api://AzureADTokenExchange"
  ]
}