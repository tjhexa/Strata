#!/usr/bin/env bash
# Start/stop/status for the local Strata web UI serving Qwen4-35B-A3B-UD-IQ4_XS
# (64K context, in-file MTP, CUDA 12.8 source build). Gitignored via build-local/.
# Offline only: no downloads, no system changes.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="$ROOT/build-local/config-qwen4.json"
LOG="$ROOT/build-local/qwen4-web.log"
PIDFILE="$ROOT/build-local/qwen4-web.pid"
PORT="${STRATA_WEB_PORT:-8080}"
URL="http://127.0.0.1:$PORT"

# Python packages already present in the user's local uv cache (no pip install, no network).
UV_CACHE="/home/tjhexa/.cache/uv/archive-v0"
export PYTHONPATH="$UV_CACHE/69RyzQgBaxFFy3wD:$UV_CACHE/QZiUb7m0wHDHtdda:$UV_CACHE/_nu4u9YOpKPSDt0_:$UV_CACHE/nPK8yGGRirQCkvve:$UV_CACHE/SY7U5EmD6Qgwb1a9:$ROOT/terminal/serve:$ROOT/terminal/tools:$ROOT/terminal"

alive() { kill -0 "$1" 2>/dev/null; }
health() { curl -sf -m 2 "$URL/health" 2>/dev/null || true; }
read_pid() { [ -f "$PIDFILE" ] && cat "$PIDFILE" || true; }
descendants() {
  local p="$1" c
  for c in $(pgrep -P "$p" 2>/dev/null || true); do
    echo "$c"
    descendants "$c"
  done
}

start() {
  local pid
  pid="$(read_pid)"
  if [ -n "$pid" ] && alive "$pid" && [ -n "$(health)" ]; then
    echo "already running (pid $pid): $URL/"
    health; echo
    return 0
  fi
  rm -f "$PIDFILE"
  echo "starting Strata web server on $URL ..."
  # setsid starts a new session/process group; the child bash writes its own PID
  # (equal to PGID) and execs server.py, so stop can kill server + engine together.
  setsid bash -c 'echo $$ > "$1"; shift; exec python3 "$@"' _ "$PIDFILE" \
    "$ROOT/terminal/serve/server.py" --engine strata --config "$CONFIG" \
    --port "$PORT" --offline --no-api-key >> "$LOG" 2>&1 < /dev/null &
  for _ in $(seq 1 180); do
    pid="$(read_pid)"
    if [ -n "$pid" ] && ! alive "$pid"; then
      echo "server exited before ready; last lines of $LOG:"
      tail -20 "$LOG"
      rm -f "$PIDFILE"
      return 1
    fi
    if [ -n "$(health)" ]; then
      echo "ready (pid $pid): $URL/"
      health; echo
      echo "chat UI: $URL/   API: $URL/v1"
      return 0
    fi
    sleep 1
  done
  echo "timed out waiting for readiness; see $LOG"
  return 1
}

stop() {
  local pid
  pid="$(read_pid)"
  if [ -z "$pid" ]; then
    echo "not running (no $PIDFILE)"
    return 0
  fi
  if alive "$pid"; then
    local kids
    kids="$(descendants "$pid")"
    kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
    for k in $kids; do kill -TERM "$k" 2>/dev/null || true; done
    for _ in $(seq 1 20); do alive "$pid" || break; sleep 1; done
    if alive "$pid"; then
      kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
      for k in $(descendants "$pid"); do kill -KILL "$k" 2>/dev/null || true; done
    fi
  fi
  rm -f "$PIDFILE"
  echo "stopped (pid $pid)"
}

status() {
  local pid
  pid="$(read_pid)"
  if [ -n "$pid" ] && alive "$pid"; then
    echo "running (pid $pid, pgid $pid): $URL/"
    health; echo
  else
    echo "not running"
  fi
  if command -v nvidia-smi >/dev/null 2>&1; then
    echo "VRAM: $(nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader)"
  fi
}

case "${1:-status}" in
  start)   start ;;
  stop)    stop ;;
  restart) stop; start ;;
  status)  status ;;
  logs)    tail -n "${2:-40}" "$LOG" ;;
  *) echo "usage: $0 {start|stop|restart|status|logs [N]}" >&2; exit 2 ;;
esac
