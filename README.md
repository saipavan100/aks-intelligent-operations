# Foundry Kubernetes MCP lab

This lab lets a Microsoft Foundry agent inspect pods in a Kubernetes namespace. The agent asks a remote MCP server for current information. The server runs in AKS and uses a Kubernetes service account with read-only RBAC. No sample application is required. The server can inspect its own pod.

## How the parts fit together

GitHub Actions creates Azure resources with Terraform. Foundry runs a model and the agent. A project connection calls the MCP server over HTTPS. The server asks the Kubernetes API for pod status. RBAC permits listing pods only in the `desk-mcp` namespace.

## Learning sequence

1. Read [the deployment guide](docs/live-mcp.md). The existing resource group, state account, and GitHub identities are the foundation.
2. Run **Verify lab**. This checks the code without creating Azure resources.
3. Run **Create lab** to plan and apply AKS, Azure Container Registry, and Key Vault. The environment prompts you to review changes.
4. Run **Agent infrastructure** with apply to create the Foundry resource, project and model.
5. Run **Foundry live MCP**. It builds and deploys the server, creates the agent connection, and performs a live check. Then open the Foundry project and ask the agent about pods.
6. After testing, run **Agent infrastructure** with destroy, then **Terraform destroy** with the required phrase. Verify both results and check for remaining Azure resources. The identity foundation and state account remain.

Costs start when billable resources are created. Follow [the guide](docs/live-mcp.md) for authentication, limitations and cleanup. Screenshots can be recorded with **Capture public workflow evidence**.

## Repository map

- `infra/bootstrap`, `infra/dev`, `infra/agent` contain Terraform roots and separate state.
- `mcp` contains the Node MCP server, image, Kubernetes RBAC, and deployment.
- `.github/workflows` contains creation, validation, agent, evidence and destroy workflows.
- `tests` checks authentication, MCP calls and a disposable Kubernetes cluster.

This is a learning lab with one worker and a public HTTPS endpoint. It requires additional production hardening, private networking, monitoring and an appropriate certificate lifecycle before real use.
