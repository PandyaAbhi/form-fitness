#!/usr/bin/env bash
set -euo pipefail
FORM_LOCAL_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export HERMES_HOME="$(cd "$FORM_LOCAL_ROOT/../form-hermes-home" && pwd)"
export HERMES_RUNTIME_DIR="$HERMES_HOME/tools"
FORM_HERMES_BIN="$(cd "$FORM_LOCAL_ROOT/../form-hermes-api-env/bin" && pwd)/hermes"
if [ ! -f "$HERMES_HOME/auth.json" ]; then
  echo 'Sign in first: run scripts/sign-in.sh from this folder.' >&2
  exit 1
fi
"$FORM_HERMES_BIN" gateway &
FORM_GATEWAY_PID=$!
trap 'kill "$FORM_GATEWAY_PID" 2>/dev/null || true' EXIT INT TERM
node "$FORM_LOCAL_ROOT/server.mjs"
