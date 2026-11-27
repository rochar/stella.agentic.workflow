#!/usr/bin/env bash
# PostToolUse hook (matcher: ExitPlanMode) for stella-agentic-workflow-docs.
# Plan mode lets the agent write only Claude Code's own plan file, so a plan
# made there never reaches docs/plans/ unless something says so at the moment
# it is approved. PostToolUse fires only when ExitPlanMode succeeds (the user
# approved the plan), and its additionalContext reaches the agent before its
# next action — so the reminder costs nothing in sessions that never plan.
set -uo pipefail

cat >/dev/null 2>&1 || true # the payload is not needed

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
# Fall back to self-location so the hook also works when run outside Claude
# Code (e.g. manual testing) where CLAUDE_PLUGIN_ROOT is not exported.
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# Only where the docs structure is bootstrapped (same definition as the other
# hooks): elsewhere, SessionStart already pointed at docs-init.
# shellcheck source=../scripts/lib/template-files.sh
. "${PLUGIN_ROOT}/scripts/lib/template-files.sh" 2>/dev/null || exit 0
docs_bootstrapped "${PLUGIN_ROOT}/templates/docs" "${PROJECT_DIR}/docs" || exit 0

cat <<'JSON'
{"hookSpecificOutput": {"hookEventName": "PostToolUse", "additionalContext": "stella-agentic-workflow-docs: the plan was approved. Before changing any code, save it as a plan record with the docs-plan skill: docs/plans/PLAN-YYYYMMDD-slug.md copied from docs/plans/plan.template.md, carrying over the approved approach and steps (each with Files and Verify), with its index line in docs/plans/README.md, or refine the live plan that already covers this work. Then tick each step as its Verify holds. Skip this only if the user said not to keep the plan."}}
JSON
