#!/usr/bin/env bash
# End-to-end API tests. Runs against the full stack (Nginx -> Express -> PostgreSQL)
# started with `docker compose up -d --build`.
#
#   BASE_URL=http://localhost:8088/api bash tests/api-smoke.sh
#
# Requires: curl, jq
set -uo pipefail

BASE_URL="${BASE_URL:-http://localhost:8088/api}"
PASSED=0
FAILED=0

# request METHOD PATH [JSON_BODY] -> sets $STATUS and $BODY
request() {
  local method="$1" path="$2" data="${3:-}" out
  out="$(mktemp)"
  if [[ -n "$data" ]]; then
    STATUS="$(curl -s -o "$out" -w '%{http_code}' -X "$method" -H 'Content-Type: application/json' -d "$data" "$BASE_URL$path")"
  else
    STATUS="$(curl -s -o "$out" -w '%{http_code}' -X "$method" "$BASE_URL$path")"
  fi
  BODY="$(cat "$out")"
  rm -f "$out"
}

check() {
  local description="$1" condition="$2"
  if eval "$condition"; then
    PASSED=$((PASSED + 1)); echo "PASS  $description"
  else
    FAILED=$((FAILED + 1)); echo "FAIL  $description"
    echo "      status=$STATUS body=$(echo "$BODY" | head -c 300)"
  fi
}

wait_for_api() {
  for _ in $(seq 1 60); do
    curl -sf "$BASE_URL/health" >/dev/null 2>&1 && return 0
    sleep 2
  done
  echo "API not reachable at $BASE_URL" >&2
  exit 1
}

wait_for_api

# --- Health -------------------------------------------------------------------
request GET /health
check "GET /health returns 200 and ok=true" '[[ $STATUS == 200 ]] && [[ $(echo "$BODY" | jq -r .ok) == true ]]'

# --- Seed data ----------------------------------------------------------------
request GET /modulos
check "GET /modulos returns the seeded module tree" '[[ $STATUS == 200 ]] && [[ $(echo "$BODY" | jq length) -ge 2 ]]'

# --- Nodes --------------------------------------------------------------------
request POST /nodos '{"nombre":"   "}'
check "POST /nodos rejects an empty name (400)" '[[ $STATUS == 400 ]]'

request POST /nodos '{"nombre":"Orphan","parent_id":999999}'
check "POST /nodos rejects a parent that does not exist (400)" '[[ $STATUS == 400 ]]'

request POST /nodos '{"nombre":"  Smoke test module  "}'
check "POST /nodos creates a root module (201) and trims the name" '[[ $STATUS == 201 ]] && [[ $(echo "$BODY" | jq -r .nombre) == "Smoke test module" ]]'
ROOT_ID="$(echo "$BODY" | jq -r .id)"

request POST /nodos "{\"nombre\":\"Smoke sub-level\",\"parent_id\":$ROOT_ID}"
check "POST /nodos creates a child node (201)" '[[ $STATUS == 201 ]] && [[ $(echo "$BODY" | jq -r .parent_id) == "$ROOT_ID" ]]'
CHILD_ID="$(echo "$BODY" | jq -r .id)"

# --- User stories -------------------------------------------------------------
request POST /hu "{\"nodo_id\":$CHILD_ID,\"codigo\":\"HU-900\"}"
check "POST /hu requires a name (400)" '[[ $STATUS == 400 ]]'

request POST /hu "{\"nodo_id\":$CHILD_ID,\"codigo\":\"HU-900\",\"nombre\":\"Smoke story\",\"estado\":\"NOT_A_STATE\"}"
check "POST /hu creates a story and defaults an unknown status to PENDIENTE" '[[ $STATUS == 201 ]] && [[ $(echo "$BODY" | jq -r .estado) == PENDIENTE ]]'
HU_ID="$(echo "$BODY" | jq -r .id)"

request PATCH "/hu/$HU_ID/estado" '{"estado":"NOT_A_STATE"}'
check "PATCH /hu/:id/estado rejects an invalid status (400)" '[[ $STATUS == 400 ]]'

request PATCH "/hu/$HU_ID/estado" '{"estado":"TERMINADO"}'
check "PATCH /hu/:id/estado updates the status" '[[ $STATUS == 200 ]] && [[ $(echo "$BODY" | jq -r .estado) == TERMINADO ]]'

request PATCH /hu/999999/estado '{"estado":"TERMINADO"}'
check "PATCH /hu/:id/estado returns 404 for an unknown story" '[[ $STATUS == 404 ]]'

# --- Statistics ---------------------------------------------------------------
request GET /estadisticas
check "GET /estadisticas counts the story under its root module" \
  '[[ $STATUS == 200 ]] && [[ $(echo "$BODY" | jq --argjson id "$ROOT_ID" ".porModulo[] | select(.modulo_id == \$id) | .terminado") == 1 ]]'

# --- Cascade delete -----------------------------------------------------------
request DELETE "/nodos/$ROOT_ID"
check "DELETE /nodos/:id removes the module (204)" '[[ $STATUS == 204 ]]'

request PATCH "/hu/$HU_ID/estado" '{"estado":"PENDIENTE"}'
check "Deleting a module also deletes its sub-levels and stories (cascade)" '[[ $STATUS == 404 ]]'

echo
echo "Passed: $PASSED  Failed: $FAILED"
[[ $FAILED -eq 0 ]]
