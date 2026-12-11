#!/usr/bin/env bash
# End-to-end HTTP smoke test for the built backend (echo mode).
# Run after `pixi run bin`; needs no LLM endpoint and no API key.
set -euo pipefail
cd "$(dirname "$0")/.."

BIN=./nova_chat_bin
BASE=http://127.0.0.1:8091
if [ ! -x "$BIN" ]; then
  echo "$BIN not found — run 'pixi run bin' first" >&2
  exit 1
fi
if curl -sS -m 1 "$BASE/health" >/dev/null 2>&1; then
  echo "port 8091 is already serving; stop that server before smoke testing" >&2
  exit 1
fi

LOG=/tmp/nova_chat_smoke.log
ENV=.pixi/envs/default
export LD_LIBRARY_PATH="$(pwd)/$ENV/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export MODULAR_HOME="$(pwd)/$ENV/share/max"

ok() { echo "  PASS $1"; }
fail() { echo "  FAIL $1" >&2; tail -30 "$LOG" >&2; exit 1; }

NOVA_CHAT_ECHO=1 "$BIN" >"$LOG" 2>&1 &
PID=$!
cleanup() {
  kill "$PID" 2>/dev/null || true
  wait "$PID" 2>/dev/null || true
}
trap cleanup EXIT

for _ in $(seq 1 40); do
  if curl -sS -m 1 "$BASE/health" >/dev/null 2>&1; then break; fi
  if ! kill -0 "$PID" 2>/dev/null; then fail "server exited during startup"; fi
  sleep 0.25
done
curl -sS -m 2 "$BASE/health" >/dev/null 2>&1 || fail "server did not start"

body=$(curl -sS -m 3 "$BASE/health")
[[ "$body" == *'"status":"ok"'* ]] && ok "GET /health" || fail "GET /health: $body"

body=$(curl -sS -m 3 "$BASE/api/models")
[[ "$body" == *'"models"'* && "$body" == *'"default"'* ]] \
  && ok "GET /api/models" || fail "GET /api/models: $body"

body=$(curl -sS -m 3 -X POST "$BASE/api/chat" -H 'Content-Type: application/json' \
  -d '{"messages":[{"role":"user","content":"你好,Nova!"}]}')
[[ "$body" == *'"content":"你好,Nova!"'* && "$body" != *'"model":""'* ]] \
  && ok "POST /api/chat (UTF-8 echo, default model)" || fail "POST /api/chat: $body"

body=$(curl -sS -m 3 -N -X POST "$BASE/api/chat/stream" -H 'Content-Type: application/json' \
  -d '{"messages":[{"role":"user","content":"stream smoke"}]}')
frames=$(printf '%s' "$body" | grep -o 'data:' | wc -l)
[[ "$frames" -ge 2 && "$body" == *"data:"* ]] \
  && ok "POST /api/chat/stream (SSE, $frames frames)" || fail "POST /api/chat/stream: $body"

code=$(curl -sS -m 3 -o /dev/null -w '%{http_code}' -X POST "$BASE/api/chat" \
  -H 'Content-Type: application/json' -d 'not json')
[[ "$code" == "400" ]] && ok "invalid JSON -> 400" || fail "invalid JSON -> $code"

code=$(curl -sS -m 3 -o /dev/null -w '%{http_code}' -X POST "$BASE/api/chat" \
  -H 'Content-Type: application/json' -d '{"messages":[{"role":"user"}]}')
[[ "$code" == "400" ]] && ok "malformed message -> 400" || fail "malformed message -> $code"

body=$(curl -sS -m 3 "$BASE/openapi.json")
[[ "$body" == *'"/api/chat"'* ]] && ok "GET /openapi.json" || fail "GET /openapi.json: $body"

body=$(curl -sS -m 3 "$BASE/docs")
[[ "$body" == *"swagger-ui"* ]] && ok "GET /docs" || fail "GET /docs: $body"

echo
echo "SMOKE PASS"
