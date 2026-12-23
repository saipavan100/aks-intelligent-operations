#!/usr/bin/env bash
# Legacy operator path only. Create lab uses Terraform access.tf and the platform job instead.
set -euo pipefail
group=${1:?group}
prefix=${2:?prefix}
# Find the scope for registry grants.
acr=$(az acr show -g "$group" -n "${prefix}acr" --query id -o tsv)
aks=$(az aks show -g "$group" -n "${prefix}-aks" --query id -o tsv)
# Resolve the AKS node identity that downloads images.
kubelet=$(az aks show -g "$group" -n "${prefix}-aks" --query identityProfile.kubeletidentity.objectId -o tsv)
identity() { az identity show -g "$group" -n "desk-$1" --query principalId -o tsv; }
# Check for an existing grant before adding one.
grant() {
  if [[ $(az role assignment list --scope "$2" --query "[?principalId=='$1' && roleDefinitionName=='$3'] | length(@)" -o tsv) != 0 ]]; then return; fi
  az role assignment create --assignee-object-id "${1:?}" --assignee-principal-type ServicePrincipal --scope "${2:?}" --role "$3" -o none
  echo "Granted $3"
}
grant "$kubelet" "$acr" AcrPull
grant "$(identity push)" "$acr" AcrPush
grant "$(identity deploy)" "$aks" "Azure Kubernetes Service Cluster User Role"
grant "$(identity deploy)" "$aks/namespaces/desk" "Azure Kubernetes Service RBAC Writer"
grant "$(identity plan)" "$aks" "Azure Kubernetes Service Cluster User Role"
# The operator grants only the current user temporary cluster-level rights.
# Remove the exact new assignment even if installation fails.
# Optional legacy setup uses temporary human privileges outside the automated path.
if [[ ${3:-} == ingress ]]; then
  user=$(az ad signed-in-user show --query id -o tsv)
  role="Azure Kubernetes Service RBAC Cluster Admin"
  export KUBECONFIG
  KUBECONFIG=$(mktemp)
  # Remove the temporary access and local connection file.
  cleanup() {
    rm -f "$KUBECONFIG"
    if [[ -n ${temporary:-} ]]; then
      az role assignment delete --ids "$temporary"
      test "$(az role assignment list --scope "$aks" --query "[?id=='$temporary'] | length(@)" -o tsv)" = 0 && echo "Temporary assignment removed"
    fi
  }
  # Always attempt cleanup when the script exits.
  trap cleanup EXIT
  az aks get-credentials -g "$group" -n "${prefix}-aks" --file "$KUBECONFIG" --overwrite-existing
  kubelogin convert-kubeconfig -l azurecli
  if ! kubectl auth can-i create namespaces --quiet; then
    # Record the ID so cleanup deletes only the temporary assignment.
    temporary=$(az role assignment create --name "$(cat /proc/sys/kernel/random/uuid)" --assignee-object-id "$user" --assignee-principal-type User --role "$role" --scope "$aks" --query id -o tsv)
    echo "Waiting for temporary operator access"
    for i in {1..40}; do
      if kubectl auth can-i create namespaces --quiet 2>/dev/null; then break; fi
      sleep 6
    done
  fi
  bash "$(dirname "$0")/platform.sh" ingress
fi
