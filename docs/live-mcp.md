# Ask Foundry about live pods

Open the diagnosis project in Microsoft Foundry and select desk-live in the Agents playground. After deployment, each question goes from Foundry to AKS. GitHub Actions can finish and your laptop can turn off.

```mermaid
flowchart TD
  A[Foundry Playground] --> B[desk-live prompt agent]
  B --> C[desk-pods project connection]
  C -->|Bearer over HTTPS| D[Azure load balancer]
  D --> E[Caddy in desk-mcp]
  E -->|Loopback| F[Node MCP server]
  F -->|Projected Kubernetes token| G[Kubernetes API]
  G -->|List only| H[Pods in desk-mcp]
```

## Scope

Ask "How many pods are running in desk-mcp right now? Include the observation time." Then ask "Which pod has the most restarts? Check that pod by name." The desk_pods tool counts Running pods that are not terminating and reports readiness separately. The desk_pod_status tool finds one exact name. The desk_deployments, desk_services and desk_events tools return selected deployment status, service ports and event reasons. Event messages are omitted.

The count covers only desk-mcp, including the bridge itself. It excludes system pods and other namespaces. The service account can list pod objects in desk-mcp. Only selected status fields leave the server. The agent cannot read Secrets, execute commands or delete a pod.

## Deployment order

1. Review the changes and merge them to main after CI. Check registration of Microsoft.CognitiveServices, Foundry model quota in eastus2, remote MCP support, operator access, desk-deploy agent permissions and desk-apply project connection write access. Use protected GitHub environments and existing state grants.
2. Run Agent infrastructure with apply for the project and model in agent.tfstate. Provision AKS and ACR before running Foundry live MCP. Confirm the public DNS label is available. The bridge uses its own public IP and load balancer Service. Caddy obtains a certificate and stores it on temporary storage. Repeated recreations can exhaust issuance limits.
3. Run Foundry live MCP from main. The publish job uploads the bridge image. The connection job creates or rotates the desk-pods RemoteTool connection. The platform job deploys the pinned image, requires anonymous HTTPS to return 401 and records the running count. The last job publishes a new agent version and verifies a fresh tool call and the matching answer. Rerun the workflow if a rollout changed the count.
4. Check the two playground questions above. Compare the timestamp and result against a terminal authorized for the same cluster.

```bash
kubectl -n desk-mcp get pods -o json | jq '[.items[] | select(.status.phase=="Running" and .metadata.deletionTimestamp==null)] | length'
```

## Credential boundary

GitHub jobs still use federated Azure sign-in. Foundry uses a [CustomKeys connection](https://learn.microsoft.com/azure/foundry/agents/how-to/mcp-authentication) for the MCP call, so the bridge requires no extra Entra application registration. A protected runner generates a 256-bit bearer, masks it, submits it via a private temporary file, and removes the file on exit. Only the SHA-256 digest crosses to the bridge job. The credential stays out of Git, deployment YAML, Terraform state and workflow outputs. Terraform owns the project. The workflow owns the credential-bearing connection.

This shared bearer grants access to anyone who obtains it. Limit project membership and connection access. Rotation can interrupt access until both jobs complete. If a deployment stops mid-rotation, verify DNS ownership and rerun the entire workflow. Restrict the project to trusted lab users.

## Cleanup

Destroy the agent project with Agent infrastructure before releasing the AKS public DNS name. The destroy identity needs permission for Microsoft.CognitiveServices/locations/resourceGroups/deletedAccounts/delete at the subscription scope. Terraform purges the deleted account permanently. Verify the run and deleted-resource list. Verify the connection is gone to prevent requests to a stale hostname. Then run Terraform destroy with DESTROY desk-dev. Check the managed node group for remaining public IPs and disks. Identity and state storage are separate.

## Checks without Azure

In mcp, use Node 24 and run npm ci --ignore-scripts and npm test. Verify lab tests run against a disposable kind cluster. Only a live Foundry test confirms DNS, TLS, credential delivery and model compatibility.
