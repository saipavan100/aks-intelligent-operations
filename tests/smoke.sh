#!/usr/bin/env bash
set -euo pipefail
url=${1:-http://127.0.0.1:8080}
curl -fsS --retry 25 --retry-all-errors --retry-delay 2 "$url/health/ready" >/dev/null
curl -fsS "$url/" | grep -q "Incident desk"
api="$url/api/incidents"
test "$(curl -sS -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d '{"title":" ","severity":"P1"}' "$api")" = 400
id=$(curl -fsS -H 'Content-Type: application/json' -d '{"title":"Pipeline smoke test","severity":"P2"}' "$api" | jq -er '.id')
curl -fsS "$api" | jq -e --argjson id "$id" 'any(.[]; .id==$id and .resolved==false)'
curl -fsS -X PUT "$api/$id/resolve" | jq -e '.resolved==true'
echo "Incident lifecycle passed"
