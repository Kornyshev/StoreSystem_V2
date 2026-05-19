#!/usr/bin/env bash
# Common helpers for sandbox smoke and flow tests
AUTH=http://localhost:8001
PRODUCTS=http://localhost:8002
ORDERS=http://localhost:8003
CHAT=http://localhost:8004

# Returns HTTP code, body goes to outfile (default /dev/null)
# Usage: hit <METHOD> <URL> <OUTFILE> [extra curl args...]
hit() {
  local method="$1" url="$2" outfile="${3:-/dev/null}"
  shift 3 || true
  curl -sS -o "$outfile" -w "%{http_code}" -m 10 -X "$method" "$@" "$url"
}

# Just print code
code() {
  curl -sS -o /dev/null -w "%{http_code}\n" -m 10 "$@"
}

# Pretty row: METHOD PATH -> CODE
row() {
  local label="$1" url="$2"
  shift 2
  local c
  c=$(curl -sS -o /dev/null -w "%{http_code}" -m 10 "$@" "$url" 2>/dev/null)
  printf "%-50s -> %s\n" "$label" "$c"
}
