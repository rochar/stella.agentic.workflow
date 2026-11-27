#!/usr/bin/env bash
# Adds the plugin's managed block (templates/claude-md-block.md between
# stella-agentic-workflow-docs markers) to the repository's CLAUDE.md, creating
# the file if needed. The block is what reaches sessions where the plugin is not
# loaded. Idempotent and never overwriting: an existing block, current or not,
# is left alone — refreshing an outdated one is doctor-docs.sh --fix's job.
# Usage: init-claude-md.sh [target-dir]
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BLOCK_TEMPLATE="${SCRIPT_DIR}/../templates/claude-md-block.md"

# shellcheck source=lib/claude-md-block.sh
. "${SCRIPT_DIR}/lib/claude-md-block.sh"

TARGET_DIR="${1:-${CLAUDE_PROJECT_DIR:-$(pwd)}}"

if [ ! -f "${BLOCK_TEMPLATE}" ]; then
  echo "error: block template not found: ${BLOCK_TEMPLATE}" >&2
  exit 1
fi

file="$(claude_md_file "${TARGET_DIR}")"
case "$(claude_md_state "${file}" "${BLOCK_TEMPLATE}")" in
  absent)
    claude_md_write "${file}" "${BLOCK_TEMPLATE}" || exit 1
    echo "Created: ${file} (with the docs block)" ;;
  missing)
    claude_md_write "${file}" "${BLOCK_TEMPLATE}" || exit 1
    echo "Added the docs block to ${file}" ;;
  current)
    echo "${file} already has the docs block — nothing to do." ;;
  outdated)
    echo "${file} has an older docs block — left as is; run docs-doctor to refresh it." ;;
  broken)
    echo "error: ${file} has unpaired or repeated stella-agentic-workflow-docs markers — fix them by hand." >&2
    exit 1 ;;
esac
