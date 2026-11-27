#!/usr/bin/env bash
# Single definition of the block this plugin manages in a repository's CLAUDE.md.
# The block is what reaches sessions where the plugin is NOT loaded (not
# installed for this checkout): it points them at docs/ and tells them how to
# install the plugin. scripts/init-claude-md.sh adds it (never replacing an
# existing one) and scripts/doctor-docs.sh checks it and, with --fix, refreshes
# it. Its content is templates/claude-md-block.md, wrapped in the markers below.

CLAUDE_MD_BEGIN='<!-- stella-agentic-workflow-docs:begin -->'
CLAUDE_MD_END='<!-- stella-agentic-workflow-docs:end -->'

# The CLAUDE.md the block belongs in: whichever of ./CLAUDE.md and
# .claude/CLAUDE.md already holds the begin marker (./CLAUDE.md first), so a
# root CLAUDE.md created later never gets a second block; otherwise
# ./CLAUDE.md, or .claude/CLAUDE.md when only that one exists.
# Usage: claude_md_file <target_dir>
claude_md_file() {
  local f
  for f in "$1/CLAUDE.md" "$1/.claude/CLAUDE.md"; do
    if [ -f "${f}" ] && grep -qxF -e "${CLAUDE_MD_BEGIN}" -e "${CLAUDE_MD_BEGIN}"$'\r' "${f}"; then
      printf '%s\n' "${f}"
      return 0
    fi
  done
  if [ ! -f "$1/CLAUDE.md" ] && [ -f "$1/.claude/CLAUDE.md" ]; then
    printf '%s\n' "$1/.claude/CLAUDE.md"
  else
    printf '%s\n' "$1/CLAUDE.md"
  fi
}

# The block exactly as it must appear (LF line endings, even when the template
# was checked out with CRLF, e.g. core.autocrlf=true on Windows).
# Usage: claude_md_block <block_template>
claude_md_block() {
  printf '%s\n' "${CLAUDE_MD_BEGIN}"
  tr -d '\r' < "$1"
  printf '%s\n' "${CLAUDE_MD_END}"
}

# Prints one of: absent (no CLAUDE.md), missing (no block), current, outdated,
# broken (markers unpaired, repeated, or out of order). CRLF files compare as LF.
# Usage: claude_md_state <claude_md> <block_template>
claude_md_state() {
  local file="$1" tmpl="$2" positions
  [ -f "${file}" ] || { echo absent; return 0; }
  positions="$(tr -d '\r' < "${file}" | awk -v b="${CLAUDE_MD_BEGIN}" -v e="${CLAUDE_MD_END}" '
    $0 == b { nb++; pb = NR } $0 == e { ne++; pe = NR }
    END { print nb + 0, ne + 0, (pb < pe) ? "ordered" : "unordered" }')"
  case "${positions}" in
    "0 0 "*) echo missing; return 0 ;;
    "1 1 ordered") : ;;
    *) echo broken; return 0 ;;
  esac
  if [ "$(tr -d '\r' < "${file}" | awk -v b="${CLAUDE_MD_BEGIN}" -v e="${CLAUDE_MD_END}" '
        $0 == b { on = 1 } on { print } $0 == e { on = 0 }')" = "$(claude_md_block "${tmpl}")" ]; then
    echo current
  else
    echo outdated
  fi
}

# Adds the block (appended, creating CLAUDE.md if needed) or replaces an
# existing one in place, keeping the file's line endings. Returns 1, changing
# nothing, when the markers are broken; non-zero whenever the write fails.
# Usage: claude_md_write <claude_md> <block_template>
claude_md_write() {
  local file="$1" tmpl="$2" state eol="" block tmp blockfile status=1
  state="$(claude_md_state "${file}" "${tmpl}")"
  [ "${state}" = broken ] && return 1
  [ "${state}" = current ] && return 0
  if [ -f "${file}" ] && grep -q $'\r$' "${file}"; then eol=$'\r'; fi
  block="$(claude_md_block "${tmpl}" | awk -v eol="${eol}" '{ printf "%s%s\n", $0, eol }')"
  case "${state}" in
    absent)
      mkdir -p "$(dirname "${file}")" && printf '%s\n' "${block}" > "${file}"
      ;;
    missing)
      # End the last line if needed, then leave one blank line before the block.
      local sep=""
      if [ -s "${file}" ]; then
        [ -z "$(tail -c 1 "${file}")" ] || sep="${eol}"$'\n'
        sep="${sep}${eol}"$'\n'
      fi
      printf '%s%s\n' "${sep}" "${block}" >> "${file}"
      ;;
    outdated)
      tmp="$(mktemp)" || return 1
      blockfile="$(mktemp)" || { rm -f "${tmp}"; return 1; }
      if printf '%s\n' "${block}" > "${blockfile}" \
        && awk -v b="${CLAUDE_MD_BEGIN}" -v e="${CLAUDE_MD_END}" -v blockfile="${blockfile}" '
          { line = $0; sub(/\r$/, "", line) }
          line == b { while ((getline l < blockfile) > 0) print l; skip = 1; next }
          skip && line == e { skip = 0; next }
          !skip { print }' "${file}" > "${tmp}" \
        && cat "${tmp}" > "${file}"; then
        status=0
      fi
      rm -f "${tmp}" "${blockfile}"
      return "${status}"
      ;;
  esac
}
