#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=kubernetes/platform
apply=(kubectl apply --server-side --field-manager=desk-platform)
"${apply[@]}" -f "$root/namespaces"
"${apply[@]}" -k "$root"
if [[ ${1:-} == ingress ]]; then
  helm repo add traefik https://traefik.github.io/charts --force-update
  helm upgrade --install edge traefik/traefik -n edge --version 43.3.1 \
    -f "$root/traefik-values.yaml" --set service.spec.type="${EDGE_SERVICE_TYPE:-LoadBalancer}" --atomic --timeout 5m
  kubectl get services -n edge
fi
