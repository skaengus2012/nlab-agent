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
    echo "  --design [BIN_DIR]"
    echo "                  Install the claude-design launcher into BIN_DIR"
    echo "                  (default: \$CLAUDE_DESIGN_BIN_DIR, else ~/.local/bin). They start Claude Code with the"
    echo "                  design plugin enabled for that session only. Not part of --all or the default."
    echo "                  Example: ./setup.sh --design"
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

DESIGN_BIN_SRC="$PLATFORM_DIR/bin"

install_design_launchers() {
    local bin_dir="${1:-${CLAUDE_DESIGN_BIN_DIR:-$HOME/.local/bin}}" name target
    [ "$bin_dir" = / ] || bin_dir="${bin_dir%/}"
    mkdir -p "$bin_dir"
    for name in claude-design; do
        target="$bin_dir/$name"
        # a file setup did not write is never replaced
        if [ -e "$target" ] || [ -L "$target" ]; then
            if [ -L "$target" ] || ! grep -qs '^# nlab-agent:claude-design$' "$target"; then
                echo "⚠️  Skipped $target: it already exists and was not installed by this setup."
                continue
            fi
        fi
        cp "$DESIGN_BIN_SRC/$name" "$target"
        chmod +x "$target"
        echo "✅ Installed $target"
    done
    case ":$PATH:" in
        *":$bin_dir:"*) ;;
        *) echo "⚠️  $bin_dir is not on your PATH. Add it to run claude-design from any directory." ;;
    esac
}

# Parse Arguments
case "$1" in
    --global)
        link_global_skills
        ;;
    --project)
        link_project_instructions "${2:-.}"
        ;;
    --design)
        install_design_launchers "${2:-}"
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
    -*)
        echo "❌ Error: unknown option: $1 (see --help)" >&2
        exit 1
        ;;
    *)
        link_global_skills
        link_project_instructions "${1:-.}"
        ;;
esac

echo ""
echo "✨ Setup complete! Claude will now follow nlab-agent protocols."
