#!/usr/bin/env bash
set -euo pipefail
# Require canonical formatting across the Terraform tree.
terraform fmt -check -recursive infra
# Validate each root independently.
for dir in infra/bootstrap infra/dev infra/agent; do
  # Download dependencies without reading Azure state.
  terraform -chdir="$dir" init -backend=false -input=false
  # Check types and references.
  terraform -chdir="$dir" validate
done
