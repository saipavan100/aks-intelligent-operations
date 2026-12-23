#!/usr/bin/env bash
# Check the agent's access and both failure scenarios on a disposable cluster. No model is called.
set -euo pipefail
# Ask the API server what the agent identity may do.
can() { kubectl auth can-i "$@" --as=system:serviceaccount:desk:diagnosis-agent; }
# Fail the run if a forbidden action is allowed.
cannot() { if can "$@"; then echo "Agent must not: $*"; exit 1; fi; }
# Require the reads the tools depend on.
can list pods -n desk
can list events -n desk
can get pods --subresource=log -n desk
# Require that writes, secrets and other namespaces stay out of reach.
cannot delete pods -n desk
cannot patch deployments -n desk
cannot create pods --subresource=exec -n desk
cannot get secrets -n desk
cannot list pods -n edge
# Read the cluster exactly as the agent does and wait for the expected clue.
expect() {
  local seen
  for _ in {1..30}; do
    seen=$(python3 agent/evidence.py --namespace desk)
    if grep -q "$1" <<<"$seen"; then echo "Found: $1"; return; fi
    sleep 4
  done
  echo "Missing: $1"
  echo "$seen"
  return 1
}
python3 agent/scenario.py image-pull --namespace desk
expect 'ImagePullBackOff'
expect 'example.invalid/backend:missing'
python3 agent/scenario.py reset --namespace desk
python3 agent/scenario.py crash --namespace desk
expect 'CrashLoopBackOff'
expect 'unable to open database file'
python3 agent/scenario.py reset --namespace desk
echo "Agent access and failure scenarios passed"
