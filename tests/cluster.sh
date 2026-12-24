#!/usr/bin/env bash
set -euo pipefail
kind create cluster --wait 120s
trap 'kubectl get pods -A; kind delete cluster' EXIT
bash tests/mcp.sh
