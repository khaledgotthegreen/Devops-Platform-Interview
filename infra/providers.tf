terraform {
  required_providers { #Tells Terraform which plugin to download 
    azurerm = {
      source  = "hashicorp/azurerm" # activates the Azure Resource Manager provider. Container App,VNet,ACR
      version = "~> 3.100"
    }
    azuread = {
      source  = "hashicorp/azuread" # activates the AD / Entra ID provider. user,groups,serviceprincipals 
      version = "~> 2.0"
  }
}


#Important: Terraform does not necessarily recreate everything on every run.
#It reads the existing Terraform state and compares it with your code. If nothing changed, it should make no infrastructure changes.


backend "azurerm" {
    resource_group_name  = "tfstate-rg"
    storage_account_name = "tfstate123"
    container_name       = "tfstate"
    key                  = "platform.tfstate"
  }
}

provider "azurerm" {
  features {}                      #features {} is required by the provider, even if you're not configuring any special provider features.
 }

provider "azuread" {}

data "azurerm_client_config" "my_azure_info" {} 
#This is a data source. It does not create anything. It asks Azure: "Who is the Azure identity currently running Terraform?"
#It can retrieve information such as: Current tenant_id, //subscription_id
