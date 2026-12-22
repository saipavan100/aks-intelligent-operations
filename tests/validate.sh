#!/usr/bin/env bash
set -euo pipefail
helm lint helm/desk
helm template desk helm/desk >/dev/null
terraform fmt -check -recursive infra
for dir in infra/bootstrap infra/dev; do
  terraform -chdir="$dir" init -backend=false -input=false
  terraform -chdir="$dir" validate
done
