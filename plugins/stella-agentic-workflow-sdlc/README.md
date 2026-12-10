# stella.agentic.workflow.sdlc

A Claude Code plugin that defines the software development lifecycle (SDLC) for AI agents:
one track-based workflow, from spec to close-out, that each repository adapts in a file of its
own, and the set of plugins the workflow is built on.

Plugin name (kebab-case, as required by Claude Code): `stella-agentic-workflow-sdlc`.

Visual overview: [stella-agentic-workflow-sdlc.md](../../stella-agentic-workflow-sdlc.md).

## What it does

Every session in a repository that uses the plugin is told, in about 70 words, to read the
repository's workflow before changing code and to propose a track. The workflow itself is two
files the plugin deploys to `docs/stella-agentic-workflow-sdlc/`:

| File | Owner | What it holds |
| --- | --- | --- |
| `workflow.md` | The plugin. Rewritten at session start whenever it differs from the plugin's copy, unless a newer plugin version wrote it. | The workflow, with a Mermaid diagram |
| `config.md` | The repository. Created once, never overwritten. | The test suites (which files trigger each, where and how to run it), how to follow CI, extra Large-track triggers, any override. It wins where the two disagree. |

### The workflow

| Track | When | Chain |
| --- | --- | --- |
| **Small** | Bug fix, tweak, or a change in one area with no design choice | Implement → affected tests → `/code-review medium` → fix → commit |
| **Feature** (default) | New behaviour inside the existing architecture | `/feature-dev:feature-dev` → plan saved with `docs-plan` → implement → `/simplify` → `/code-review high` → fix → build and all tests → commit |
| **Large** | Acceptance criteria need agreeing first, multi-session work, or work that touches an ADR | Three questions that challenge the idea, `docs-spec` and the user's approval, then the Feature chain, with `/code-review xhigh`, and `/security-review` before the push |

`workflow.md` also covers: proposing the track and when to skip that; continuing a plan that
already exists; moving work up a track when it outgrows its own; four changes to how
`feature-dev` runs (read the ADRs first, don't re-ask what the spec settles, save the design as
a plan before coding, `/simplify` and `/code-review` in place of its Quality Review phase);
close-out after CI, with the two events that always leave a learning; a comment rule (why, not what); and the docs rules every track follows. The template is
[`templates/stella-agentic-workflow-sdlc/workflow.md`](templates/stella-agentic-workflow-sdlc/workflow.md).

### Deployment

The `SessionStart` hook ([`hooks-handlers/session-start.sh`](hooks-handlers/session-start.sh))
prints [`context/dev-workflow.md`](context/dev-workflow.md) and runs
[`scripts/deploy-workflow.sh`](scripts/deploy-workflow.sh):

- **Only where the docs framework is set up** (`docs/README.md` and the `adrs`, `specs` and `plans` READMEs exist). Elsewhere the hook prints one line pointing at
  `/stella-agentic-workflow-docs:docs-init` and creates nothing, so a repository that merely
  has the plugin enabled gets no stray `docs/` folder.
- **Quiet when up to date.** It reports only files it created or rewrote. Line endings are
  ignored in the comparison.
- **A new `config.md` section is announced, not written.** When a plugin update adds a
  section to the template, the session is told which one the repository's file lacks, each
  session until it is there. A section emptied on purpose still counts if its heading stays.
- **A hand edit of `workflow.md` is undone** at the next session start, with a note. Put the
  change in `config.md`.
- **Never through a symbolic link.** A `workflow.md` that is a link, or whose folder is one,
  is not written, and a `config.md` that is one is left as it is: a link checked out with a
  repository could point anywhere.
- **A failed deploy is said in the session.** The pointer is kept and one `NOTE:` line
  follows it, since the files it names may be missing or outdated.
- **In this plugin's own repository** (one that holds
  `plugins/stella-agentic-workflow-sdlc/templates/`), the working tree's templates are
  deployed instead of the installed copy, so a session start does not undo a template edit
  that is not released yet. Templates there that are symbolic links are not read.

Run the script by hand with `bash scripts/deploy-workflow.sh <repo>`.

## Required plugins

| Required plugin | Marketplace | Lifecycle stage it serves |
| --- | --- | --- |
| `stella-agentic-workflow-docs` | `stella-agentic` (this one) | Specs, plans, decisions, memories, learnings in `docs/` |
| `feature-dev` | `claude-plugins-official` | Build: guided feature development with explorer, architect, and reviewer agents |
| `commit-commands` | `claude-plugins-official` | Ship: commit, push, and open a pull request |
| `claude-md-management` | `claude-plugins-official` | Maintain: audit and revise `CLAUDE.md` |

`/simplify` and `/code-review` are built into Claude Code and need no plugin.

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

Then bootstrap `docs/` with `/stella-agentic-workflow-docs:docs-init` (see the
[repository README](../../README.md#quickstart)), start a new session so the two workflow
files are created, fill in `config.md`, and commit them. The session that creates them
offers to fill in `config.md` from what it finds (test suites from `CLAUDE.md` and the project
files, CI from the workflow files), showing you the result first, and to link `workflow.md` from the root `README.md`, so people find the workflow; the
link is recommended, and the plugin never edits the README itself.
