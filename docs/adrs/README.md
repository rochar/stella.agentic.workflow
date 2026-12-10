# Architectural Decision Records (ADRs)

Records of architectural and structural decisions that future work across the project must
follow: technology choices, conventions adopted, structural patterns, trade-offs accepted, and
approaches rejected (with reasons).

**When to add one:** when such a decision is made — at decision time, not retroactively. A
design choice that shapes only one feature or change is not an ADR: it belongs in that plan's
`## Approach`, with the alternatives rejected. Most plans need no new ADR.

**Does it qualify?** The decision must be hard to reverse, bind work beyond the plan that made
it, and fit one of these categories:

- **Boundaries** — module, service, or ownership boundaries, and layering rules.
- **Contract** — public APIs, file or message formats, and protocols others depend on.
- **Data** — the data model, storage, consistency, or migration policy.
- **Cross-cutting** — a pattern every part must follow (auth, error handling, logging, naming).
- **Platform** — adopting or retiring a technology, framework, runtime, or hosting model.
- **Rejection** — an approach ruled out for good, recorded so it is not proposed again.

If none fits, it is not an ADR: put it in the plan's `## Approach`, a memory, or a rule in
`CLAUDE.md`.

**Naming:** each ADR is one file `ADR-YYYYMMDD-slug.md` — its creation date (equal to its
`date:`, never changed afterwards) and a kebab-case noun-phrase slug, at most 4 words (e.g.
`ADR-20261003-use-postgres.md`). Dates, not sequence numbers, so parallel branches never claim
the same id. The whole stem is the id: refer to an ADR elsewhere as `ADR-YYYYMMDD-slug`.

**Front matter:** `id`, `status`, `date`, `superseded-by`, `scope` (paths or areas it binds),
and `summary` (the decision in one line). It is written to be enough on its own: read the body
only when the ADR is `accepted` and its `scope` touches your task.

**Status:** `proposed | accepted | rejected | superseded`, kept current in both the front matter
and the index line below. Only **accepted** ADRs bind future work. `rejected` and `superseded`
records are history: never follow them, and never delete them. To supersede an ADR, write a new
one whose `## Context` says why, then set the old one's `status: superseded` and
`superseded-by: ADR-YYYYMMDD-slug`. Git history keeps earlier states; there is no log section.

**Body:** `## Context` holds the forces, constraints, and rejected options (one line each, with
why). `## Decision` holds the decision in a few imperative sentences and a `Binds:` line — what
future work must respect. Keep both short.

**Template:** copy [`adr.template.md`](./adr.template.md) from this folder. Template files are
not records — never list them in the index.

**Index line:** `- ADR-YYYYMMDD-slug — status — one-line summary` — ordered by id (oldest
first); keep the status current here whenever it changes, and keep the whole line at most 120
characters.

## Index

- ADR-20260930-single-file-records — accepted — One prefixed file per record, YAML front matter
- ADR-20261003-dated-record-ids — accepted — Records are named by creation date; the full file stem is the id
- ADR-20261003-plugin-visual-maps — accepted — Each plugin has a root Mermaid map, updated with every plugin change
- ADR-20261127-managed-claude-md-block — accepted — The plugin owns a marked block in consuming repos' CLAUDE.md
- ADR-20261209-dev-workflow-plugin — accepted — Dev workflow is its own plugin; repos adapt it in a config.md they own
