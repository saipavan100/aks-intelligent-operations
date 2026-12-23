terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.0"
    }
  }
}
variable "group" { type = string }
variable "location" { type = string }
variable "vm_size" { type = string }
variable "node_count" {
  type    = number
  default = 2
}
variable "name" { type = string }

data "azurerm_client_config" "current" {}

resource "azurerm_kubernetes_cluster" "this" {
  name                      = var.name
  location                  = var.location
  resource_group_name       = var.group
  dns_prefix                = var.name
  sku_tier                  = "Free"
  local_account_disabled    = true
  oidc_issuer_enabled       = true
  workload_identity_enabled = true
  azure_active_directory_role_based_access_control {
    tenant_id          = data.azurerm_client_config.current.tenant_id
    azure_rbac_enabled = true
  }
  default_node_pool {
    name       = "system"
    node_count = var.node_count
    vm_size    = var.vm_size
  }
  identity { type = "SystemAssigned" }
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_policy      = "azure"
  }
}
output "pull_identity" {
  value = azurerm_kubernetes_cluster.this.kubelet_identity[0].object_id
}

output "id" { value = azurerm_kubernetes_cluster.this.id }
