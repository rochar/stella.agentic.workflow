# Development workflow: this repository's configuration

This file belongs to the repository: the `stella-agentic-workflow-sdlc` plugin creates it once
and never overwrites it. It adapts [`workflow.md`](workflow.md), which the plugin owns and
rewrites, to this repository; where the two disagree, this file wins.

## Large-track triggers

Kinds of work that always take the Large track here, on top of the general ones in
`workflow.md` (for example: a new integration, a database migration).

_None._

## Tests

The commands behind "the affected tests" and "all tests". With no rows, use the commands in
`CLAUDE.md`.

| Suite | Command | Covers |
| --- | --- | --- |

## Close-out

How to follow CI after a push (for example `gh run watch`), or `none` when the repository has
no CI.

_Not set._

## Overrides

Anything else this repository does differently from `workflow.md`.

_None._
