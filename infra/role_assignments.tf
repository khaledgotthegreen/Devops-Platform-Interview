# ============================================================================
# Azure RBAC Role Assignments
# ============================================================================
#
# This file controls WHAT each identity is allowed to do.
#
# Identities are created in identities.tf.
# Permissions are granted here.
# ============================================================================


# ============================================================================
# 1. AKS -> ACR
# ============================================================================
#
# Allows the AKS kubelet identity to pull private container images from ACR.
#
# Flow:
#
# AKS Node / Kubelet
#        |
#        | AcrPull
#        v
# Azure Container Registry
#
# No registry username/password is stored in Kubernetes.
# ============================================================================

resource "azurerm_role_assignment" "aks_acr_pull" {

  # AKS kubelet identity.
  #
  # kubelet_identity[0].object_id is the Entra object ID of the identity
  # used by AKS nodes when interacting with Azure resources.
  principal_id = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id

  # Minimum required permission for pulling images.
  role_definition_name = "AcrPull"

  # Limit the permission to this specific ACR.
  scope = azurerm_container_registry.acr.id

  # Avoid unnecessary AAD service-principal validation.
  skip_service_principal_aad_check = true
}


# ============================================================================
# 2. Azure DevOps -> AKS
# ============================================================================
#
# Allows the Azure DevOps service principal to authenticate to AKS and
# retrieve administrator-level Kubernetes credentials.
#
# Flow:
#
# Azure DevOps
#      |
#      | OIDC
#      v
# Entra ID Service Principal
#      |
#      | AKS Cluster Admin Role
#      v
# AKS
#
# This is used by the application deployment pipeline.
# ============================================================================

resource "azurerm_role_assignment" "ado_aks_admin" {

  # Scope the permission to this AKS cluster.
  scope = azurerm_kubernetes_cluster.main.id

  # Allows the pipeline to retrieve administrator credentials for the
  # Kubernetes cluster.
  role_definition_name = "Azure Kubernetes Service Cluster Admin Role"

  # Azure DevOps WIF service principal.
  principal_id = azuread_service_principal.ado_wif.object_id
}


# ============================================================================
# 3. Azure DevOps -> ACR
# ============================================================================
#
# Allows the Azure DevOps application pipeline to push container images
# into ACR.
#
# Flow:
#
# Azure DevOps
#      |
#      | OIDC
#      v
# Entra ID Service Principal
#      |
#      | AcrPush
#      v
# ACR
# ============================================================================

resource "azurerm_role_assignment" "ado_acr_push" {

  # Restrict registry permissions to this ACR.
  scope = azurerm_container_registry.acr.id

  # Allows push/pull operations required by the application pipeline.
  role_definition_name = "AcrPush"

  # Azure DevOps WIF service principal.
  principal_id = azuread_service_principal.ado_wif.object_id
}