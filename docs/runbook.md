# GitHub Actions operations

Run application-ci on every push and pull request without Azure credentials. The other five workflows are manual and share a concurrency group. Check for pending operations before dispatching another run. GitHub can replace a pending run.

## Before granting access

1. Verify trial expiry, remaining credit, VM family and regional quotas, pricing, budget alerts and cleanup time. Allow eight vCPUs plus upgrade headroom. Leave AZURE_ENABLED unset until ready.
2. Protect main and require review of workflow and infrastructure changes. Create environments desk-plan, desk-apply, desk-destroy, desk-push and desk-deploy. Restrict each to main. Require reviewers on apply, destroy and deploy. Use a second reviewer and prevent self-review when available.
3. Bootstrap under an authorized operator in Azure Cloud Shell. Register Microsoft.Storage, Microsoft.Compute, Microsoft.Network, Microsoft.ManagedIdentity, Microsoft.ContainerService, Microsoft.ContainerRegistry and Microsoft.KeyVault. Create rg-desk-dev and run Terraform in infra/bootstrap with location and storage_name. Set ARM_SUBSCRIPTION_ID and grant bootstrap storage data access. Secure bootstrap state separately. Never upload raw plans, state or screenshots.
4. Give each environment its own user-assigned identity outside the dev group. Federate with https://token.actions.githubusercontent.com and audience api://AzureADTokenExchange. Use GitHub's exact environment subject for this repository. Check whether immutable subject identifiers are enabled before configuring trust. Store each client ID in its environment as AZURE_CLIENT_ID.
5. Set repository variables AZURE_TENANT_ID, AZURE_SUBSCRIPTION_ID, PREFIX, STATE_ACCOUNT, REGION and VM_SIZE. Use a unique lowercase alphanumeric prefix starting with a letter. No client secrets. Grant desk-plan Reader on rg-desk-dev and apply/destroy Contributor there. All three require Storage Blob Data Contributor on the dedicated tfstate container for leasing. Keep identity and role management separate.
6. Set AZURE_ENABLED to true after these checks. Dispatch terraform-plan, then terraform-apply. Inspect the preview summary before approving. Execution replans and compares the managed resource fingerprint without publishing a plan file.
7. Give the AKS kubelet AcrPull and desk-push AcrPush on the registry. Create namespace desk as an operator. Grant desk-deploy AKS Cluster User on AKS and AKS RBAC Writer only at the desk namespace scope. Keep this namespace free of privileged accounts and sensitive data.
8. Run application-cd. It tests containers before pushing and deploys immutable image digests. Helm handles readiness failures. For a failed smoke test inspect helm history desk -n desk and dispatch rollback with a healthy revision. Use synthetic incidents only.
9. Dispatch terraform-destroy with DESTROY desk-dev and review the preview. Check disks, node groups, IPs, costs and access grants afterward. The bootstrap storage, identities and dev resource group remain. Disable AZURE_ENABLED when finished.

Capture the run summaries, approved plan, rollout, recovery and billing evidence privately. Redact identifiers before publishing.
