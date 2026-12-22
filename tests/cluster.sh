#!/usr/bin/env bash
set -euo pipefail
kind create cluster --wait 120s
trap 'kubectl get pods -A; kubectl get events -A --sort-by=.metadata.creationTimestamp | tail -15; kind delete cluster' EXIT
for app in frontend backend; do
  docker build -t "desk-$app:ci" "$app"
  kind load docker-image "desk-$app:ci"
done
helm repo add traefik https://traefik.github.io/charts
helm upgrade --install edge traefik/traefik -n edge --create-namespace --set service.spec.type=ClusterIP --set deployment.replicas=1 --set ingressClass.name=traefik --set providers.kubernetesCRD.enabled=false --wait
opts=(--set frontend=desk-frontend:ci --set backend=desk-backend:ci -n desk --wait --timeout 180s)
helm install desk helm/desk --create-namespace "${opts[@]}"
helm upgrade desk helm/desk "${opts[@]}" --set publicDemo=true
kubectl -n desk port-forward svc/frontend 18080:8080 &
kubectl -n edge port-forward svc/edge-traefik 18081:80 &
bash tests/smoke.sh http://127.0.0.1:18080
url=http://127.0.0.1:18081
curl -fsS --retry 15 --retry-delay 2 --retry-all-errors "$url/" | grep -q "Incident desk"
curl -fsS "$url/api/incidents" | jq -e 'length>0'
for method in POST PUT DELETE; do
  test "$(curl -so /dev/null -w '%{http_code}' -X "$method" "$url/api/incidents")" = 403
done
helm rollback desk 1 -n desk --wait
test -z "$(kubectl get ingress -n desk -o name)"
helm uninstall desk -n desk --wait
echo "Install, upgrade, read-only ingress, rollback and uninstall passed"
