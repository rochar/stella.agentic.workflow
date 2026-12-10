#!/usr/bin/env bash
# Deploys the development workflow into a repository's docs/ tree:
#   docs/stella-agentic-workflow-sdlc/workflow.md  plugin-owned, rewritten when it differs
#                                                  (never over a newer plugin version's copy)
#   docs/stella-agentic-workflow-sdlc/config.md    repo-owned, created once, never overwritten
#                                                  (a template section it lacks is reported)
# Idempotent, and prints only what it changed (nothing when up to date), so the
# SessionStart hook can pass its output straight into the session context.
# Usage: deploy-workflow.sh [target-repo-dir]
#   (default: CLAUDE_PROJECT_DIR, else the current directory)
# Exit: 0 deployed or up to date; 3 the docs framework is not set up there
# (nothing written); 1 any other failure. (Not 2: bash itself exits 2 for a
# script it cannot parse, which the hook must not read as "not set up".)
set -uo pipefail

PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET_DIR="${1:-${CLAUDE_PROJECT_DIR:-$(pwd)}}"
FOLDER="stella-agentic-workflow-sdlc"
SRC_DIR="${PLUGIN_ROOT}/templates/${FOLDER}"
DEST_DIR="${TARGET_DIR}/docs/${FOLDER}"

# In this plugin's own source repository the working tree is ahead of the
# installed copy: deploy the tree's templates, or every session start would undo
# a template edit that is not released yet. Regular files only: a link checked
# out with a repository could have any file on the machine copied into the tree.
OWN_SRC_DIR="${TARGET_DIR}/plugins/${FOLDER}/templates/${FOLDER}"
if [ -f "${OWN_SRC_DIR}/workflow.md" ] && [ ! -L "${OWN_SRC_DIR}/workflow.md" ] \
  && [ -f "${OWN_SRC_DIR}/config.md" ] && [ ! -L "${OWN_SRC_DIR}/config.md" ]; then
  SRC_DIR="${OWN_SRC_DIR}"
fi

# Only where the docs framework is set up: a repo that merely has the plugin
# enabled (user scope) must not get a stray folder. A docs/README.md alone is
# any repository's own documentation, so the record folders the workflow relies
# on must be there too.
for f in README.md adrs/README.md specs/README.md plans/README.md; do
  if [ ! -f "${TARGET_DIR}/docs/${f}" ]; then
    echo "stella-agentic-workflow-sdlc: ${TARGET_DIR}/docs/${f} not found — bootstrap docs/ first (/stella-agentic-workflow-docs:docs-init)." >&2
    exit 3
  fi
done
for f in workflow.md config.md; do
  if [ ! -f "${SRC_DIR}/${f}" ]; then
    echo "stella-agentic-workflow-sdlc: template missing: ${SRC_DIR}/${f}" >&2
    exit 1
  fi
done

# Line endings are ignored: a plugin cache and a working tree checked out with
# different core.autocrlf settings must not make the file look edited.
same_text() { cmp -s <(tr -d '\r' < "$1") <(tr -d '\r' < "$2"); }

# The version stamped on a workflow.md's first line ("workflow v1.2.3"), or nothing.
stamp() { head -n 1 "$1" | sed -n 's/.*workflow v\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\).*/\1/p'; }
# newer A B: version A is higher than version B.
newer() {
  local a b i
  IFS=. read -r -a a <<< "$1"
  IFS=. read -r -a b <<< "$2"
  for i in 0 1 2; do
    [ "${a[i]}" -gt "${b[i]}" ] && return 0
    [ "${a[i]}" -lt "${b[i]}" ] && return 1
  done
  return 1
}

# This runs unattended at session start, so it never writes through a symbolic
# link: one checked out with a repository could point at any file or folder on
# the machine. That holds for the folder as much as for the file in it.
if [ -L "${DEST_DIR}" ]; then
  echo "stella-agentic-workflow-sdlc: docs/${FOLDER} is a symbolic link — not writing through it." >&2
  exit 1
fi
mkdir -p "${DEST_DIR}" || exit 1
if [ -L "${DEST_DIR}/workflow.md" ]; then
  echo "stella-agentic-workflow-sdlc: docs/${FOLDER}/workflow.md is a symbolic link — not writing through it." >&2
  exit 1
fi
# A folder at that path would take the copy inside it and report it as created.
if [ -e "${DEST_DIR}/workflow.md" ] && [ ! -f "${DEST_DIR}/workflow.md" ]; then
  echo "stella-agentic-workflow-sdlc: docs/${FOLDER}/workflow.md is not a regular file — not writing to it." >&2
  exit 1
fi

if [ ! -f "${DEST_DIR}/workflow.md" ]; then
  cp "${SRC_DIR}/workflow.md" "${DEST_DIR}/workflow.md" || exit 1
  echo "stella-agentic-workflow-sdlc: created docs/${FOLDER}/workflow.md — commit it."
elif ! same_text "${SRC_DIR}/workflow.md" "${DEST_DIR}/workflow.md"; then
  # Collaborators update the plugin at different times: an older install must
  # not put its text back over a newer one's, or the file flips with each session.
  # (No exit here: a missing config.md is still created below.)
  ours="$(stamp "${SRC_DIR}/workflow.md")"
  theirs="$(stamp "${DEST_DIR}/workflow.md")"
  if [ -n "${ours}" ] && [ -n "${theirs}" ] && newer "${theirs}" "${ours}"; then
    echo "stella-agentic-workflow-sdlc: docs/${FOLDER}/workflow.md comes from plugin v${theirs}, newer than the v${ours} installed here — left as it is. Tell the user to run: claude plugin update stella-agentic-workflow-sdlc@stella-agentic"
  else
    cp "${SRC_DIR}/workflow.md" "${DEST_DIR}/workflow.md" || exit 1
    echo "stella-agentic-workflow-sdlc: rewrote docs/${FOLDER}/workflow.md from the plugin's copy (a plugin update, or a local edit — those belong in config.md). Commit it."
  fi
fi

# Anything already at that path, a dangling link included, is the repository's.
if [ ! -e "${DEST_DIR}/config.md" ] && [ ! -L "${DEST_DIR}/config.md" ]; then
  cp "${SRC_DIR}/config.md" "${DEST_DIR}/config.md" || exit 1
  echo "stella-agentic-workflow-sdlc: created docs/${FOLDER}/config.md — offer to fill it in for this repository: Tests as one row per suite (file globs, folder, commands) from CLAUDE.md and the project files, Close-out from the CI workflow files, shown to the user before saving. Also offer to link docs/${FOLDER}/workflow.md from the root README.md if it is not linked there. Then commit."
elif [ -f "${DEST_DIR}/config.md" ]; then
  # config.md is never rewritten, so a section a plugin update added to the
  # template would stay silently absent: name it until the repository has it.
  # Only the headings are compared — a section emptied on purpose still counts.
  # Its headings are read once, in full: piped into grep -q, a long config.md
  # would have its writer killed (SIGPIPE) when grep leaves at the first match,
  # and under pipefail a heading that is there would read as missing.
  missing=""
  have="$(tr -d '\r' < "${DEST_DIR}/config.md" | grep '^## ')"
  while IFS= read -r heading; do
    grep -qxF -- "${heading}" <<< "${have}" || missing="${missing}${missing:+, }${heading#\#\# }"
  done < <(tr -d '\r' < "${SRC_DIR}/config.md" | grep '^## ')
  if [ -n "${missing}" ]; then
    echo "stella-agentic-workflow-sdlc: docs/${FOLDER}/config.md lacks section(s) the plugin's template has: ${missing}. Offer to add them from ${SRC_DIR}/config.md, keeping what the file already says."
  fi
fi

exit 0
