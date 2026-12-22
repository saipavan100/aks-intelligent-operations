# GitHub Actions lab

The operator runs scripts/trust.sh once in Azure Cloud Shell against a dedicated empty lab resource group. The existing group is a data source and remains after destroy. Verify the immutable GitHub subject and protected main-only environments before granting access. The apply, destroy and deploy environments require review. Contributor on the group can manage its identities, so keep unrelated workloads out of this lab.

Configure the GitHub Actions repository variable DESK_CONFIG using a JSON object with group, region, prefix, state, vm, subscription, tenant and the five client IDs keyed plan, apply, destroy, push and deploy. Never include passwords, tokens or keys. Remove this variable to disable dispatch. Do not publish the configuration.

Run Bootstrap state once. It uses the Azure management API and creates a private tfstate container with versioning. The separate infra/bootstrap Terraform root is an alternative for a dedicated state group. Do not use both. An authorized operator grants Storage Blob Data Contributor at container scope to plan, apply and destroy. Run Terraform plan and check quota and cost before approving apply. Dev requests one four-core node to fit the trial quota. This lab has no redundancy or surge capacity. Verify SKU and cluster acceptance before proceeding. The reusable module defaults to two nodes.

After apply grant AcrPull to the kubelet, AcrPush to desk-push, and AKS Cluster User plus namespace-scoped AKS RBAC Writer to desk-deploy for the precreated desk namespace. Run application-cd and inspect Helm history. To recover dispatch rollback with a healthy revision. Destroy requires DESTROY desk-dev and manual approval. Review residual storage, identities, role assignments and costs.

## Platform ownership

After AKS provisioning, configure desk-platform with main-only protection and required review. Federate the separate desk-platform identity with scripts/trust.sh and set PLATFORM_CLIENT_ID only in that environment. Grant cluster user login and authorized platform permissions for the run. Do not grant cluster-wide administration to desk-deploy. Run Kubernetes platform before CD. The optional ingress input creates a billable LoadBalancer. Disabling the input skips changes to Traefik. It does not uninstall it.

An authorized operator can instead run bash scripts/access.sh GROUP PREFIX ingress from a pinned checkout with a temporary role. Both paths invoke scripts/platform.sh. The namespace manifests are applied before dependent objects. Re-running is supported. Helm owns the application Ingress, never the namespace. The reader Role has no binding until the future agent is reviewed. Network policies require a policy-capable CNI. Test data only, HTTP demo without TLS.
