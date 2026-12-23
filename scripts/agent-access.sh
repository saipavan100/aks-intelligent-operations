#!/usr/bin/env bash
# One-time operator step in Azure Cloud Shell, run by the owner of the lab group.
set -euo pipefail
# Stay inside the existing lab group.
group=RG-Lab
scope=$(az group show -n "$group" --query id -o tsv)
# Terraform is told not to register providers, so enable Foundry once here.
az provider register -n Microsoft.CognitiveServices --wait
# The release identity publishes the agent and runs the diagnosis workflow.
principal=$(az identity show -g "$group" -n desk-deploy --query principalId -o tsv)
# This role can build and use agents but cannot manage Azure resources. It was called Azure AI User before.
role=$(az role definition list --query "[?roleName=='Foundry User' || roleName=='Azure AI User'].name | [0]" -o tsv)
# Stop if neither name exists.
[[ $role =~ ^[0-9a-f-]{36}$ ]]
az role assignment create --assignee-object-id "$principal" --assignee-principal-type ServicePrincipal --role "$role" --scope "$scope" -o none
# Show the grant so the operator can check it.
az role assignment list --assignee "$principal" --scope "$scope" --query '[].roleDefinitionName' -o tsv
