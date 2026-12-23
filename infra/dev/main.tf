# Declare the Terraform runtime and provider requirements.
terraform {
  # Reject incompatible CLI versions before initialization.
  required_version = ">= 1.9, < 2.0"
  # Tell init which plugins to install.
  required_providers {
    # Use the Azure Resource Manager provider.
    azurerm = {
      # Locate the plugin or module implementation.
      source  = "hashicorp/azurerm"
      # Constrain provider upgrades.
      version = "~> 4.0"
    }
  }
  # Keep the workload inventory outside the temporary runner.
  backend "azurerm" {
    # Use a token for blob access instead of a storage key.
    use_azuread_auth = true
    # Match the foundation container.
    container_name   = "tfstate"
    # Keep this environment in a dedicated blob.
    key              = "dev.tfstate"
  }
}
# Set the Azure defaults for this root.
provider "azurerm" {
  # Configure resource-specific AzureRM behavior.
  features {
    # Control what happens when deleting the vault.
    key_vault {
      # Leave deleted vaults recoverable without requesting a permanent purge.
      purge_soft_delete_on_destroy = false
    }
  }
  # Expect required Azure providers to be registered already.
  resource_provider_registrations = "none"
}
# Accept "prefix" from the caller.
variable "prefix" {
  # Reject input values of the wrong type.
  type = string
  # Check naming constraints before provisioning.
  validation {
    # Start with a lowercase letter and use 6 to 16 alphanumeric characters.
    condition     = can(regex("^[a-z][a-z0-9]{5,15}$", var.prefix))
    # Show an actionable message for invalid prefixes.
    error_message = "Choose a unique lowercase alphanumeric prefix of 6 to 16 characters."
  }
}
# Accept "location" from the caller.
variable "location" { type = string }
# Accept "vm_size" from the caller.
variable "vm_size" { type = string }
# Read existing Azure metadata without taking ownership.
data "azurerm_client_config" "current" {}
# Accept "resource_group" from the caller.
variable "resource_group" { type = string }
# Read existing Azure metadata without taking ownership.
data "azurerm_resource_group" "dev" {
  # Choose the Azure object name.
  name = var.resource_group
}
# Store the two application images in Azure Container Registry.
resource "azurerm_container_registry" "app" {
  # Choose the Azure object name.
  name                = "${var.prefix}acr"
  # Use the region passed by the workflow.
  location            = var.location
  # Keep this object inside the existing lab group.
  resource_group_name = data.azurerm_resource_group.dev.name
  # Use the Basic registry tier for this lab.
  sku                 = "Basic"
  # Require identity-based access instead of an admin password.
  admin_enabled       = false
}
# Reserve a secret store for future workloads.
resource "azurerm_key_vault" "app" {
  # Choose the Azure object name.
  name                       = "${var.prefix}-vault"
  # Use the region passed by the workflow.
  location                   = var.location
  # Keep this object inside the existing lab group.
  resource_group_name        = data.azurerm_resource_group.dev.name
  # Use the signed-in Entra directory.
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  # Select the standard vault tier.
  sku_name                   = "standard"
  # Use Azure roles to control vault data access.
  rbac_authorization_enabled = true
  # Keep a deleted vault recoverable for one week.
  soft_delete_retention_days = 7
}
# Instantiate the reusable Kubernetes cluster definition.
module "aks" {
  # Override the module default with one worker to conserve credits.
  node_count = 1
  # Read the child module from this checkout.
  source     = "../modules/aks"
  # Pass the existing group into the module.
  group      = data.azurerm_resource_group.dev.name
  # Use the region passed by the workflow.
  location   = var.location
  # Choose the CPU and memory capacity of each worker.
  vm_size    = var.vm_size
  # Choose the Azure object name.
  name       = "${var.prefix}-aks"
}
# Expose the node object ID for registry access.
output "pull_identity" { value = module.aks.pull_identity }
