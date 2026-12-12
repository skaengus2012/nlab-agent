# Plan: Install the claude-design launcher via setup (#43)

## Background
The `_design` worktree hook from #41 enabled the design plugin per folder. It reaches every session opened there, and has to be set up again per worktree. Claude Code can enable a plugin for one run with `--settings`, which writes nothing to disk.

## Decisions
- Revert PR #42 in one commit (hook, setup option, tests, docs, #41 spec).
- One launcher in `platforms/claude/bin/`: `claude-design`. A variant without permission prompts is left to the user as a shell alias of `claude-design --dangerously-skip-permissions`.
- It passes `--strict-mcp-config`: the plugin bundles MCP servers (Slack, Figma, ...) that the skills do not need. The flag is not limited to the plugin: the session gets no MCP server, the user's and the project's included, and `--mcp-config <file>` adds servers back. The skills still load.
- `setup.sh --design [BIN_DIR]` copies it, opt-in and outside `--all` and the default. The directory is the argument, else `$CLAUDE_DESIGN_BIN_DIR`, else `~/.local/bin`.
- Copy, not symlink: the launcher keeps working if this checkout moves. Run setup again to update.
- A file that does not carry the `# nlab-agent:claude-design` marker is never overwritten; setup warns and skips it.
- Nothing is written to `~/.claude` or any `settings*.json`.

## Verification
`bash tests/design-launchers.test.sh` uses temporary directories and a fake `claude`. It checks the installed files, the arguments the launcher passes to `claude`, running setup twice, a foreign file, the default directory, and `CLAUDE_DESIGN_BIN_DIR`.

## Out of scope
- The Claude desktop app cannot pass options; it keeps using a folder-scoped `settings.local.json`.
- Setup does not remove hooks that `--design-hook` installed, or the `settings.local.json` files the hook wrote. `README.md` lists the manual steps.
