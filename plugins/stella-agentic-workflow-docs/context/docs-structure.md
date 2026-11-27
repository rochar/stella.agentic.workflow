## Agentic docs (stella.agentic.workflow.docs)

This repository keeps knowledge agents leave behind in `docs/` — `adrs/` (architectural &
structural decisions), `specs/` (what to build and why), `plans/` (how to build it), `memories/`
(durable facts not derivable from code or git history), `learnings/` (failures, gotchas,
corrections). Each folder's `README.md` is the index of its contents.

1. Skim the indexes relevant to your task before starting; never silently contradict an
   accepted ADR. A record whose index line marks it as no longer current (a status or a
   retirement suffix — each folder's `README.md` defines its own) is history, not guidance.
2. When your work produces a decision, spec, plan, durable fact, or lesson, record it in the
   matching folder and update that folder's index in the same change.
3. Before writing or editing any record, read that folder's `README.md` — it defines naming,
   front matter, templates, and the index-line format.
4. Load lazily: answer "is there a decision or plan about X?" from the index line alone; a
   record's front matter (`status`, `summary`) comes next; open its body only when needed.
