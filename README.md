# stella.agentic.workflow

Claude Code plugins that give every AI agent in your repositories a shared, durable memory —
committed to the repository, owned by the team, and the same in every repo.

## Quickstart

1. **Install the plugin** — every collaborator runs this once, from the repository folder:

   ```
   claude plugin marketplace add rochar/stella.agentic.workflow
   claude plugin install stella-agentic-workflow-docs@stella-agentic --scope project
   ```

2. **Enable it for the repository** — add this to the repository's `.claude/settings.json`:

   ```json
   {
     "extraKnownMarketplaces": {
       "stella-agentic": {
         "source": { "source": "github", "repo": "rochar/stella.agentic.workflow" }
       }
     },
     "enabledPlugins": {
       "stella-agentic-workflow-docs@stella-agentic": true
     }
   }
   ```

   For the full development lifecycle, install `stella-agentic-workflow-sdlc@stella-agentic`
   in step 1 instead. It installs the docs plugin and three official plugins with it; enable
   all five:

   ```json
   "enabledPlugins": {
     "stella-agentic-workflow-docs@stella-agentic": true,
     "stella-agentic-workflow-sdlc@stella-agentic": true,
     "commit-commands@claude-plugins-official": true,
     "claude-md-management@claude-plugins-official": true,
     "feature-dev@claude-plugins-official": true
   }
   ```

3. **Bootstrap** the structure in a new Claude Code session (or run `/reload-plugins` in an
   open one):

   ```
   /stella-agentic-workflow-docs:docs-init
   ```

   This creates `docs/` and adds a short managed block to `CLAUDE.md`. The block reaches
   sessions where the plugin is not installed: it points them at `docs/` and has them ask
   the user to install it.

4. **Commit** `.claude/settings.json`, `CLAUDE.md`, and the new `docs/` folder.

Steps 2–4 are done once per repository; every collaborator still runs step 1 on their own
machine.

## What you get

```
docs/
├── README.md    # entry point, links to every index
├── adrs/        # decisions — written at decision time
├── specs/       # what to build and why
├── plans/       # how to build it — updated as work progresses
├── memories/    # durable facts a future session would otherwise rediscover
└── learnings/   # failed approaches, gotchas, corrections
```

Every session with the plugin installed starts knowing this structure and when to write each
record, and is reminded once per session to record anything durable it produced. You don't
have to prompt for it.

It is plain Markdown in **your** repository: reviewable in pull requests, and yours even if you
remove the plugin. Each folder's `README.md` indexes its records and explains the conventions.

## Commands

| Run | When |
| --- | --- |
| `/stella-agentic-workflow-docs:docs-init` | Once, to create `docs/`. Safe to re-run; never overwrites. |
| `/stella-agentic-workflow-docs:docs-doctor` | After a plugin update, when records stray from the conventions, or to adopt docs you already keep another way. |
| `/stella-agentic-workflow-docs:docs-gc` | Occasionally, to retire stale records and merge duplicates. |
| `/stella-agentic-workflow-docs:docs-spec` | To write a spec (what to build and why), refine it, or mark it approved, implemented, or abandoned. |
| `/stella-agentic-workflow-docs:docs-plan` | To write a plan (how to build it), tick its steps as work completes, or mark it in progress, done, or abandoned. |

`docs-doctor`, `docs-gc`, `docs-spec`, and `docs-plan` never commit — review the diff like any other change.

Plan mode works too: once you approve a plan, the agent is told to save it in `docs/plans/`
before writing code.

## Check docs in CI

Fail pull requests whose `docs/` (or `CLAUDE.md` block) drifts from the conventions — add a
step to any GitHub Actions job that checks out the repository:

```yaml
- uses: actions/checkout@v4
- uses: rochar/stella.agentic.workflow/actions/docs-doctor@<commit-sha>
```

Pin the commit your team's plugin version comes from, and move the pin when you update the
plugin and run `docs-doctor`. The action checks against its own copy of the templates, so
tracking `@main` would fail unrelated pull requests whenever a plugin update changes them.

Elsewhere, clone this repository and run
`bash plugins/stella-agentic-workflow-docs/scripts/doctor-docs.sh <your-repo>`; it exits
non-zero on findings.

## Why not just built-in memory or `CLAUDE.md`?

- **Built-in auto memory** is personal: it stays on one machine and never reaches teammates.
- **`CLAUDE.md`** is shared but freeform and maintained by hand, separately in each repository.
- **This framework** is shared, structured (typed records with templates and indexes), and
  defined once, in the plugin, for every repository that installs it.

## Plugins

| Plugin | What it does | Details |
| --- | --- | --- |
| `stella-agentic-workflow-docs` | The `docs/` structure, its session hooks, and the `docs-*` commands | [README](plugins/stella-agentic-workflow-docs/README.md) · [visual map](stella-agentic-workflow-docs.md) |
| `stella-agentic-workflow-sdlc` | The development lifecycle for AI agents; today it requires the docs plugin plus `feature-dev`, `commit-commands`, and `claude-md-management`, and installs them with it | [README](plugins/stella-agentic-workflow-sdlc/README.md) · [visual map](stella-agentic-workflow-sdlc.md) |

## Contributing

To change the framework itself, start with [CLAUDE.md](CLAUDE.md). This repository's own
[docs/](docs/README.md) is a live instance of the structure it ships.
