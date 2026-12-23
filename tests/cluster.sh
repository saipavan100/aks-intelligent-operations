#!/usr/bin/env bash
set -euo pipefail
# Run Kubernetes locally using Docker containers as nodes.
kind create cluster --wait 120s
# Clean up background tunnels and the disposable cluster.
trap 'kubectl get pods -A; kubectl get events -A --sort-by=.metadata.creationTimestamp | tail -15; kind delete cluster' EXIT
for app in frontend backend; do
  docker build -t "desk-$app:ci" "$app"
  # Supply the image directly instead of depending on Azure Registry.
  kind load docker-image "desk-$app:ci"
done
bash scripts/platform.sh
# Exercise a repeated platform apply without requesting an Azure load balancer.
EDGE_SERVICE_TYPE=ClusterIP bash scripts/platform.sh ingress
kubectl get ns desk edge monitoring
kubectl -n desk get quota,limitrange,networkpolicy,role
# Select the images loaded into the local cluster.
opts=(--set frontend=desk-frontend:ci --set backend=desk-backend:ci -n desk --wait --timeout 180s)
# Start with an internal release.
helm install desk helm/desk "${opts[@]}"
# Create a second revision with a public route.
helm upgrade desk helm/desk "${opts[@]}" --set publicDemo=true
# Use separate tunnels for trusted and public tests.
kubectl -n desk port-forward svc/frontend 18080:8080 &
kubectl -n edge port-forward svc/edge-traefik 18081:80 &
bash tests/smoke.sh http://127.0.0.1:18080
url=http://127.0.0.1:18081
curl -fsS --retry 15 --retry-delay 2 --retry-all-errors "$url/" | grep -q "Incident desk"
curl -fsS "$url/api/incidents" | jq -e 'length>0'
# Probe prohibited public write methods.
for method in POST PUT DELETE; do
  test "$(curl -so /dev/null -w '%{http_code}' -X "$method" "$url/api/incidents")" = 403
done
# Check the diagnosis agent's access and the failures it will be tested on.
bash tests/mcp.sh
bash tests/agent.sh
# Return to the internal revision.
helm rollback desk 1 -n desk --wait
# Verify the public route is gone.
test -z "$(kubectl get ingress -n desk -o name)"
helm uninstall desk -n desk --wait
# Confirm the platform survives removal of the release.
kubectl get namespace desk
echo "Install, upgrade, read-only ingress, rollback and uninstall passed"
