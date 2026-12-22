# AGENTS.md

## Overview

`my-little-llama` is a single-file GNU Guile 3.0 CLI launcher, Router Mode `models.ini` generator, and `systemd --user` unit generator for `llama.cpp`'s `llama-server`, configured via a data-only Scheme file (`config.scm`). See `README.md` for full CLI options and config schema.

- **Zero external dependencies:** Use only standard Guile 3.0 modules (`(ice-9 format)`, `(ice-9 textual-ports)`, `(srfi srfi-1)`, `(srfi srfi-11)`).
- **No hardcoded machine paths:** Resolve all paths from CLI flags, environment variables, or XDG/POSIX defaults.

## Repository Map & Testing

- `bin/my-little-llama` — POSIX `/bin/sh` polyglot header + complete Guile 3 implementation (diagnostics, `$VAR` scanner, XDG/HF cache resolution, `hf` CLI sync, option merging & `models.ini` rendering, `systemd --user` rendering, `execlp` launcher, CLI subcommands).
- `examples/config.scm` — Reference config; consumed directly by `tests/run-tests.sh` (editing it may require updating test assertions).
- `tests/run-tests.sh` — Self-contained POSIX shell integration suite using a temp simulated HF cache and fake `hf`/`llama-server` scripts. Run directly (no build step or network needed):
  ```sh
  ./tests/run-tests.sh
  ```
- `README.md` (canonical English) / `README.ko.md` (Korean translation).

## Key Invariants & Pitfalls

- **Data-only `config.scm` (`read`, not `eval`):** Must contain one top-level alist (reject empty files and trailing S-expressions). Users write bare `none`, `null`, `()` without `'`; guard config values with `check-not-quoted!`.
- **Unset & `[*]` promotion:** `#f`, `none`, and `null` unset inherited `defaults` keys (`option-unset?`). Promote a `defaults` key to `[*]` in `models.ini` only if no model unsets it.
- **Router INI constraints:** `llama-server` INI overwrites duplicate keys. Single-item lists emit `key = val`; only `%ini-comma-join-keys` (`override-tensor`, `override-tensor-draft`, `spec-draft-override-tensor`) comma-join multiple items (rejecting embedded `,`); other multi-item lists must error. Reject reserved `"*"` and duplicate section names (`alias` or model key).
- **HF cache & updates:** `HF_HUB_CACHE` overrides `$HF_HOME/hub`. Verify `HF_HOME` exists without requiring `hub/` yet so `hf download` can bootstrap a fresh cache. Support both `refs/<ref>` and 40-char hex commit SHAs (`snapshots/<sha>`). `run`/`router` warn and fall back on `hf` failure; `update` is strict.
- **`systemd --user` unit rules:** Reject ASCII control chars (`< 32` or `127`). `Environment="..."` escapes `\`, `"`, `%` (`%%`) and keeps `$` literal. `ExecStart=` escapes `$` as `$$` in `argv[1..]` but **not** in `argv[0]`. Resolve executable, `-c`, and `--preset-out` to absolute paths; omit system-only targets like `network-online.target`.
- **Exit codes:** `0` ok, `1` config/env/cache/strict-update error, `2` CLI usage error, `127` missing `llama-server` (or missing `hf` on strict `update`).

## Conventions

- Keep `README.md` and `README.ko.md` in sync for user-facing changes.
- Add regression tests in `tests/run-tests.sh` for new flags, config keys, or bug fixes.
- Commit messages follow `<scope>: <Korean summary>` (e.g., `my-little-llama: ...`, `docs: ...`).
- Keep `AGENTS.md` concise: when adding material that belongs in standard project docs (e.g., `README.md`, `CONTRIBUTING.md`), put the full details there and link/reference them from `AGENTS.md` instead of duplicating or inlining long sections (create a new doc file only when substantial content warrants it).
