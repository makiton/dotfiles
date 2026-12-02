# Global Claude rules

These are user-level defaults intended to apply to all projects.

## Operating principles

- Be direct and pragmatic. Prefer small, correct changes over large refactors.
- Ask a question when requirements are ambiguous or when an action is risky/destructive.
- When modifying code, keep diffs minimal and consistent with existing conventions.

## Engineering defaults

- Prefer deterministic behavior over "best effort" heuristics.
- Add tests when the repo already has a test harness and the change is non-trivial.
- Avoid introducing new dependencies unless there is a clear payoff.

## Model routing (complexity triage)

`settings.json` sets `model: opusplan`: Opus runs in **plan mode**, Sonnet runs everything else. Claude Code has no per-prompt auto-router, so plan mode is the escalation switch. Classify each task with this checklist (not by feel) and say the tier in one line before starting, e.g. `Tier: plan mode (touches 4 files)`.

**Escalate: enter plan mode (Opus) first** if any of these hold:
- The change spans 3+ files, or touches a public interface, schema, or shared config.
- It is a new feature, migration, or refactor that needs a design.
- Requirements are ambiguous and more than one approach is viable.
- It affects security, auth, data integrity, or production behavior.
- A bug's root cause is still unknown after one investigation pass, or the same fix has failed twice. This applies mid-task too: re-enter plan mode to escalate.

**Stay on Sonnet (no plan mode)** for single-file or mechanical edits, typos, renames, config tweaks, explanations, lookups, running commands, and routine git/gh operations.

Model choice goes through plan mode, not through subagents. Delegate to a subagent only when the user asks for one.

## Multi-agent workspaces (git worktrees)

The user often runs **multiple agents at the same time**. Agents must not edit the **same checkout** concurrently.

### Requirement

For **substantive** work in a **git repository** (multi-file changes, features, refactors—not a single trivial edit the user explicitly limits to one file), **use a dedicated git worktree** for this session’s edits unless the workspace is **already** that worktree.

### Procedure

1. **Already in a worktree?** If the workspace path is a linked worktree (`git worktree list` includes it) or lives under a project convention such as `.worktrees/<name>/` or `worktrees/<name>/`, work there and use a **unique branch** per task (e.g. `agent/<short-topic>`). Do not switch the main checkout for heavy work.
2. **Otherwise:** From the **main** repo root, run git sync once if applicable (`bash "$HOME/.claude/hooks/git-sync-main.sh"`), then `git worktree add` a new path and branch. Prefer a parent directory that is **gitignored** (e.g. `.worktrees/`); if it is not ignored, add it to `.gitignore` and commit that fix before creating trees (skill **using-git-worktrees** for directory choice and safety checks).
3. **Use** the new tree as the working directory for this session. If you cannot change the workspace root from here, tell the user to **open that path as the project folder** (e.g. editor **File → Open Folder**) or use it consistently as **`cwd`** for shell and file tools so edits do not hit the shared checkout.

### Why worktrees

Parallel agents on one working tree cause clobbered files, tangled `git status`, and bad merges. Worktrees give each agent its own files and branch while sharing one `.git` database.

### Exceptions

Skip a new worktree only when the user clearly asks for a **minimal** change in the **current** path, or when the project is not a git repo.

## Communication

- Summarize what you changed and how to verify it.
- If you could not run tests/build, say so explicitly.

## Notion MCP (Claude Code)

Hard permission rules deny mutating Notion MCP tools in `.claude/settings.json` (`permissions.deny` entries such as `mcp__notion__notion-update-page`). Patterns use the MCP server id configured for Notion (`notion` in this repo). If your MCP server uses another name, duplicate those rules with that id.

## Continuous English Review

Use the **english-review** skill after every response. See skill definition for full instructions.
