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
  az role assignment create --assignee-object-id "${1:?}" --assignee-principal-type ServicePrincipal --scope "${2:?}" --role "$3" -o none
  echo "Granted $3"
}
grant "$kubelet" "$acr" AcrPull
grant "$(identity push)" "$acr" AcrPush
grant "$(identity deploy)" "$aks" "Azure Kubernetes Service Cluster User Role"
grant "$(identity deploy)" "$aks/namespaces/desk" "Azure Kubernetes Service RBAC Writer"
az aks command invoke -g "$group" -n "${prefix}-aks" --command 'set -e
kubectl get namespace desk || kubectl create namespace desk
kubectl get nodes' --query logs -o tsv
if [[ ${3:-} == ingress ]]; then
  az aks command invoke -g "$group" -n "${prefix}-aks" --command 'set -e
helm repo add traefik https://traefik.github.io/charts
helm upgrade --install edge traefik/traefik -n edge --create-namespace --set ingressClass.name=traefik --set providers.kubernetesCRD.enabled=false --wait
kubectl get svc -n edge' --query logs -o tsv
fi
