#!/usr/bin/env bash
set -euo pipefail
# Resolve paths from the repository root.
cd "$(dirname "$0")/.."
# Use Git as the source for cluster policy.
root=kubernetes/platform
# Record desk-platform as the owner of the fields it manages.
apply=(kubectl apply --server-side --field-manager=desk-platform)
# Ensure the namespaces exist before any namespaced object.
"${apply[@]}" -f "$root/namespaces"
# Render the Kustomize bundle and reconcile it through the API.
"${apply[@]}" -k "$root"
# Only manage the controller when ingress is requested.
if [[ ${1:-} == ingress ]]; then
  # Register the upstream Helm chart source on this runner.
  helm repo add traefik https://traefik.github.io/charts --force-update
  # Pin the controller chart. The lab uses a LoadBalancer and local tests use ClusterIP.
  helm upgrade --install edge traefik/traefik -n edge --version 43.3.1 \
    -f "$root/traefik-values.yaml" --set service.spec.type="${EDGE_SERVICE_TYPE:-LoadBalancer}" --atomic --timeout 5m
  # Report the assigned service address.
  kubectl get services -n edge
fi
