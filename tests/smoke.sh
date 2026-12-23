#!/usr/bin/env bash
set -euo pipefail
# Use Compose locally or the supplied port-forward address.
url=${1:-http://127.0.0.1:8080}
# Wait until the API reports database connectivity.
curl -fsS --retry 25 --retry-all-errors --retry-delay 2 "$url/health/ready" >/dev/null
# Check the frontend document.
curl -fsS "$url/" | grep -q "Incident desk"
api="$url/api/incidents"
# Reject a blank title with HTTP 400.
test "$(curl -sS -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d '{"title":" ","severity":"P1"}' "$api")" = 400
# Create a sample and remember its ID.
id=$(curl -fsS -H 'Content-Type: application/json' -d '{"title":"Pipeline smoke test","severity":"P2"}' "$api" | jq -er '.id')
# Find that exact open record in the collection.
curl -fsS "$api" | jq -e --argjson id "$id" 'any(.[]; .id==$id and .resolved==false)'
# Resolve it and verify the response.
curl -fsS -X PUT "$api/$id/resolve" | jq -e '.resolved==true'
echo "Incident lifecycle passed"
