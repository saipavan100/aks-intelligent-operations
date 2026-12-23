#!/usr/bin/env bash
set -euo pipefail
cd infra/bootstrap
account=${TF_VAR_storage_name:?}
group=${TF_VAR_resource_group:?}
[[ ${GITHUB_ACTIONS:-} == true && ! -e terraform.tfstate && ! -e terraform.tfstate.backup ]]
trap 'rm -f terraform.tfstate terraform.tfstate.backup' EXIT
terraform init -input=false
inventory=$(az storage account list -g "$group" -o json)
id=$(jq -r --arg n "$account" '.[] | select(.name==$n) | .id' <<<"$inventory")
if [[ -n $id ]]; then
  jq -e --arg n "$account" '.[] | select(.name==$n) | .tags.workload=="desk-state"' <<<"$inventory" >/dev/null
  terraform import azurerm_storage_account.state "$id"
  containers=$(az storage container-rm list -g "$group" --storage-account "$account" -o json)
  if jq -e 'any(.[]; .name=="tfstate")' <<<"$containers" >/dev/null; then
    terraform import azurerm_storage_container.state "$id/blobServices/default/containers/tfstate"
  fi
else
  count=$(az resource list -g "$group" --query "[?starts_with(name, '$PREFIX')] | length(@)" -o tsv)
  [[ "$count" == 0 ]] || { echo 'Recover existing state before rebuilding'; exit 1; }
fi
terraform apply -input=false -auto-approve
