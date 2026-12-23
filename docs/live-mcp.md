# Ask Microsoft Foundry about live pods

The existing Diagnose desk experiment runs Python function tools on a GitHub runner. It uses Kubernetes impersonation, which the ordinary release writer may lack. It also exercises intentional failures. Leave it stopped for this test. The new desk-live agent uses a remote Streamable HTTP MCP tool. No runner, Python callback, kubectl subprocess or workstation is needed to answer questions once deployed.

```mermaid
flowchart TD
  A[Foundry Playground] --> B[desk-live prompt agent]
  B --> C[desk-pods project connection]
  C -->|Project managed identity| D[HTTPS load balancer]
  D --> E[Caddy in desk-mcp]
  E -->|Loopback| F[Node MCP server]
  F -->|Projected service account token| G[Kubernetes API]
  G -->|List only| H[Pods in desk]
```

## Scope

Ask "How many pods are running in desk now? Include the observation time." Then ask "Which pod has the most restarts? Check that pod by name." The first tool, desk_pods, counts non-terminating Running pods and reports readiness separately. The second, desk_pod_status, finds one exact name. Ask about kube-system or secrets and expect a scope limitation. No logs, shell commands, changes or arbitrary queries are exposed. The service account can list full pod objects in desk. Only selected status fields leave the server.

## Before spending credits

1. Review the branch and merge to main after CI. Use the existing protected GitHub environments and state container grants. Verify Microsoft.CognitiveServices registration, Foundry data-plane permission for desk-deploy and operator access to the project. scripts/agent-access.sh currently grants access across RG-Lab. Prefer project scope when the project exists.
2. Use a single-tenant Entra API application dedicated to this bridge. Set its Application ID URI to api:// followed by its application client ID. Set api.requestedAccessTokenVersion to 2. No secret or redirect is needed. Set the repository variable MCP_API_CLIENT_ID to the GUID only. Do not reuse a management or Graph audience. The server verifies signature, tenant, issuer, expiry, audience and project object ID. The connection is shared within the project, so restrict project membership.
3. Confirm Foundry model quota, version and remote MCP support for the existing gpt-oss-120b deployment in eastus2 before applying. Confirm public DNS label availability in the AKS region. This design adds a public IP and load balancer service. The TLS sidecar issues public certificates and uses temporary storage. Frequent recreations may hit issuance limits. Use persistent certificate management for a long-running installation.
4. Run Agent infrastructure with apply for the separate agent.tfstate root and project connection. Run Create lab for AKS and registry. The application public demo can stay off. Run Foundry live MCP from main. The workflow reads the current project principal, publishes an image digest, applies access.yaml and deployment.yaml, checks anonymous HTTPS returns 401, then publishes and probes desk-live. A stale count, missing MCP call or mismatched response fails verification. Rerun during a stable rollout if pod counts changed.
5. In Microsoft Foundry open diagnosis, Agents, desk-live, Playground. Inspect the tool invocation and compare its timestamp and count with an authorized terminal using the same cluster.

```bash
kubectl -n desk get pods -o json | jq '[.items[] | select(.status.phase=="Running" and .metadata.deletionTimestamp==null)] | length'
```

## Cleanup

Run Agent infrastructure with destroy before removing AKS so the agent does not keep a stale remote URL. Then run Terraform destroy with DESTROY desk-dev. Check the managed node resource group for remaining public IPs. The state account, identity foundation and dedicated API registration are separate. Keep MCP_API_CLIENT_ID configured until teardown completes.

## Sanity checks

Run npm ci --ignore-scripts and npm test inside mcp with Node 24. The SDK tests use locally signed tokens and synthetic pod data. Verify lab uses kind, tests negative RBAC, checks Caddy routing without TLS, and compares the MCP SDK result against real pods in that disposable cluster. The test-only loopback listener is injected by kubectl exec in kind. Production always verifies Entra tokens. Only a live Foundry call can validate managed identity exchange, DNS, TLS and model compatibility.
