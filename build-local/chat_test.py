"""Minimal local API smoke test for the built engine (no downloads)."""
import json
import sys
import time
import urllib.request

port = int(sys.argv[1]) if len(sys.argv) > 1 else 8099
prompt = sys.argv[2] if len(sys.argv) > 2 else "Reply with exactly: strata ok"
body = {
    "model": "local",
    "messages": [{"role": "user", "content": prompt}],
    "max_tokens": 64,
    "temperature": 0,
}
req = urllib.request.Request(
    f"http://127.0.0.1:{port}/v1/chat/completions",
    data=json.dumps(body).encode("utf-8"),
    headers={"Content-Type": "application/json"},
    method="POST",
)
t0 = time.monotonic()
with urllib.request.urlopen(req, timeout=600) as resp:
    data = json.loads(resp.read().decode("utf-8"))
dt = time.monotonic() - t0
msg = data["choices"][0]["message"]
usage = data.get("usage", {})
print(f"elapsed={dt:.2f}s")
print("reply:", repr(msg.get("content")))
print("usage:", usage)
if usage.get("completion_tokens"):
    print(f"decode={usage['completion_tokens'] / dt:.1f} tok/s (includes prefill)")
