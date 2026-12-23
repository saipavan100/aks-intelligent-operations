# AKS lab operations

Use a dedicated RG-Lab and the existing main-only GitHub environments. Review changes to workflows and Terraform before approving jobs. The application receives no Azure credentials.

## Identity setup

The lab has six GitHub identities including desk-platform. Preserve them and their OIDC trust. For a new lab, review scripts/trust.sh and its repository-specific subject. Protect desk-platform with a required reviewer and main-only deployments before using scripts/identity-bootstrap.sh. This one-time operator script creates the platform identity and delegates restricted role operations. AcrPull covers the new kubelet whose object ID is unknown before creation. The platform identity administers this cluster. Set PLATFORM_CLIENT_ID to the resulting client ID.

DESK_CONFIG contains group, region, prefix, state, vm, subscription, tenant, plan, apply, destroy, push and deploy. Use identifiers only. Grant the state users plan, apply and destroy Storage Blob Data Contributor on the private tfstate container during identity setup. Restore those grants if the state account was removed. Never discard an existing workload state blob.

## Create lab

Dispatch Create lab on main. The foundation job imports tagged storage and its private container into temporary bootstrap state or creates them with Terraform. It retains both across destroys. The workload root uses the remote state. Review the Terraform preview, platform and deployment gates. The platform script applies the versioned namespace and policy files before Helm installs Traefik. Image publishing and the application release follow. The public option is for sample data over HTTP only.

## Destroy

Dispatch Terraform destroy with DESTROY desk-dev. Inspect the plan and approve the protected job. Terraform removes the cluster, registry, vault and workload assignments. The vault is soft deleted. Check the Azure inventory including the managed node group for leftover disks and IPs. State storage and identity setup are separate. Never run scripts/access.sh for the new workflow because it duplicates Terraform role assignments.
