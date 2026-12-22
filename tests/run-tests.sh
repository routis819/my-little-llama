#!/bin/sh
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BIN="$ROOT_DIR/bin/my-little-llama"
EXAMPLE_CFG="$ROOT_DIR/examples/config.scm"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

pass() {
  PASS=$((PASS + 1))
  printf 'PASS: %s\n' "$1"
}

fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL: %s\n' "$1" >&2
}

assert_eq() {
  desc=$1
  expected=$2
  actual=$3
  if [ "$expected" = "$actual" ]; then
    pass "$desc"
  else
    fail "$desc (expected '$expected', got '$actual')"
  fi
}

assert_contains() {
  desc=$1
  needle=$2
  haystack=$3
  if printf '%s\n' "$haystack" | grep -Fq -- "$needle"; then
    pass "$desc"
  else
    fail "$desc (missing: $needle)"
  fi
}

assert_not_contains() {
  desc=$1
  needle=$2
  haystack=$3
  if printf '%s\n' "$haystack" | grep -Fq -- "$needle"; then
    fail "$desc (unexpectedly found: $needle)"
  else
    pass "$desc"
  fi
}

run_expect_fail() {
  expected_code=$1
  shift
  set +e
  OUT=$("$@" 2>&1)
  RC=$?
  set -e
  if [ "$RC" -eq "$expected_code" ]; then
    return 0
  else
    return 1
  fi
}

# ---------------------------------------------------------------------------
# Setup simulated HF hub cache and fake executables

HUB="$TMP/hf/hub"
mkdir -p "$TMP/bin" "$TMP/.local/lib" "$TMP/.cache"

mk_hf_repo() {
  org=$1
  repo=$2
  ref=$3
  rev=$4
  repo_dir="$HUB/models--${org}--${repo}"
  mkdir -p "$repo_dir/refs" "$repo_dir/blobs" "$repo_dir/snapshots/$rev"
  printf '%s\n' "$rev" > "$repo_dir/refs/$ref"
}

link_blob() {
  org=$1
  repo=$2
  rev=$3
  rel=$4
  blob_name=$5
  repo_dir="$HUB/models--${org}--${repo}"
  mkdir -p "$(dirname "$repo_dir/snapshots/$rev/$rel")"
  : > "$repo_dir/blobs/$blob_name"
  target="$repo_dir/blobs/$blob_name"
  ln -s "$target" "$repo_dir/snapshots/$rev/$rel"
}

mk_hf_repo unsloth gemma-4-26B-A4B-it-GGUF main rev1
link_blob unsloth gemma-4-26B-A4B-it-GGUF rev1 gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf b1
link_blob unsloth gemma-4-26B-A4B-it-GGUF rev1 mmproj-F16.gguf b2
link_blob unsloth gemma-4-26B-A4B-it-GGUF rev1 MTP/mtp-gemma-4-26B-A4B-it-Q8_0.gguf b3

mk_hf_repo unsloth gemma-4-31B-it-GGUF main rev2
link_blob unsloth gemma-4-31B-it-GGUF rev2 gemma-4-31B-it-UD-Q8_K_XL.gguf b1
link_blob unsloth gemma-4-31B-it-GGUF rev2 mmproj-F16.gguf b2
link_blob unsloth gemma-4-31B-it-GGUF rev2 MTP/mtp-gemma-4-31B-it-Q8_0.gguf b3

mk_hf_repo unsloth Qwen4-35B-A3B-GGUF main rev3
link_blob unsloth Qwen4-35B-A3B-GGUF rev3 Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf b1
link_blob unsloth Qwen4-35B-A3B-GGUF rev3 Qwen4-35B-A3B-UD-Q8_K_XL-00002-of-00002.gguf b2
link_blob unsloth Qwen4-35B-A3B-GGUF rev3 mmproj-F16.gguf b3
link_blob unsloth Qwen4-35B-A3B-GGUF rev3 MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf b4

mk_hf_repo unsloth medgemma-2-26B-A4B-it-GGUF main rev4
link_blob unsloth medgemma-2-26B-A4B-it-GGUF rev4 medgemma-2-26B-A4B-it-UD-Q8_K_XL.gguf b1
link_blob unsloth medgemma-2-26B-A4B-it-GGUF rev4 mmproj-F16.gguf b2

mk_hf_repo meta-models Muse-Glimmer-1.5-30B-GGUF main rev5
link_blob meta-models Muse-Glimmer-1.5-30B-GGUF rev5 Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf b1
link_blob meta-models Muse-Glimmer-1.5-30B-GGUF rev5 mmproj-Muse-Glimmer-1.5-30B-INT4.gguf b2
link_blob meta-models Muse-Glimmer-1.5-30B-GGUF rev5 dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf b3

cat > "$TMP/bin/hf" <<'EOF'
#!/bin/sh
echo "HF_ARGS=$*"
EOF
cat > "$TMP/bin/llama-server" <<'EOF'
#!/bin/sh
echo "LLAMA_LD=$LD_LIBRARY_PATH"
echo "LLAMA_ARGS=$*"
EOF
chmod +x "$TMP/bin/hf" "$TMP/bin/llama-server"

export HF_HOME="$TMP/hf"
export HOME="$TMP"
export XDG_CACHE_HOME="$TMP/.cache"
unset XDG_RUNTIME_DIR || true
unset HF_HUB_CACHE || true
export PATH="$TMP/bin:$PATH"

# 1. Example config end-to-end checks
CHECK_OUT=$("$BIN" -c "$EXAMPLE_CFG" check)
assert_contains "example config check passes" "All checks passed." "$CHECK_OUT"

LIST_OUT=$("$BIN" -c "$EXAMPLE_CFG" list)
assert_contains "list shows qwen4 OK" "qwen4-35b-a3b" "$LIST_OUT"

PRESET_OUT=$("$BIN" -c "$EXAMPLE_CFG" render-preset)
assert_contains "preset promotes flash-attn to [*]" "flash-attn = on" "$PRESET_OUT"
assert_contains "preset includes gemma-4-26b-a4b model-draft" "MTP/mtp-gemma-4-26B-A4B-it-Q8_0.gguf" "$PRESET_OUT"
assert_contains "preset includes gemma-4-31b model-draft" "MTP/mtp-gemma-4-31B-it-Q8_0.gguf" "$PRESET_OUT"
assert_contains "preset includes qwen4 model-draft" "MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf" "$PRESET_OUT"
assert_contains "preset includes medgemma-2-26b-a4b model" "medgemma-2-26B-A4B-it-UD-Q8_K_XL.gguf" "$PRESET_OUT"
assert_contains "preset includes muse-glimmer-1.5-30b dflash draft" "dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf" "$PRESET_OUT"

RUN_QWEN=$("$BIN" -c "$EXAMPLE_CFG" run qwen4-35b-a3b)
assert_contains "run invokes hf with MTP include" "--include MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf" "$RUN_QWEN"
assert_contains "run passes --model-draft" "--model-draft $HUB/models--unsloth--Qwen4-35B-A3B-GGUF/snapshots/rev3/MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf" "$RUN_QWEN"

RUN_NO_DRAFT=$("$BIN" -c "$EXAMPLE_CFG" --no-draft --no-update --dry-run qwen4-35b-a3b)
assert_not_contains "--no-draft omits --model-draft" "--model-draft" "$RUN_NO_DRAFT"

# 2. Bare none / null / () vs quoted 'none / '()
cat > "$TMP/unset.scm" <<'EOF'
((server . ())
 (defaults
  (cache-ram . 4096)
  (jinja . #t))
 (models
  ("m1"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf")
   (options
    (cache-ram . none)
    (extra-empty . ())))
  ("m2"
   (hf-repo . "unsloth/gemma-4-31B-it-GGUF")
   (model-file . "gemma-4-31B-it-UD-Q8_K_XL.gguf")
   (options
    (jinja . null)))))
EOF
UNSET_INI=$("$BIN" -c "$TMP/unset.scm" render-preset)
assert_not_contains "none/null prevent [*] section creation" "[*]" "$UNSET_INI"
M1_SEC=$(printf '%s\n' "$UNSET_INI" | awk '/^\[m1\]/{flag=1} /^\[m2\]/{flag=0} flag')
M2_SEC=$(printf '%s\n' "$UNSET_INI" | awk '/^\[m2\]/{flag=1} flag')
assert_not_contains "none omits cache-ram in [m1]" "cache-ram =" "$M1_SEC"
assert_contains "jinja remains in [m1]" "jinja = true" "$M1_SEC"
assert_contains "cache-ram remains in [m2]" "cache-ram = 4096" "$M2_SEC"
assert_not_contains "null omits jinja in [m2]" "jinja =" "$M2_SEC"
assert_not_contains "empty list () produces no INI line" "extra-empty =" "$UNSET_INI"

cat > "$TMP/quoted-opt.scm" <<'EOF'
((models
  ("m1"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf")
   (options (cache-ram . 'none)))))
EOF
if run_expect_fail 1 "$BIN" -c "$TMP/quoted-opt.scm" --no-update --dry-run m1; then
  assert_contains "quoted 'none gives helpful error" "omit leading" "$OUT"
else
  fail "quoted 'none should exit 1"
fi

cat > "$TMP/quoted-alist.scm" <<'EOF'
((server . '())
 (models
  ("m1"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf"))))
EOF
if run_expect_fail 1 "$BIN" -c "$TMP/quoted-alist.scm" --no-update --dry-run m1; then
  assert_contains "quoted '() gives helpful error" "omit leading" "$OUT"
else
  fail "quoted '() should exit 1"
fi

# 3. List handling in run vs render-preset (Bug 1)
cat > "$TMP/lists.scm" <<'EOF'
((models
  ("m1"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf")
   (options
    (override-tensor . ("blk\\.0\\.ffn=CPU" "per_layer_token_embd\\.weight=CPU"))))))
EOF
LIST_RUN=$("$BIN" -c "$TMP/lists.scm" --no-update --dry-run m1)
assert_contains "run passes repeated --override-tensor" "--override-tensor 'blk\\.0\\.ffn=CPU' --override-tensor 'per_layer_token_embd\\.weight=CPU'" "$LIST_RUN"
LIST_INI=$("$BIN" -c "$TMP/lists.scm" render-preset)
assert_contains "render-preset comma-joins override-tensor" 'override-tensor = blk\.0\.ffn=CPU,per_layer_token_embd\.weight=CPU' "$LIST_INI"

cat > "$TMP/bad-list-ini.scm" <<'EOF'
((models
  ("m1"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf")
   (options
    (lora . ("a.gguf" "b.gguf"))))))
EOF
if run_expect_fail 1 "$BIN" -c "$TMP/bad-list-ini.scm" render-preset; then
  assert_contains "non-comma-joinable multi-item list rejected in render-preset" "cannot represent without overwriting" "$OUT"
else
  fail "non-comma-joinable multi-item list should fail in render-preset"
fi

# 4. Duplicate alias & reserved "*" rejection
cat > "$TMP/dup-alias.scm" <<'EOF'
((models
  ("m1"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf")
   (alias . "same"))
  ("m2"
   (hf-repo . "unsloth/gemma-4-31B-it-GGUF")
   (model-file . "gemma-4-31B-it-UD-Q8_K_XL.gguf")
   (alias . "same"))))
EOF
if run_expect_fail 1 "$BIN" -c "$TMP/dup-alias.scm" render-preset; then
  assert_contains "duplicate alias rejected in render-preset" "Duplicate preset section name" "$OUT"
else
  fail "duplicate alias should fail in render-preset"
fi

# 5. Commit SHA hf-ref & HF_HUB_CACHE override
SHA="0123456789abcdef0123456789abcdef01234567"
mkdir -p "$TMP/custom-hub/models--org--sha/snapshots/$SHA"
: > "$TMP/custom-hub/models--org--sha/snapshots/$SHA/model.gguf"
cat > "$TMP/sha.scm" <<EOF
((models
  ("sha-m"
   (hf-repo . "org/sha")
   (hf-ref . "$SHA")
   (model-file . "model.gguf"))))
EOF
SHA_OUT=$(env -u HF_HOME HF_HUB_CACHE="$TMP/custom-hub" "$BIN" -c "$TMP/sha.scm" --no-update --dry-run sha-m)
assert_contains "HF_HUB_CACHE + 40-char SHA resolved without HF_HOME" "$TMP/custom-hub/models--org--sha/snapshots/$SHA/model.gguf" "$SHA_OUT"

# 6. Ambiguous file lookup & subpath disambiguation
mkdir -p "$HUB/models--org--ambig/refs" \
         "$HUB/models--org--ambig/snapshots/r1/a" \
         "$HUB/models--org--ambig/snapshots/r1/b"
printf 'r1\n' > "$HUB/models--org--ambig/refs/main"
: > "$HUB/models--org--ambig/snapshots/r1/a/m.gguf"
: > "$HUB/models--org--ambig/snapshots/r1/b/m.gguf"
cat > "$TMP/ambig.scm" <<'EOF'
((models
  ("ambig"
   (hf-repo . "org/ambig")
   (model-file . "m.gguf"))))
EOF
if run_expect_fail 1 "$BIN" -c "$TMP/ambig.scm" --no-update --dry-run ambig; then
  assert_contains "ambiguous filename rejected" "Multiple matches" "$OUT"
else
  fail "ambiguous filename should exit 1"
fi

# 7. Strict update vs best-effort run exit codes & HF_HOME check
mkdir -p "$TMP/empty-bin"
if run_expect_fail 127 env PATH="$TMP/empty-bin:/usr/bin:/bin" "$BIN" -c "$EXAMPLE_CFG" update qwen4-35b-a3b; then
  pass "strict update exits 127 when hf missing"
else
  fail "strict update should exit 127 when hf missing (got $RC)"
fi

if run_expect_fail 1 env -u HF_HOME -u HF_HUB_CACHE "$BIN" -c "$EXAMPLE_CFG" update qwen4-35b-a3b; then
  assert_contains "update fails when HF_HOME and HF_HUB_CACHE unset" "HF_HOME" "$OUT"
else
  fail "update without HF_HOME or HF_HUB_CACHE should exit 1 (got $RC)"
fi

# 8. Quoted forms on top-level keys (auto-update, ld-library-paths)
cat > "$TMP/quoted-auto-update.scm" <<'EOF'
((auto-update . '#f)
 (models
  ("m1"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf"))))
EOF
if run_expect_fail 1 "$BIN" -c "$TMP/quoted-auto-update.scm" --dry-run m1; then
  assert_contains "quoted auto-update '#f rejected cleanly" "omit leading" "$OUT"
else
  fail "quoted auto-update '#f should exit 1"
fi

cat > "$TMP/quoted-ld.scm" <<'EOF'
((ld-library-paths . '())
 (models
  ("m1"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf"))))
EOF
if run_expect_fail 1 "$BIN" -c "$TMP/quoted-ld.scm" --no-update --dry-run m1; then
  assert_contains "quoted ld-library-paths '() rejected in run" "omit leading" "$OUT"
else
  fail "quoted ld-library-paths '() in run should exit 1"
fi
if run_expect_fail 1 "$BIN" -c "$TMP/quoted-ld.scm" check; then
  assert_contains "quoted ld-library-paths '() rejected in check" "omit leading" "$OUT"
else
  fail "quoted ld-library-paths '() in check should exit 1"
fi

# 9. Comma-joined draft tensor override aliases in render-preset
cat > "$TMP/draft-ot.scm" <<'EOF'
((models
  ("m1"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf")
   (options
    (override-tensor-draft . ("blk\\.0\\.ffn=CPU" "blk\\.1\\.ffn=CPU"))
    (spec-draft-override-tensor . ("blk\\.2\\.ffn=CPU" "blk\\.3\\.ffn=CPU"))))))
EOF
DRAFT_OT_INI=$("$BIN" -c "$TMP/draft-ot.scm" render-preset)
assert_contains "render-preset comma-joins override-tensor-draft" 'override-tensor-draft = blk\.0\.ffn=CPU,blk\.1\.ffn=CPU' "$DRAFT_OT_INI"
assert_contains "render-preset comma-joins spec-draft-override-tensor" 'spec-draft-override-tensor = blk\.2\.ffn=CPU,blk\.3\.ffn=CPU' "$DRAFT_OT_INI"

# 10. render-systemd unit generation, escaping, and installation
UNIT_STDOUT=$("$BIN" -c "$EXAMPLE_CFG" render-systemd)
assert_contains "render-systemd has [Unit]" "[Unit]" "$UNIT_STDOUT"
assert_contains "render-systemd has [Service]" "[Service]" "$UNIT_STDOUT"
assert_contains "render-systemd has [Install]" "[Install]" "$UNIT_STDOUT"
assert_contains "render-systemd uses Type=simple" "Type=simple" "$UNIT_STDOUT"
assert_contains "render-systemd includes systemctl --user comment" "systemctl --user daemon-reload" "$UNIT_STDOUT"
assert_contains "render-systemd exports HF_HOME" "Environment=\"HF_HOME=$HF_HOME\"" "$UNIT_STDOUT"
assert_contains "render-systemd exports PATH" "Environment=\"PATH=$PATH\"" "$UNIT_STDOUT"
assert_contains "render-systemd ExecStart invokes router with abs config" "ExecStart=$BIN -c $EXAMPLE_CFG router" "$UNIT_STDOUT"

UNIT_FLAGS=$("$BIN" -c "$EXAMPLE_CFG" --no-mmproj --no-draft --no-update --host 127.0.0.1 --port 8081 --preset-out "$TMP/p.ini" render-systemd -- --webui)
assert_contains "render-systemd forwards flags and extra args" "ExecStart=$BIN -c $EXAMPLE_CFG --no-mmproj --no-draft --no-update --preset-out $TMP/p.ini --host 127.0.0.1 --port 8081 router -- --webui" "$UNIT_FLAGS"

cat > "$TMP/systemd-env.scm" <<'EOF'
((ld-library-paths . ("$CUSTOM_LIB_ROOT/lib"))
 (models
  ("m1"
   (hf-repo . "org/sha")
   (model-file . "model.gguf"))))
EOF
UNIT_ENV=$(env -u HF_HOME HF_HUB_CACHE="$TMP/custom%hub" CUSTOM_LIB_ROOT="$TMP/rocm\$100" "$BIN" -c "$TMP/systemd-env.scm" --port '80%0' --host 'a b$c' render-systemd)
assert_contains "render-systemd exports HF_HUB_CACHE without HF_HOME and escapes %" 'Environment="HF_HUB_CACHE='"$TMP"'/custom%%hub"' "$UNIT_ENV"
assert_contains "render-systemd exports custom ld-library-paths var keeping literal $" 'Environment="CUSTOM_LIB_ROOT='"$TMP"'/rocm$100"' "$UNIT_ENV"
assert_contains "render-systemd escapes spaces, $, % in ExecStart" '--host "a b$$c" --port "80%%0" router' "$UNIT_ENV"

UNIT_CUSTOM="$TMP/units/custom.service"
UNIT_DRY_OUT=$("$BIN" -c "$EXAMPLE_CFG" --dry-run --unit-out "$UNIT_CUSTOM" render-systemd)
assert_contains "dry-run --unit-out prints target unit" "# target unit: $UNIT_CUSTOM" "$UNIT_DRY_OUT"
if [ ! -e "$UNIT_CUSTOM" ]; then
  pass "dry-run --unit-out does not write file"
else
  fail "dry-run --unit-out should not write file"
fi

UNIT_WRITE_OUT=$("$BIN" -c "$EXAMPLE_CFG" --unit-out "$UNIT_CUSTOM" render-systemd)
assert_contains "--unit-out prints written path" "Wrote systemd user unit: $UNIT_CUSTOM" "$UNIT_WRITE_OUT"
if [ -f "$UNIT_CUSTOM" ]; then
  pass "--unit-out writes unit file"
else
  fail "--unit-out should write unit file"
fi

XDG_UNIT_DIR="$TMP/xdg-cfg"
DRY_INSTALL=$(XDG_CONFIG_HOME="$XDG_UNIT_DIR" "$BIN" -c "$EXAMPLE_CFG" --dry-run --install-unit render-systemd)
assert_contains "dry-run --install-unit targets XDG_CONFIG_HOME" "# target unit: $XDG_UNIT_DIR/systemd/user/my-little-llama.service" "$DRY_INSTALL"
if [ ! -e "$XDG_UNIT_DIR/systemd/user/my-little-llama.service" ]; then
  pass "dry-run --install-unit does not write file"
else
  fail "dry-run --install-unit should not write file"
fi

XDG_CONFIG_HOME="$XDG_UNIT_DIR" "$BIN" -c "$EXAMPLE_CFG" --install-unit render-systemd >/dev/null
if [ -f "$XDG_UNIT_DIR/systemd/user/my-little-llama.service" ]; then
  pass "--install-unit writes under XDG_CONFIG_HOME"
else
  fail "--install-unit should write under XDG_CONFIG_HOME"
fi

env -u XDG_CONFIG_HOME HOME="$TMP/home-fallback" "$BIN" -c "$EXAMPLE_CFG" --install-unit render-systemd >/dev/null
if [ -f "$TMP/home-fallback/.config/systemd/user/my-little-llama.service" ]; then
  pass "--install-unit falls back to HOME/.config"
else
  fail "--install-unit should fall back to HOME/.config"
fi

if run_expect_fail 2 "$BIN" -c "$EXAMPLE_CFG" --install-unit --unit-out "$UNIT_CUSTOM" render-systemd; then
  assert_contains "--install-unit + --unit-out exits 2" "Cannot combine --install-unit with --unit-out" "$OUT"
else
  fail "--install-unit + --unit-out should exit 2 (got $RC)"
fi

if run_expect_fail 2 "$BIN" -c "$EXAMPLE_CFG" render-systemd extra-pos; then
  assert_contains "render-systemd with positional arg exits 2" "takes no positional arguments" "$OUT"
else
  fail "render-systemd with positional arg should exit 2 (got $RC)"
fi

assert_not_contains "render-systemd omits system-only network-online.target" "network-online.target" "$UNIT_STDOUT"

# 11. render-systemd edge cases: argv[0] $, %, backslash/quote escaping, control chars, relative paths, unset ld-library-paths var
SPECIAL_DIR="$TMP/dir \$1/sub%2"
mkdir -p "$SPECIAL_DIR"
ln -s "$BIN" "$SPECIAL_DIR/my-little-llama"
SPECIAL_UNIT=$("$SPECIAL_DIR/my-little-llama" -c "$EXAMPLE_CFG" --host 'a"b\c' render-systemd)
assert_contains "ExecStart argv[0] preserves single $ and escapes %" "ExecStart=\"$TMP/dir \$1/sub%%2/my-little-llama\"" "$SPECIAL_UNIT"
assert_contains "ExecStart escapes backslash and quote in args" '--host "a\"b\\c"' "$SPECIAL_UNIT"

ESC_ENV_UNIT=$(CUSTOM_LIB_ROOT="$TMP/a\"b\\c" "$BIN" -c "$TMP/systemd-env.scm" render-systemd)
assert_contains "Environment escapes backslash and quote" 'Environment="CUSTOM_LIB_ROOT='"$TMP"'/a\"b\\c"' "$ESC_ENV_UNIT"

if run_expect_fail 1 "$BIN" -c "$EXAMPLE_CFG" --host "bad	tab" render-systemd; then
  assert_contains "control char in ExecStart arg exits 1" "control characters" "$OUT"
else
  fail "control char in ExecStart arg should exit 1 (got $RC)"
fi

if run_expect_fail 1 env CUSTOM_LIB_ROOT="$(printf 'bad\nline')" "$BIN" -c "$TMP/systemd-env.scm" render-systemd; then
  assert_contains "newline in Environment var exits 1" "control characters" "$OUT"
else
  fail "newline in Environment var should exit 1 (got $RC)"
fi

mkdir -p "$TMP/rel-cwd/sub"
cp "$EXAMPLE_CFG" "$TMP/rel-cwd/sub/cfg.scm"
REL_UNIT=$(cd "$TMP/rel-cwd" && "$BIN" -c sub/cfg.scm --preset-out out/models.ini render-systemd)
assert_contains "relative -c and --preset-out resolve to absolute paths" "ExecStart=$BIN -c $TMP/rel-cwd/sub/cfg.scm --preset-out $TMP/rel-cwd/out/models.ini router" "$REL_UNIT"

cat > "$TMP/unset-hf-home-ld.scm" <<'EOF'
((ld-library-paths . ("$HF_HOME/lib"))
 (models
  ("m1"
   (hf-repo . "org/sha")
   (model-file . "model.gguf"))))
EOF
if run_expect_fail 1 env -u HF_HOME HF_HUB_CACHE="$TMP/custom-hub" "$BIN" -c "$TMP/unset-hf-home-ld.scm" render-systemd; then
  assert_contains "unset HF_HOME referenced in ld-library-paths fails render-systemd" "HF_HOME" "$OUT"
else
  fail "unset HF_HOME in ld-library-paths should exit 1 (got $RC)"
fi

printf 'Summary: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
