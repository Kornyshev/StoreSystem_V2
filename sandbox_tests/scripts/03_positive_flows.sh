#!/usr/bin/env bash
# Positive flows: registration → login → products → orders → chat
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib.sh"

TS="${1:-$(date +%Y%m%d_%H%M%S)}"
OUT="$ROOT/sandbox_tests/runs/flows_${TS}"
mkdir -p "$OUT"

JSON='Content-Type: application/json'
RAND=$(date +%s)
EMAIL="qa_user_${RAND}@example.com"
NAME="qa user ${RAND}"
PASS="StrongPass1!"

log() { echo "$@" | tee -a "$OUT/flow.log"; }

############ Flow 1: Register + Login + verify-token ############
log "============ Flow 1: Register + Login ============"

log "[F1.1] POST /register/  email=$EMAIL"
HTTP=$(curl -sS -o "$OUT/register.body" -w "%{http_code}" -m 10 \
  -X POST "$AUTH/register/" -H "$JSON" \
  -d "{\"name\":\"$NAME\",\"email\":\"$EMAIL\",\"password\":\"$PASS\"}")
log "  -> HTTP $HTTP"
log "  body: $(head -c 300 "$OUT/register.body")"
echo "" >> "$OUT/flow.log"

log "[F1.2] POST /login/"
HTTP=$(curl -sS -o "$OUT/login.body" -w "%{http_code}" -m 10 \
  -X POST "$AUTH/login/" -H "$JSON" \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PASS\"}")
log "  -> HTTP $HTTP"
log "  body: $(head -c 400 "$OUT/login.body")"
ACCESS_TOKEN=$(python3 -c "import json,sys;d=json.load(open('$OUT/login.body'));print(d.get('access_token',''))" 2>/dev/null || echo "")
USER_ID=$(python3 -c "import json,sys;d=json.load(open('$OUT/login.body'));print(d.get('user_id',''))" 2>/dev/null || echo "")
log "  user_id=$USER_ID"
log "  access_token=${ACCESS_TOKEN:0:30}..."
echo "" >> "$OUT/flow.log"

if [ -z "$ACCESS_TOKEN" ]; then
  log "[F1] FAIL: no access_token, aborting auth-dependent flows"
else
  AUTH_HDR="Authorization: Bearer $ACCESS_TOKEN"

  log "[F1.3] POST /verify-token"
  HTTP=$(curl -sS -o "$OUT/verify.body" -w "%{http_code}" -m 10 \
    -X POST "$AUTH/verify-token" -H "$JSON" \
    -d "{\"token\":\"$ACCESS_TOKEN\"}")
  log "  -> HTTP $HTTP"
  log "  body: $(head -c 200 "$OUT/verify.body")"
  echo "" >> "$OUT/flow.log"

  ############ Flow 2: Products (as ordinary user) ############
  log "============ Flow 2: Products (ordinary user) ============"

  log "[F2.1] GET /products/ (ordinary user)"
  HTTP=$(curl -sS -o "$OUT/products_list.body" -w "%{http_code}" -m 10 \
    -H "$AUTH_HDR" "$PRODUCTS/products/")
  log "  -> HTTP $HTTP"
  log "  body head: $(head -c 200 "$OUT/products_list.body")"
  echo "" >> "$OUT/flow.log"

  log "[F2.2] POST /products/ (without superadmin)"
  HTTP=$(curl -sS -o "$OUT/products_create.body" -w "%{http_code}" -m 10 \
    -H "$AUTH_HDR" -H "$JSON" -X POST "$PRODUCTS/products/" \
    -d '{"name":"qa-product","quantity":10,"price":99.9,"description":"qa test","weight":1.0,"image_url":"https://example.com/img.png","supplier_id":null,"warehouse_id":null}')
  log "  -> HTTP $HTTP"
  log "  body: $(head -c 300 "$OUT/products_create.body")"
  echo "" >> "$OUT/flow.log"

  log "[F2.3] GET /suppliers/"
  HTTP=$(curl -sS -o "$OUT/suppliers_list.body" -w "%{http_code}" -m 10 \
    -H "$AUTH_HDR" "$PRODUCTS/suppliers/")
  log "  -> HTTP $HTTP"
  log "  body head: $(head -c 200 "$OUT/suppliers_list.body")"
  echo "" >> "$OUT/flow.log"

  log "[F2.4] GET /warehouses/"
  HTTP=$(curl -sS -o "$OUT/warehouses_list.body" -w "%{http_code}" -m 10 \
    -H "$AUTH_HDR" "$PRODUCTS/warehouses/")
  log "  -> HTTP $HTTP"
  log "  body head: $(head -c 200 "$OUT/warehouses_list.body")"
  echo "" >> "$OUT/flow.log"
fi

############ Flow 5: GraphQL Orders ############
log "============ Flow 5: GraphQL Orders ============"
log "[F5.1] Introspect: types"
HTTP=$(curl -sS -o "$OUT/graphql_types.body" -w "%{http_code}" -m 10 \
  -X POST "$ORDERS/graphql" -H "$JSON" \
  -d '{"query":"{ __schema { queryType { name fields { name } } mutationType { name fields { name } } } }"}')
log "  -> HTTP $HTTP"
log "  body head: $(head -c 600 "$OUT/graphql_types.body")"
echo "" >> "$OUT/flow.log"

############ Flow 6: Chat (without WebSocket) ############
if [ -n "${ACCESS_TOKEN:-}" ]; then
  log "============ Flow 6: Chat REST ============"
  AUTH_HDR="Authorization: Bearer $ACCESS_TOKEN"

  log "[F6.1] GET /chats/"
  HTTP=$(curl -sS -o "$OUT/chats_list.body" -w "%{http_code}" -m 10 \
    -H "$AUTH_HDR" "$CHAT/chats/")
  log "  -> HTTP $HTTP"
  log "  body head: $(head -c 200 "$OUT/chats_list.body")"
  echo "" >> "$OUT/flow.log"

  log "[F6.2] POST /chats/ — create chat"
  HTTP=$(curl -sS -o "$OUT/chats_create.body" -w "%{http_code}" -m 10 \
    -H "$AUTH_HDR" -H "$JSON" -X POST "$CHAT/chats/" \
    -d "{\"name\":\"qa-chat-$RAND\",\"is_group\":false,\"participants\":[\"$USER_ID\"]}")
  log "  -> HTTP $HTTP"
  log "  body head: $(head -c 300 "$OUT/chats_create.body")"
  echo "" >> "$OUT/flow.log"
fi

echo
echo "Flow run saved to: $OUT"
