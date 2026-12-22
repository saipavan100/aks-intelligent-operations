# AKS Intelligent Operations

A development lab for investigating Kubernetes failures. Start with an incident desk, deploy it through Azure Pipelines and compare manual diagnoses with a read-only Foundry agent in a later phase.

## Run the desk

With Docker Compose running, use `docker compose up --build -d` and open http://127.0.0.1:8080. Run `bash tests/smoke.sh` with curl and jq, then `docker compose down`. The smoke test creates and resolves a sample incident.

React and TypeScript call the .NET 10 API through nginx. The latest 100 incidents are searchable. SQLite lives inside the backend container and resets on replacement. Use synthetic data only. There is no sign-in. Keep the app internal and use port forwarding for demos.

## Deployment

The bootstrap root provisions separate Azure Blob state storage. The dev root defines ACR, Key Vault and an Entra-enabled AKS cluster. The Helm chart uses only internal services. Run `bash tests/validate.sh` with Helm and Terraform installed. Offline validation requires cached providers.

GitHub checks require no Azure credentials. Azure releases require separate federated service connections and a protected environment. See [the operator guide](docs/runbook.md) before provisioning.

## Research question

Can a tool-calling model distinguish a failed image pull from an application crash using only namespace-scoped evidence? Establish a working release and a tested rollback before introducing failures or enabling AI tools.
