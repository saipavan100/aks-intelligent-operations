#!/usr/bin/env bash
# One-time identity setup by the resource group owner. No workload resources.
set -euo pipefail
# Constrain delegation to the existing lab group.
group=RG-Lab
scope=$(az group show -n "$group" --query id -o tsv)
region=$(az group show -n "$group" --query location -o tsv)
# Ensure a platform operator exists independently of AKS.
az identity create -g "$group" -n desk-platform -l "$region" -o none
# Match the repository IDs and the protected GitHub environment.
subject='repo:saipavan100@129273174/aks-intelligent-operations@1507452331:environment:desk-platform'
# Create a trust record only if absent.
if ! az identity federated-credential show -g "$group" --identity-name desk-platform -n github -o none 2>/dev/null; then
  # The audience limits this assertion to an Azure token exchange.
  az identity federated-credential create -g "$group" --identity-name desk-platform -n github --issuer https://token.actions.githubusercontent.com --subject "$subject" --audiences api://AzureADTokenExchange -o none
fi
# Resolve the object that receives an Azure role.
principal() { az identity show -g "$group" -n "desk-$1" --query principalId -o tsv; }
# Use the role definition GUID in the condition.
role() { az role definition list --name "$1" --query '[0].name' -o tsv; }
declare -a rules
# Build an allow list of role and principal combinations.
pair() {
  local r p
  r=$(role "$1")
  p=$(principal "$2")
  # Reject malformed identifiers before interpolating them into Azure conditions.
  [[ $r =~ ^[0-9a-f-]{36}$ && $p =~ ^[0-9a-f-]{36}$ ]]
  # SOURCE becomes Request for creation and Resource for deletion.
  rules+=("(@SOURCE[Microsoft.Authorization/roleAssignments:RoleDefinitionId] GuidEquals $r AND @SOURCE[Microsoft.Authorization/roleAssignments:PrincipalId] GuidEquals $p)")
}
# Only the publisher needs to upload images.
pair AcrPush push
# These identities can retrieve a cluster user profile.
for name in plan deploy platform; do pair "Azure Kubernetes Service Cluster User Role" "$name"; done
# The release identity writes inside desk via access.tf.
pair "Azure Kubernetes Service RBAC Writer" deploy
# Reserve cluster administration for platform configuration.
pair "Azure Kubernetes Service RBAC Cluster Admin" platform
# The kubelet identity does not exist yet, so this exception checks only the pull role.
pull=$(role AcrPull)
[[ $pull =~ ^[0-9a-f-]{36}$ ]]
expr="(@SOURCE[Microsoft.Authorization/roleAssignments:RoleDefinitionId] GuidEquals $pull)"
# Permit any one of the listed combinations.
for rule in "${rules[@]}"; do expr+=" OR $rule"; done
# Build a separate constraint for each infrastructure identity.
for actor in apply destroy; do
  id=$(principal "$actor")
  # Check the proposed assignment when granting access.
  write="${expr//SOURCE/Request}"
  # Never allow the destroy identity to create assignments.
  if [[ $actor == destroy ]]; then write="!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})"; fi
  # Check existing assignment properties when deleting a grant.
  condition="((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR ($write)) AND ((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (${expr//SOURCE/Resource}))"
  # Restrict IAM delegation without changing the base Contributor role.
  az role assignment create --assignee-object-id "$id" --assignee-principal-type ServicePrincipal --role 'Role Based Access Control Administrator' --scope "$scope" --condition "$condition" --condition-version 2.0 -o none
done
# Store this login identifier as PLATFORM_CLIENT_ID.
az identity show -g "$group" -n desk-platform --query clientId -o tsv
