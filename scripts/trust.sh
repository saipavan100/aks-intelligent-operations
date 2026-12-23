#!/usr/bin/env bash
# One-time operator step in Azure Cloud Shell. No access keys or client passwords.
set -euo pipefail
# Supply the existing resource group, for example RG-Lab.
group=${1:?resource group}
# Use the full Azure resource ID as the boundary for base roles.
scope=$(az group show -n "$group" --query id -o tsv)
# Place identities in the resource group region.
region=$(az group show -n "$group" --query location -o tsv)
# The trust relationship belongs to this repository.
repo=saipavan100/aks-intelligent-operations
# Combine the owner and repository names with their immutable numeric IDs.
ids=$(curl -fsSL "https://api.github.com/repos/$repo" | jq -r '"repo:\(.owner.login)@\(.owner.id)/\(.name)@\(.id)"')
# Stop if a different repository now occupies the same path.
[[ "$ids" == 'repo:saipavan100@129273174/aks-intelligent-operations@1507452331' ]]
# Separate the six duties so a release cannot administer the cluster.
for env in plan apply destroy push deploy platform; do
  # Use matching Azure identity and GitHub environment names.
  name="desk-$env"
  # Create an identity that survives deletion of AKS.
  az identity create -g "$group" -n "$name" -l "$region" -o none
  # Skip an existing credential. Inspect its claims separately if trust changes.
  if ! az identity federated-credential show -g "$group" --identity-name "$name" -n github -o none 2>/dev/null; then
    # Trust the GitHub issuer only for the matching environment and exchange audience.
    az identity federated-credential create -g "$group" --identity-name "$name" -n github \
      --issuer https://token.actions.githubusercontent.com --subject "$ids:environment:$name" \
      --audiences api://AzureADTokenExchange -o none
  fi
  # Azure role assignments target the object ID, not the login client ID.
  principal=$(az identity show -g "$group" -n "$name" --query principalId -o tsv)
  # Grant only the resource group roles needed before Terraform runs.
  case "$env" in
    # Reader can inspect resources. State blob rights are separate.
    plan) role=Reader ;;
    # Contributor manages resources. Delegated IAM is configured separately.
    apply|destroy) role=Contributor ;;
    # Terraform supplies narrower permissions for the remaining actors.
    *) continue ;;
  esac
  # Bind the selected directory object to the role at group scope.
  az role assignment create --assignee-object-id "$principal" --assignee-principal-type ServicePrincipal --scope "$scope" --role "$role" -o none
done
echo "Trust configured"
# Use the client IDs to configure GitHub Actions variables.
az identity list -g "$group" --query "[?starts_with(name,'desk-')].[name,clientId]" -o tsv
# Identify the directory and subscription for the login.
az account show --query '[tenantId,id]' -o tsv
