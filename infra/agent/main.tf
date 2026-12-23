# Keep the agent in its own root so the cluster can be destroyed without losing it.
terraform {
  # Reject incompatible CLI versions before initialization.
  required_version = ">= 1.9, < 2.0"
  # Tell init which plugins to install.
  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.4"
    }
    # Use the Azure Resource Manager provider.
    azurerm = {
      # Locate the plugin or module implementation.
      source = "hashicorp/azurerm"
      # Require a release that manages Foundry projects.
      version = "~> 4.81"
    }
  }
  # Share the state account with the dev root.
  backend "azurerm" {
    # Use a token for blob access instead of a storage key.
    use_azuread_auth = true
    # Match the foundation container.
    container_name = "tfstate"
    # Use a different blob from the cluster state.
    key = "agent.tfstate"
  }
}
# Set the Azure defaults for this root.
provider "azurerm" {
  # RG-scoped destroy should never request a subscription-level permanent purge.
  features {
    cognitive_account {
      purge_soft_delete_on_destroy = false
    }
  }
  # Expect Microsoft.CognitiveServices to be registered already.
  resource_provider_registrations = "none"
}
# Build consistent names from the prefix used by the cluster.
variable "prefix" { type = string }
# Use the existing lab group.
variable "resource_group" { type = string }
# Choose a region that offers the model, independently of the cluster region.
variable "agent_location" {
  type    = string
  default = "eastus2"
}
# Create the Foundry resource. It has no hourly charge. Model tokens are billed.
resource "azurerm_cognitive_account" "foundry" {
  # Choose the Azure object name.
  name = "${var.prefix}-foundry"
  # Projects and Entra sign-in need a unique subdomain.
  custom_subdomain_name = "${var.prefix}-foundry"
  # Use the model region.
  location = var.agent_location
  # Keep this object inside the existing lab group.
  resource_group_name = var.resource_group
  # AIServices is the kind behind a Foundry resource.
  kind = "AIServices"
  # Select the pay-as-you-go tier.
  sku_name = "S0"
  # Allow projects inside this resource.
  project_management_enabled = true
  # Require Entra identities instead of API keys.
  local_auth_enabled = false
  # Projects require the resource to have its own identity.
  identity { type = "SystemAssigned" }
}
# Hold the agent and its conversations.
resource "azurerm_cognitive_account_project" "diagnosis" {
  # Choose the Azure object name.
  name = "diagnosis"
  # Create the project inside the Foundry resource.
  cognitive_account_id = azurerm_cognitive_account.foundry.id
  # A project shares the region of its resource.
  location = azurerm_cognitive_account.foundry.location
  # Give the project its own Azure identity.
  identity { type = "SystemAssigned" }
}
# Deploy one low-cost model billed per token. This subscription has no quota for gpt-5-mini.
resource "azurerm_cognitive_deployment" "model" {
  # Agents refer to the model by this deployment name.
  name = "gpt-oss-120b"
  # Create the deployment inside the Foundry resource.
  cognitive_account_id = azurerm_cognitive_account.foundry.id
  # Azure requires a project to exist before this model is deployed.
  depends_on = [azurerm_cognitive_account_project.diagnosis]
  # Pin the version so behavior changes only through review.
  model {
    format  = "OpenAI-OSS"
    name    = "gpt-oss-120b"
    version = "4"
  }
  # Global Standard has no reserved capacity to pay for.
  sku {
    name = "GlobalStandard"
    # Deployment capacity controls throughput, not total spending.
    capacity = 20
  }
  # Stay on the pinned version until it retires.
  version_upgrade_option = "OnceCurrentVersionExpired"
}
# Print the address that agent/create_agent.py and agent/diagnose.py need.
output "project_endpoint" {
  value = "https://${azurerm_cognitive_account.foundry.custom_subdomain_name}.services.ai.azure.com/api/projects/${azurerm_cognitive_account_project.diagnosis.name}"
}
