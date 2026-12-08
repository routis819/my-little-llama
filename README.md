# `my-little-llama` Usage & Configuration Guide

> Language: **English (canonical)** | [한국어 (번역)](README.ko.md)

<p align="center"><img src="assets/my-little-llama.jpg" alt="my-little-llama" width="420" /></p>

`my-little-llama` is a GNU Guile 3 CLI launcher for managing and running `llama.cpp`'s `llama-server` with a declarative Scheme configuration file (`config.scm`).

## 1. Overview

- **Single file, zero external dependencies**: Runs on standard GNU Guile 3.0 alone (no external Scheme libraries such as `guile-json` are required).
- **Data-only Scheme configuration**: `config.scm` is parsed as pure data (`read`) rather than evaluated as code, while supporting `;` comments.
- **Single-model & Router Mode support**:
  - Direct single-model launch (`run <model>` or `<model>`)
  - Dynamic `models.ini` generation and execution for `llama-server`'s built-in Router Mode (`router`, `render-preset`)
- **Hugging Face cache resolution & best-effort updates**:
  - Automatically resolves model GGUF and `mmproj` file paths from the `HF_HOME` cache (`refs/<ref>` → `snapshots/<rev>`).
  - On `run`/`router`, attempts to update via the `hf` CLI if available, and logs a warning before falling back to the local cache when `hf` is missing or fails.
- **Strict path validation**: Exits non-zero immediately if `HF_HOME`, the config file, or any referenced environment variable is missing or empty.

## 2. Requirements & Installation

### Required Software

- **GNU Guile 3.0+** (`guile-3.0`, `guile3.0`, or `guile` in `PATH`)
  - Ubuntu 24.04: `sudo apt update && sudo apt install guile-3.0`
  - CentOS / RHEL: `sudo dnf install guile30`
- **`llama-server`** (available in `PATH`, or configured via `binary` in `config.scm`)

### Optional Software

- **Hugging Face CLI (`hf`)**: When `hf` (from `huggingface_hub`) is in `PATH`, `my-little-llama` can update models before launching and run the `update` subcommand. Without it, `run`, `router`, `list`, and `check` still work using the local cache.

### Symlinks & Environment Setup

```bash
# Link the executable (if ~/.local/bin is in your PATH)
mkdir -p ~/.local/bin
ln -sfn /path/to/my-little-llama/bin/my-little-llama ~/.local/bin/my-little-llama

# Copy the example configuration to XDG_CONFIG_HOME
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/my-little-llama"
cp /path/to/my-little-llama/examples/config.scm "${XDG_CONFIG_HOME:-$HOME/.config}/my-little-llama/config.scm"

# Set HF_HOME (required)
export HF_HOME=/path/to/huggingface-cache
```

## 3. Environment Variables & Path Resolution

`my-little-llama` contains no hardcoded machine-specific filesystem paths. All paths are resolved from CLI flags, environment variables, and XDG/POSIX standards.

### Required Environment Variables

| Variable | Purpose | Behavior if unset/empty |
| --- | --- | --- |
| `HF_HUB_CACHE` | Direct Hugging Face hub directory override (optional; takes precedence over `HF_HOME`) | Falls back to `$HF_HOME/hub` |
| `HF_HOME` | Hugging Face cache root (contains `$HF_HOME/hub`); required unless `HF_HUB_CACHE` is set | Immediate exit `1` |
| `$VAR` / `${VAR}` inside `config.scm` `ld-library-paths` | e.g. `"$HOME/.local/lib"` (`$$` escapes a literal `$`) | Immediate exit `1` |

### Config Lookup Order (`config.scm`)

1. CLI option `-c PATH` or `--config PATH` (`--config=PATH`)
2. Environment variable `MY_LITTLE_LLAMA_CONFIG`
3. `$XDG_CONFIG_HOME/my-little-llama/config.scm`
4. `$HOME/.config/my-little-llama/config.scm`

If no file is found or it is not readable, `my-little-llama` exits with `1`.

### Router Preset Output Lookup Order (`models.ini`)

When `router` generates `models.ini`, the output path is chosen in this order:

1. CLI option `--preset-out PATH` (`--preset-out=PATH`)
2. `$XDG_RUNTIME_DIR/my-little-llama/models.ini`
3. `$XDG_CACHE_HOME/my-little-llama/models.ini`
4. `$HOME/.cache/my-little-llama/models.ini`

## 4. Configuration (`config.scm`)

`config.scm` must contain **exactly one top-level association list (alist)**. Empty files or trailing S-expressions after the root alist are rejected with an error.

### Top-Level Keys

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `version` | integer | optional | Config schema version (`1`) |
| `binary` | string | `"llama-server"` | `llama-server` binary name or path |
| `hf-binary` | string | `"hf"` | Hugging Face CLI binary name or path |
| `auto-update` | boolean | `#t` | Whether `run`/`router` attempts `hf` updates (`#f` disables) |
| `ld-library-paths` | string list | `()` | Directories prepended to `LD_LIBRARY_PATH` (supports `$VAR` expansion) |
| `server` | alist | `()` | Server flags shared by `run` and `router` (`host`, `port`, `timeout`, `metrics`, `no-webui`, etc.) |
| `router` | alist | `()` | Extra flags passed only in `router` mode (`models-max`, `sleep-idle-seconds`, etc.) |
| `defaults` | alist | `()` | Common model flags; in `render-preset`/`router`, entries shared by all models are promoted to `[*]` |
| `models` | alist (required) | none | Association list mapping model key strings to per-model alists |

### Per-Model Keys (inside each `models` entry)

| Key | Type | Required | Description |
| --- | --- | --- | --- |
| Entry key (car) | string | yes | Model identifier used on the CLI (e.g. `"gemma-4-26b-a4b"`) |
| `hf-repo` | string | yes | Hugging Face repository ID (`"<org>/<repo>"`) |
| `hf-ref` | string | no | Branch/tag ref name or 40-char commit SHA (default: `"main"`) |
| `model-file` | string | yes | GGUF filename or snapshot-relative subpath (use `00001-of-0000N` for split GGUFs) |
| `mmproj-file` | string / `#f` | no | Multimodal projector GGUF filename or subpath (omit or `#f` for text-only) |
| `model-draft-file` | string / `#f` | no | Draft/MTP GGUF filename or subpath passed via `--model-draft` / `model-draft` (omit or `#f` to disable) |
| `alias` | string | no | Unique value for `llama-server --alias` and `models.ini` section name (defaults to model key) |
| `hf-include` | string list | no | Explicit `--include` globs for `hf download`, overriding auto-derived patterns |
| `options` | alist | no | Model-specific `llama-server` flags (overrides `defaults`) |

### Value Mapping Rules (CLI Flags & `models.ini`)

`config.scm` is read as raw Scheme data via `read` (not evaluated), so write `none`, `null`, and `()` **without** a leading `'` quote. Each `(key . value)` pair in `server`, `router`, `defaults`, and `options` maps as follows:

| Scheme Value | CLI Arguments (`run` / `router`) | `models.ini` (`router` / `render-preset`) |
| --- | --- | --- |
| `#t` | `--<key>` | `<key> = true` |
| `#f`, `none`, `null` | Omitted (unsets an inherited `defaults` key) | Omitted from section (prevents `[*]` promotion for that key) |
| string or number | `--<key> <value>` | `<key> = <value>` |
| list `(a b ...)` | `--<key> a --<key> b ...` | Single-element `(a)` emits `<key> = a`; `override-tensor`, `override-tensor-draft`, and `spec-draft-override-tensor` join elements as `<key> = a,b`; other multi-element lists fail with an error (since `llama.cpp` INI overwrites duplicate keys) |

### Example `config.scm`

```scheme
;; $XDG_CONFIG_HOME/my-little-llama/config.scm
((version . 1)
 (binary . "llama-server")
 (hf-binary . "hf")
 (auto-update . #t)
 (ld-library-paths . ("$HOME/.local/lib"))

 (server
  (host . "0.0.0.0")
  (port . 8000)
  (timeout . 600)
  (metrics . #t)
  (no-webui . #t))

 (router
  (models-max . 1)
  (sleep-idle-seconds . 600))

 (defaults
  (device . "ROCm0,ROCm1")
  (split-mode . "layer")
  (tensor-split . "1,1")
  (fit . "off")
  (load-mode . "dio")
  (threads . 8)
  (parallel . 1)
  (n-gpu-layers . 999)
  (flash-attn . "on")
  (cache-ram . 4096)
  (jinja . #t))

 (models
  ;; 1) Single-file GGUF + mmproj + MTP draft
  ("gemma-4-26b-a4b"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (hf-ref . "main")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (model-draft-file . "MTP/mtp-gemma-4-26B-A4B-it-Q8_0.gguf")
   (alias . "gemma-4-26b-a4b")
   (options
    ;; Multi-Token Prediction (MTP) speculative decoding
    (spec-type . "draft-mtp")
    (spec-draft-n-max . 2)
    (ubatch-size . 512)
    (cache-type-k . "f16")
    (cache-type-v . "f16")
    (ctx-size . 262144)
    (temp . 1.0) (top-p . 0.95) (top-k . 64)
    (min-p . 0.0) (repeat-penalty . 1.0)))

  ;; 2) Unsetting an inherited default (cache-ram) with #f + MTP draft
  ("gemma-4-31b"
   (hf-repo . "unsloth/gemma-4-31B-it-GGUF")
   (model-file . "gemma-4-31B-it-UD-Q8_K_XL.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (model-draft-file . "MTP/mtp-gemma-4-31B-it-Q8_0.gguf")
   (alias . "gemma-4-31b")
   (options
    ;; Multi-Token Prediction (MTP) speculative decoding
    (spec-type . "draft-mtp")
    (spec-draft-n-max . 2)
    (ubatch-size . 512)
    (cache-type-k . "f16")
    (cache-type-v . "q8_0")
    (ctx-size . 262144)
    (cache-ram . #f)
    (temp . 1.0) (top-p . 0.95) (top-k . 64)
    (min-p . 0.0) (repeat-penalty . 1.0)))

  ;; 3) Split GGUF + MTP draft + repeatable list option (override-tensor)
  ("qwen4-35b-a3b"
   (hf-repo . "unsloth/Qwen4-35B-A3B-GGUF")
   (model-file . "Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (model-draft-file . "MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf")
   (alias . "qwen4-35b-a3b")
   (options
    (image-min-tokens . 1024)
    ;; Layer 2 Engram/PLE (~20.5B) CPU offload
    (override-tensor . ("per_layer_token_embd\\.weight=CPU"))
    ;; Multi-Token Prediction (MTP) speculative decoding
    (spec-type . "draft-mtp")
    (spec-draft-n-max . 2)
    (batch-size . 2048)
    (ubatch-size . 384)
    (flash-attn . "auto")
    (cache-type-k . "f16") (cache-type-v . "f16")
    (ctx-size . 131072)
    (temp . 1.0) (top-p . 0.95) (top-k . 20)
    (min-p . 0.0) (repeat-penalty . 1.0)
    (reasoning-format . "auto")))))
```

## 5. Usage

### Subcommands

| Command | Description |
| --- | --- |
| `my-little-llama [OPTIONS] run <model> [-- <extra>...]` | Launch `llama-server` with a single model |
| `my-little-llama [OPTIONS] <model> [-- <extra>...]` | Shorthand for `run <model>` |
| `my-little-llama [OPTIONS] router [-- <extra>...]` | Generate `models.ini` and launch `llama-server --models-preset` |
| `my-little-llama [OPTIONS] update [<model>]` | Explicitly update one model (or all models) via `hf` (strict mode) |
| `my-little-llama [OPTIONS] render-preset` | Print generated `models.ini` to stdout (or write to `--preset-out`) |
| `my-little-llama [OPTIONS] render-systemd [-- <extra>...]` | Print a `systemd --user` unit running Router Mode (or write via `--unit-out` / `--install-unit`) |
| `my-little-llama [OPTIONS] list` | List configured models and their local cache status |
| `my-little-llama [OPTIONS] check` | Validate config, `HF_HOME/hub`, `ld-library-paths`, and all model/`mmproj`/draft files |
| `my-little-llama help` | Print usage help |

### Common Options

| Option | Description |
| --- | --- |
| `-c`, `--config PATH` | Override `config.scm` path |
| `--no-mmproj` | Omit `--mmproj`, `mmproj` preset entries, and `mmproj` from `hf` downloads |
| `--no-draft` | Omit `--model-draft`, `model-draft` preset entries, and draft/MTP files from `hf` downloads |
| `--no-update` | Skip the `hf` update step before `run` or `router` (offline mode) |
| `--dry-run` | Print planned `hf`/server commands and generated preset without writing or `exec` |
| `--preset-out PATH` | Override output path for generated `models.ini` |
| `--unit-out PATH` | Output path for generated `systemd --user` unit (default: stdout) |
| `--install-unit` | Write `my-little-llama.service` to `${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/` |
| `--host HOST` | Override `server.host` |
| `--port PORT` | Override `server.port` |
| `-h`, `--help` | Show help and exit |
| `-- <extra>...` | Forward trailing arguments verbatim to `llama-server` |

### Examples

```bash
# 1. Validate environment and local cache
my-little-llama check
my-little-llama list

# 2. Preview commands and generated models.ini
my-little-llama --dry-run gemma-4-26b-a4b
my-little-llama --dry-run router

# 3. Run single model (text-only, custom port, temporary web UI)
my-little-llama --no-mmproj --port 8001 qwen4-35b-a3b -- --webui

# 4. Run offline without attempting hf updates
my-little-llama --no-update gemma-4-31b

# 5. Start Router Mode (auto-loads/unloads models per request "model" field)
my-little-llama router

# 6. Pre-download or update models without starting a server
my-little-llama update
my-little-llama update qwen4-35b-a3b
```

While Router Mode is running, `llama-server` exposes `/models`, `/models/load`, and `/models/unload` to inspect or manually load and unload models.

### Running as a `systemd --user` Service

`render-systemd` generates a `my-little-llama.service` user unit with `ExecStart` configured for Router Mode (regenerating `models.ini` on each start) and captures `HF_HUB_CACHE` / `HF_HOME`, `PATH`, and any environment variables referenced by `ld-library-paths`:

```bash
# Preview generated unit on stdout
my-little-llama render-systemd

# Install persistently to ${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/my-little-llama.service
my-little-llama --install-unit render-systemd
systemctl --user daemon-reload
systemctl --user enable --now my-little-llama.service
journalctl --user -u my-little-llama.service -f

# Or write a runtime-only unit to a custom user unit search path
my-little-llama --unit-out "$XDG_RUNTIME_DIR/systemd/user/my-little-llama.service" render-systemd
systemctl --user daemon-reload
systemctl --user start my-little-llama.service   # or: systemctl --user enable --runtime --now my-little-llama.service

# Optional: keep user services running after logout
loginctl enable-linger "$USER"
```

## 6. Hugging Face Updates & Local Cache Resolution

### 1) Best-Effort Updates on `run` / `router`

When `auto-update` is `#t` and `--no-update` is not passed:

1. `my-little-llama` searches `PATH` for `hf-binary` (default `hf`).
   - **Not found**: Logs a warning to `stderr` and proceeds to local cache resolution.
2. Runs `hf download <hf-repo> --revision <hf-ref> --include ...`.
   - **Exit `0`**: Uses the refreshed snapshot (also works on a fresh `$HF_HOME` without `hub/` yet).
   - **Non-zero / signal**: Logs a warning to `stderr` and falls back to the existing local cache.
3. If the required model, `mmproj`, or draft file is also missing from the local cache, `my-little-llama` exits with `1`.

> [!NOTE]
> The `update [<model>]` subcommand is strict and does not fall back: missing `hf` exits `127`, and a failed download exits `1`.

### 2) Multi-Shard, `mmproj` & Draft `--include` Derivation

Unless `hf-include` is explicitly set on a model, download globs are derived from `model-file`, `mmproj-file`, and `model-draft-file`:

- Filenames ending in `-<digits>-of-<total>.gguf` (such as `Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf`) become `...-*-of-<total>.gguf` so all shards are fetched together.
- Filenames without `/` emit both `<glob>` and `*/<glob>` to match files at the snapshot root or in subdirectories.
- Passing `--no-mmproj` or `--no-draft` excludes `mmproj` or draft patterns from `hf download`, respectively.

### 3) Snapshot File Lookup & Ambiguity Protection

1. Reads `<rev>` from `<hub-dir>/models--<org>--<repo>/refs/<hf-ref>` (where `<hub-dir>` is `$HF_HUB_CACHE` or `$HF_HOME/hub`), or uses `snapshots/<hf-ref>` directly when `hf-ref` is a 40-character commit SHA.
2. Uses `snapshots/<rev>/<model-file>` directly if it resolves to a regular file (including symlinks into `blobs/`).
3. If `model-file` has no `/` and is not at the snapshot root, recursively walks real subdirectories under `snapshots/<rev>`.
4. If multiple matches exist across subdirectories, exits `1` and lists all candidates; set a snapshot-relative subpath (e.g. `"UD-Q8_K_XL/..."`) in `config.scm` to disambiguate.

## 7. Exit Codes

| Code | Meaning |
| --- | --- |
| `0` | Success (`--help`, `help`, `list`, `check`, `render-preset`, `--dry-run`, `update`, etc.) |
| `1` | Config error, missing required env var (`HF_HOME`, etc.), missing/ambiguous cache file, or strict `update` failure |
| `2` | CLI syntax error (no arguments, unknown option, or wrong argument count) |
| `127` | `llama-server` executable missing, or `hf` executable missing during strict `update` |
