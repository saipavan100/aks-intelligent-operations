#!/usr/bin/env bash
set -euo pipefail
# Pass the resource naming prefix into Terraform and suppress interactive hints.
export TF_VAR_prefix="${PREFIX:?}" TF_IN_AUTOMATION=1
# Select the workload root, separate from state storage. The agent workflow sets TF_ROOT.
cd "${TF_ROOT:-infra/dev}"
# Combine this account name with the container and key in main.tf.
terraform init -input=false -backend-config="storage_account_name=${STATE_ACCOUNT:?}"
# Reject invalid configuration before contacting resources for a plan.
terraform validate
# Keep the unredacted plan inside temporary runner storage.
plan="$RUNNER_TEMP/dev.tfplan"
# Remove the file on both success and failure.
trap 'rm -f "$plan"' EXIT
# Normal plans require no extra switches.
flags=()
# The first argument selects teardown planning.
if [[ $1 == destroy ]]; then flags+=(-destroy); fi
# Save a plan privately while allowing two minutes to acquire the state lock.
terraform plan -input=false -lock-timeout=2m "${flags[@]}" -out="$plan" >/dev/null
# Publish only resource addresses and actions in the run summary.
terraform show -json "$plan" | jq -r '.resource_changes[]? | [.address, (.change.actions|join(","))] | @tsv' | tee -a "$GITHUB_STEP_SUMMARY"
# Hash sorted JSON of managed changes so a second job can detect drift.
hash=$(terraform show -json "$plan" | jq -Sc '[.resource_changes[]? | select(.mode=="managed") | {address,change}]' | sha256sum | cut -d' ' -f1)
# Give GitHub the hash rather than a potentially sensitive plan.
echo "fingerprint=$hash" >> "$GITHUB_OUTPUT"
# Preview finishes without modifying resources.
if [[ $2 == execute ]]; then
  # Stop if the second plan differs from the reviewed changes.
  [[ $hash == "${EXPECTED:?}" ]] || { echo "Plan changed. Review a new run."; exit 1; }
  # Apply the local binary plan whose hash just matched.
  terraform apply -input=false -lock-timeout=2m "$plan"
fi
