---
id: ADR-20261127-managed-claude-md-block
status: accepted # proposed | accepted | rejected | superseded
date: 2026-11-27
superseded-by:
scope: plugins/stella-agentic-workflow-docs (templates/claude-md-block.md, init-claude-md.sh, doctor-docs.sh, hooks)
summary: The docs plugin owns a marked block in each consuming repo's CLAUDE.md, for sessions where it is not loaded
---
## Context
A consuming repo reported a session where the plugin was enabled in `.claude/settings.json`
but not installed on that machine: no hook ran and no `docs-*` skill was listed, so the agent
never learned the `docs/` conventions and kept a plan-mode plan out of `docs/plans/`. A plugin
that is not loaded cannot warn about itself; the repo's `CLAUDE.md` is the one file every
session loads.
Rejected: a `docs-doctor` check or a hook warning (both need the plugin loaded); only
suggesting a `CLAUDE.md` link in `docs-init` (hand-maintained, drifts, never refreshed);
growing `context/docs-structure.md` (it is not injected when the plugin is not loaded, and
its 200-word budget is nearly spent).

## Decision
The plugin keeps one block in the consuming repo's `CLAUDE.md` (or `.claude/CLAUDE.md` when
only that exists), between `<!-- stella-agentic-workflow-docs:begin -->` and `:end -->`
markers, with the content of `templates/claude-md-block.md`. `init-claude-md.sh` (run by
`docs-init`) adds it, never replacing an existing one; `doctor-docs.sh` reports it missing or
outdated as scaffold findings and `--fix` rewrites it wholesale; the `SessionStart` hook notes
when it is not current. Text between the markers is plugin-owned; everything outside them is
never touched. Plan-mode guidance is enforced by a `PostToolUse` hook on `ExitPlanMode`, not
by more always-injected text.

Binds: changes to the block go through `templates/claude-md-block.md`, kept as short as the
injected context; this repo's `CLAUDE.md` carries the current block.
