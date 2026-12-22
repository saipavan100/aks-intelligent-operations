#!/usr/bin/env bash
# Run once as the lab operator after provisioning. Never store admin credentials in Git.
set -euo pipefail
group=${1:?group}
prefix=${2:?prefix}
acr=$(az acr show -g "$group" -n "${prefix}acr" --query id -o tsv)
aks=$(az aks show -g "$group" -n "${prefix}-aks" --query id -o tsv)
kubelet=$(az aks show -g "$group" -n "${prefix}-aks" --query identityProfile.kubeletidentity.objectId -o tsv)
identity() { az identity show -g "$group" -n "desk-$1" --query principalId -o tsv; }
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
if [[ ${3:-} == ingress ]]; then
  user=$(az ad signed-in-user show --query id -o tsv)
  role="Azure Kubernetes Service RBAC Cluster Admin"
  export KUBECONFIG
  KUBECONFIG=$(mktemp)
  cleanup() {
    rm -f "$KUBECONFIG"
    if [[ -n ${temporary:-} ]]; then
      az role assignment delete --ids "$temporary"
      test "$(az role assignment list --scope "$aks" --query "[?id=='$temporary'] | length(@)" -o tsv)" = 0 && echo "Temporary assignment removed"
    fi
  }
  trap cleanup EXIT
  az aks get-credentials -g "$group" -n "${prefix}-aks" --file "$KUBECONFIG" --overwrite-existing
  kubelogin convert-kubeconfig -l azurecli
  if ! kubectl auth can-i create namespaces --quiet; then
    temporary=$(az role assignment create --name "$(cat /proc/sys/kernel/random/uuid)" --assignee-object-id "$user" --assignee-principal-type User --role "$role" --scope "$aks" --query id -o tsv)
    echo "Waiting for temporary operator access"
    for i in {1..40}; do
      if kubectl auth can-i create namespaces --quiet 2>/dev/null; then break; fi
      sleep 6
    done
  fi
  kubectl get namespace desk || kubectl create namespace desk
  kubectl get nodes
  helm repo add traefik https://traefik.github.io/charts
  helm upgrade --install edge traefik/traefik -n edge --create-namespace --set ingressClass.name=traefik --set providers.kubernetesCRD.enabled=false --wait
  kubectl get svc -n edge
fi
