#!/usr/bin/env bash
# Run only on the disposable kind cluster created by tests/cluster.sh.
set -euo pipefail
[[ $(kubectl config current-context) == kind-kind ]]
docker build -t desk-mcp:ci mcp
kind load docker-image desk-mcp:ci
kubectl apply -f mcp/access.yaml
actor=system:serviceaccount:desk-mcp:pod-reader
kubectl auth can-i list pods -n desk --as="$actor"
for check in 'list pods -n edge' 'list secrets -n desk' 'delete pods -n desk' 'get pods --subresource=log -n desk'; do
  if kubectl auth can-i $check --as="$actor"; then exit 1; fi
done
export PREFIX=sample HOSTNAME_MCP=sample-mcp.eastus.cloudapp.azure.com IMAGE=desk-mcp:ci
export TENANT=11111111-1111-1111-1111-111111111111 AUDIENCE=22222222-2222-2222-2222-222222222222 PROJECT_OID=33333333-3333-3333-3333-333333333333
# Disable the external service and certificate issuance in CI.
envsubst < mcp/deployment.yaml | sed 's/type: LoadBalancer/type: ClusterIP/;s|sample-mcp.eastus.cloudapp.azure.com|http://:8081|' | kubectl apply -f -
trap 'kubectl -n desk-mcp logs deployment/bridge --all-containers --tail=15 || true' ERR
kubectl -n desk-mcp rollout status deployment/bridge --timeout=80s
# Use the production reader inside the pod with its actual projected token and CA.
actual=$(kubectl -n desk-mcp exec -i deployment/bridge -c reader -- node --input-type=module < tests/mcp-kind.mjs)
expected=$(kubectl get pods -n desk -o json | jq '[.items[] | select(.status.phase=="Running" and .metadata.deletionTimestamp==null)] | length')
[[ "$actual" == "$expected" && "$actual" -gt 0 ]]
echo "MCP reader matches kubectl: $actual running"
