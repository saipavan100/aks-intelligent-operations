#!/usr/bin/env bash
# One-time operator step in Azure Cloud Shell. No access keys or client passwords.
set -euo pipefail
group=${1:?resource group}
scope=$(az group show -n "$group" --query id -o tsv)
region=$(az group show -n "$group" --query location -o tsv)
repo=saipavan100/aks-intelligent-operations
ids=$(curl -fsSL "https://api.github.com/repos/$repo" | jq -r '"repo:\(.owner.login)@\(.owner.id)/\(.name)@\(.id)"')
[[ "$ids" == 'repo:saipavan100@129273174/aks-intelligent-operations@1507452331' ]]
for env in plan apply destroy push deploy platform; do
  name="desk-$env"
  az identity create -g "$group" -n "$name" -l "$region" -o none
  if ! az identity federated-credential show -g "$group" --identity-name "$name" -n github -o none 2>/dev/null; then
    az identity federated-credential create -g "$group" --identity-name "$name" -n github \
      --issuer https://token.actions.githubusercontent.com --subject "$ids:environment:$name" \
      --audiences api://AzureADTokenExchange -o none
  fi
  principal=$(az identity show -g "$group" -n "$name" --query principalId -o tsv)
  case "$env" in
    plan) role=Reader ;;
    apply|destroy) role=Contributor ;;
    *) continue ;;
  esac
  az role assignment create --assignee-object-id "$principal" --assignee-principal-type ServicePrincipal --scope "$scope" --role "$role" -o none
done
echo "Trust configured"
az identity list -g "$group" --query "[?starts_with(name,'desk-')].[name,clientId]" -o tsv
az account show --query '[tenantId,id]' -o tsv
