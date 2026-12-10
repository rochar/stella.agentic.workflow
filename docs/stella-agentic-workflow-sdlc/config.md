# Development workflow: this repository's configuration

This file belongs to the repository: the `stella-agentic-workflow-sdlc` plugin creates it once
and never overwrites it. It adapts [`workflow.md`](workflow.md), which the plugin owns and
rewrites, to this repository; where the two disagree, this file wins.

## Large-track triggers

Kinds of work that always take the Large track here, on top of the general ones in
`workflow.md` (for example: a new integration, a database migration).

- A new plugin in `plugins/`.
- A change to the layout or conventions of the files a plugin puts in consuming repositories.

## Tests

One row per suite. "The affected tests" are the rows whose globs match a changed file; "all
tests" are every row. Run a row's commands in the order given, from its folder; each must
exit non-zero on failure. With no rows, use the commands in `CLAUDE.md`.

| Suite | Triggered by (globs) | Run from | Commands (in order) |
| --- | --- | --- | --- |
| Repository checks | `**` | `.` | `bash scripts/checks.sh` |

## Close-out

How to follow CI after a push (for example `gh run watch`), or `none` when the repository has
no CI.

`gh run watch` on the `CI` workflow (`.github/workflows/ci.yml`), which runs on pushes to
`main` and on pull requests.

## Overrides

Anything else this repository does differently from `workflow.md`.

- After a change to a plugin, the report required by `CLAUDE.md` (token usage and performance
  in consuming repos) is part of finishing the work.
