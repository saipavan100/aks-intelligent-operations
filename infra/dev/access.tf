# Group previously created identities needed by the workload.
locals {
  # Look up only actors that receive resource-level grants.
  actors = toset(["push", "deploy", "plan", "platform"])
}
# Read existing Azure metadata without taking ownership.
data "azurerm_user_assigned_identity" "actor" {
  # Create one instance per distinct actor.
  for_each            = local.actors
  # Follow the desk naming convention in trust.sh.
  name                = "desk-${each.key}"
  # Keep this object inside the existing lab group.
  resource_group_name = var.resource_group
}
# Allow the kubelet to download images independently of the pipeline.
resource "azurerm_role_assignment" "pull" {
  # Limit this role to the resource identified below.
  scope                            = azurerm_container_registry.app.id
  # Select the Azure permission set for this grant.
  role_definition_name             = "AcrPull"
  # Target the directory object that receives this permission.
  principal_id                     = module.aks.pull_identity
  # Skip the directory check for a newly created kubelet object.
  skip_service_principal_aad_check = true
}
# Let the publishing job upload images to this registry.
resource "azurerm_role_assignment" "push" {
  # Limit this role to the resource identified below.
  scope                = azurerm_container_registry.app.id
  # Select the Azure permission set for this grant.
  role_definition_name = "AcrPush"
  # Target the directory object that receives this permission.
  principal_id         = data.azurerm_user_assigned_identity.actor["push"].principal_id
}
# Grant user profile retrieval separately from Kubernetes API permissions.
resource "azurerm_role_assignment" "login" {
  # Create one instance per distinct actor.
  for_each             = toset(["plan", "deploy", "platform"])
  # Limit this role to the resource identified below.
  scope                = module.aks.id
  # Select the Azure permission set for this grant.
  role_definition_name = "Azure Kubernetes Service Cluster User Role"
  # Target the directory object that receives this permission.
  principal_id         = data.azurerm_user_assigned_identity.actor[each.key].principal_id
}
# Restrict ordinary Helm writes to one namespace.
resource "azurerm_role_assignment" "writer" {
  # The scope is an Azure path. Kubernetes still needs a Namespace object.
  scope                = "${module.aks.id}/namespaces/desk"
  # Select the Azure permission set for this grant.
  role_definition_name = "Azure Kubernetes Service RBAC Writer"
  # Target the directory object that receives this permission.
  principal_id         = data.azurerm_user_assigned_identity.actor["deploy"].principal_id
}

# The dedicated platform identity is trusted only by the protected platform environment.
# Cluster-level administration lets the platform create namespaces and install Traefik.
resource "azurerm_role_assignment" "platform" {
  # Limit this role to the resource identified below.
  scope                = module.aks.id
  # Select the Azure permission set for this grant.
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  # Target the directory object that receives this permission.
  principal_id         = data.azurerm_user_assigned_identity.actor["platform"].principal_id
}
