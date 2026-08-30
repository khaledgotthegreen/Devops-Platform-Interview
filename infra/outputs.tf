output "resource_group_name" {
  description = "Name of the Azure Resource Group."
  value       = azurerm_resource_group.main.name
}

output "acr_login_server" {
  description = "ACR login server used when tagging and pushing images."
  value       = azurerm_container_registry.acr.login_server
}

output "aks_name" {
  description = "Name of the AKS cluster."
  value       = azurerm_kubernetes_cluster.main.name
}

output "aks_id" {
  description = "Resource ID of the AKS cluster."
  value       = azurerm_kubernetes_cluster.main.id
}

output "aks_kubelet_identity_object_id" {
  description = "Object ID of the AKS kubelet identity used for ACR access."
  value       = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id
}

output "ado_service_principal_object_id" {
  description = "Object ID of the Azure DevOps CI/CD service principal."
  value       = azuread_service_principal.ado_wif.object_id
}