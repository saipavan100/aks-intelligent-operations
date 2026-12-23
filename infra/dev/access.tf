locals {
  actors = toset(["push", "deploy", "plan", "platform"])
}
data "azurerm_user_assigned_identity" "actor" {
  for_each            = local.actors
  name                = "desk-${each.key}"
  resource_group_name = var.resource_group
}
resource "azurerm_role_assignment" "pull" {
  scope                            = azurerm_container_registry.app.id
  role_definition_name             = "AcrPull"
  principal_id                     = module.aks.pull_identity
  skip_service_principal_aad_check = true
}
resource "azurerm_role_assignment" "push" {
  scope                = azurerm_container_registry.app.id
  role_definition_name = "AcrPush"
  principal_id         = data.azurerm_user_assigned_identity.actor["push"].principal_id
}
resource "azurerm_role_assignment" "login" {
  for_each             = toset(["plan", "deploy", "platform"])
  scope                = module.aks.id
  role_definition_name = "Azure Kubernetes Service Cluster User Role"
  principal_id         = data.azurerm_user_assigned_identity.actor[each.key].principal_id
}
resource "azurerm_role_assignment" "writer" {
  scope                = "${module.aks.id}/namespaces/desk"
  role_definition_name = "Azure Kubernetes Service RBAC Writer"
  principal_id         = data.azurerm_user_assigned_identity.actor["deploy"].principal_id
}

# The dedicated platform identity is trusted only by the protected platform environment.
resource "azurerm_role_assignment" "platform" {
  scope                = module.aks.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = data.azurerm_user_assigned_identity.actor["platform"].principal_id
}
