#!/usr/bin/env bash
# Targeted validation tests for /register/ after FIX-1
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib.sh"

TS="${1:-$(date +%Y%m%d_%H%M%S)}"
OUT="$ROOT/sandbox_tests/runs/validation_${TS}"
mkdir -p "$OUT"
JSON='Content-Type: application/json'
SEED=$(date +%s)

try_register() {
  local label="$1" name="$2" email="$3" password="$4"
  local body
  body=$(python3 -c "import json,sys;print(json.dumps({'name':sys.argv[1],'email':sys.argv[2],'password':sys.argv[3]}))" "$name" "$email" "$password")
  local code
  code=$(curl -sS -o "$OUT/${label}.body" -w "%{http_code}" -m 10 \
    -X POST "$AUTH/register/" -H "$JSON" -d "$body")
  printf "%-30s -> HTTP %s\n" "$label" "$code"
  echo "$code" > "$OUT/${label}.code"
}

LONG_51=$(python3 -c "print('X'*51)")
EXACT_50=$(python3 -c "print('X'*50)")

# 01 valid baseline
try_register "01_valid"             "ValidUser${SEED}"   "valid_${SEED}@test.com"       "ValidPass123"
# 02 empty name
try_register "02_name_empty"        ""                    "empty_${SEED}@test.com"       "ValidPass123"
# 03 only spaces (3 chars, but regex (?!\s*$) should reject)
try_register "03_name_spaces_only"  "   "                 "spaces_${SEED}@test.com"      "ValidPass123"
# 04 leading space
try_register "04_name_leading_space" " LeadingSpace"      "lead_${SEED}@test.com"        "ValidPass123"
# 05 too short (2 chars)
try_register "05_name_too_short"    "Ab"                  "short_${SEED}@test.com"       "ValidPass123"
# 06 too long (51 chars)
try_register "06_name_too_long"     "$LONG_51"            "long_${SEED}@test.com"        "ValidPass123"
# 07 boundary min (3 chars)
try_register "07_name_boundary_min" "Abc"                 "bmin_${SEED}@test.com"        "ValidPass123"
# 08 boundary max (50 chars)
try_register "08_name_boundary_max" "$EXACT_50"           "bmax_${SEED}@test.com"        "ValidPass123"
# 09 invalid email format
try_register "09_invalid_email"     "ValidName${SEED}"    "not_an_email"                 "ValidPass123"

echo
echo "Saved to: $OUT"
