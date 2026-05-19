#!/usr/bin/env bash
# Smoke test all known endpoints
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib.sh"

TS="${1:-$(date +%Y%m%d_%H%M%S)}"
OUT="$ROOT/sandbox_tests/runs/smoke_${TS}"
mkdir -p "$OUT"

FAKE_BEARER='Authorization: Bearer fake-token-for-smoke'
JSON='Content-Type: application/json'
TMP_UUID="00000000-0000-0000-0000-000000000000"

probe() {
  local name="$1" method="$2" url="$3"
  shift 3
  local body_file="$OUT/${name}.body"
  local code_file="$OUT/${name}.code"
  local c
  c=$(curl -sS -o "$body_file" -w "%{http_code}" -m 10 -X "$method" "$@" "$url" 2>/dev/null)
  echo "$c" > "$code_file"
  printf "%-7s %-55s -> %s\n" "$method" "$(echo "$url" | sed 's|http://localhost:[0-9]*||')" "$c"
}

echo "=== AUTH UI (Jinja) ==="
probe "auth_ui_root"           GET  "$AUTH/"
probe "auth_ui_login_redirect" GET  "$AUTH/login"
probe "auth_ui_login"          GET  "$AUTH/login/"
probe "auth_ui_register"       GET  "$AUTH/register/"
probe "auth_ui_products"       GET  "$AUTH/products"
probe "auth_ui_suppliers"      GET  "$AUTH/suppliers"
probe "auth_ui_warehouses"     GET  "$AUTH/warehouses"
probe "auth_ui_pending"        GET  "$AUTH/pending-approval"
probe "auth_ui_userlist"       GET  "$AUTH/user-list"
probe "auth_ui_orders"         GET  "$AUTH/orders"
probe "auth_ui_cart"           GET  "$AUTH/cart"
probe "auth_ui_shipments"      GET  "$AUTH/shipments"
probe "auth_ui_warehouse_det"  GET  "$AUTH/warehouses_detail/$TMP_UUID"
probe "auth_ui_chat"           GET  "$AUTH/chat-ui"
probe "auth_ui_admin_orders"   GET  "$AUTH/admin_orders"

echo "=== AUTH REST ==="
probe "auth_docs"                  GET  "$AUTH/docs"
probe "auth_openapi"               GET  "$AUTH/openapi.json"
probe "auth_register_empty"        POST "$AUTH/register/" -H "$JSON" -d '{}'
probe "auth_login_empty"           POST "$AUTH/login/" -H "$JSON" -d '{}'
probe "auth_login_wrong"           POST "$AUTH/login/" -H "$JSON" -d '{"email":"nobody@example.com","password":"WrongPass1!"}'
probe "auth_users_no_token"        GET  "$AUTH/users/"
probe "auth_users_fake_token"      GET  "$AUTH/users/" -H "$FAKE_BEARER"
probe "auth_check_superadmin_fake" GET  "$AUTH/check-superadmin" -H "$FAKE_BEARER"
probe "auth_user_name_random"      GET  "$AUTH/user_name/$TMP_UUID"
probe "auth_pending_products"      GET  "$AUTH/get-pending-products/"
probe "auth_get_user_token"        GET  "$AUTH/get-user-token/$TMP_UUID"
probe "auth_verify_token_empty"    POST "$AUTH/verify-token" -H "$JSON" -d '{}'

echo "=== PRODUCTS REST (without token) ==="
probe "products_docs"           GET    "$PRODUCTS/docs"
probe "products_list_no_token"  GET    "$PRODUCTS/products/"
probe "products_list_fake"      GET    "$PRODUCTS/products/" -H "$FAKE_BEARER"
probe "products_get_random"     GET    "$PRODUCTS/products/$TMP_UUID" -H "$FAKE_BEARER"
probe "products_create_empty"   POST   "$PRODUCTS/products/" -H "$FAKE_BEARER" -H "$JSON" -d '{}'
probe "products_search"         GET    "$PRODUCTS/search_products/?name=test" -H "$FAKE_BEARER"
probe "suppliers_list"          GET    "$PRODUCTS/suppliers/" -H "$FAKE_BEARER"
probe "suppliers_get_random"    GET    "$PRODUCTS/suppliers/$TMP_UUID" -H "$FAKE_BEARER"
probe "suppliers_create_empty"  POST   "$PRODUCTS/suppliers/" -H "$FAKE_BEARER" -H "$JSON" -d '{}'
probe "suppliers_search"        GET    "$PRODUCTS/search_suppliers/?name=test" -H "$FAKE_BEARER"
probe "warehouses_list"         GET    "$PRODUCTS/warehouses/" -H "$FAKE_BEARER"
probe "warehouses_get_random"   GET    "$PRODUCTS/warehouses/$TMP_UUID" -H "$FAKE_BEARER"
probe "warehouses_create_empty" POST   "$PRODUCTS/warehouses/" -H "$FAKE_BEARER" -H "$JSON" -d '{}'
probe "piw_get_by_wh"           GET    "$PRODUCTS/productinwarehouses/$TMP_UUID" -H "$FAKE_BEARER"
probe "piw_get_with_filters"    GET    "$PRODUCTS/productinwarehouses/$TMP_UUID/products" -H "$FAKE_BEARER"
probe "piw_create_empty"        POST   "$PRODUCTS/productinwarehouses" -H "$FAKE_BEARER" -H "$JSON" -d '{}'
probe "upload_empty"            POST   "$PRODUCTS/upload" -H "$FAKE_BEARER"

echo "=== ORDERS GraphQL ==="
probe "orders_graphql_get"      GET   "$ORDERS/graphql"
probe "orders_graphql_introspect" POST "$ORDERS/graphql" -H "$JSON" -d '{"query":"{ __schema { queryType { name } mutationType { name } } }"}'
probe "orders_docs"             GET   "$ORDERS/docs"

echo "=== CHAT REST ==="
probe "chat_docs"               GET  "$CHAT/docs"
probe "chats_list_no_token"     GET  "$CHAT/chats/"
probe "chats_list_fake"         GET  "$CHAT/chats/" -H "$FAKE_BEARER"
probe "chats_get_random"        GET  "$CHAT/chats/$TMP_UUID" -H "$FAKE_BEARER"
probe "chats_create_empty"      POST "$CHAT/chats/" -H "$FAKE_BEARER" -H "$JSON" -d '{}'
probe "chats_add_user_empty"    PATCH "$CHAT/chats/add_user" -H "$FAKE_BEARER" -H "$JSON" -d '{}'
probe "chat_messages_get"       GET  "$CHAT/chats/$TMP_UUID/messages" -H "$FAKE_BEARER"
probe "chat_message_post_empty" POST "$CHAT/chats/$TMP_UUID/messages" -H "$FAKE_BEARER" -H "$JSON" -d '{}'

echo
echo "Results in: $OUT"
echo "5xx count: $(grep -lE '^5' $OUT/*.code 2>/dev/null | wc -l | tr -d ' ')"
echo "5xx endpoints:"
for f in "$OUT"/*.code; do
  c=$(cat "$f")
  if [[ "$c" =~ ^5 ]]; then
    echo "  $(basename "$f" .code): $c"
  fi
done
