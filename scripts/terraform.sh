#!/usr/bin/env bash
set -euo pipefail
export TF_VAR_prefix="${PREFIX:?}" TF_IN_AUTOMATION=1
cd infra/dev
terraform init -input=false -backend-config="storage_account_name=${STATE_ACCOUNT:?}"
terraform validate
plan="$RUNNER_TEMP/dev.tfplan"
trap 'rm -f "$plan"' EXIT
flags=()
if [[ $1 == destroy ]]; then flags+=(-destroy); fi
terraform plan -input=false -lock-timeout=2m "${flags[@]}" -out="$plan" >/dev/null
terraform show -json "$plan" | jq -r '.resource_changes[]? | [.address, (.change.actions|join(","))] | @tsv' | tee -a "$GITHUB_STEP_SUMMARY"
hash=$(terraform show -json "$plan" | jq -Sc '[.resource_changes[]? | select(.mode=="managed") | {address,change}]' | sha256sum | cut -d' ' -f1)
echo "fingerprint=$hash" >> "$GITHUB_OUTPUT"
if [[ $2 == execute ]]; then
  [[ $hash == "${EXPECTED:?}" ]] || { echo "Plan changed. Review a new run."; exit 1; }
  terraform apply -input=false -lock-timeout=2m "$plan"
fi
