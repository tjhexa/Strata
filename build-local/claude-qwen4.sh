#!/usr/bin/env bash
# Launch Claude Code against the local Qwen4-35B-A3B Strata server (64K + MTP).
# Uses an isolated CLAUDE_CONFIG_DIR so ~/.claude/settings.json (which pins
# deepseek-v4.1-flash and an opencode.ai base URL) cannot override the local server.
# Any arguments are passed through to claude, e.g. ./claude-qwen4.sh -p "hello"
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WEB="$ROOT/build-local/qwen4-web.sh"
CONFIG_DIR="${CLAUDE_QWEN4_CONFIG_DIR:-$ROOT/build-local/claude-config}"
MODEL="qwen4-35b-a3b-ud-iq4_xs"
mkdir -p "$CONFIG_DIR"

if ! curl -sf -m 2 http://127.0.0.1:8080/health >/dev/null 2>&1; then
  "$WEB" start
fi

export CLAUDE_CONFIG_DIR="$CONFIG_DIR"
export ANTHROPIC_BASE_URL="http://127.0.0.1:8080"
export ANTHROPIC_AUTH_TOKEN="strata-local"
export ANTHROPIC_MODEL="$MODEL"
export ANTHROPIC_SMALL_FAST_MODEL="$MODEL"
export ANTHROPIC_DEFAULT_SONNET_MODEL="$MODEL"
export ANTHROPIC_DEFAULT_OPUS_MODEL="$MODEL"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="$MODEL"
export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
export DISABLE_AUTOUPDATER=1
export DISABLE_TELEMETRY=1
export CLAUDE_CODE_MAX_CONTEXT_TOKENS=65536
export CLAUDE_CODE_MAX_OUTPUT_TOKENS=8192

exec claude --model "$MODEL" "$@"
