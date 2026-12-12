# nlab-agent - Multi-Agent Orchestration & Capabilities

This repository defines the core capabilities, operating protocols, and state-management rules for AI agents working on Android development and Product Management.

<operating_principles>
- **Plan before action**: Every complex task must begin with a structured plan (`create-plans`).
- **Evidence over assumptions**: Never claim completion without running verification (`verification-before-completion`).
- **Context preservation**: Keep the decision-making history intact using project memory.
- **Role-switching**: Seamlessly transition between PM (Strategic) and Developer (Tactical) perspectives.
- **Root-cause focus**: Use systematic debugging to find the source, not just fix the symptom.
</operating_principles>

<working_agreements>
- All implementation work must follow the TDD cycle when applicable.
- Code reviews must be rigorous and evidence-driven.
- Resolve ambiguity and align on specifications before starting high-effort tasks using `create-plans` and `brainstorming`.
- **Source of Truth**: The `skills/` directory is the primary source of truth. Always browse it to discover the latest tools.
</working_agreements>

<state_management>
nlab-agent uses the `.nlab/` directory for persistent state:
- `.nlab/state/` -- Mode state files (JSON).
- `.nlab/memory/` -- Project decision logs.
</state_management>

<model_resolution>
- **Strategic (PM/Arch)**: Use high-reasoning models (Opus-tier).
- **Tactical (Coding)**: Use balanced models (Sonnet-tier).
- **Verification (QA)**: Use fast models (Haiku-tier).
</model_resolution>

<skills>
The following is a high-level map of available skill categories. Check the `skills/` directory for the full list and latest documentation, because this map can lag behind it.

### 📝 PM & Planning
- `create-plans`, `brainstorming`, `create-gh-issue`

### 🛠 Engineering & Debugging
- `systematic-debugging`, `test-driven-development`

### 🛡 Quality & Workflow
- `requesting-code-review`, `receiving-code-review`, `verification-before-completion`, `resolve-merge-conflicts`
</skills>

<platforms>
nlab-agent supports multiple AI agent environments. Use the setup scripts in `platforms/` to initialize protocols for your specific agent.

### 🌌 Antigravity
- **Setup**: `./platforms/antigravity/setup.sh`
- **Focus**: Global skill integration and project protocols.

### 🤖 Claude Code
- **Setup**: `./platforms/claude/setup.sh`
- **Focus**: Project-level protocol recognition via `CLAUDE.md`.
- **Claude-only skills**: `platforms/claude/skills/` holds skills that need Claude-specific tools (e.g. `enter-worktree-on-claude-desktop`). Only this setup links them; other AI agents do not use them.
- **Design launchers**: `./platforms/claude/setup.sh --design` installs `claude-design` and `claude-design-yolo`, which enable the design plugin for one session only. See `README.md`.

### 💻 OpenAI Codex
- **Setup**: `./platforms/codex/setup.sh`
- **Focus**: Global skill integration and project-level protocol recognition via `CODEX.md`.
</platforms>

<cancellation>
Invoke cancellation protocols to clear agent state and preserve logs if a task is blocked.
</cancellation>
