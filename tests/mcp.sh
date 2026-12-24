#!/usr/bin/env bash
# Run only on the disposable kind cluster created by tests/cluster.sh.
set -euo pipefail
[[ $(kubectl config current-context) == kind-kind ]]
docker build -t desk-mcp:ci mcp
kind load docker-image desk-mcp:ci
kubectl apply -f mcp/access.yaml
actor=system:serviceaccount:desk-mcp:pod-reader
for resource in pods services events deployments; do
  kubectl auth can-i list "$resource" -n desk-mcp --as="$actor"
done
for check in 'list pods -n kube-system' 'list secrets -n desk-mcp' 'delete pods -n desk-mcp' 'get pods --subresource=log -n desk-mcp'; do
  if kubectl auth can-i $check --as="$actor"; then exit 1; fi
done
export PREFIX=sample HOSTNAME_MCP=sample-mcp.eastus.cloudapp.azure.com IMAGE=desk-mcp:ci
MCP_TOKEN_SHA256=$(openssl rand -hex 32 | sha256sum | cut -d" " -f1)
export MCP_TOKEN_SHA256
# Disable the external service and certificate issuance in CI.
envsubst < mcp/deployment.yaml | sed 's/type: LoadBalancer/type: ClusterIP/;s|sample-mcp.eastus.cloudapp.azure.com|http://:8081|' | kubectl apply -f -
trap 'kubectl -n desk-mcp logs deployment/bridge --all-containers --tail=15 || true' ERR
kubectl -n desk-mcp rollout status deployment/bridge --timeout=80s
# Use the production reader inside the pod with its actual projected token and CA.
actual=$(kubectl -n desk-mcp exec -i deployment/bridge -c reader -- node --input-type=module < tests/mcp-kind.mjs)
expected=$(kubectl get pods -n desk-mcp -o json | jq '[.items[] | select(.status.phase=="Running" and .metadata.deletionTimestamp==null)] | length')
[[ "$actual" == "$expected" && "$actual" -gt 0 ]]
echo "MCP reader matches kubectl: $actual running"
