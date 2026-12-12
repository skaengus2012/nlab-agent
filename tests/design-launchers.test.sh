#!/usr/bin/env bash
# Tests platforms/claude/bin/claude-design{,-yolo} and `platforms/claude/setup.sh --design`.
# Uses temporary directories and a fake `claude`; the real ~/.claude and ~/.local/bin are never touched.
# Usage: bash tests/design-launchers.test.sh
set -u

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SETUP="$REPO_ROOT/platforms/claude/setup.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Isolate setup.sh from the real home directory, whatever it ends up doing.
export HOME="$TMP/home"; mkdir -p "$HOME"
unset CLAUDE_HOME CLAUDE_DESIGN_BIN_DIR

pass=0
fail=0
ok()  { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
check() { if "${@:2}" >/dev/null 2>&1; then ok; else bad "$1"; fi; }

# A fake `claude` that records its arguments, one per line.
mkdir -p "$TMP/fake"
cat > "$TMP/fake/claude" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$CLAUDE_ARGS_FILE"
EOF
chmod +x "$TMP/fake/claude"
export CLAUDE_ARGS_FILE="$TMP/args.txt"

has_arg() { grep -qxF -- "$1" "$CLAUDE_ARGS_FILE"; }
settings_ok() {
    python3 - "$CLAUDE_ARGS_FILE" <<'EOF'
import json, sys
args = open(sys.argv[1]).read().split("\n")
d = json.loads(args[args.index("--settings") + 1])
sys.exit(0 if d["enabledPlugins"]["design@knowledge-work-plugins"] is True else 1)
EOF
}

# 1. install into an explicit directory
BIN="$TMP/bin"
bash "$SETUP" --design "$BIN" >/dev/null 2>&1
check "install: claude-design is missing or not executable" test -x "$BIN/claude-design"
check "install: claude-design-yolo is missing or not executable" test -x "$BIN/claude-design-yolo"

# 2. claude-design enables the plugin for one run, skips plugin MCP servers, and passes other arguments on
PATH="$TMP/fake:$PATH" "$BIN/claude-design" --resume abc >/dev/null 2>&1
check "claude-design: the --settings value is not JSON enabling the design plugin" settings_ok
check "claude-design: --strict-mcp-config is missing" has_arg "--strict-mcp-config"
check "claude-design: extra arguments were not passed on" has_arg "--resume"
check "claude-design: must not skip permissions" bash -c '! grep -qxF -- --dangerously-skip-permissions "$CLAUDE_ARGS_FILE"'

# 3. claude-design-yolo does the same and also skips permissions
PATH="$TMP/fake:$PATH" "$BIN/claude-design-yolo" -p hi >/dev/null 2>&1
check "claude-design-yolo: the --settings value is not JSON enabling the design plugin" settings_ok
check "claude-design-yolo: --strict-mcp-config is missing" has_arg "--strict-mcp-config"
check "claude-design-yolo: --dangerously-skip-permissions is missing" has_arg "--dangerously-skip-permissions"
check "claude-design-yolo: extra arguments were not passed on" has_arg "-p"

# 4. running setup again changes nothing
cp "$BIN/claude-design" "$TMP/before"
bash "$SETUP" --design "$BIN" >/dev/null 2>&1
check "rerun: claude-design changed" cmp -s "$BIN/claude-design" "$TMP/before"

# 5. a file that setup did not write is kept, and the other script is still installed
BIN2="$TMP/bin2"; mkdir -p "$BIN2"
printf '#!/bin/sh\necho mine\n' > "$BIN2/claude-design"
out="$(bash "$SETUP" --design "$BIN2" 2>&1)"
check "foreign file: it was overwritten" grep -q "echo mine" "$BIN2/claude-design"
check "foreign file: no warning was printed" grep -q "claude-design" <<<"$out"
check "foreign file: claude-design-yolo was not installed" test -x "$BIN2/claude-design-yolo"

# 6. without a directory it installs into $HOME/.local/bin, and only there
H="$TMP/home2"; mkdir -p "$H"
HOME="$H" bash "$SETUP" --design >/dev/null 2>&1
check "default: claude-design is not in \$HOME/.local/bin" test -x "$H/.local/bin/claude-design"
check "default: setup wrote something outside .local/bin" bash -c '[ "$(cd "$1" && find . -type f | grep -vc "^./.local/bin/claude-design")" = 0 ]' _ "$H"

# 7. CLAUDE_DESIGN_BIN_DIR picks the directory when no argument is given
BIN3="$TMP/bin3"
CLAUDE_DESIGN_BIN_DIR="$BIN3" bash "$SETUP" --design >/dev/null 2>&1
check "env: CLAUDE_DESIGN_BIN_DIR was ignored" test -x "$BIN3/claude-design"

# 8. the option is documented and is not part of the default run
check "help: --design is not documented" bash -c 'bash "$1" --help | grep -q -- "--design"' _ "$SETUP"

echo "passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
