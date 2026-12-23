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
}
# Set the Azure defaults for this root.
provider "azurerm" {
  # Configure resource-specific AzureRM behavior.
  features {}
  # Expect required Azure providers to be registered already.
  resource_provider_registrations = "none"
  # Authenticate storage operations through Entra.
  storage_use_azuread             = true
}
# Accept "location" from the caller.
variable "location" { type = string }
# Accept "storage_name" from the caller.
variable "storage_name" { type = string }

# Accept "resource_group" from the caller.
variable "resource_group" { type = string }
# The state account outlives a normal workload destroy.
resource "azurerm_storage_account" "state" {
  # Choose the Azure object name.
  name                            = var.storage_name
  # Keep this object inside the existing lab group.
  resource_group_name             = var.resource_group
  # Use the region passed by the workflow.
  location                        = var.location
  # Standard storage is sufficient for this small inventory.
  account_tier                    = "Standard"
  # Replicate locally within one region.
  account_replication_type        = "LRS"
  # Disable authentication with shared account keys.
  shared_access_key_enabled       = false
  # Block anonymous blob access.
  allow_nested_items_to_be_public = false
  # Require TLS 1.2 or newer.
  min_tls_version                 = "TLS1_2"
  # The adoption script checks this ownership marker.
  tags                            = { workload = "desk-state" }
  # Protect the inventory against accidental overwrites.
  blob_properties {
    # Retain earlier blob versions.
    versioning_enabled = true
    # Allow recovery of deleted blobs for seven days.
    delete_retention_policy { days = 7 }
    # Keep deleted containers recoverable too.
    container_delete_retention_policy { days = 7 }
  }
  # Reject Terraform plans that would destroy this configured account.
  lifecycle { prevent_destroy = true }
}
# Create a separate container for Terraform state.
resource "azurerm_storage_container" "state" {
  # Match the backend container name in infra/dev.
  name                  = "tfstate"
  # This reference makes Terraform create the account first.
  storage_account_id    = azurerm_storage_account.state.id
  # Require authenticated access.
  container_access_type = "private"
}
