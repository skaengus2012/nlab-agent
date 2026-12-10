# nlab-agent

Multi-agent orchestration protocols and platform-agnostic AI skills designed for AI coding assistants (Google Antigravity, Claude Code, OpenAI Codex, etc.).

## Project Structure

- `AGENTS.md`: Multi-agent orchestration rules, operating principles, and protocol definitions.
- `skills/`: Platform-agnostic AI skill definitions (Markdown with YAML frontmatter).
- `platforms/`: Platform-specific setup scripts and configurations (`antigravity`, `claude`, `codex`).
- `PERMISSIONS.md`: Tool execution permissions configuration for agent automation.
- `CONTRIBUTING.md`: Development guidelines and commit conventions.

## Supported Platforms & Installation

Run the setup script corresponding to your agent environment:

### 🌌 Antigravity

Links skills globally (`~/.gemini/antigravity/skills/`), configures permissions, and sets up project protocols:

```bash
# Full setup (global skills + project protocols)
./platforms/antigravity/setup.sh

# Or global only
./platforms/antigravity/setup.sh --global

# Or link to a specific project directory
./platforms/antigravity/setup.sh --project /path/to/project
```

### 🤖 Claude Code

Links skills globally (`~/.claude/skills/`), applies the permission rules of `PERMISSIONS.md` to `~/.claude/settings.json`, and links `AGENTS.md` as `CLAUDE.md` to establish project protocols for Claude Code:

```bash
# Link to current repository root (default)
./platforms/claude/setup.sh

# Or link to a specific project directory
./platforms/claude/setup.sh --project /path/to/project
```

Skills under `platforms/claude/skills/` are Claude-only (e.g. `enter-worktree-on-claude-desktop`, which needs the Claude desktop app). They are linked only by this setup; other AI agents do not use them.

#### Design plugin in `_design` worktrees (optional)

Use this when some git worktrees of a project are only for design work. After a one-time setup, every new worktree whose directory name **ends with `_design`** has the `design@knowledge-work-plugins` plugin enabled from the start.

```bash
# once per project, on each machine
./platforms/claude/setup.sh --design-hook /path/to/project

# then, in that project (agents: name the worktree directory accordingly)
git worktree add ../my-feature_design -b my-feature
```

- **What is installed**: a copy of `platforms/claude/hooks/post-checkout` in the project's git hooks. Run the command again to update it. It is not part of `--all` or the default setup.
- **What the hook does**: writes `.claude/settings.local.json` in the new worktree and, unless git already ignores it, adds it to `.git/info/exclude` (it warns if a `.gitignore` negation rule overrides that). An existing settings file is left as is, and nothing is written when `.claude` is a symlink. No committed file changes.
- **Name rule**: only the directory name counts, not the branch. `feature_design` works; `feature_design_v2` and `feature-design` do not.
- **Not covered**: worktrees that already exist, new clones, and `git worktree add --no-checkout`.
- **Plugin not installed**: setup asks whether to install it (and keeps it disabled at user scope); the hook only prints the commands, which are:
  ```bash
  claude plugin marketplace add anthropics/knowledge-work-plugins
  claude plugin install design@knowledge-work-plugins --scope user
  claude plugin disable design@knowledge-work-plugins --scope user
  ```
- **Existing hooks**: a `post-checkout` hook of your own, or a `core.hooksPath` that leads elsewhere (e.g. husky), is left untouched. Setup copies the hook to `.git/hooks/nlab-agent-design-hook` instead and prints a line that calls it, for you to add to your hook (for husky, `.husky/post-checkout`, which is usually committed). The line does nothing when that file is absent.
- **Remove**: delete the `post-checkout` file that setup installed in the project's `.git/hooks/`. If you added the line to a hook of your own, remove only that line, then delete `.git/hooks/nlab-agent-design-hook`. Settings files already written stay in their worktrees.

### 💻 OpenAI Codex

Links skills globally (`~/.codex/skills/`), writes the permission rules of `PERMISSIONS.md` to `~/.codex/rules/nlab-agent.rules`, and creates `CODEX.md` in the target project:

```bash
# Full setup (global skills + project CODEX.md)
./platforms/codex/setup.sh

# Or global only
./platforms/codex/setup.sh --global

# Or link to a specific project directory
./platforms/codex/setup.sh --project /path/to/project
```

### Permission settings written by setup

The global step of each setup script applies the `auto-allow` and `prompt-required` blocks of [PERMISSIONS.md](PERMISSIONS.md) to your user-level settings, so they affect every project the agent works in. That file lists what each platform receives.

- **Claude Code**: entries are added to `permissions.allow` and `permissions.ask` in `~/.claude/settings.json` (or `$CLAUDE_HOME/settings.json`). Your other settings and rules are kept and nothing is removed. A settings file that is not valid JSON is left untouched and setup prints a warning.
- **Codex**: `~/.codex/rules/nlab-agent.rules` (or `$CODEX_HOME/rules/`) is rewritten on every run. Codex treats `allow` as "run outside the sandbox without prompting", so review the `auto-allow` list before running setup.
- **Undo**: for Codex delete the rules file. For Claude Code remove the rules that setup added from `~/.claude/settings.json`; setup does not track which entries are its own.

## Available Skills

| Category | Skills | Description |
| :--- | :--- | :--- |
| **📝 PM & Planning** | `create-plans`, `brainstorming`, `create-gh-issue`, `create-gh-issue-analysis-report` | Task planning, architecture exploration, issue creation, and requirements analysis reports from GitHub issues. |
| **🛠 Engineering & Debugging** | `systematic-debugging`, `test-driven-development` | Hypothesis-driven root-cause debugging and TDD cycles. |
| **🛡 Quality & Workflow** | `requesting-code-review`, `receiving-code-review`, `verification-before-completion` | Evidence-based code reviews and pre-completion verification. |

## Adding New Skills

1. Create a new directory under `skills/<skill-name>/`.
2. Add a `SKILL.md` file with YAML frontmatter (`name`, `description`) and detailed workflow instructions.
3. Run the setup script for your platform to link the new skill.

## Contributing

Please review [CONTRIBUTING.md](CONTRIBUTING.md) before making changes. Commit subjects use the repository convention:

```text
Implement/Fix/Chore IssueNumber - Description
```
