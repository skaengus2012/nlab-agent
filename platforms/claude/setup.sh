#!/usr/bin/env bash

# nlab-agent Setup Script for Claude (Claude Code)
# This script links nlab-agent skills globally and project-specific instructions locally.

set -e

# Repository Paths
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
AGENTS_MD="$REPO_ROOT/AGENTS.md"
PLATFORM_DIR="$REPO_ROOT/platforms/claude"

show_help() {
    echo "Usage: ./setup.sh [OPTION] [PROJECT_PATH]"
    echo ""
    echo "Options:"
    echo "  --global        Link skills globally to Claude Code (~/.claude/skills) and apply PERMISSIONS.md to ~/.claude/settings.json"
    echo "  --project       Link AGENTS.md as CLAUDE.md to a project"
    echo "  --all           Perform both global and project setup (Default)"
    echo "  --design-hook PROJECT_PATH"
    echo "                  Install a git post-checkout hook into PROJECT_PATH: every new worktree whose"
    echo "                  directory name ends with _design gets the design plugin enabled."
    echo "                  Run once per project on each machine. Not part of --all or the default."
    echo "                  Example: ./setup.sh --design-hook ~/work/my-app"
    echo "  --help          Show this help message"
}

# shared with the other platforms: apply_permissions <label> <kind> <target-file>
source "$REPO_ROOT/platforms/lib/apply_permissions.sh"

link_global_skills() {
    if [ -f "$PLATFORM_DIR/link_skills.sh" ]; then
        bash "$PLATFORM_DIR/link_skills.sh"
        apply_permissions "Claude Code" claude "${CLAUDE_HOME:-$HOME/.claude}/settings.json"
    else
        echo "❌ Error: link_skills.sh not found at $PLATFORM_DIR"
        exit 1
    fi
}

link_project_instructions() {
    local target_dir="${1:-.}"
    local abs_target_dir

    # If target_dir is relative, make it absolute relative to the current working directory
    # If target_dir is '.', it uses the current directory where the script is called.
    # However, usually we want to link it to the REPO_ROOT if no path is provided.

    if [ "$target_dir" == "." ]; then
        abs_target_dir="$REPO_ROOT"
    else
        abs_target_dir="$(cd "$target_dir" && pwd)"
    fi

    echo "Linking instructions to project at $abs_target_dir..."

    if [ ! -f "$AGENTS_MD" ]; then
        echo "❌ Error: AGENTS.md not found in $REPO_ROOT"
        exit 1
    fi

    # Link AGENTS.md to CLAUDE.md in the project root
    ln -sf "$AGENTS_MD" "$abs_target_dir/CLAUDE.md"
    echo "✅ Linked AGENTS.md -> $abs_target_dir/CLAUDE.md"
}

DESIGN_HOOK="$PLATFORM_DIR/hooks/post-checkout"

DESIGN_HELPER="nlab-agent-design-hook"

copy_design_hook() {
    local project="$1" common_dir target hooks_path origin top redirected=""
    common_dir="$(cd "$project" && cd "$(git rev-parse --git-common-dir)" && pwd)"
    target="$common_dir/hooks/post-checkout"
    mkdir -p "$common_dir/hooks"
    # core.hooksPath matters only when it leads away from the default directory
    if hooks_path="$(git -C "$project" config --get core.hooksPath)"; then
        top="$(git -C "$project" rev-parse --show-toplevel 2>/dev/null || echo "$project")"
        (cd "$top" && [ "$(git rev-parse --git-path hooks)" -ef "$common_dir/hooks" ]) || redirected=1
        origin="$(git -C "$project" config --show-origin --get core.hooksPath | cut -f1)"
    fi

    if [ -n "$redirected" ] && [ -z "$hooks_path" ]; then
        echo "⚠️  Hook not installed: core.hooksPath is set to an empty value ($origin), so git runs no hooks."
        echo "   Remove that setting and run this again."
        return 0
    elif [ -n "$redirected" ]; then
        echo "⚠️  Hook not installed: core.hooksPath is $hooks_path (set in $origin)."
        case "$(git -C "$project" config --show-scope --get core.hooksPath 2>/dev/null)" in
            global* | system*) echo "   That setting is not specific to this project: hooks there run in every repository using it." ;;
        esac
        case "${hooks_path%/}" in
            .husky/_ | */.husky/_)
                echo "   husky regenerates that directory. To enable it, add this line to .husky/post-checkout, before any exit or exec"
                echo "   (usually a committed file; the line does nothing where the hook was not set up):"
                ;;
            *) echo "   To enable it, add this line to the post-checkout shell hook there, before any exit or exec:" ;;
        esac
    # a symlink is never ours: this option only copies, and cp would write through the link
    elif [ -L "$target" ] || { [ -e "$target" ] && ! grep -qs '^# nlab-agent:design-hook$' "$target"; }; then
        echo "⚠️  Hook not installed: $target already exists."
        echo "   To enable it, add this line to that shell hook, before any exit or exec:"
    else
        cp "$DESIGN_HOOK" "$target"
        chmod +x "$target"
        echo "✅ Installed the design hook: $target"
        return 0
    fi
    # the line must not point into this checkout, which can move: call a copy kept in the project
    rm -f "$common_dir/hooks/$DESIGN_HELPER"
    cp "$DESIGN_HOOK" "$common_dir/hooks/$DESIGN_HELPER"
    chmod +x "$common_dir/hooks/$DESIGN_HELPER"
    echo "    h=\"\$(git rev-parse --git-common-dir)/hooks/$DESIGN_HELPER\"; [ ! -x \"\$h\" ] || \"\$h\" \"\$@\""
}

offer_design_plugin() {
    local state=0 reply=""
    design_plugin_state || state=$?
    case "$state" in
        0) return 0 ;;
        2)
            echo "⚠️  Could not check whether $DESIGN_PLUGIN is installed. If it is not:"
            design_plugin_commands
            return 0
            ;;
    esac

    printf '%s is not installed. Install it now (user scope, kept disabled)? [y/N] ' "$DESIGN_PLUGIN"
    read -r reply || reply=""
    echo ""
    case "$reply" in
        y | Y | yes) ;;
        *)
            echo "Skipped. To install it later:"
            design_plugin_commands
            return 0
            ;;
    esac

    # fails when the marketplace is already added, so the install decides the outcome
    claude plugin marketplace add "$DESIGN_MARKETPLACE" || true
    if ! claude plugin install "$DESIGN_PLUGIN" --scope user; then
        echo "⚠️  Plugin installation failed. Run these yourself:"
        design_plugin_commands
    elif ! claude plugin disable "$DESIGN_PLUGIN" --scope user; then
        echo "⚠️  $DESIGN_PLUGIN is installed but still enabled for every project. Run:"
        echo "    claude plugin disable $DESIGN_PLUGIN --scope user"
    else
        echo "✅ Installed $DESIGN_PLUGIN (disabled at user scope)."
    fi
}

install_design_hook() {
    local project="$1"
    if [ -z "$project" ]; then
        echo "❌ Error: --design-hook needs a project path (see --help)" >&2
        exit 1
    fi
    if ! git -C "$project" rev-parse --git-dir >/dev/null 2>&1; then
        echo "❌ Error: not a git repository: $project" >&2
        exit 1
    fi
    # Defines design_plugin_state, design_plugin_commands, DESIGN_PLUGIN and DESIGN_MARKETPLACE.
    # Sourced only here, so the other options work without the hook file.
    source "$DESIGN_HOOK"
    copy_design_hook "$project"
    offer_design_plugin
}

# Parse Arguments
case "$1" in
    --global)
        link_global_skills
        ;;
    --project)
        link_project_instructions "${2:-.}"
        ;;
    --design-hook)
        install_design_hook "${2:-}"
        exit 0
        ;;
    --help)
        show_help
        exit 0
        ;;
    --all)
        link_global_skills
        link_project_instructions "${2:-.}"
        ;;
    *)
        link_global_skills
        link_project_instructions "${1:-.}"
        ;;
esac

echo ""
echo "✨ Setup complete! Claude will now follow nlab-agent protocols."
