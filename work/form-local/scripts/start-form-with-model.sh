#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export FORM_AI_PROVIDER=ollama
export FORM_OLLAMA_MODEL=qwen2.5:3b
export FORM_OLLAMA_VISION_MODEL=qwen3-vl:4b
exec node server.mjs
