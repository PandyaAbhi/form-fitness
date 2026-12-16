#!/usr/bin/env bash
set -euo pipefail
FORM_LOCAL_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export HERMES_HOME="$(cd "$FORM_LOCAL_ROOT/../form-hermes-home" && pwd)"
export HERMES_RUNTIME_DIR="$HERMES_HOME/tools"
exec "$FORM_LOCAL_ROOT/../form-hermes-api-env/bin/hermes" auth add openai-codex --browser --label form-personal
