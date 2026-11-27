---
name: docs-init
description: Bootstrap the standard agentic docs/ structure (adrs, specs, plans, memories, learnings) with README index files in the current repository. Use when the docs/ structure is missing or incomplete.
---

Bootstrap the standard agentic documentation structure in the current repository.

Run the two bundled idempotent scripts:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/init-docs.sh"
bash "${CLAUDE_PLUGIN_ROOT}/scripts/init-claude-md.sh"
```

The script creates `docs/` with `adrs/`, `specs/`, `plans/`, `memories/`, and `learnings/`
subfolders, each containing a `README.md` index and the document templates (`*.template.md`), plus a root
`docs/README.md` that links to the five indexes. It only creates what is missing and never
overwrites existing files, so it is safe to run in a repository that already has a `docs/`
folder (re-running it also backfills templates missing from an older bootstrap).

The second script adds the plugin's managed block — between
`<!-- stella-agentic-workflow-docs:begin -->` and `:end -->` markers — to the repository's
`CLAUDE.md` (or `.claude/CLAUDE.md` if only that exists), creating the file if needed. The
block points at `docs/README.md` and tells sessions where the plugin is not installed to
follow the folder READMEs by hand and ask the user to install it; it also covers saving a
plan-mode plan to `docs/plans/`. It never replaces an existing block: an outdated one is
refreshed by `docs-doctor`.

After running it:

1. Report which files were created or changed (the scripts print them).
2. Remind the user to commit the new files and `CLAUDE.md` so the structure is shared with the
   team and with cloud sessions, and that every collaborator still installs the plugin once
   (`claude plugin marketplace add rochar/stella.agentic.workflow`, then
   `claude plugin install stella-agentic-workflow-docs@stella-agentic --scope project`).
