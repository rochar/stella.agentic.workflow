---
id: ADR-20261209-dev-workflow-plugin
status: accepted # proposed | accepted | rejected | superseded
date: 2026-12-09
superseded-by:
scope: plugins/stella-agentic-workflow-sdlc, docs/stella-agentic-workflow-sdlc in consuming repos
summary: The dev workflow is its own plugin, built on official plugins; workflow.md is plugin-owned, config.md repo-owned
---
## Context
Repositories that use the docs plugin each wrote the same development workflow into their own
`CLAUDE.md` (tracks, the `feature-dev` chain, tests, close-out), so it drifted between them and
none of them got improvements. The workflow needs one definition, and each repository still
needs a place for what is its own: test commands, CI, extra triggers.
Rejected: putting it in the docs plugin (a repo may want the `docs/` structure without this
workflow); a custom orchestrator with its own planner, reviewers and implementer agents
(duplicates `feature-dev`, `/simplify` and `/code-review`, and costs far more per change);
injecting the whole workflow into every session (about 1,000 words paid by sessions that
change no code); a managed block in `CLAUDE.md` (the same cost, in every session).

## Decision
The workflow ships in a second plugin, `stella-agentic-workflow-sdlc`, which declares the docs
plugin and the official plugins it drives as `dependencies`. Its `SessionStart` hook injects a
pointer of at most 80 words and deploys two files to `docs/stella-agentic-workflow-sdlc/`,
only where the docs framework is bootstrapped (`docs/README.md` and the `adrs`, `specs` and
`plans` READMEs exist): `workflow.md`, stamped with the plugin version and rewritten whenever
it differs from the plugin's copy unless a newer version wrote it, and `config.md`, created
once and never overwritten. `config.md` wins where the
two disagree.

Binds: change the workflow in the plugin's `templates/`, never in a deployed copy, and bump
the plugin version and the template's stamp with it; anything
that differs per repository goes in `config.md`, not in `workflow.md`; the docs plugin leaves
`docs/stella-agentic-workflow-*/` folders alone.
