#!/usr/bin/env bash
set -euo pipefail
# Check chart structure.
helm lint helm/desk
# Render templates without contacting a cluster.
helm template desk helm/desk >/dev/null
# Require canonical formatting across the Terraform tree.
terraform fmt -check -recursive infra
# Validate the foundation and dev roots independently.
for dir in infra/bootstrap infra/dev; do
  # Download dependencies without reading Azure state.
  terraform -chdir="$dir" init -backend=false -input=false
  # Check types and references.
  terraform -chdir="$dir" validate
done
