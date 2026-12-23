# AKS Intelligent Operations

A development lab for investigating Kubernetes failures. Start with an incident desk, deploy it through GitHub Actions and compare manual diagnoses with a read-only Foundry agent in a later phase.

## Start with the infrastructure

Read [the lab runbook](docs/runbook.md) and open [Verify lab](https://github.com/saipavan100/aks-intelligent-operations/actions/workflows/application-ci.yml). Download the AKS-Lab artifact from a successful run for the illustrated PDF and HTML guide. The [guide source](docs/story.html) lives alongside the code.

Follow [identity trust](scripts/trust.sh), [restricted delegation](scripts/identity-bootstrap.sh), [Create lab](.github/workflows/create.yml), [state](scripts/foundation.sh), [workload planning](scripts/terraform.sh), [role grants](infra/dev/access.tf) and [cluster setup](scripts/platform.sh) in order. The older scripts/access.sh is outside this path.

## Run the desk

With Docker Compose running, use `docker compose up --build -d` and open http://127.0.0.1:8080. Run `bash tests/smoke.sh` with curl and jq, then `docker compose down`. The smoke test creates and resolves a sample incident.

React and TypeScript call the .NET 10 API through nginx. The latest 100 incidents are searchable. SQLite lives inside the backend container and resets on replacement. Use synthetic data only. There is no sign-in. Keep the app internal and use port forwarding for demos.

## Deployment

The bootstrap root provisions separate Azure Blob state storage. The dev root defines ACR, Key Vault and an Entra-enabled AKS cluster. The Helm chart uses only internal services. Run `bash tests/validate.sh` with Helm and Terraform installed. Offline validation requires cached providers.

GitHub checks require no Azure credentials. Azure releases require federated Azure identities and protected GitHub environments. See [the operator guide](docs/runbook.md) before provisioning.

## Research question

Can a tool-calling model distinguish a failed image pull from an application crash using only namespace-scoped evidence? Establish a working release and a tested rollback before introducing failures or enabling AI tools.

## Diagnosis agent

The agent runs in Microsoft Foundry on one low-cost pay-per-token model. It asks for evidence through three read-only tools: pod status, pod events and pod logs. [diagnose.py](agent/diagnose.py) runs those tools with kubectl as the diagnosis-agent service account and checks that every quote the agent cites really appears in the cluster output.

1. Once, as the owner of RG-Lab, run [agent-access.sh](scripts/agent-access.sh) in Azure Cloud Shell. It enables Foundry and lets desk-deploy use agents.
2. Run the Agent infrastructure workflow. It applies [infra/agent](infra/agent/main.tf), which has its own state, so destroying the cluster leaves the agent in place.
3. With the lab running, run Diagnose desk. Choose image-pull or crash to break the backend first. The workflow repairs it afterwards, and fails if the diagnosis is wrong or its evidence is not in the cluster output.

Pod status, events and up to 60 log lines per request are sent to the model. Keep to synthetic data.
