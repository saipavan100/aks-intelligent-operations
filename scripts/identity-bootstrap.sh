#!/usr/bin/env bash
# One-time identity setup by the resource group owner. No workload resources.
set -euo pipefail
group=RG-Lab
scope=$(az group show -n "$group" --query id -o tsv)
region=$(az group show -n "$group" --query location -o tsv)
az identity create -g "$group" -n desk-platform -l "$region" -o none
subject='repo:saipavan100@129273174/aks-intelligent-operations@1507452331:environment:desk-platform'
if ! az identity federated-credential show -g "$group" --identity-name desk-platform -n github -o none 2>/dev/null; then
  az identity federated-credential create -g "$group" --identity-name desk-platform -n github --issuer https://token.actions.githubusercontent.com --subject "$subject" --audiences api://AzureADTokenExchange -o none
fi
principal() { az identity show -g "$group" -n "desk-$1" --query principalId -o tsv; }
role() { az role definition list --name "$1" --query '[0].name' -o tsv; }
declare -a rules
pair() {
  local r p
  r=$(role "$1")
  p=$(principal "$2")
  [[ $r =~ ^[0-9a-f-]{36}$ && $p =~ ^[0-9a-f-]{36}$ ]]
  rules+=("(@SOURCE[Microsoft.Authorization/roleAssignments:RoleDefinitionId] GuidEquals $r AND @SOURCE[Microsoft.Authorization/roleAssignments:PrincipalId] GuidEquals $p)")
}
pair AcrPush push
for name in plan deploy platform; do pair "Azure Kubernetes Service Cluster User Role" "$name"; done
pair "Azure Kubernetes Service RBAC Writer" deploy
pair "Azure Kubernetes Service RBAC Cluster Admin" platform
pull=$(role AcrPull)
[[ $pull =~ ^[0-9a-f-]{36}$ ]]
expr="(@SOURCE[Microsoft.Authorization/roleAssignments:RoleDefinitionId] GuidEquals $pull)"
for rule in "${rules[@]}"; do expr+=" OR $rule"; done
for actor in apply destroy; do
  id=$(principal "$actor")
  write="${expr//SOURCE/Request}"
  if [[ $actor == destroy ]]; then write="!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})"; fi
  condition="((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR ($write)) AND ((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (${expr//SOURCE/Resource}))"
  az role assignment create --assignee-object-id "$id" --assignee-principal-type ServicePrincipal --role 'Role Based Access Control Administrator' --scope "$scope" --condition "$condition" --condition-version 2.0 -o none
done
az identity show -g "$group" -n desk-platform --query clientId -o tsv
