#!/usr/bin/env bash
# SessionStart hook for stella-agentic-workflow-sdlc.
# Whatever this script prints to stdout is added to the session context: the
# thin pointer to the development workflow, then whatever the deploy changed.
# The pointer is paid for in every session — keep it short.
set -uo pipefail

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
# Fall back to self-location so the hook also works when run outside Claude Code
# (e.g. manual testing) where CLAUDE_PLUGIN_ROOT is not exported.
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# The deploy runs first because it decides whether the docs framework is set up
# here (exit 3). If it is not, nothing was written and the pointer would name
# files that do not exist: say why instead, in one line. A docs/ that is partly
# there is the doctor's to complete, as the docs plugin's own hook says.
deploy_out="$(bash "${PLUGIN_ROOT}/scripts/deploy-workflow.sh" "${PROJECT_DIR}" 2>/dev/null)"
deploy_status=$?
if [ "${deploy_status}" -eq 3 ]; then
  echo "NOTE: stella-agentic-workflow-sdlc: no development workflow here yet — docs/ is not bootstrapped. Run /stella-agentic-workflow-docs:docs-init (docs-doctor if part of docs/ is already there), then start a new session."
  exit 0
fi

if ! cat "${PLUGIN_ROOT}/context/dev-workflow.md"; then
  echo "stella-agentic-workflow-sdlc: cannot read ${PLUGIN_ROOT}/context/dev-workflow.md — the development workflow was NOT injected into this session." >&2
  exit 1
fi

if [ -n "${deploy_out}" ]; then
  echo ""
  echo "${deploy_out}"
fi
# A non-zero exit would make Claude Code discard the pointer, so a failed deploy
# still exits 0. Stderr never reaches the session on exit 0, and the pointer
# names files that may now be missing or outdated, so the session is told on
# stdout. What the deploy did before failing is reported above.
if [ "${deploy_status}" -ne 0 ]; then
  echo ""
  echo "NOTE: stella-agentic-workflow-sdlc: could not deploy docs/stella-agentic-workflow-sdlc/ — workflow.md or config.md may be missing or outdated. Tell the user; running \"${PLUGIN_ROOT}/scripts/deploy-workflow.sh\" shows why."
fi

exit 0
