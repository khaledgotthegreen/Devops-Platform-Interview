resource "azurerm_virtual_network" "main" {
  name                = "${local.base_name}-vnet"
  address_space       = ["10.0.0.0/16"]
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
}


# Keep AKS networking isolated from other workloads so future services
# can use separate subnets and network controls.
resource "azurerm_subnet" "aks" {
  name                 = "aks"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.0.0/22"]
}

  

#Why don't we need DNS? Because Azure already provides default DNS resolution for resources in a VNet.