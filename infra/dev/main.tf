terraform {
  required_version = ">= 1.9, < 2.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
  backend "azurerm" {
    use_azuread_auth = true
    container_name   = "tfstate"
    key              = "dev.tfstate"
  }
}
provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy = false
    }
  }
  resource_provider_registrations = "none"
}
variable "prefix" {
  type = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9]{5,15}$", var.prefix))
    error_message = "Choose a unique lowercase alphanumeric prefix of 6 to 16 characters."
  }
}
variable "location" { type = string }
variable "vm_size" { type = string }
data "azurerm_client_config" "current" {}
variable "resource_group" { type = string }
data "azurerm_resource_group" "dev" {
  name = var.resource_group
}
resource "azurerm_container_registry" "app" {
  name                = "${var.prefix}acr"
  location            = var.location
  resource_group_name = data.azurerm_resource_group.dev.name
  sku                 = "Basic"
  admin_enabled       = false
}
resource "azurerm_key_vault" "app" {
  name                       = "${var.prefix}-vault"
  location                   = var.location
  resource_group_name        = data.azurerm_resource_group.dev.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
}
module "aks" {
  node_count = 1
  source     = "../modules/aks"
  group      = data.azurerm_resource_group.dev.name
  location   = var.location
  vm_size    = var.vm_size
  name       = "${var.prefix}-aks"
}
output "pull_identity" { value = module.aks.pull_identity }
