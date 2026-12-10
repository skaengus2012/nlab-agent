#!/usr/bin/env bash
# Tests platforms/claude/hooks/post-checkout and `platforms/claude/setup.sh --design-hook`.
# Uses temporary directories and a fake `claude`; the real settings and plugins are never touched.
# Usage: bash tests/design-hook.test.sh
set -u

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
HOOK="$REPO_ROOT/platforms/claude/hooks/post-checkout"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/home" "$TMP/bin"
export HOME="$TMP/home" GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
export XDG_CONFIG_HOME="$TMP/home/.config"
unset CLAUDE_HOME # setup.sh would write to it instead of the temporary HOME
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
: > "$GIT_CONFIG_GLOBAL"

# Fake claude: logs every call, answers `plugin list --json` from $FAKE_PLUGINS,
# and fails the subcommand named in $FAKE_FAIL (e.g. "install").
cat > "$TMP/bin/claude" <<'EOF'
#!/usr/bin/env bash
echo "$* | GIT_DIR=${GIT_DIR:-unset}" >> "$FAKE_LOG"
case "$*" in
    "plugin list --json") cat "$FAKE_PLUGINS" ;;
    *) case " $* " in *" ${FAKE_FAIL:-none} "*) exit 1 ;; esac ;;
esac
EOF
chmod +x "$TMP/bin/claude"

WITH_CLAUDE="$TMP/bin:/usr/bin:/bin"
WITHOUT_CLAUDE="/usr/bin:/bin"
export PATH="$WITH_CLAUDE"
export FAKE_LOG="$TMP/claude.log" FAKE_PLUGINS="$TMP/plugins.json"

INSTALLED='[{"id":"design@knowledge-work-plugins","scope":"user","enabled":false}]'
LOCAL_ONLY='[{"id":"design@knowledge-work-plugins","scope":"local","enabled":false}]'
SETTINGS=".claude/settings.local.json"
INSTALL_CMD="claude plugin install design@knowledge-work-plugins --scope user"

pass=0
fail=0
ok()  { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
check() { if "${@:2}" >/dev/null 2>&1; then ok; else bad "$1"; fi; }
check_not() { if "${@:2}" >/dev/null 2>&1; then bad "$1"; else ok; fi; }

reset_fake() { : > "$FAKE_LOG"; printf '%s\n' "$INSTALLED" > "$FAKE_PLUGINS"; unset FAKE_FAIL; }

# new_repo <name>: a repository with one commit; prints its path
new_repo() {
    local d="$TMP/$1/project"
    mkdir -p "$d"
    git -C "$d" init -q
    git -C "$d" commit -q --allow-empty -m init
    echo "$d"
}

# hooked_repo <name>: new_repo with the hook installed by hand
hooked_repo() {
    local d; d="$(new_repo "$1")"
    cp "$HOOK" "$d/.git/hooks/post-checkout" 2>/dev/null
    chmod +x "$d/.git/hooks/post-checkout" 2>/dev/null
    echo "$d"
}

# add_worktree <repo> <dir name>: output goes to $TMP/out.txt
add_worktree() { git -C "$1" worktree add -q "../$2" -b "b-$2" >"$TMP/out.txt" 2>&1; }

check "hook file is missing or not executable" test -x "$HOOK"

# 1. a new _design worktree gets the settings file, excluded from git
reset_fake
r="$(hooked_repo basic)"; add_worktree "$r" feat_design; wt="$r/../feat_design"
check "design: settings file was not written" python3 -c 'import json,sys; assert json.load(open(sys.argv[1])) == {"enabledPlugins":{"design@knowledge-work-plugins":True}}' "$wt/$SETTINGS"
check "design: settings file is not ignored" git -C "$wt" check-ignore -q "$SETTINGS"
check "design: worktree is not clean" test -z "$(git -C "$wt" status --porcelain)"
check_not "design: install commands printed although installed" grep -qF "$INSTALL_CMD" "$TMP/out.txt"
check "design: claude inherited GIT_DIR" grep -qF "plugin list --json | GIT_DIR=unset" "$FAKE_LOG"

# 2. a second _design worktree does not duplicate the exclude entry
add_worktree "$r" other_design
check "exclude: entry is duplicated" test "$(grep -c 'settings.local.json' "$r/.git/info/exclude")" = 1

# 3. other directory names get nothing
reset_fake
r="$(hooked_repo names)"
for n in plain feat_design_v2 feat-design; do
    add_worktree "$r" "$n"
    check_not "name $n: settings file was written" test -e "$r/../$n/$SETTINGS"
done
check_not "names: claude was called" test -s "$FAKE_LOG"

# 4. switching branches in an existing _design worktree does nothing
reset_fake
r="$(new_repo switch)"; add_worktree "$r" old_design; wt="$r/../old_design"
cp "$HOOK" "$r/.git/hooks/post-checkout" 2>/dev/null; chmod +x "$r/.git/hooks/post-checkout" 2>/dev/null
git -C "$wt" switch -q -c another >/dev/null 2>&1
check_not "switch: settings file was written" test -e "$wt/$SETTINGS"

# 5. an existing (committed) settings file is not overwritten
reset_fake
r="$(hooked_repo keep)"
mkdir -p "$r/.claude"; echo '{"mine":1}' > "$r/$SETTINGS"
git -C "$r" add -f "$SETTINGS"; git -C "$r" commit -q -m settings
add_worktree "$r" keep_design
check "keep: settings file was changed" test "$(cat "$r/../keep_design/$SETTINGS")" = '{"mine":1}'

# 6. an already ignored file leaves info/exclude alone; a file without a final newline is not corrupted
reset_fake
r="$(hooked_repo ignored)"
printf '**/%s\n' "$SETTINGS" > "$TMP/globalignore"
git -C "$r" config core.excludesFile "$TMP/globalignore"
add_worktree "$r" a_design
check_not "ignored: exclude was modified" grep -q 'settings.local.json' "$r/.git/info/exclude"
r="$(hooked_repo newline)"; printf 'keepme' > "$r/.git/info/exclude"
add_worktree "$r" a_design
check "newline: existing entry was corrupted" grep -qx 'keepme' "$r/.git/info/exclude"

# 7. plugin missing, or installed only at local scope: commands are printed, settings still written
for state in '[]' "$LOCAL_ONLY"; do
    reset_fake; printf '%s\n' "$state" > "$FAKE_PLUGINS"
    rm -rf "$TMP/missing"; r="$(hooked_repo missing)"; add_worktree "$r" m_design
    check "missing $state: no install command" grep -qF "$INSTALL_CMD" "$TMP/out.txt"
    check "missing $state: no disable command" grep -qF "claude plugin disable design@knowledge-work-plugins --scope user" "$TMP/out.txt"
    check "missing $state: no settings file" test -f "$r/../m_design/$SETTINGS"
    check_not "missing $state: hook ran an install" grep -q 'plugin install' "$FAKE_LOG"
done

# 8. no claude CLI, or unreadable output: worktree add still succeeds
reset_fake
r="$(hooked_repo noclaude)"
PATH="$WITHOUT_CLAUDE" git -C "$r" worktree add -q ../n_design -b n >"$TMP/out.txt" 2>&1
[ "$?" = 0 ] && ok || bad "no claude: worktree add failed"
check "no claude: no settings file" test -f "$r/../n_design/$SETTINGS"
check "no claude: no guidance" grep -qF "$INSTALL_CMD" "$TMP/out.txt"
reset_fake; echo 'not json' > "$FAKE_PLUGINS"
r="$(hooked_repo garbage)"
git -C "$r" worktree add -q ../g_design -b g >"$TMP/out.txt" 2>&1
[ "$?" = 0 ] && ok || bad "bad output: worktree add failed"
check "bad output: not reported as unchecked" grep -qi "could not check" "$TMP/out.txt"

# ---- setup.sh --design-hook ----
SETUP="$REPO_ROOT/platforms/claude/setup.sh"
# setup_hook <args...>: no input unless piped by the caller; output in $TMP/out.txt, status in $rc
setup_hook() { bash "$SETUP" "$@" >"$TMP/out.txt" 2>&1 </dev/null; rc=$?; }
answer() { printf '%s\n' "$1" | bash "$SETUP" --design-hook "$2" >"$TMP/out.txt" 2>&1; rc=$?; }

CALL_LINE='h="$(git rev-parse --git-common-dir)/hooks/nlab-agent-design-hook"; [ ! -x "$h" ] || "$h" "$@"'

# 9. fresh install: copied, executable, works, and a rerun updates our own hook
reset_fake
r="$(new_repo fresh)"; h="$r/.git/hooks/post-checkout"
setup_hook --design-hook "$r"
check "install: exited non-zero" test "$rc" = 0
check "install: hook differs from the source" cmp -s "$HOOK" "$h"
check "install: hook is not executable" test -x "$h"
check_not "install: hook is a symlink" test -L "$h"
check_not "install: CLAUDE.md was linked" test -e "$r/CLAUDE.md"
add_worktree "$r" x_design
check "install: installed hook did not run" test -f "$r/../x_design/$SETTINGS"
echo '# stale' >> "$h"
setup_hook --design-hook "$r"
check "rerun: own hook was not updated" cmp -s "$HOOK" "$h"

# 10. relative path and a linked worktree as the target both install into the shared hooks
reset_fake
r="$(new_repo relative)"; (cd "$r/.." && setup_hook --design-hook project)
check "relative path: not installed" test -x "$r/.git/hooks/post-checkout"
r="$(new_repo linked)"; git -C "$r" worktree add -q ../side -b side
setup_hook --design-hook "$r/../side"
check "worktree target: not installed in the common hooks" test -x "$r/.git/hooks/post-checkout"

# 11. someone else's hook (file or dangling symlink) is kept, and the manual call is shown
reset_fake
r="$(new_repo foreign)"; h="$r/.git/hooks/post-checkout"
printf '#!/bin/sh\necho mine\n' > "$h"; cp "$h" "$TMP/mine"
setup_hook --design-hook "$r"
check "foreign: exited non-zero" test "$rc" = 0
check "foreign: hook was changed" cmp -s "$h" "$TMP/mine"
check "foreign: no manual call line" grep -qxF "    $CALL_LINE" "$TMP/out.txt"
check_not "foreign: line depends on this checkout" grep -qF "$REPO_ROOT" <(grep -F '"$@"' "$TMP/out.txt")
rm "$h"; ln -s "$TMP/nowhere" "$h"
setup_hook --design-hook "$r"
check "symlink: link was replaced" test "$(readlink "$h")" = "$TMP/nowhere"
check_not "symlink: wrote through the link" test -e "$TMP/nowhere"
rm "$h"; ln -s "$HOOK" "$h"
setup_hook --design-hook "$r"
check "symlink to our source: setup failed" test "$rc" = 0
check "symlink to our source: link was replaced" test "$(readlink "$h")" = "$HOOK"

# 12. core.hooksPath: nothing is installed
reset_fake
r="$(new_repo hookspath)"; git -C "$r" config core.hooksPath .husky
setup_hook --design-hook "$r"
check "hooksPath: exited non-zero" test "$rc" = 0
check_not "hooksPath: installed in .git/hooks" test -e "$r/.git/hooks/post-checkout"
check_not "hooksPath: installed in hooksPath" test -e "$r/.husky/post-checkout"
check "hooksPath: not mentioned" grep -qF "core.hooksPath" "$TMP/out.txt"
check "hooksPath: no manual call line" grep -qxF "    $CALL_LINE" "$TMP/out.txt"

# 13. bad arguments fail
setup_hook --design-hook
check "missing path: exited 0" test "$rc" != 0
mkdir -p "$TMP/notgit"; setup_hook --design-hook "$TMP/notgit"
check "not a repository: exited 0" test "$rc" != 0
setup_hook --design-hook "$TMP/no-such-dir"
check "no such directory: exited 0" test "$rc" != 0

# 14. --all and the bare path form do not install the hook
reset_fake
for flag in --all ""; do
    rm -rf "$TMP/nodefault"; r="$(new_repo nodefault)"
    setup_hook $flag "$r"
    check_not "setup $flag: installed the hook" test -e "$r/.git/hooks/post-checkout"
done
check "help: no --design-hook" bash -c "bash '$SETUP' --help | grep -qF -- '--design-hook'"

# 15. plugin already installed: no question, no install
reset_fake
r="$(new_repo q1)"; answer y "$r"
check_not "installed: asked anyway" grep -qF "[y/N]" "$TMP/out.txt"
check_not "installed: ran an install" grep -q 'plugin install' "$FAKE_LOG"

# 16. missing plugin: y installs then disables at user scope; N and no input do nothing
reset_fake; echo '[]' > "$FAKE_PLUGINS"
r="$(new_repo q2)"; answer y "$r"
check "yes: not asked" grep -qF "[y/N]" "$TMP/out.txt"
check "yes: marketplace, install, disable not run in order" test "$(grep -v '^plugin list' "$FAKE_LOG" | sed 's/ |.*//' | tr '\n' ';')" = "plugin marketplace add anthropics/knowledge-work-plugins;plugin install design@knowledge-work-plugins --scope user;plugin disable design@knowledge-work-plugins --scope user;"
for reply in n ""; do
    reset_fake; echo '[]' > "$FAKE_PLUGINS"; answer "$reply" "$r"
    check_not "reply '$reply': installed" grep -q 'plugin install' "$FAKE_LOG"
    check "reply '$reply': no commands shown" grep -qF "$INSTALL_CMD" "$TMP/out.txt"
done
reset_fake; echo '[]' > "$FAKE_PLUGINS"; setup_hook --design-hook "$r"
check "no input: exited non-zero" test "$rc" = 0
check_not "no input: installed" grep -q 'plugin install' "$FAKE_LOG"

# 17. failures keep the hook installed and are reported
reset_fake; echo '[]' > "$FAKE_PLUGINS"; export FAKE_FAIL=install
r="$(new_repo q3)"; answer y "$r"
check "install failure: exited non-zero" test "$rc" = 0
check "install failure: hook missing" test -x "$r/.git/hooks/post-checkout"
check "install failure: not reported" grep -qi "installation failed" "$TMP/out.txt"
check_not "install failure: disable was run" grep -q 'plugin disable' "$FAKE_LOG"
reset_fake; echo '[]' > "$FAKE_PLUGINS"; export FAKE_FAIL=disable; answer y "$r"
check "disable failure: not reported" grep -qi "still enabled" "$TMP/out.txt"
reset_fake; echo '[]' > "$FAKE_PLUGINS"; export FAKE_FAIL=marketplace; answer y "$r"
check "marketplace already added: install skipped" grep -q 'plugin install' "$FAKE_LOG"

# 18. no claude CLI: installs the hook, asks nothing, shows the commands
reset_fake
r="$(new_repo q4)"; PATH="$WITHOUT_CLAUDE" setup_hook --design-hook "$r"
check "no claude: hook missing" test -x "$r/.git/hooks/post-checkout"
check_not "no claude: asked" grep -qF "[y/N]" "$TMP/out.txt"
check "no claude: no commands shown" grep -qF "$INSTALL_CMD" "$TMP/out.txt"

# 19. the printed line works from an existing hook, and is harmless once the helper is gone
reset_fake
r="$(new_repo manual)"; h="$r/.git/hooks/post-checkout"
printf '#!/bin/sh\n' > "$h"; chmod +x "$h"
setup_hook --design-hook "$r"
printf '%s\n' "$CALL_LINE" >> "$h"
add_worktree "$r" l_design
check "manual line: hook did not run" test -f "$r/../l_design/$SETTINGS"
rm "$r/.git/hooks/nlab-agent-design-hook"
check "manual line: worktree add failed without the helper" add_worktree "$r" gone_design
check "manual line: switch failed without the helper" git -C "$r/../gone_design" switch -q -c again

# 20. a symlinked .claude is never written through
reset_fake
r="$(hooked_repo symdir)"; mkdir -p "$TMP/shared"; ln -s "$TMP/shared" "$r/.claude"
git -C "$r" add .claude; git -C "$r" commit -q -m link
check "symlinked .claude: worktree add failed" add_worktree "$r" s_design
check_not "symlinked .claude: wrote into the shared directory" test -e "$TMP/shared/settings.local.json"
check_not "symlinked .claude: exclude was modified" grep -q 'settings.local.json' "$r/.git/info/exclude"
check "symlinked .claude: no notice" grep -qF "is a symlink" "$TMP/out.txt"

# 21. husky: point at the file the user edits, not the generated directory
reset_fake
r="$(new_repo husky)"; git -C "$r" config core.hooksPath .husky/_
setup_hook --design-hook "$r"
check "husky: .husky/post-checkout not named" grep -qF ".husky/post-checkout" "$TMP/out.txt"
check "husky: committed file not mentioned" grep -qF "committed" "$TMP/out.txt"

# 22. run directly: git variables are not passed on, and the hook cannot fail
ZERO=0000000000000000000000000000000000000000
reset_fake
r="$(new_repo direct)"; add_worktree "$r" d_design; wt="$r/../d_design"
(cd "$wt" && GIT_DIR="$(git rev-parse --git-dir)" GIT_WORK_TREE="$wt" "$HOOK" $ZERO) >/dev/null 2>&1
check "direct: claude inherited GIT_DIR" grep -qF "plugin list --json | GIT_DIR=unset" "$FAKE_LOG"
printf '[]\n' > "$FAKE_PLUGINS"
(cd "$wt" && "$HOOK" $ZERO >&-) 2>/dev/null; rc=$?
check "direct: failed when output could not be written" test "$rc" = 0

# 23. settings cannot be written (.claude is a committed file): reported, never fatal
reset_fake
r="$(hooked_repo blocked)"; echo x > "$r/.claude"; git -C "$r" add .claude; git -C "$r" commit -q -m file
check "blocked: worktree add failed" add_worktree "$r" b_design
check "blocked: not reported" grep -qF "could not set up" "$TMP/out.txt"
(cd "$r/../b_design" && source "$HOOK" && design_hook_main $ZERO) >/dev/null 2>&1; rc=$?
check "blocked: design_hook_main returned non-zero" test "$rc" = 0

# 24. a committed dangling symlink as the settings file is not written through
reset_fake
r="$(hooked_repo dangling)"; mkdir -p "$r/.claude"; ln -s "$TMP/dangling-target" "$r/$SETTINGS"
git -C "$r" add -f "$SETTINGS"; git -C "$r" commit -q -m link
check "dangling: worktree add failed" add_worktree "$r" l_design
check_not "dangling: wrote through the link" test -e "$TMP/dangling-target"

# 25. the message says where in the hook the line has to go
reset_fake
r="$(new_repo where)"; printf '#!/bin/sh\nexit 0\n' > "$r/.git/hooks/post-checkout"
setup_hook --design-hook "$r"
check "foreign: position not explained" grep -qF "shell hook, before any exit or exec" "$TMP/out.txt"

# 26. the other options do not need the hook file
mkdir -p "$TMP/nohook"; cp -R "$REPO_ROOT/platforms" "$REPO_ROOT/AGENTS.md" "$TMP/nohook/"
rm "$TMP/nohook/platforms/claude/hooks/post-checkout"
check "no hook file: --help failed" bash "$TMP/nohook/platforms/claude/setup.sh" --help
r="$(new_repo nohookproj)"
check "no hook file: --project failed" bash "$TMP/nohook/platforms/claude/setup.sh" --project "$r"

# 27. core.hooksPath: only a value leading elsewhere blocks the install
reset_fake
for v in .git/hooks absolute; do
    rm -rf "$TMP/samepath"; r="$(new_repo samepath)"; val="$v"; [ "$v" = absolute ] && val="$r/.git/hooks"
    git -C "$r" config core.hooksPath "$val"; setup_hook --design-hook "$r"
    check "hooksPath $v: not installed" test -x "$r/.git/hooks/post-checkout"
done
r="$(new_repo emptypath)"; git -C "$r" config core.hooksPath ""; setup_hook --design-hook "$r"
check_not "hooksPath empty: reported as installed" grep -qF "Installed the design hook" "$TMP/out.txt"
check "hooksPath empty: not explained" grep -qF "empty value" "$TMP/out.txt"
r="$(new_repo globalpath)"; git config --global core.hooksPath "$TMP/global-hooks"; setup_hook --design-hook "$r"
git config --global --unset core.hooksPath
check "hooksPath global: origin not shown" grep -qF "$GIT_CONFIG_GLOBAL" "$TMP/out.txt"
check "hooksPath global: scope not explained" grep -qF "every repository" "$TMP/out.txt"

# 28. a negation rule in .gitignore: warned, and the exclude entry is not repeated
reset_fake
r="$(hooked_repo negate)"; printf '!.claude/settings*.json\n' > "$r/.gitignore"
git -C "$r" add .gitignore; git -C "$r" commit -q -m negate
add_worktree "$r" a_design
check "negation: no warning" grep -qF "does not ignore" "$TMP/out.txt"
add_worktree "$r" b_design
check "negation: entry is duplicated" test "$(grep -c 'settings.local.json' "$r/.git/info/exclude")" = 1

# 29. sparse checkout: a committed settings file outside the cone is not recreated
reset_fake
r="$(hooked_repo sparse)"; mkdir -p "$r/.claude" "$r/src"; echo '{"mine":1}' > "$r/$SETTINGS"; echo x > "$r/src/f"
git -C "$r" add -f "$SETTINGS" src; git -C "$r" commit -q -m sparse; git -C "$r" sparse-checkout set src
add_worktree "$r" s_design
check_not "sparse: settings file was written" test -e "$r/../s_design/$SETTINGS"
check "sparse: worktree is not clean" test -z "$(git -C "$r/../s_design" status --porcelain)"

echo "passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
