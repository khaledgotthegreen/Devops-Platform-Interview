# variables.tf Define configurable inputs separately from the infrastructure so the same
# Terraform configuration can be reused across environments and deployments.



# General


variable "prefix" {
  description = "Prefix for all resources"
  type        = string
  default     = "platform"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "dev"
}

variable "github_repository" {
  type        = string
  description = "GitHub repo in format: org/repo"
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "eastus"
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 8080
}



# Azure Container Registry


variable "acr_sku" {
  description = "SKU for Azure Container Registry"
  type        = string
  default     = "Basic"
}

variable "acr_name" {
  description = "Globally unique Azure Container Registry name"
  type        = string
  default     = "henkelexercise"
}

# AKS


variable "aks_name" {
  description = "AKS cluster name."
  type        = string
  default     = "aks-platform-interview"
}

variable "node_count" {
  description = "Initial number of AKS nodes."
  type        = number
  default     = 1
}

variable "node_vm_size" {
  description = "Virtual machine size used by AKS nodes."
  type        = string
  default     = "Standard_D2s_v5"
}



# Azure DevOps Workload Identity Federation


variable "ado_oidc_issuer" {
  description = "OIDC token issuer URL trusted for Azure DevOps Workload Identity Federation."
  type        = string
}

variable "ado_oidc_subject" {
  description = "OIDC subject identifying the trusted Azure DevOps service connection."
  type        = string
}