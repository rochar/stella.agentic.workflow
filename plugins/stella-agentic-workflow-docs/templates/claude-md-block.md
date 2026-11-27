<!-- Managed by the stella-agentic-workflow-docs plugin (docs-init adds it, docs-doctor refreshes it); edits inside this block are overwritten. -->
## Agentic docs

Decisions, specs, plans, memories, and learnings live in `docs/`: start from `docs/README.md`,
and read a folder's `README.md` before writing a record there.

- If the `docs-*` skills are not available, the `stella-agentic-workflow-docs` plugin is not
  installed for this checkout: follow the folder READMEs by hand, and tell the user to run
  `claude plugin marketplace add rochar/stella.agentic.workflow`, then
  `claude plugin install stella-agentic-workflow-docs@stella-agentic --scope project`.
- In plan mode, write the plan in the shape of `docs/plans/plan.template.md`; once it is
  approved, save it in `docs/plans/` with its index line before changing any code.
