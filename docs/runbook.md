# GitHub Actions lab

The operator runs scripts/trust.sh once in Azure Cloud Shell against a dedicated empty lab resource group. The existing group is a data source and remains after destroy. Verify the immutable GitHub subject and protected main-only environments before granting access. The apply, destroy and deploy environments require review. Contributor on the group can manage its identities, so keep unrelated workloads out of this lab.

Configure the GitHub Actions repository variable DESK_CONFIG using a JSON object with group, region, prefix, state, vm, subscription, tenant and the five client IDs keyed plan, apply, destroy, push and deploy. Never include passwords, tokens or keys. Remove this variable to disable dispatch. Do not publish the configuration.

Run Bootstrap state once. It uses the Azure management API and creates a private tfstate container with versioning. The separate infra/bootstrap Terraform root is an alternative for a dedicated state group. Do not use both. An authorized operator grants Storage Blob Data Contributor at container scope to plan, apply and destroy. Run Terraform plan and check quota and cost before approving apply. Dev requests one four-core node to fit the trial quota. This lab has no redundancy or surge capacity. Verify SKU and cluster acceptance before proceeding. The reusable module defaults to two nodes.

After apply grant AcrPull to the kubelet, AcrPush to desk-push, and AKS Cluster User plus namespace-scoped AKS RBAC Writer to desk-deploy for the precreated desk namespace. Run application-cd and inspect Helm history. To recover dispatch rollback with a healthy revision. Destroy requires DESTROY desk-dev and manual approval. Review residual storage, identities, role assignments and costs.
