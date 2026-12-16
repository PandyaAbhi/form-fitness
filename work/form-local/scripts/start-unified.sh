#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export FORM_PHONE_HOST="${FORM_PHONE_HOST:-127.0.0.1}"
export PORT="${PORT:-5780}"
export FORM_DATA_DIR="${FORM_DATA_DIR:-$PWD/data/unified}"
export FORM_TLS_CERT="$PWD/data/unified/tls/server.pem"
export FORM_TLS_KEY="$PWD/data/unified/tls/server-key.pem"
export FORM_OLLAMA_MODEL=qwen2.5:3b
export FORM_OLLAMA_VISION_MODEL=qwen3-vl:4b
exec node unified-server.mjs
