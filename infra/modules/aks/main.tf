# Declare the Terraform runtime and provider requirements.
terraform {
  # Tell init which plugins to install.
  required_providers {
    # Use the Azure Resource Manager provider.
    azurerm = {
      # Locate the plugin or module implementation.
      source  = "hashicorp/azurerm"
      # Constrain provider upgrades.
      version = ">= 4.0"
    }
  }
}
# Accept "group" from the caller.
variable "group" { type = string }
# Accept "location" from the caller.
variable "location" { type = string }
# Accept "vm_size" from the caller.
variable "vm_size" { type = string }
# Accept "node_count" from the caller.
variable "node_count" {
  # Reject input values of the wrong type.
  type    = number
  # The dev root overrides this reusable default.
  default = 2
}
# Accept "name" from the caller.
variable "name" { type = string }

# Read existing Azure metadata without taking ownership.
data "azurerm_client_config" "current" {}

# Declare a managed Kubernetes cluster.
resource "azurerm_kubernetes_cluster" "this" {
  # Choose the Azure object name.
  name                      = var.name
  # Use the region passed by the workflow.
  location                  = var.location
  # Keep this object inside the existing lab group.
  resource_group_name       = var.group
  # Use the cluster name as its DNS prefix.
  dns_prefix                = var.name
  # Select the Free control plane tier. Workers still cost money.
  sku_tier                  = "Free"
  # Disable local cluster credentials.
  local_account_disabled    = true
  # Publish the AKS issuer for service account federation.
  oidc_issuer_enabled       = true
  # Enable future pod identities independently of GitHub OIDC.
  workload_identity_enabled = true
  # Use Entra identities to authorize Kubernetes operations.
  azure_active_directory_role_based_access_control {
    # Use the signed-in Entra directory.
    tenant_id          = data.azurerm_client_config.current.tenant_id
    # Evaluate Azure RBAC for signed-in Azure identities.
    azure_rbac_enabled = true
  }
  # Create the initial system pool.
  default_node_pool {
    # Choose the Azure object name.
    name       = "system"
    # Set the number of worker VMs.
    node_count = var.node_count
    # Choose the CPU and memory capacity of each worker.
    vm_size    = var.vm_size
  }
  # Give the control plane its own Azure identity.
  identity { type = "SystemAssigned" }
  # Define how pods communicate and traffic is filtered.
  network_profile {
    # Use Azure CNI networking.
    network_plugin      = "azure"
    # Use an overlay address range for pods.
    network_plugin_mode = "overlay"
    # Enable enforcement of Kubernetes NetworkPolicy.
    network_policy      = "azure"
  }
}
# Return the node identity used for registry pulls.
output "pull_identity" {
  # AcrPull needs the object ID, not the client ID.
  value = azurerm_kubernetes_cluster.this.kubelet_identity[0].object_id
}

# Return the cluster scope for access.tf.
output "id" { value = azurerm_kubernetes_cluster.this.id }
