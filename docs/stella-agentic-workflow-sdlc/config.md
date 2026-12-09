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

The commands behind "the affected tests" and "all tests". With no rows, use the commands in
`CLAUDE.md`.

| Suite | Command | Covers |
| --- | --- | --- |
| Repository checks | `bash scripts/checks.sh` | Everything: there is one suite, so "affected" and "all" are the same run |

## Close-out

How to follow CI after a push (for example `gh run watch`), or `none` when the repository has
no CI.

`gh run watch` on the `CI` workflow (`.github/workflows/ci.yml`), which runs on pushes to
`main` and on pull requests.

## Overrides

Anything else this repository does differently from `workflow.md`.

- After a change to a plugin, the report required by `CLAUDE.md` (token usage and performance
  in consuming repos) is part of finishing the work.
