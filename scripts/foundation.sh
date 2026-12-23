#!/usr/bin/env bash
set -euo pipefail
# Work in the separate root that owns storage.
cd infra/bootstrap
# Require the backend name supplied by GitHub.
account=${TF_VAR_storage_name:?}
# Use the existing lab group.
group=${TF_VAR_resource_group:?}
# Reject a local workstation or pre-existing local state.
[[ ${GITHUB_ACTIONS:-} == true && ! -e terraform.tfstate && ! -e terraform.tfstate.backup ]]
# Discard only the short-lived bootstrap inventory on exit.
trap 'rm -f terraform.tfstate terraform.tfstate.backup' EXIT
# Install the provider without connecting to the workload backend.
terraform init -input=false
# Read management metadata without fetching storage keys.
inventory=$(az storage account list -g "$group" -o json)
# Look for an exact account name.
id=$(jq -r --arg n "$account" '.[] | select(.name==$n) | .id' <<<"$inventory")
# Adopt the existing account if it belongs to this lab.
if [[ -n $id ]]; then
  # Require the ownership tag before importing anything.
  jq -e --arg n "$account" '.[] | select(.name==$n) | .tags.workload=="desk-state"' <<<"$inventory" >/dev/null
  # Record the account in the temporary inventory.
  terraform import azurerm_storage_account.state "$id"
  # List containers using the Azure management API.
  containers=$(az storage container-rm list -g "$group" --storage-account "$account" -o json)
  # Import the state container only if it already exists.
  if jq -e 'any(.[]; .name=="tfstate")' <<<"$containers" >/dev/null; then
    # Use the full ARM path expected by the provider.
    terraform import azurerm_storage_container.state "$id/blobServices/default/containers/tfstate"
  fi
else
  # If storage is missing, look for surviving workload resources.
  count=$(az resource list -g "$group" --query "[?starts_with(name, '$PREFIX')] | length(@)" -o tsv)
  # Avoid creating a blank inventory for an existing deployment.
  [[ "$count" == 0 ]] || { echo 'Recover existing state before rebuilding'; exit 1; }
fi
# Reconcile storage only. This root does not own the cluster.
terraform apply -input=false -auto-approve
