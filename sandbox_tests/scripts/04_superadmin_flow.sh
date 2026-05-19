#!/usr/bin/env bash
# Superadmin flow: create supplier, create product, list both
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib.sh"

TS="${1:-$(date +%Y%m%d_%H%M%S)}"
OUT="$ROOT/sandbox_tests/runs/superadmin_${TS}"
mkdir -p "$OUT"
JSON='Content-Type: application/json'
RAND=$(date +%s)

# Need a fresh login (token created before promote should still work via /verify-token-with-admin since check is DB-side)
EMAIL="qa_admin_${RAND}@example.com"
NAME="qa admin ${RAND}"
PASS="StrongPass1!"

log() { echo "$@" | tee -a "$OUT/flow.log"; }

log "[A1] Register $EMAIL"
HTTP=$(curl -sS -o "$OUT/register.body" -w "%{http_code}" -m 10 \
  -X POST "$AUTH/register/" -H "$JSON" \
  -d "{\"name\":\"$NAME\",\"email\":\"$EMAIL\",\"password\":\"$PASS\"}")
log "  -> HTTP $HTTP body=$(head -c 200 "$OUT/register.body")"
USER_ID=$(python3 -c "import json;d=json.load(open('$OUT/register.body'));print(d['user']['id'])")
log "  user_id=$USER_ID"

log "[A2] Promote to superadmin via DB"
docker compose exec -T db_auth psql -U storage_admin -d strg_users_db -c "UPDATE users SET is_superadmin = true WHERE id = '$USER_ID';" 2>&1 | tail -3 >> "$OUT/flow.log"

log "[A3] Login → token"
HTTP=$(curl -sS -o "$OUT/login.body" -w "%{http_code}" -m 10 \
  -X POST "$AUTH/login/" -H "$JSON" \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PASS\"}")
log "  -> HTTP $HTTP"
TOKEN=$(python3 -c "import json;d=json.load(open('$OUT/login.body'));print(d['access_token'])")
AUTH_HDR="Authorization: Bearer $TOKEN"

log "[A4] GET /check-superadmin"
HTTP=$(curl -sS -o "$OUT/checksu.body" -w "%{http_code}" -m 10 \
  -H "$AUTH_HDR" "$AUTH/check-superadmin")
log "  -> HTTP $HTTP body=$(cat "$OUT/checksu.body")"

log "[A5] POST /suppliers/ create"
HTTP=$(curl -sS -o "$OUT/sup_create.body" -w "%{http_code}" -m 10 \
  -H "$AUTH_HDR" -H "$JSON" -X POST "$PRODUCTS/suppliers/" \
  -d "{\"name\":\"QA Supplier $RAND\",\"contact_name\":\"QA Contact\",\"contact_email\":\"qa_sup_${RAND}@example.com\",\"phone_number\":\"+1234567890\"}")
log "  -> HTTP $HTTP body=$(head -c 300 "$OUT/sup_create.body")"
SUP_ID=$(python3 -c "import json;d=json.load(open('$OUT/sup_create.body'));print(d.get('id',''))" 2>/dev/null || echo "")
log "  supplier_id=$SUP_ID"

log "[A6] POST /warehouses/ create"
HTTP=$(curl -sS -o "$OUT/wh_create.body" -w "%{http_code}" -m 10 \
  -H "$AUTH_HDR" -H "$JSON" -X POST "$PRODUCTS/warehouses/" \
  -d "{\"name\":\"QA Warehouse $RAND\",\"location\":\"QA City\",\"capacity\":1000}")
log "  -> HTTP $HTTP body=$(head -c 300 "$OUT/wh_create.body")"
WH_ID=$(python3 -c "import json;d=json.load(open('$OUT/wh_create.body'));print(d.get('id',''))" 2>/dev/null || echo "")
log "  warehouse_id=$WH_ID"

if [ -n "$SUP_ID" ]; then
  log "[A7] POST /products/ create"
  HTTP=$(curl -sS -o "$OUT/prod_create.body" -w "%{http_code}" -m 10 \
    -H "$AUTH_HDR" -H "$JSON" -X POST "$PRODUCTS/products/" \
    -d "{\"name\":\"QA Product $RAND\",\"description\":\"qa test\",\"price\":99.99,\"stock_quantity\":10,\"supplier_id\":\"$SUP_ID\",\"weight\":1.50}")
  log "  -> HTTP $HTTP body=$(head -c 300 "$OUT/prod_create.body")"
  PROD_ID=$(python3 -c "import json;d=json.load(open('$OUT/prod_create.body'));print(d.get('id',''))" 2>/dev/null || echo "")
  log "  product_id=$PROD_ID"

  log "[A8] GET /products/ list (should contain new one)"
  HTTP=$(curl -sS -o "$OUT/prod_list.body" -w "%{http_code}" -m 10 \
    -H "$AUTH_HDR" "$PRODUCTS/products/")
  log "  -> HTTP $HTTP count=$(python3 -c "import json;print(len(json.load(open('$OUT/prod_list.body'))))" 2>/dev/null)"

  if [ -n "$PROD_ID" ]; then
    log "[A9] GET /products/$PROD_ID"
    HTTP=$(curl -sS -o "$OUT/prod_get.body" -w "%{http_code}" -m 10 \
      -H "$AUTH_HDR" "$PRODUCTS/products/$PROD_ID")
    log "  -> HTTP $HTTP body=$(head -c 200 "$OUT/prod_get.body")"
  fi
fi

log "[A10] POST /chats/ create (was 403 for plain user)"
HTTP=$(curl -sS -o "$OUT/chat_create.body" -w "%{http_code}" -m 10 \
  -H "$AUTH_HDR" -H "$JSON" -X POST "$CHAT/chats/" \
  -d "{\"name\":\"qa-chat-$RAND\",\"is_group\":false,\"participants\":[\"$USER_ID\"]}")
log "  -> HTTP $HTTP body=$(head -c 300 "$OUT/chat_create.body")"

log "[A11] GraphQL listAllOrders (superadmin)"
HTTP=$(curl -sS -o "$OUT/orders_listall.body" -w "%{http_code}" -m 10 \
  -X POST "$ORDERS/graphql" -H "$JSON" -H "$AUTH_HDR" \
  -d '{"query":"{ listAllOrders { id status total } }"}')
log "  -> HTTP $HTTP body=$(head -c 300 "$OUT/orders_listall.body")"

echo "Saved to $OUT"
