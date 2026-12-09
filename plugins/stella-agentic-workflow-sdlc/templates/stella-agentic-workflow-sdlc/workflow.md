<!-- stella-agentic-workflow-sdlc workflow v0.2.0. Managed by the plugin: rewritten at session start when it differs from the installed plugin's copy, unless a newer plugin version wrote it. This repository's settings and overrides go in config.md. -->
# Development workflow

How code changes are made in this repository, by people and agents alike.
[`config.md`](config.md) holds what is specific to this repository (test commands, extra
Large triggers, CI) and any override; where the two files disagree, `config.md` wins.

```mermaid
flowchart TD
    R["Request that changes code"] --> T{"Propose a track,<br/>user confirms"}
    T -- Small --> SI["Implement directly"]
    T -- Feature --> FD
    T -- Large --> SP["docs-spec: draft the spec,<br/>user approves it"]
    SP --> FD["/feature-dev:feature-dev<br/>read ADRs, design,<br/>user approves the design"]
    FD --> PL["docs-plan: save the plan"]
    PL --> IM["Implement, ticking plan steps"]
    IM --> SM["/simplify"]
    SI --> TS["Run the affected tests"]
    TS --> CR["/code-review"]
    SM --> CR
    CR --> FX["Fix the findings"]
    FX --> TA["Tests: affected (Small),<br/>build + all (Feature, Large)"]
    TA --> CM["Commit code and docs together"]
    CM --> CO["Close-out: CI green,<br/>plan done, spec implemented"]
    SI -. "needs a design choice" .-> FD
    IM -. "meets a Large trigger" .-> SP
```

## 1. Pick a track

Before starting, propose the track with a one-line reason and let the user confirm or override
it. Skip the proposal when the user names the track or the command, and for work that changes
no code (questions, reviews, subagent tasks). When no user can answer (a non-interactive run),
pick the track from the table yourself, without waiting, and say which one and why.

| Track | When | Spec / plan needed |
| --- | --- | --- |
| **Small** | Bug fix, tweak, or a change in one area with no design choice | None |
| **Feature** (default) | New behaviour inside the existing architecture | Plan |
| **Large** | Acceptance criteria need agreeing first; multi-session work; work that changes, supersedes or needs a new ADR; any trigger `config.md` adds | Spec and plan (and the ADR) |

When more than one row matches, the largest track wins. Only the Large track needs a spec.

## 2. Follow the track

- **Small**: implement directly → run the affected tests → `/code-review` → fix the findings
  and rerun the affected tests → commit.
- **Feature**: `/feature-dev:feature-dev <request>` → `/simplify` → `/code-review` → fix the
  findings → build and run all tests → commit.
- **Large**: `/stella-agentic-workflow-docs:docs-spec` drafts the spec and the user approves
  it → `/feature-dev:feature-dev <path to the spec>` → then the same as Feature.
- **Continuing a plan that already exists** (a later session, or a plan saved from plan
  mode): `/feature-dev:feature-dev <path to the plan>`. The plan is the approved design: skip
  the architecture phase and don't save a second plan.

If the work outgrows its track, stop and move it up: a Small change that needs a design choice
becomes Feature; a Feature change that meets a Large trigger, or changes the acceptance
criteria of a live spec, becomes Large. Code already written stays, but the plan (and spec) is
written and approved before any more is added.

## 3. `feature-dev` in this workflow

`feature-dev` runs as designed, with four changes:

1. **Read the ADRs first.** Before exploring or designing, read the accepted ADRs in
   `docs/adrs/README.md` whose scope touches the work.
2. **With an approved spec, don't re-ask what it settles.** Discovery and clarifying
   questions cover only what the spec leaves open; an answer that changes requirements goes
   into the spec.
3. **Save the design as a plan before writing code.** Once the user approves the
   architecture, save it with `/stella-agentic-workflow-docs:docs-plan`: checkbox steps,
   status `in-progress`, the ADRs it relies on in `adrs:`, and in `spec:` the live spec that
   covers the work, else `none`. Then implement, ticking steps as they are completed. If the
   plan proves wrong, stop, update it and tell the user before continuing.
4. **Skip the Quality Review phase and continue.** After implementation, run `/simplify`
   (applies cleanups, doesn't look for bugs) and then `/code-review` (correctness bugs and
   broken `CLAUDE.md` rules) in its place, so the code is reviewed once. Fix what the review
   finds, or pass `--fix`. The Summary phase still runs, at the end.

## 4. Tests and commit

- **Small** and docs-only changes run the affected tests (none for docs-only).
- **Feature** and **Large** build and run all tests, after the last fix.

The commands are in `config.md` → Tests; when it lists none, use the ones in `CLAUDE.md`.
Commit the code together with its docs changes (`/commit-commands:commit` or
`/commit-commands:commit-push-pr`).

## 5. Close-out

After pushing, wait for CI (`config.md` → Close-out says how) and fix it if red. Then tick the
remaining plan steps and spec criteria, and set the plan to `done` and the spec to
`implemented` (front matter and index line), or tell the user what stays open. A step that
waits on CI is closed in a follow-up docs commit. With no CI, or when the change is not
pushed, close out in the same commit as the code.

## 6. Docs rules on every track

The records in `docs/` are respected by every workflow, plugin, skill and subagent used here,
`feature-dev` and `/code-review` included.

- **Start from the docs.** Read the accepted ADRs whose scope touches the work and, when a
  spec or plan exists for it, treat that as the source of requirements and approach. Never
  silently contradict an accepted ADR.
- **Keep the plan current as you go.** Tick each step as it is completed and update steps that
  change; a status change goes in both the front matter and the index line (`abandoned` if
  the work is dropped).
- **Update the spec when reality changes it.** Tick acceptance criteria as they are met; if
  scope, requirements or criteria change, edit the spec (an `approved` spec goes back to
  `draft` until re-approved). Mark it `implemented` only when every criterion is ticked.
- **Record what the work produces.** New architectural decisions → `adrs/`; durable facts not
  derivable from code or git → `memories/`; failures, gotchas, corrections → `learnings/`.
  These apply on every track, Small included.
- **Docs changes ship with the code**, in the same commit or pull request.
