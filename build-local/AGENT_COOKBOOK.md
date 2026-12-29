# Agent cookbooks: Claude Code and Hermes Agent on local Strata + Qwen4 (64K)

Two step-by-step recipes for pointing coding agents at the local Strata server built in
`build-local/` on this PC. Both were checked live with `strata connect <app> --check` on
2026-12-29 against the 64K Qwen4 server (prompt + tool call).

## The server both cookbooks use

Hardware and build (measured here): RTX 5060 Ti 16 GB, i5-12400 (12 threads), 62 GB RAM,
CUDA 12.8.61 toolkit, local source build `build-local/strata` (`strata 0.1.97`, geometry
`q4_lite`, `--families`: `qwen4exp qwen35moe`). No CUDA 13 install, no downloads, no system
changes beyond this checkout.

- Start / stop / status / logs:

  ```bash
  ./build-local/qwen4-web.sh start      # ready on http://127.0.0.1:8080/
  ./build-local/qwen4-web.sh status
  ./build-local/qwen4-web.sh stop
  ./build-local/qwen4-web.sh logs 40
  ```

  The script runs `terminal/serve/server.py --engine strata --config build-local/config-qwen4.json
  --port 8080 --offline --no-api-key`, writes `build-local/qwen4-web.pid`, and kills both the
  server and its engine child on stop.

- Model: `Qwen4-35B-A3B-UD-IQ4_XS` (2 shards + PLE shard 2 + `mmproj` + `dflash` in
  `/media/tjhexa/Acer/models/Qwen4-35B-A3B-UD-IQ4_XS/`). Locally prepared, with no downloads:
  - `build-local/trunk40-UD-IQ4_XS.gguf` (40-layer trunk view from shard 1)
  - `build-local/qwen4-pack-trunk` (pack + tokenizer)
  - `build-local/mtp-rt-blk40` (in-file `blk.40` MTP drafter + `draft_vocab.bin`)
  - `terminal/data/qwen4_strp_ranks.bin` (expert profile)
- Effective flags: `--pack ... --native trunk40 --native-dense-gguf trunk40 --ple-gguf shard2
  --expert-profile ... --expert-cache auto --prefill auto --vram-reserve-mib 512 --kv int8
  --max-context 65536 --kv-resident 32768 --mtp .../mtp-rt-blk40 --spec 4 --spec-min-p 0.5`.
  Vision is off (`images: false`).
- Measured at 65536 context (`tools/strata_bench.py`, 3 runs, thinking off):
  chat decode **170.0 tok/s** (144.8-221.7, n=9), agent decode **166.1 tok/s**
  (142.1-189.8, n=15), 4K/16K prompt **2709.8 / 3043.2 tok/s**, TTFT 0.18 s / 5.30 s,
  agent cache hit 69.5%. Peak VRAM **15398 / 16311 MiB** on a 57853-token prompt, with
  **26.7 GiB RAM available**; a 62453-token prompt found its needle correctly, and a
  66053-token prompt was rejected cleanly with HTTP 400.
- Caveat: this is a CUDA 12.8 build for sm_120. Strata's own setup warns that CUDA 13 is
  the supported fast path for Qwen4 on Blackwell and that CUDA 12.8 sm_120 engines crashed
  on long prompts upstream (issues #220/#224). Long prompts up to 62.5K worked here, but
  treat that as an unverified-risk area.

---

## Cookbook 1: Claude Code (Anthropic Messages)

`claude` is installed here at `~/.local/bin/claude`. Strata's adapter id is `claude-code`.

### Option A - one-shot environment (no config files changed)

Start the server first (`./build-local/qwen4-web.sh start`), then:

> **Important on this PC:** `~/.claude/settings.json` pins `"model": "deepseek-v4.1-flash"`
> and an `env` block with `ANTHROPIC_BASE_URL=https://opencode.ai/inference/go/anthropic`,
> `ANTHROPIC_AUTH_TOKEN=oc_sk_...`, and `ANTHROPIC_MODEL=deepseek-v4.1-flash`. Claude Code
> 2.1.358 applies those settings over shell env vars, so plain env vars alone show
> `deepseek-v4.1-flash · API Usage Billing` and send requests to opencode.ai. Isolate the
> config directory with `CLAUDE_CONFIG_DIR` as below (no changes to `~/.claude/settings.json`).
> Easiest: `./build-local/claude-qwen4.sh` starts the server if needed and runs Claude Code
> with this isolated config directory; pass any `claude` args through, e.g.
> `./build-local/claude-qwen4.sh -p "your task"`.

```bash
CLAUDE_CONFIG_DIR="$PWD/build-local/claude-config" \
ANTHROPIC_BASE_URL=http://127.0.0.1:8080 \
ANTHROPIC_AUTH_TOKEN=strata-local \
ANTHROPIC_MODEL=qwen4-35b-a3b-ud-iq4_xs \
ANTHROPIC_SMALL_FAST_MODEL=qwen4-35b-a3b-ud-iq4_xs \
ANTHROPIC_DEFAULT_SONNET_MODEL=qwen4-35b-a3b-ud-iq4_xs \
ANTHROPIC_DEFAULT_OPUS_MODEL=qwen4-35b-a3b-ud-iq4_xs \
ANTHROPIC_DEFAULT_HAIKU_MODEL=qwen4-35b-a3b-ud-iq4_xs \
CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
DISABLE_AUTOUPDATER=1 \
DISABLE_TELEMETRY=1 \
CLAUDE_CODE_MAX_CONTEXT_TOKENS=65536 \
CLAUDE_CODE_MAX_OUTPUT_TOKENS=8192 \
claude --model qwen4-35b-a3b-ud-iq4_xs
```

Or send a single prompt non-interactively: `claude -p "your task" --model qwen4-35b-a3b-ud-iq4_xs`
with the same env. Verified with `./build-local/claude-qwen4.sh -p "Reply with exactly: helper ok"`
→ `helper ok`, served by the local engine (11.5K-token Claude Code prompt, 159.8 tok/s).

### Option B - persistent settings (Strata writes, with backup)

> On this PC, `~/.claude/settings.json` currently has `"model": "deepseek-v4.1-flash"` at
> the top level and the opencode.ai `env` block. `strata connect claude-code --write` merges
> its `env` block over the old one, but does not remove that top-level `"model"`, so the
> banner can still show deepseek. Either remove/change that `"model"` key yourself or use
> Option A / `./build-local/claude-qwen4.sh`, which avoids touching your existing config.

```bash
python3 terminal/strata.py connect claude-code \
  --url http://127.0.0.1:8080 \
  --model qwen4-35b-a3b-ud-iq4_xs \
  --context 65536 --write
```

This merges the following `"env"` block into `~/.claude/settings.json` (existing keys are
preserved; a backup of the replaced file is made):

```json
{
  "env": {
    "ANTHROPIC_BASE_URL": "http://127.0.0.1:8080",
    "ANTHROPIC_AUTH_TOKEN": "strata-local",
    "ANTHROPIC_MODEL": "qwen4-35b-a3b-ud-iq4_xs",
    "ANTHROPIC_SMALL_FAST_MODEL": "qwen4-35b-a3b-ud-iq4_xs",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "qwen4-35b-a3b-ud-iq4_xs",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "qwen4-35b-a3b-ud-iq4_xs",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "qwen4-35b-a3b-ud-iq4_xs",
    "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
    "DISABLE_AUTOUPDATER": "1",
    "DISABLE_TELEMETRY": "1",
    "CLAUDE_CODE_MAX_CONTEXT_TOKENS": "65536",
    "CLAUDE_CODE_MAX_OUTPUT_TOKENS": "8192"
  }
}
```

Preview first with `--dry-run` instead of `--write`.

### Gotchas (from Strata's `launch/harness.py`)
- `ANTHROPIC_BASE_URL` is the **server root without `/v1`**. Claude Code appends
  `/v1/messages` itself; including `/v1` produces `/v1/v1/messages` and fails.
- Set `CLAUDE_CODE_MAX_CONTEXT_TOKENS=65536` and `CLAUDE_CODE_MAX_OUTPUT_TOKENS=8192`:
  without them Claude Code assumes a 100K window and never compacts, or compacts on every turn.
- Set `"anthropic_thinking": "on_request"` in the model config (or run defaults) so Claude
  Code's short helper and auto-compaction summary requests do not spend their output room on
  thinking (#6460).
- Add `--conversation-cache-min-tokens 2048` (and optionally `--conversation-cache-slots 8`)
  to the engine args so short side requests (titles, summaries) do not evict the main parked
  conversation (#6463).
- No Anthropic login or credential is used; `strata-local` is only checked by your own server.
- The stderr notice `[claude-code:unrecognized_model]` is harmless.

### Verification run here
```bash
python3 terminal/strata.py connect claude-code \
  --url http://127.0.0.1:8080 --model qwen4-35b-a3b-ud-iq4_xs --context 65536 \
  --check --output json
```
Result: `ok: true`; prompt check answered `'pong'` (0.3 s); tool call invoked `get_weather`
with `{"city": "Paris"}` (0.5 s). Tested adapter baseline: Claude Code 2.1.302.

---

## Cookbook 2: Hermes Agent (OpenAI-compatible chat + tools)

Hermes is **not installed on this PC yet**, but its protocol check passes against the server.
Strata's adapter id is `hermes`. Hermes requires a context window of **at least 64,000 tokens**
unless the provider is `lmstudio` with an explicit `context_length`, so this 64K server fits
its minimum exactly.

### Step 1 - write `~/.hermes/config.yaml` via Strata

```bash
python3 terminal/strata.py connect hermes \
  --url http://127.0.0.1:8080 \
  --model qwen4-35b-a3b-ud-iq4_xs \
  --context 65536 --write
```

This writes (use `--dry-run` to preview; `--write` backs up an existing file):

```yaml
model:
  default: qwen4-35b-a3b-ud-iq4_xs
  provider: lmstudio
  base_url: http://127.0.0.1:8080/v1
  context_length: 65536
compression:
  enabled: true
  threshold_tokens: 32142
auxiliary:
  compression:
    context_length: 65536
```

Note `base_url` **does include `/v1`** here (unlike Claude Code). `auxiliary.compression.context_length`
is 65536 because Hermes floors its summarizer at the same 64K minimum.

### Step 2 - run Hermes

```bash
OPENAI_API_KEY=strata-local hermes chat -Q --yolo -q "your task"
```

`OPENAI_API_KEY` is only a placeholder checked by your local Strata server.

### Context budget notes
- Hermes's system prompt and ~20 tools take about **12.9K tokens**; at 64K that leaves roughly
  **51K tokens** for the conversation before compaction.
- Hermes floors its own compaction threshold at 64K, so with `threshold_tokens: 32142` it
  compacts later than the raw number suggests. If prompts grow close to 64K, lower the
  threshold or start the server with a larger `--max-context` (e.g. 131072 with
  `--kv-resident 32768`, not yet tested on this PC).

### Verification run here
```bash
python3 terminal/strata.py connect hermes \
  --url http://127.0.0.1:8080 --model qwen4-35b-a3b-ud-iq4_xs --context 65536 \
  --check --output json
```
Result: `ok: true`; prompt check answered `'pong'` (0.2 s); tool call invoked `get_weather`
with `{"city": "Paris"}` (0.4 s). Tested adapter baseline: Hermes Agent 2026.9.24.

---

## Troubleshooting and reference
- **Server not reachable:** `./build-local/qwen4-web.sh status`; if stopped, `start`, and check
  `./build-local/qwen4-web.sh logs 40`.
- **Claude Code 404 / `/v1/v1/messages`:** remove `/v1` from `ANTHROPIC_BASE_URL`.
- **Context overflow:** the server rejects requests larger than 65536 tokens with HTTP 400
  (`request exceeds the context window ... requests are never truncated`), not a crash.
- **No images:** `config-qwen4.json` has vision off; both agents will see `images: false`.
- **Stopping:** `./build-local/qwen4-web.sh stop` frees GPU memory back to ~2 MiB.
- **Other adapters:** `python3 terminal/strata.py connect` lists all supported apps, including
  `opencode`, `codex`, `omp`, `pi`, `cline`, and `openclaw`.
