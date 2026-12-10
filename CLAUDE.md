# Agentic Workflow

`stella.agentic.workflow` is a common framework for managing agentic workflows across
repositories (documentation structure, decisions, memories, plugins, hooks, workflow state), so
AI agents behave consistently across sessions and projects.

- **Other repos consume this one.** Prefer relative paths and self-describing files over
  absolute paths or host-specific assumptions.
- **The artifacts are the interface.** The layout and conventions of the files are what must
  stay stable.

## How to Behave

1. When a step doesn't need my input, keep going. Put status notes in the same message as your next action.
Stop and ask only when you can't continue without me, or before anything destructive: deleting data, force-pushing, or changing anything outside this repository.

2. Once you have answered something, treat that answer as done. Focus on what I'm asking now, and don't go back over an earlier answer unless I ask about it or point out a problem with it.

3. When you finish a change to a plugin (skills, hooks, injected context, scripts, templates, etc.), report how it changes token usage and performance in consuming repos. Say what is loaded into every session (injected context, skill names and descriptions), what loads only when a skill is invoked (its body), and any runtime cost added to hooks or scripts. Give rough before and after sizes.

## Project Structure

- `.claude-plugin/marketplace.json` — the `stella-agentic` plugin marketplace, listing every
  plugin under `plugins/`; `.claude/settings.json` enables them in this repo. Plugin and
  marketplace names must be kebab-case (no dots); the dotted form goes in `displayName`.
- `plugins/<name>/` — one plugin each; read its `README.md` before changing it.
  - `stella-agentic-workflow-docs` — the `docs/` structure: hooks, injected context, the
    `templates/docs/` scaffold, and the `docs-init`, `docs-doctor`, `docs-gc`, `docs-spec`,
    `docs-plan` skills.
  - `stella-agentic-workflow-sdlc` — the development lifecycle for AI agents: a track-based
    workflow (Small, Feature, Large) that a `SessionStart` hook deploys to
    `docs/stella-agentic-workflow-sdlc/` in consuming repos. Its `dependencies` require the
    docs plugin and, from `claude-plugins-official`, `commit-commands`,
    `claude-md-management`, and `feature-dev`.
- `docs/` — this repo's own instance of that structure.
- `actions/<name>/action.yml` — GitHub Actions for consuming repos' CI (e.g. `docs-doctor`
  runs `doctor-docs.sh`); this repo's own CI uses them too.
- `<plugin-name>.md` (root) — one visual map per plugin: Mermaid diagrams of its artifacts,
  session/context flow, and the files it manages; linked from the README's Plugins table.
- `stella-agentic-workflow-sdlc.html` (root) — a generated page showing how the workflow works
  and what reaches a session's context; `scripts/build-workflow-html.sh` builds it from the
  plugins' files.

## Conventions

- `templates/docs/` is the scaffold's source of truth; `init-docs.sh` only copies it,
  idempotently and without overwriting. Edit the templates, not the script.
- This repo's `docs/` scaffold (folder `README.md` prose and every `*.template.md`) must match
  `templates/docs/` byte-for-byte, so change both together. Records (`<PREFIX>-YYYYMMDD-slug.md`
  and their index lines) live only in `docs/`.
- Any change to a plugin's artifacts (manifest, hooks, skills, agents, commands, scripts,
  context, templates) updates its root `<plugin-name>.md` map in the same change. A new plugin
  ships its map, a row in the README's Plugins table, and its `marketplace.json` entry.
- Bump a plugin's `version` in its `plugin.json` in every change to that plugin: installs
  are cached by version, so an unbumped change never reaches consuming repos.
- Scripts run on Linux in CI and in Git Bash locally, so write portable bash and awk. Under
  `set -o pipefail`, avoid filters that stop reading early (`head`, awk's `exit`): they
  kill the writer on Linux only.
- A plugin's `dependencies` are listed identically in its `plugin.json` and its
  `marketplace.json` entry, and every other marketplace they name is in
  `allowCrossMarketplaceDependenciesOn` (otherwise the install silently skips them).
- `context/docs-structure.md` is injected into every session of every consuming repo: keep it a
  thin pointer. Record conventions belong in the folder `README.md`s.
- `stella-agentic-workflow-sdlc.html` is generated: never edit it. After any change to either
  plugin's hooks, handlers, injected context, skills, manifest or sdlc templates, run
  `bash scripts/build-workflow-html.sh` and commit the result (`checks.sh` fails otherwise).
- `templates/claude-md-block.md` is the managed block in every consuming repo's `CLAUDE.md`,
  also loaded in every session: keep it as short. This repo's `CLAUDE.md` carries it too
  (`doctor-docs.sh` checks it).
- The sdlc plugin's `workflow.md` is plugin-owned and rewritten at session start; `config.md`
  is repo-owned and never overwritten. Edit `templates/stella-agentic-workflow-sdlc/`, not a
  deployed copy, and copy `workflow.md` to this repo's `docs/stella-agentic-workflow-sdlc/`
  in the same change (byte-for-byte). What differs per repository goes in `config.md`.
  The template's first line carries the plugin version (`workflow v<version>`): bump it with
  `plugin.json` on every workflow change, since an older install never overwrites a newer copy.
  `context/dev-workflow.md` is injected into every session: at most 80 words.

## Tests

`bash scripts/checks.sh` runs every check (JSON validity, shellcheck, bootstrap idempotency,
hook behaviour, workflow deploy, doctor, scaffold diff, context word budgets, plugin visual
maps, generated workflow page, plugin dependencies). CI runs it on pushes to `main` and on
pull requests.

It needs `jq` and `shellcheck`. Without `jq`, the JSON, stop-hook, plan-mode and dependency
checks fail (15 of them): that is a missing tool, not a regression.

<!-- stella-agentic-workflow-docs:begin -->
<!-- Managed by the stella-agentic-workflow-docs plugin (docs-init adds it, docs-doctor refreshes it); edits inside this block are overwritten. -->
## Agentic docs

Decisions, specs, plans, memories, and learnings live in `docs/`: start from `docs/README.md`,
and read a folder's `README.md` before writing a record there.

- If the `docs-*` skills are not available, the `stella-agentic-workflow-docs` plugin is not
  installed for this checkout: follow the folder READMEs by hand, and tell the user to run
  `claude plugin marketplace add rochar/stella.agentic.workflow`, then
  `claude plugin install stella-agentic-workflow-docs@stella-agentic --scope project`.
- In plan mode, write the plan in the shape of `docs/plans/plan.template.md`; once it is
  approved, save it in `docs/plans/` with its index line before changing any code.
<!-- stella-agentic-workflow-docs:end -->
