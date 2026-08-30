locals {
  base_name = "${var.prefix}-${var.environment}"
}
# Build a consistent base name so resource naming stays standardized
# across the environment without repeating the naming logic.


# ── Resource Group ────────────────────────────────────────────────

resource "azurerm_resource_group" "main" {                    # Keep the infrastructure resources under a single resource group so they can be managed and cleaned up as one logical environment.
  name     = "${local.base_name}-rg"
  location = var.location
}


# ── Azure Container Registry ──────────────────────────────────────

resource "azurerm_container_registry" "acr" {                # Store the application's built Docker images in ACR so the deployment platforms can pull a versioned image without depending on public registries.
  name = var.acr_name

  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = var.acr_sku

  admin_enabled                 = false 
    # Disable registry admin credentials so workloads authenticate through
    # Azure identity and RBAC instead of storing ACR usernames/passwords.

  public_network_access_enabled = true
    # Public access is enabled for this exercise so the deployment platform
    # can reach ACR without requiring a private endpoint/VPN configuration.
}


# ── Log Analytics Workspace ───────────────────────────────────────


resource "azurerm_log_analytics_workspace" "logs" {           # Used by the Container Apps environment for logging/monitoring.
  name                = "${local.base_name}-logs"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  sku               = "PerGB2018"
  retention_in_days = 30                                       # we are not keeping the logs forever. 
}



# ============================================================================
# Azure Kubernetes Service
# ============================================================================

# Host the application on Kubernetes so the deployment model supports
# Kubernetes Deployments, Pods, Services, replicas, and health probes.
resource "azurerm_kubernetes_cluster" "main" {
  name                = var.aks_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  dns_prefix = "${local.base_name}-aks"


  # The system node pool provides the compute where Kubernetes workloads
  # are scheduled.
  default_node_pool {
    name           = "system"
    node_count     = var.node_count
    vm_size        = var.node_vm_size
    vnet_subnet_id = azurerm_subnet.aks.id
  }


  # Let Azure manage the cluster identity rather than storing credentials
  # directly in the Terraform configuration.
  identity {
    type = "SystemAssigned"
  }


  # Use Azure CNI so Kubernetes networking integrates with the Azure VNet.
  network_profile {
    network_plugin = "azure"
    network_policy = "azure"
  }
}











