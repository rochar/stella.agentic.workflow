# stella.agentic.workflow.sdlc

A Claude Code plugin that defines the software development lifecycle (SDLC) for AI agents:
one workflow — spec → plan → build → review → commit — and the set of plugins every
repository needs to follow it.

Plugin name (kebab-case, as required by Claude Code): `stella-agentic-workflow-sdlc`.

Visual overview: [stella-agentic-workflow-sdlc.md](../../stella-agentic-workflow-sdlc.md).

## What it does

This version is a skeleton. It ships a manifest and nothing else: no hooks, no injected
context, no skills. Its one job today is to make sure the tools the lifecycle is built on are
installed together.

| Required plugin | Marketplace | Lifecycle stage it serves |
| --- | --- | --- |
| `stella-agentic-workflow-docs` | `stella-agentic` (this one) | Specs, plans, decisions, memories, learnings in `docs/` |
| `feature-dev` | `claude-plugins-official` | Build: guided feature development with explorer, architect, and reviewer agents |
| `commit-commands` | `claude-plugins-official` | Ship: commit, push, and open a pull request |
| `claude-md-management` | `claude-plugins-official` | Maintain: audit and revise `CLAUDE.md` |

The workflow itself (stages, gates, and which tool drives each) comes in later versions; see
`docs/plans/PLAN-20260930-add-dev-workflow-plugin.md` in this repository.

## How the requirement is enforced

The four plugins are declared as `dependencies`, in both
[`.claude-plugin/plugin.json`](.claude-plugin/plugin.json) and this plugin's entry in the
marketplace's [`marketplace.json`](../../.claude-plugin/marketplace.json):

- **Installing this plugin installs them.** `claude plugin install`, `/reload-plugins`, and
  plugin updates all install a declared dependency that is missing.
- **Without them it does not load.** If a dependency is uninstalled or disabled, Claude Code
  reports `Dependency "<name>" is not installed` (or `is disabled`) for this plugin in
  `claude plugin list` instead of loading it.
- **The cross-marketplace ones need an allowlist.** Claude Code installs a dependency from
  another marketplace only when the marketplace that hosts the dependent plugin lists it in
  `allowCrossMarketplaceDependenciesOn`; `marketplace.json` lists `claude-plugins-official`.
  The dependencies are repeated in the marketplace entry so that a missing allowlist refuses
  the install with an error, rather than installing this plugin without them.

Keep the two dependency lists identical; `scripts/checks.sh` fails when they differ or when a
dependency's marketplace is not on the allowlist.

## Installation

```
claude plugin marketplace add rochar/stella.agentic.workflow
claude plugin install stella-agentic-workflow-sdlc@stella-agentic --scope project
```

The second command installs the four required plugins as well; every collaborator runs both
once per clone. The repository's `.claude/settings.json` enables all five, so the set is
visible there and an install leaves no uncommitted change:

```json
{
  "enabledPlugins": {
    "stella-agentic-workflow-docs@stella-agentic": true,
    "stella-agentic-workflow-sdlc@stella-agentic": true,
    "commit-commands@claude-plugins-official": true,
    "claude-md-management@claude-plugins-official": true,
    "feature-dev@claude-plugins-official": true
  }
}
```

See the [repository README](../../README.md#quickstart) for the marketplace entry and for
bootstrapping `docs/`.
