#!/usr/bin/env bash
# Repository checks (see CLAUDE.md, "Tests").
# Run locally from anywhere inside the repository, and in CI by
# .github/workflows/ci.yml. Runs every check and exits non-zero if any failed.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_DIR="${REPO_ROOT}/plugins/stella-agentic-workflow-docs"
TEMPLATES_DIR="${PLUGIN_DIR}/templates/docs"
DOCS_DIR="${REPO_ROOT}/docs"
CONTEXT_FILE="${PLUGIN_DIR}/context/docs-structure.md"
SDLC_DIR="${REPO_ROOT}/plugins/stella-agentic-workflow-sdlc"
SDLC_FOLDER="stella-agentic-workflow-sdlc"
SDLC_CONTEXT_FILE="${SDLC_DIR}/context/dev-workflow.md"

failures=0
fail() { echo "FAIL: $*" >&2; failures=$((failures + 1)); }
note() { echo; echo "==> $*"; }
# Character count independent of locale (${#var} counts bytes under LC_ALL=C).
char_len() { printf '%s' "$1" | LC_ALL=C tr -d '\200-\277' | wc -c | tr -d ' '; }

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "${TMP_ROOT}"' EXIT

# --- 1. Every tracked JSON file parses -------------------------------------
note "JSON files parse"
while IFS= read -r f; do
  if jq empty "${REPO_ROOT}/${f}" 2>/dev/null; then
    echo "ok: ${f}"
  else
    fail "invalid JSON: ${f}"
  fi
done < <(git -C "${REPO_ROOT}" ls-files -c -o --exclude-standard '*.json')

# --- 2. shellcheck on tracked shell scripts ---------------------------------
note "shellcheck"
if command -v shellcheck >/dev/null 2>&1; then
  while IFS= read -r f; do
    # -x + SCRIPTDIR follow the sourced lib via the scripts' shellcheck source= directives
    if shellcheck -x --source-path=SCRIPTDIR "${REPO_ROOT}/${f}"; then
      echo "ok: ${f}"
    else
      fail "shellcheck: ${f}"
    fi
  done < <(git -C "${REPO_ROOT}" ls-files -c -o --exclude-standard '*.sh')
else
  echo "shellcheck not installed — skipped (CI runs it)."
fi

# --- 3. init-docs.sh: bootstraps, is idempotent, never overwrites -----------
note "init-docs.sh bootstrap / idempotency / no-overwrite"
target="${TMP_ROOT}/bootstrap"
mkdir -p "${target}"

out1="$(bash "${PLUGIN_DIR}/scripts/init-docs.sh" "${target}")" \
  || fail "init-docs.sh first run exited non-zero"
case "${out1}" in
  Created:*) echo "ok: first run created the structure" ;;
  *) fail "first run did not report created files: ${out1}" ;;
esac

out2="$(bash "${PLUGIN_DIR}/scripts/init-docs.sh" "${target}")" \
  || fail "init-docs.sh second run exited non-zero"
case "${out2}" in
  *"nothing to do"*) echo "ok: second run had nothing to do" ;;
  *) fail "second run is not idempotent: ${out2}" ;;
esac

sentinel="local edit that must survive re-running init-docs"
echo "${sentinel}" >> "${target}/docs/adrs/README.md"
rm "${target}/docs/plans/README.md"
bash "${PLUGIN_DIR}/scripts/init-docs.sh" "${target}" >/dev/null \
  || fail "init-docs.sh third run exited non-zero"
if grep -qF "${sentinel}" "${target}/docs/adrs/README.md"; then
  echo "ok: existing file left untouched"
else
  fail "init-docs.sh overwrote an existing file"
fi
if [ -f "${target}/docs/plans/README.md" ]; then
  echo "ok: missing file was recreated"
else
  fail "init-docs.sh did not recreate a deleted file"
fi

# --- 3b. init-claude-md.sh: adds the managed block, idempotent, never replaces ---
note "init-claude-md.sh"
INIT_MD="${PLUGIN_DIR}/scripts/init-claude-md.sh"
BLOCK_BEGIN='<!-- stella-agentic-workflow-docs:begin -->'
md_dir="${TMP_ROOT}/claude-md"
mkdir -p "${md_dir}/new" "${md_dir}/existing" "${md_dir}/crlf"
bash "${INIT_MD}" "${md_dir}/new" >/dev/null || fail "init-claude-md.sh exited non-zero without a CLAUDE.md"
if grep -qxF "${BLOCK_BEGIN}" "${md_dir}/new/CLAUDE.md" 2>/dev/null; then
  echo "ok: creates CLAUDE.md with the block"
else
  fail "init-claude-md.sh did not create CLAUDE.md with the block"
fi
printf '# Team rules\n\nKeep this line.' > "${md_dir}/existing/CLAUDE.md"
bash "${INIT_MD}" "${md_dir}/existing" >/dev/null || fail "init-claude-md.sh exited non-zero on an existing CLAUDE.md"
case "$(bash "${INIT_MD}" "${md_dir}/existing")" in
  *"nothing to do"*) echo "ok: second run had nothing to do" ;;
  *) fail "init-claude-md.sh is not idempotent" ;;
esac
if [ "$(grep -cxF "${BLOCK_BEGIN}" "${md_dir}/existing/CLAUDE.md")" -eq 1 ] \
  && grep -qxF "Keep this line." "${md_dir}/existing/CLAUDE.md"; then
  echo "ok: appends the block once and keeps existing content"
else
  fail "init-claude-md.sh lost content or duplicated the block: $(cat "${md_dir}/existing/CLAUDE.md")"
fi
sed -i.bak 's/^## Agentic docs$/## Team-edited heading/' "${md_dir}/existing/CLAUDE.md" && rm "${md_dir}/existing/CLAUDE.md.bak"
bash "${INIT_MD}" "${md_dir}/existing" >/dev/null
if grep -qxF "## Team-edited heading" "${md_dir}/existing/CLAUDE.md"; then
  echo "ok: leaves an outdated block for docs-doctor"
else
  fail "init-claude-md.sh replaced an existing block"
fi
printf '# Rules\r\nLine.\r\n' > "${md_dir}/crlf/CLAUDE.md"
bash "${INIT_MD}" "${md_dir}/crlf" >/dev/null
if [ "$(grep -c $'\r$' "${md_dir}/crlf/CLAUDE.md")" -eq "$(wc -l < "${md_dir}/crlf/CLAUDE.md")" ]; then
  echo "ok: keeps CRLF line endings"
else
  fail "init-claude-md.sh mixed line endings into a CRLF CLAUDE.md"
fi
# A block template checked out with CRLF (core.autocrlf=true) still reads as current.
crlf_plugin="${TMP_ROOT}/crlf-plugin"
cp -R "${PLUGIN_DIR}" "${crlf_plugin}"
sed -i.bak $'s/$/\r/' "${crlf_plugin}/templates/claude-md-block.md" && rm "${crlf_plugin}/templates/claude-md-block.md.bak"
mkdir -p "${md_dir}/crlf-template"
bash "${crlf_plugin}/scripts/init-claude-md.sh" "${md_dir}/crlf-template" >/dev/null
case "$(bash "${crlf_plugin}/scripts/init-claude-md.sh" "${md_dir}/crlf-template")" in
  *"nothing to do"*) echo "ok: a CRLF checkout of the block template still reads as current" ;;
  *) fail "a CRLF block template makes a fresh block read as outdated" ;;
esac
# A block in .claude/CLAUDE.md stays the managed one once a root CLAUDE.md appears.
mkdir -p "${md_dir}/dotclaude/.claude"
echo "# Rules" > "${md_dir}/dotclaude/.claude/CLAUDE.md"
bash "${INIT_MD}" "${md_dir}/dotclaude" >/dev/null
echo "# Root rules" > "${md_dir}/dotclaude/CLAUDE.md"
case "$(bash "${INIT_MD}" "${md_dir}/dotclaude")" in
  *".claude/CLAUDE.md already has the docs block"*) echo "ok: keeps managing the block in .claude/CLAUDE.md" ;;
  *) fail "init-claude-md.sh added a second block to a new root CLAUDE.md" ;;
esac

# --- 4. session-start.sh hook smoke test ------------------------------------
note "session-start.sh hook"
context_probe="$(head -n 1 "${CONTEXT_FILE}")"

empty="${TMP_ROOT}/empty"
mkdir -p "${empty}"
hook_out="$(CLAUDE_PROJECT_DIR="${empty}" CLAUDE_PLUGIN_ROOT="${PLUGIN_DIR}" \
  bash "${PLUGIN_DIR}/hooks-handlers/session-start.sh")" \
  || fail "hook exited non-zero in a repo without docs/"
case "${hook_out}" in
  *"${context_probe}"*) echo "ok: hook injects the docs conventions" ;;
  *) fail "hook did not print context/docs-structure.md" ;;
esac
case "${hook_out}" in
  *"not fully bootstrapped"*"docs-init"*) echo "ok: hook flags a missing docs/ tree" ;;
  *) fail "hook did not flag the missing docs/ tree (or did not point at docs-init)" ;;
esac

# A partial tree (typically an older plugin version's bootstrap) needs the
# doctor, not just docs-init's backfill.
partial="${TMP_ROOT}/partial"
bash "${PLUGIN_DIR}/scripts/init-docs.sh" "${partial}" >/dev/null
rm -r "${partial}/docs/specs"
hook_out="$(CLAUDE_PROJECT_DIR="${partial}" CLAUDE_PLUGIN_ROOT="${PLUGIN_DIR}" \
  bash "${PLUGIN_DIR}/hooks-handlers/session-start.sh")" \
  || fail "hook exited non-zero in a partially bootstrapped repo"
case "${hook_out}" in
  *"not fully bootstrapped"*"docs-doctor"*) echo "ok: hook points a partial docs/ tree at docs-doctor" ;;
  *) fail "hook did not point a partial docs/ tree at docs-doctor: ${hook_out}" ;;
esac

hook_out="$(CLAUDE_PROJECT_DIR="${target}" CLAUDE_PLUGIN_ROOT="${PLUGIN_DIR}" \
  bash "${PLUGIN_DIR}/hooks-handlers/session-start.sh")" \
  || fail "hook exited non-zero in a bootstrapped repo without the CLAUDE.md block"
case "${hook_out}" in
  *"not fully bootstrapped"*) fail "hook flagged a bootstrapped docs/ tree as missing files" ;;
  *"NOTE: CLAUDE.md lacks"*"docs-doctor"*) echo "ok: hook points a missing CLAUDE.md block at docs-doctor" ;;
  *) fail "hook did not flag the missing CLAUDE.md block: ${hook_out}" ;;
esac

bash "${INIT_MD}" "${target}" >/dev/null
hook_out="$(CLAUDE_PROJECT_DIR="${target}" CLAUDE_PLUGIN_ROOT="${PLUGIN_DIR}" \
  bash "${PLUGIN_DIR}/hooks-handlers/session-start.sh")" \
  || fail "hook exited non-zero in a bootstrapped repo"
case "${hook_out}" in
  *"NOTE:"*) fail "hook printed a NOTE for a bootstrapped repo with the CLAUDE.md block: ${hook_out}" ;;
  *) echo "ok: hook is quiet when docs/ and the CLAUDE.md block are in place" ;;
esac

# --- 4b. stop.sh hook smoke test ---------------------------------------------
note "stop.sh hook"

# Session markers land under TMPDIR — point it at our temp root so runs are
# hermetic and the EXIT trap cleans the markers up.
run_stop() { # $1 = stop_hook_active, $2 = project dir, $3 = session id
  printf '{"session_id": "%s", "stop_hook_active": %s}' "$3" "$1" \
    | TMPDIR="${TMP_ROOT}" CLAUDE_PROJECT_DIR="$2" CLAUDE_PLUGIN_ROOT="${PLUGIN_DIR}" \
      bash "${PLUGIN_DIR}/hooks-handlers/stop.sh"
}
sid="checks-$$"

stop_out="$(run_stop false "${target}" "${sid}")" \
  || fail "stop hook exited non-zero on a session's first stop with docs/"
if printf '%s' "${stop_out}" | jq -e '.decision == "block"' >/dev/null 2>&1; then
  echo "ok: stop hook emits a valid JSON block decision on the session's first stop"
else
  fail "stop hook did not emit a valid block decision on the first stop: ${stop_out}"
fi

stop_out="$(run_stop false "${target}" "${sid}")" \
  || fail "stop hook exited non-zero on a later stop of the same session"
if [ -z "${stop_out}" ]; then
  echo "ok: stop hook nudges the same session only once"
else
  fail "stop hook nudged the same session twice: ${stop_out}"
fi

stop_out="$(run_stop true "${target}" "${sid}-active")" \
  || fail "stop hook exited non-zero when stop_hook_active is true"
if [ -z "${stop_out}" ]; then
  echo "ok: stop hook never blocks the same stop twice"
else
  fail "stop hook blocked again despite stop_hook_active: ${stop_out}"
fi

stop_out="$(run_stop false "${empty}" "${sid}-empty")" \
  || fail "stop hook exited non-zero in a repo without docs/"
if [ -z "${stop_out}" ]; then
  echo "ok: stop hook is silent without a docs/ tree"
else
  fail "stop hook nudged a repo that has no docs/ tree: ${stop_out}"
fi

plain="${TMP_ROOT}/plain"
mkdir -p "${plain}/docs"
stop_out="$(run_stop false "${plain}" "${sid}-plain")" \
  || fail "stop hook exited non-zero in a repo with a non-framework docs/"
if [ -z "${stop_out}" ]; then
  echo "ok: stop hook is silent when docs/ is not bootstrapped"
else
  fail "stop hook nudged a non-framework docs/ folder: ${stop_out}"
fi

# In-progress plans are named in the nudge so the agent ticks what it verified.
inprog="${TMP_ROOT}/inprog"
cp -R "${target}" "${inprog}"
sed -i.bak 's/^_No plans yet\._$/- PLAN-20260101-add-cache — in-progress — Cache responses/' \
  "${inprog}/docs/plans/README.md" && rm "${inprog}/docs/plans/README.md.bak"
stop_out="$(run_stop false "${inprog}" "${sid}-inprog")"
if printf '%s' "${stop_out}" | jq -e '.reason | contains("In progress: PLAN-20260101-add-cache —")' >/dev/null 2>&1; then
  echo "ok: stop hook names in-progress plans"
else
  fail "stop hook did not name the in-progress plan (or emitted invalid JSON): ${stop_out}"
fi
if printf '%s' "$(run_stop false "${target}" "${sid}-noplan")" | jq -e '.reason | contains("In progress") | not' >/dev/null 2>&1; then
  echo "ok: stop hook names no plan when none is in progress"
else
  fail "stop hook mentioned in-progress plans in a repo without any"
fi

# Without CLAUDE_PLUGIN_ROOT the hook must self-locate (the path
# for manual runs); run_stop covers the env-provided production path.
stop_out="$(printf '{"session_id": "%s", "stop_hook_active": false}' "${sid}-noenv" \
  | TMPDIR="${TMP_ROOT}" CLAUDE_PROJECT_DIR="${target}" \
    bash "${PLUGIN_DIR}/hooks-handlers/stop.sh")" \
  || fail "stop hook exited non-zero without CLAUDE_PLUGIN_ROOT"
if printf '%s' "${stop_out}" | jq -e '.decision == "block"' >/dev/null 2>&1; then
  echo "ok: stop hook self-locates when CLAUDE_PLUGIN_ROOT is unset"
else
  fail "stop hook did not nudge via self-location fallback: ${stop_out}"
fi

# --- 4c. exit-plan-mode.sh hook smoke test ----------------------------------
note "exit-plan-mode.sh hook"
run_plan_hook() { # $1 = project dir
  printf '{"tool_name": "ExitPlanMode"}' \
    | CLAUDE_PROJECT_DIR="$1" CLAUDE_PLUGIN_ROOT="${PLUGIN_DIR}" bash "${PLUGIN_DIR}/hooks-handlers/exit-plan-mode.sh"
}
plan_out="$(run_plan_hook "${target}")" || fail "exit-plan-mode hook exited non-zero with docs/"
if printf '%s' "${plan_out}" | jq -e '.hookSpecificOutput.hookEventName == "PostToolUse"
    and (.hookSpecificOutput.additionalContext | contains("docs-plan"))' >/dev/null 2>&1; then
  echo "ok: exit-plan-mode hook asks for the plan record via valid PostToolUse JSON"
else
  fail "exit-plan-mode hook did not emit valid additionalContext JSON: ${plan_out}"
fi
failures_before=${failures}
for dir in "${empty}" "${plain}"; do
  plan_out="$(run_plan_hook "${dir}")" || fail "exit-plan-mode hook exited non-zero in ${dir}"
  [ -z "${plan_out}" ] || fail "exit-plan-mode hook spoke in a repo without a bootstrapped docs/: ${plan_out}"
done
[ "${failures}" -eq "${failures_before}" ] && echo "ok: exit-plan-mode hook is silent without a bootstrapped docs/"
if jq -e '.hooks.PostToolUse[] | select(.matcher == "ExitPlanMode") | .hooks[].command | contains("exit-plan-mode.sh")' \
    "${PLUGIN_DIR}/hooks/hooks.json" >/dev/null 2>&1; then
  echo "ok: hooks.json wires exit-plan-mode.sh to PostToolUse ExitPlanMode"
else
  fail "hooks.json does not wire exit-plan-mode.sh to a PostToolUse ExitPlanMode matcher"
fi

# --- 4d. sdlc plugin: deploy-workflow.sh and its SessionStart hook -----------
note "sdlc deploy-workflow.sh and session-start.sh hook"
SDLC_DEPLOY="${SDLC_DIR}/scripts/deploy-workflow.sh"
SDLC_TMPL="${SDLC_DIR}/templates/${SDLC_FOLDER}"
run_sdlc_hook() { # $1 = project dir
  CLAUDE_PROJECT_DIR="$1" CLAUDE_PLUGIN_ROOT="${SDLC_DIR}" bash "${SDLC_DIR}/hooks-handlers/session-start.sh"
}
sdlc_probe="$(head -n 1 "${SDLC_CONTEXT_FILE}")"
# The least the deploy accepts as a bootstrapped docs/ (see its gate).
sdlc_min_docs() { # $1 = repo dir
  mkdir -p "$1/docs/adrs" "$1/docs/specs" "$1/docs/plans"
  for f in README.md adrs/README.md specs/README.md plans/README.md; do echo "# Docs" > "$1/docs/${f}"; done
}

if bash "${SDLC_DEPLOY}" "${empty}" >/dev/null 2>&1 || [ -e "${empty}/docs" ]; then
  fail "deploy-workflow.sh deployed (or exited 0) in a repo without docs/"
else
  echo "ok: deploy refuses a repo without a bootstrapped docs/ and creates nothing"
fi
hook_out="$(run_sdlc_hook "${empty}")" || fail "sdlc hook exited non-zero in a repo without docs/"
case "${hook_out}" in
  *"${sdlc_probe}"*) fail "sdlc hook pointed at a workflow file it did not deploy" ;;
  *"docs-init"*)
    if [ -e "${empty}/docs" ]; then
      fail "sdlc hook created docs/ in a repo without it"
    else
      echo "ok: sdlc hook points a repo without docs/ at docs-init and creates nothing"
    fi ;;
  *) fail "sdlc hook did not point a repo without docs/ at docs-init: ${hook_out}" ;;
esac

# A docs/README.md alone is any repository's own documentation, not the framework.
sdlc_plain="${TMP_ROOT}/sdlc-plain"
mkdir -p "${sdlc_plain}/docs"
echo "# My product docs" > "${sdlc_plain}/docs/README.md"
hook_out="$(run_sdlc_hook "${sdlc_plain}")" || fail "sdlc hook exited non-zero in a repo with its own docs/"
bash "${SDLC_DEPLOY}" "${sdlc_plain}" >/dev/null 2>&1
if [ "$?" -eq 3 ] && [ ! -e "${sdlc_plain}/docs/${SDLC_FOLDER}" ] && [[ "${hook_out}" == NOTE:*docs-init*docs-doctor* ]]; then
  echo "ok: a repo with only its own docs/README.md gets the docs-init note and no workflow folder"
else
  fail "sdlc deployed into (or did not exit 3 for) a docs/ that is not the framework's: ${hook_out}"
fi

sdlc_repo="${TMP_ROOT}/sdlc"
mkdir -p "${sdlc_repo}"
bash "${PLUGIN_DIR}/scripts/init-docs.sh" "${sdlc_repo}" >/dev/null
sdlc_dest="${sdlc_repo}/docs/${SDLC_FOLDER}"
hook_out="$(run_sdlc_hook "${sdlc_repo}")" || fail "sdlc hook exited non-zero in a bootstrapped repo"
case "${hook_out}" in
  *"${sdlc_probe}"*"created docs/${SDLC_FOLDER}/workflow.md"*"created docs/${SDLC_FOLDER}/config.md"*"Tests as one row per suite"*"from the root README.md"*)
    echo "ok: sdlc hook injects the pointer and reports both created files, with the README link offer" ;;
  *) fail "sdlc hook did not print its context and the two created files: ${hook_out}" ;;
esac
if cmp -s "${SDLC_TMPL}/workflow.md" "${sdlc_dest}/workflow.md" && cmp -s "${SDLC_TMPL}/config.md" "${sdlc_dest}/config.md"; then
  echo "ok: both files deployed from the templates"
else
  fail "deployed workflow.md / config.md differ from the templates"
fi
hook_out="$(run_sdlc_hook "${sdlc_repo}")"
if [ "${hook_out}" = "$(cat "${SDLC_CONTEXT_FILE}")" ]; then
  echo "ok: a second session prints only the pointer"
else
  fail "sdlc hook is not quiet once deployed: ${hook_out}"
fi
echo "local edit" >> "${sdlc_dest}/workflow.md"
echo "repo setting" >> "${sdlc_dest}/config.md"
deploy_out="$(bash "${SDLC_DEPLOY}" "${sdlc_repo}")" || fail "deploy-workflow.sh exited non-zero on an edited tree"
if cmp -s "${SDLC_TMPL}/workflow.md" "${sdlc_dest}/workflow.md" && grep -qxF "repo setting" "${sdlc_dest}/config.md"; then
  echo "ok: an edited workflow.md is restored and an edited config.md survives"
else
  fail "deploy did not restore workflow.md, or it overwrote config.md"
fi
case "${deploy_out}" in
  *"rewrote docs/${SDLC_FOLDER}/workflow.md"*) echo "ok: deploy reports the rewrite" ;;
  *) fail "deploy did not report rewriting workflow.md: ${deploy_out}" ;;
esac
sed -i.bak $'s/$/\r/' "${sdlc_dest}/workflow.md" && rm "${sdlc_dest}/workflow.md.bak"
if deploy_out="$(bash "${SDLC_DEPLOY}" "${sdlc_repo}")" && [ -z "${deploy_out}" ]; then
  echo "ok: a CRLF checkout of workflow.md is not rewritten"
else
  fail "deploy rewrote a workflow.md that differs only in line endings, or exited non-zero: ${deploy_out}"
fi
# Collaborators on different plugin versions: a copy stamped by a newer version
# is left alone (with a note); an older or equal stamp is rewritten.
sed -i.bak '1s/workflow v[0-9.]*[0-9]/workflow v99.0.0/' "${sdlc_dest}/workflow.md" && rm "${sdlc_dest}/workflow.md.bak"
deploy_out="$(bash "${SDLC_DEPLOY}" "${sdlc_repo}")" || fail "deploy-workflow.sh exited non-zero on a newer workflow.md"
if [[ "${deploy_out}" == *"newer than"*"claude plugin update"* ]] && head -n 1 "${sdlc_dest}/workflow.md" | grep -qF "workflow v99.0.0"; then
  echo "ok: a workflow.md from a newer plugin version is left alone, with a note"
else
  fail "deploy overwrote (or did not report) a workflow.md stamped by a newer plugin version: ${deploy_out}"
fi
# Leaving a newer workflow.md alone must not skip a config.md that is missing.
mv "${sdlc_dest}/config.md" "${TMP_ROOT}/sdlc-config.keep"
bash "${SDLC_DEPLOY}" "${sdlc_repo}" >/dev/null
if cmp -s "${SDLC_TMPL}/config.md" "${sdlc_dest}/config.md" && head -n 1 "${sdlc_dest}/workflow.md" | grep -qF "workflow v99.0.0"; then
  echo "ok: next to a newer workflow.md a missing config.md is still created"
else
  fail "deploy did not create config.md next to a workflow.md stamped by a newer plugin version"
fi
mv "${TMP_ROOT}/sdlc-config.keep" "${sdlc_dest}/config.md"
sed -i.bak '1s/workflow v[0-9.]*[0-9]/workflow v0.0.1/' "${sdlc_dest}/workflow.md" && rm "${sdlc_dest}/workflow.md.bak"
bash "${SDLC_DEPLOY}" "${sdlc_repo}" >/dev/null
if cmp -s <(tr -d '\r' < "${SDLC_TMPL}/workflow.md") <(tr -d '\r' < "${sdlc_dest}/workflow.md"); then
  echo "ok: a workflow.md from an older plugin version is rewritten"
else
  fail "deploy did not rewrite a workflow.md stamped by an older plugin version"
fi
# The stamp is the plugin's version (read without jq, so this runs everywhere).
sdlc_version="$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "${SDLC_DIR}/.claude-plugin/plugin.json" | head -n 1)"
if [ -n "${sdlc_version}" ] && head -n 1 "${SDLC_TMPL}/workflow.md" | grep -qF "workflow v${sdlc_version}."; then
  echo "ok: the workflow.md template is stamped with the plugin version (${sdlc_version})"
else
  fail "the first line of the workflow.md template must carry \"workflow v${sdlc_version}.\" — the version in the sdlc plugin.json"
fi
# config.md is never rewritten, so a template section it lacks is named in every
# session until it is there; an emptied section that kept its heading is not.
sdlc_cfg="${TMP_ROOT}/sdlc-cfg"
sdlc_min_docs "${sdlc_cfg}"
bash "${SDLC_DEPLOY}" "${sdlc_cfg}" >/dev/null
sed -i.bak '/^## Close-out$/,/^## Overrides$/{/^## Overrides$/!d;}' "${sdlc_cfg}/docs/${SDLC_FOLDER}/config.md" \
  && rm "${sdlc_cfg}/docs/${SDLC_FOLDER}/config.md.bak"
cp "${sdlc_cfg}/docs/${SDLC_FOLDER}/config.md" "${TMP_ROOT}/sdlc-cfg.orig"
deploy_out="$(bash "${SDLC_DEPLOY}" "${sdlc_cfg}")" || fail "deploy-workflow.sh exited non-zero on a config.md lacking a section"
if [[ "${deploy_out}" == *"lacks section(s)"*": Close-out."* ]] && cmp -s "${sdlc_cfg}/docs/${SDLC_FOLDER}/config.md" "${TMP_ROOT}/sdlc-cfg.orig"; then
  echo "ok: a template section missing from config.md is named, and config.md is not touched"
else
  fail "deploy did not name the missing Close-out section, or it changed config.md: ${deploy_out}"
fi
printf '\n## Close-out\n' >> "${sdlc_cfg}/docs/${SDLC_FOLDER}/config.md"
if deploy_out="$(bash "${SDLC_DEPLOY}" "${sdlc_cfg}")" && [ -z "${deploy_out}" ]; then
  echo "ok: a section kept as a bare heading counts as present"
else
  fail "deploy reported a config.md section whose heading is there: ${deploy_out}"
fi
# The docs doctor leaves the folder alone: it belongs to the sdlc plugin.
case "$(bash "${PLUGIN_DIR}/scripts/doctor-docs.sh" "${sdlc_repo}")" in
  *"docs/${SDLC_FOLDER}"*) fail "doctor-docs.sh reports docs/${SDLC_FOLDER}/ as a finding" ;;
  *) echo "ok: doctor-docs.sh does not report docs/${SDLC_FOLDER}/" ;;
esac
# A failed deploy keeps the pointer (exit 0) and tells the session, on stdout:
# stderr never reaches it, and the pointer names files that may not be there.
sdlc_blocked="${TMP_ROOT}/sdlc-blocked"
sdlc_min_docs "${sdlc_blocked}"
echo "in the way" > "${sdlc_blocked}/docs/${SDLC_FOLDER}"
hook_out="$(run_sdlc_hook "${sdlc_blocked}" 2>/dev/null)" || fail "sdlc hook exited non-zero when the deploy failed"
case "${hook_out}" in
  *"${sdlc_probe}"*"NOTE: stella-agentic-workflow-sdlc: could not deploy"*)
    echo "ok: sdlc hook keeps the pointer and tells the session when the deploy fails" ;;
  *) fail "sdlc hook did not report a failed deploy on stdout: ${hook_out}" ;;
esac
# A folder where workflow.md belongs is not written into and not reported as created.
sdlc_dir="${TMP_ROOT}/sdlc-dir"
sdlc_min_docs "${sdlc_dir}"
mkdir -p "${sdlc_dir}/docs/${SDLC_FOLDER}/workflow.md"
if bash "${SDLC_DEPLOY}" "${sdlc_dir}" >/dev/null 2>&1 || [ -e "${sdlc_dir}/docs/${SDLC_FOLDER}/workflow.md/workflow.md" ]; then
  fail "deploy-workflow.sh copied into a folder named workflow.md (or exited 0)"
else
  echo "ok: deploy refuses a workflow.md that is not a regular file"
fi
# Unattended, so never through a symbolic link, which could point outside the repository.
sdlc_link="${TMP_ROOT}/sdlc-link"
sdlc_min_docs "${sdlc_link}"
mkdir -p "${sdlc_link}/docs/${SDLC_FOLDER}"
echo "outside the repository" > "${TMP_ROOT}/sdlc-outside.md"
if ln -s "${TMP_ROOT}/sdlc-outside.md" "${sdlc_link}/docs/${SDLC_FOLDER}/workflow.md" 2>/dev/null \
  && [ -L "${sdlc_link}/docs/${SDLC_FOLDER}/workflow.md" ]; then
  if bash "${SDLC_DEPLOY}" "${sdlc_link}" >/dev/null 2>&1 || ! grep -qxF "outside the repository" "${TMP_ROOT}/sdlc-outside.md"; then
    fail "deploy-workflow.sh wrote through a symbolic link at workflow.md (or exited 0)"
  else
    echo "ok: deploy refuses to write through a symlinked workflow.md"
  fi
  # The folder itself may be the link: nothing is created behind it either.
  sdlc_linkdir="${TMP_ROOT}/sdlc-linkdir"
  sdlc_min_docs "${sdlc_linkdir}"
  mkdir -p "${TMP_ROOT}/sdlc-outside-dir"
  ln -s "${TMP_ROOT}/sdlc-outside-dir" "${sdlc_linkdir}/docs/${SDLC_FOLDER}"
  if bash "${SDLC_DEPLOY}" "${sdlc_linkdir}" >/dev/null 2>&1 \
    || [ -e "${TMP_ROOT}/sdlc-outside-dir/workflow.md" ] || [ -e "${TMP_ROOT}/sdlc-outside-dir/config.md" ]; then
    fail "deploy-workflow.sh wrote through a symbolic link at docs/${SDLC_FOLDER} (or exited 0)"
  else
    echo "ok: deploy refuses to write through a symlinked docs/${SDLC_FOLDER}/"
  fi
  # Nor does it read through one: templates in the repository that are links
  # are not the plugin's own source, so the installed templates are deployed.
  sdlc_ownlink="${TMP_ROOT}/sdlc-ownlink"
  sdlc_min_docs "${sdlc_ownlink}"
  mkdir -p "${sdlc_ownlink}/plugins/${SDLC_FOLDER}/templates/${SDLC_FOLDER}"
  ln -s "${TMP_ROOT}/sdlc-outside.md" "${sdlc_ownlink}/plugins/${SDLC_FOLDER}/templates/${SDLC_FOLDER}/workflow.md"
  echo "# Unreleased config" > "${sdlc_ownlink}/plugins/${SDLC_FOLDER}/templates/${SDLC_FOLDER}/config.md"
  bash "${SDLC_DEPLOY}" "${sdlc_ownlink}" >/dev/null 2>&1
  if cmp -s "${SDLC_TMPL}/workflow.md" "${sdlc_ownlink}/docs/${SDLC_FOLDER}/workflow.md"; then
    echo "ok: deploy does not copy from a symlinked template in the repository"
  else
    fail "deploy-workflow.sh deployed a symlinked template from the repository's plugins/ folder"
  fi
else
  echo "symbolic links not available here — symlink tests skipped (CI runs them)."
fi
# In the plugin's own source repository the tree's templates win over the
# installed copy, so a session start does not undo an unreleased template edit.
sdlc_own="${TMP_ROOT}/sdlc-own"
sdlc_min_docs "${sdlc_own}"
mkdir -p "${sdlc_own}/plugins/${SDLC_FOLDER}/templates/${SDLC_FOLDER}"
echo "# Unreleased workflow" > "${sdlc_own}/plugins/${SDLC_FOLDER}/templates/${SDLC_FOLDER}/workflow.md"
echo "# Unreleased config" > "${sdlc_own}/plugins/${SDLC_FOLDER}/templates/${SDLC_FOLDER}/config.md"
bash "${SDLC_DEPLOY}" "${sdlc_own}" >/dev/null || fail "deploy-workflow.sh exited non-zero in the plugin's own repository"
if grep -qxF "# Unreleased workflow" "${sdlc_own}/docs/${SDLC_FOLDER}/workflow.md" 2>/dev/null \
  && [ -z "$(bash "${SDLC_DEPLOY}" "${sdlc_own}")" ]; then
  echo "ok: in the plugin's own repository the tree's templates are deployed"
else
  fail "deploy-workflow.sh deployed the installed templates over the tree's own in the plugin's repository"
fi
if cmp -s "${SDLC_TMPL}/workflow.md" "${DOCS_DIR}/${SDLC_FOLDER}/workflow.md" && [ -f "${DOCS_DIR}/${SDLC_FOLDER}/config.md" ]; then
  echo "ok: this repository's workflow.md matches the template and it has a config.md"
else
  fail "docs/${SDLC_FOLDER}/workflow.md must match the plugin template byte-for-byte, next to a config.md"
fi

# --- 5. This repo's docs/ carries the templates/docs scaffold ----------------
# Per CLAUDE.md: every *.template.md matches byte-for-byte; folder README.md
# prose matches, but docs/ indexes may ADD record index lines; the only extra
# files allowed under docs/ are dated records (PREFIX-YYYYMMDD-slug.md files).
note "docs/ scaffold matches templates/docs"
failures_before=${failures}
# shellcheck source=../plugins/stella-agentic-workflow-docs/scripts/lib/template-files.sh
. "${PLUGIN_DIR}/scripts/lib/template-files.sh"

# template_files enumerates only *.md — a non-markdown file in templates/docs
# would be silently invisible to init-docs.sh and the hook, so forbid it here.
while IFS= read -r rel; do
  case "${rel}" in
    *.md) : ;;
    *) fail "non-markdown file in templates/docs (invisible to init-docs.sh and the hook): ${rel}" ;;
  esac
done < <(cd "${TEMPLATES_DIR}" && find . -type f | sed 's|^\./||' | sort)

while IFS= read -r rel; do
  tmpl="${TEMPLATES_DIR}/${rel}"
  inst="${DOCS_DIR}/${rel}"
  if [ ! -f "${inst}" ]; then
    fail "scaffold file missing from docs/: docs/${rel}"
    continue
  fi
  case "${rel}" in
    *README.md)
      # Additions (index lines) are fine; changed or removed template prose is not.
      # (diff exits 1 on any difference, so under pipefail its output is
      # captured and tested rather than used as a pipeline exit status.)
      readme_diff="$(diff -u "${tmpl}" "${inst}" || true)"
      # The index placeholder goes once the first index line is added.
      removed="$(printf '%s' "${readme_diff}" | grep '^-' | grep -v '^--- ' | grep -vE '^-_No .* yet\._$' || true)"
      if [ -n "${removed}" ]; then
        fail "README prose diverged from template (only added index lines are allowed): docs/${rel}"
      fi
      # The added lines are index lines; the folder READMEs cap them at 120 characters.
      while IFS= read -r added; do
        added="${added#+}"
        [ -n "${added}" ] || continue
        len="$(char_len "${added}")"
        if [ "${len}" -gt 120 ]; then
          fail "index line over 120 characters (${len}) in docs/${rel}: ${added}"
        fi
      done < <(printf '%s' "${readme_diff}" | grep '^+' | grep -v '^+++ ' || true)
      ;;
    *)
      if ! cmp -s "${tmpl}" "${inst}"; then
        fail "must match templates/docs byte-for-byte: docs/${rel}"
      fi
      ;;
  esac
done < <(template_files "${TEMPLATES_DIR}")

while IFS= read -r rel; do
  if [ ! -f "${TEMPLATES_DIR}/${rel}" ]; then
    case "${rel}" in
      "${SDLC_FOLDER}/workflow.md"|"${SDLC_FOLDER}/config.md") : ;; # the sdlc plugin's files (4d)
      */*/*) fail "unexpected nested file under docs/ (records are single files): docs/${rel}" ;;
      */[A-Z]*-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-*.md) : ;; # dated record file — expected
      *)
        fail "unexpected non-record file under docs/: docs/${rel}"
        ;;
    esac
  fi
done < <(cd "${DOCS_DIR}" && find . -type f | sed 's|^\./||' | sort)
[ "${failures}" -eq "${failures_before}" ] && echo "ok: scaffold in sync"

# --- 5b. doctor-docs.sh: clean trees pass, drift is found and repaired -------
note "doctor-docs.sh"
DOCTOR="${PLUGIN_DIR}/scripts/doctor-docs.sh"

fresh="${TMP_ROOT}/doctor-fresh"
mkdir -p "${fresh}"
bash "${PLUGIN_DIR}/scripts/init-docs.sh" "${fresh}" >/dev/null
case "$(bash "${DOCTOR}" "${fresh}")" in
  *"] CLAUDE_MD_MISSING CLAUDE.md "*) echo "ok: doctor reports CLAUDE_MD_MISSING" ;;
  *) fail "doctor did not report a missing CLAUDE.md block" ;;
esac
bash "${INIT_MD}" "${fresh}" >/dev/null
if bash "${DOCTOR}" "${fresh}" >/dev/null; then
  echo "ok: a fresh bootstrap conforms"
else
  fail "doctor reports findings on a fresh bootstrap (a template without an \`id: <PREFIX>-YYYYMMDD-slug\` line?)"
fi
if bash "${DOCTOR}" "${REPO_ROOT}" >/dev/null; then
  echo "ok: this repository's docs/ conforms"
else
  fail "doctor reports findings on this repository's docs/: run scripts/doctor-docs.sh here"
fi

drift="${TMP_ROOT}/doctor-drift"
cp -R "${fresh}" "${drift}"
# fill_record <template> <out> <sed-expr>: a record built from its template,
# every <placeholder> line filled, then the given front-matter edits applied.
fill_record() {
  sed 's/^<.*/Filled./; s/<[^>]*>/filled/g; s/^[^<]*>$/Filled./; s/YYYY-MM-DD/2026-01-01/g' "$1" | sed "$3" > "$2"
}
index_line="- PLAN-20260101-add-cache — done — Cache responses"
fill_record "${TEMPLATES_DIR}/plans/plan.template.md" "${drift}/docs/plans/PLAN-20260101-add-cache.md" \
  's/^id: .*/id: PLAN-20260101-add-cache/; s/^status: proposed/status: done/; s/^spec: .*/spec: none/; s/^adrs: .*/adrs: ADR-20260101-use-x, ADR-20260102-other/; s/^- \[ \]/- [x]/'
sed -i.bak "s/^_No plans yet\._\$/${index_line}/; s/^Plans produced/Plans (old wording) produced/" \
  "${drift}/docs/plans/README.md" && rm "${drift}/docs/plans/README.md.bak"
echo "stale" >> "${drift}/docs/adrs/adr.template.md"
echo "# old" > "${drift}/docs/plans/problem.template.md"
rm "${drift}/docs/specs/README.md"
echo "# 0001 — Wrong layout" > "${drift}/docs/memories/0001-wrong-layout.txt"

sed -i.bak 's/^## Agentic docs$/## Old heading/' "${drift}/CLAUDE.md" && rm "${drift}/CLAUDE.md.bak"
doctor_out="$(bash "${DOCTOR}" "${drift}")" && fail "doctor exited 0 on a drifted tree"
for code in README_DRIFT TEMPLATE_DRIFT OBSOLETE_TEMPLATE MISSING BAD_NAME CLAUDE_MD_DRIFT; do
  case "${doctor_out}" in
    *"] ${code} "*) echo "ok: doctor reports ${code}" ;;
    *) fail "doctor did not report ${code}: ${doctor_out}" ;;
  esac
done
case "${doctor_out}" in
  *PLAN-20260101-add-cache*) fail "doctor flagged a conforming record: ${doctor_out}" ;;
esac

bash "${DOCTOR}" --fix "${drift}" >/dev/null
if grep -qxF -- "${index_line}" "${drift}/docs/plans/README.md" \
  && cmp -s <(sed '/^## Index$/q' "${TEMPLATES_DIR}/plans/README.md") \
            <(sed '/^## Index$/q' "${drift}/docs/plans/README.md"); then
  echo "ok: --fix refreshes README prose and keeps index lines"
else
  fail "--fix did not refresh docs/plans/README.md prose while keeping its index line"
fi
if [ ! -e "${drift}/docs/plans/problem.template.md" ] && [ -f "${drift}/docs/specs/README.md" ] \
  && cmp -s "${TEMPLATES_DIR}/adrs/adr.template.md" "${drift}/docs/adrs/adr.template.md"; then
  echo "ok: --fix repairs missing, drifted, and obsolete scaffold files"
else
  fail "--fix did not repair the scaffold"
fi
if grep -qxF "## Agentic docs" "${drift}/CLAUDE.md" && ! grep -qxF "## Old heading" "${drift}/CLAUDE.md"; then
  echo "ok: --fix refreshes the CLAUDE.md block"
else
  fail "--fix did not refresh the CLAUDE.md block"
fi
broken_md="${TMP_ROOT}/doctor-broken-md"
cp -R "${fresh}" "${broken_md}"
echo "${BLOCK_BEGIN}" >> "${broken_md}/CLAUDE.md"
cp "${broken_md}/CLAUDE.md" "${TMP_ROOT}/broken-claude-md.orig"
case "$(bash "${DOCTOR}" --fix "${broken_md}")" in
  *"] CLAUDE_MD_MERGE CLAUDE.md "*) echo "ok: doctor reports repeated markers as CLAUDE_MD_MERGE" ;;
  *) fail "doctor did not report repeated CLAUDE.md markers" ;;
esac
cmp -s "${broken_md}/CLAUDE.md" "${TMP_ROOT}/broken-claude-md.orig" || fail "--fix changed a CLAUDE.md with broken markers"
# OS metadata files are never findings; --fix never deletes a *.template.md in
# a folder the plugin does not own; index-line length counts characters, not
# bytes, whatever the locale.
touch "${drift}/docs/.DS_Store" "${drift}/docs/plans/.DS_Store"
mkdir -p "${drift}/docs/guides"
echo "# team template" > "${drift}/docs/guides/runbook.template.md"
printf -- '---\nid: PLAN-20260103-long-summary\nstatus: abandoned\ndate: 2026-01-03\nspec: none\nadrs: none\nsummary: Long\n---\n' \
  > "${drift}/docs/plans/PLAN-20260103-long-summary.md"
# exactly 120 characters (126 bytes: each em dash is three)
long_line="- PLAN-20260103-long-summary — abandoned — $(printf 'x%.0s' $(seq 1 77))"
echo "${long_line}" >> "${drift}/docs/plans/README.md"
doctor_out="$(LC_ALL=C bash "${DOCTOR}" --fix "${drift}")"
case "${doctor_out}" in
  *.DS_Store*|*LINE_TOO_LONG*) fail "doctor flagged OS metadata or a <=120-char index line: ${doctor_out}" ;;
esac
if [ -f "${drift}/docs/guides/runbook.template.md" ]; then
  echo "ok: --fix leaves templates outside the scaffold locations alone"
else
  fail "--fix deleted a *.template.md outside the plugin's scaffold locations"
fi
rm -r "${drift}/docs/guides"
# An abandoned record may be a pointer stub without the template's sections.
printf -- '---\nid: PLAN-20260102-old-pointer\nstatus: abandoned\ndate: 2026-01-02\nspec: none\nadrs: none\nsummary: Moved to SPEC-20260101-x\n---\nMoved to SPEC-20260101-x.\n' \
  > "${drift}/docs/plans/PLAN-20260102-old-pointer.md"
echo "- PLAN-20260102-old-pointer — abandoned — Moved to SPEC-20260101-x" >> "${drift}/docs/plans/README.md"
rm "${drift}/docs/memories/0001-wrong-layout.txt"
# Every folder's records are prefixed single files checked by their front
# matter; the pre-0.3.0 directory layout and unprefixed names are findings.
adrs="${drift}/docs/adrs"
fill_record "${TEMPLATES_DIR}/adrs/adr.template.md" "${adrs}/ADR-20260101-use-x.md" \
  's/^id: .*/id: ADR-20260101-use-x/; s/^status: proposed/status: accepted/'
sed -i.bak 's/^_No ADRs yet\._$/- ADR-20260101-use-x — accepted — Use X/' "${adrs}/README.md" \
  && rm "${adrs}/README.md.bak"
fill_record "${TEMPLATES_DIR}/memories/memory.template.md" "${drift}/docs/memories/MEM-20260101-a-fact.md" \
  's/^id: .*/id: MEM-20260101-a-fact/'
echo "- MEM-20260101-a-fact — environment — A fact" >> "${drift}/docs/memories/README.md"
sed -i.bak '/^_No memories yet\._$/d' "${drift}/docs/memories/README.md" && rm "${drift}/docs/memories/README.md.bak"
sed 's/^id: .*/id: ADR-20260101-bad-one/; s/^status: .*/status: bogus/; /^summary:/d' "${adrs}/ADR-20260101-use-x.md" \
  > "${adrs}/ADR-20260101-bad-one.md"
mkdir -p "${adrs}/0003-old-layout" && echo "# 0003 — Old" > "${adrs}/0003-old-layout/decision.md"
echo "# 0004 — Bare" > "${adrs}/0004-bare.md"
# Unfilled `Binds:` line, a value that is not valid YAML unquoted, a wrong-case
# prefix, and front matter that never closes.
sed 's/^id: .*/id: ADR-20260101-raw-binds/; s/^Binds: .*/Binds: <what future work must respect>/; s/^summary: .*/summary: Use X: it is fast/' \
  "${adrs}/ADR-20260101-use-x.md" > "${adrs}/ADR-20260101-raw-binds.md"
cp "${adrs}/ADR-20260101-use-x.md" "${adrs}/adr-20260101-lower-case.md"
{ echo "---"; sed 's/^id: .*/id: ADR-20260101-unclosed/; /^---$/d' "${adrs}/ADR-20260101-use-x.md"; } > "${adrs}/ADR-20260101-unclosed.md"
# Dated naming: a pre-0.4.0 sequence-numbered record and its old-format index
# line, an id that is not the file stem, a date: that differs from the name, an
# impossible date, and a superseded-by that is not a dated id.
sed 's/^id: .*/id: ADR-0008/' "${adrs}/ADR-20260101-use-x.md" > "${adrs}/ADR-0008-legacy.md"
echo "- ADR-0008-legacy — accepted — 2026-01-01 — Legacy" >> "${adrs}/README.md"
sed 's/^id: .*/id: ADR-20260101-other/' "${adrs}/ADR-20260101-use-x.md" > "${adrs}/ADR-20260101-wrong-id.md"
sed 's/^id: .*/id: ADR-20260202-wrong-date/' "${adrs}/ADR-20260101-use-x.md" > "${adrs}/ADR-20260202-wrong-date.md"
sed 's/^id: .*/id: ADR-20261301-bad-month/; s/^date: .*/date: 2026-13-01/' "${adrs}/ADR-20260101-use-x.md" \
  > "${adrs}/ADR-20261301-bad-month.md"
sed 's/^id: .*/id: ADR-20260101-old-ref/; s/^status: .*/status: superseded/; s/^superseded-by:.*/superseded-by: ADR-0001/' \
  "${adrs}/ADR-20260101-use-x.md" > "${adrs}/ADR-20260101-old-ref.md"
# A date with nine digits, a calendar date that does not exist, a plan still
# referencing a sequence-numbered spec, and an index line that kept its old
# date column after the record was renamed.
cp "${adrs}/ADR-20260101-use-x.md" "${adrs}/ADR-202601011-typo.md"
sed 's/^id: .*/id: ADR-20260231-feb-thirty/; s/^date: .*/date: 2026-02-31/' "${adrs}/ADR-20260101-use-x.md" \
  > "${adrs}/ADR-20260231-feb-thirty.md"
sed 's/^id: .*/id: PLAN-20260101-old-refs/; s/^spec: .*/spec: SPEC-0001-old/' \
  "${drift}/docs/plans/PLAN-20260101-add-cache.md" > "${drift}/docs/plans/PLAN-20260101-old-refs.md"
fill_record "${TEMPLATES_DIR}/learnings/learning.template.md" "${drift}/docs/learnings/LRN-20260101-a-lesson.md" \
  's/^id: .*/id: LRN-20260101-a-lesson/'
sed -i.bak 's/^_No learnings yet\._$/- LRN-20260101-a-lesson — 2026-01-01 — A lesson/' "${drift}/docs/learnings/README.md" \
  && rm "${drift}/docs/learnings/README.md.bak"
# Template list items (a spec's `- In: <...>`, `- [ ] <...>`) left unfilled.
# Labeled lines of an optional section (Boundaries' `- Never:`) may be dropped.
fill_record "${TEMPLATES_DIR}/specs/spec.template.md" "${drift}/docs/specs/SPEC-20260101-a-need.md" \
  's/^id: .*/id: SPEC-20260101-a-need/; /^- Never: /d'
sed -i.bak 's/^_No specs yet\._$/- SPEC-20260101-a-need — draft — A need/' "${drift}/docs/specs/README.md" \
  && rm "${drift}/docs/specs/README.md.bak"
sed 's/^id: .*/id: SPEC-20260101-raw-scope/; s/^- In: .*/- In: <what this covers>/' \
  "${drift}/docs/specs/SPEC-20260101-a-need.md" > "${drift}/docs/specs/SPEC-20260101-raw-scope.md"
sed 's/^id: .*/id: SPEC-20260101-raw-criteria/; s/^- \[ \] .*/- [ ] <specific, testable condition>/' \
  "${drift}/docs/specs/SPEC-20260101-a-need.md" > "${drift}/docs/specs/SPEC-20260101-raw-criteria.md"
# A labeled line of a required section (Scope's `- Out:`) dropped.
sed 's/^id: .*/id: SPEC-20260101-no-out/; /^- Out: /d' \
  "${drift}/docs/specs/SPEC-20260101-a-need.md" > "${drift}/docs/specs/SPEC-20260101-no-out.md"
# A plan step without its `- Verify:` sub-line; a box left unticked under a
# status that says the work is complete (a `done` plan, an `implemented` spec).
# A ticked `implemented` spec conforms.
sed 's/^id: .*/id: PLAN-20260101-no-verify/; /^  - Verify: /d' \
  "${drift}/docs/plans/PLAN-20260101-add-cache.md" > "${drift}/docs/plans/PLAN-20260101-no-verify.md"
sed 's/^id: .*/id: PLAN-20260101-open-step/; s/^- \[x\] 1\./- [ ] 1./' \
  "${drift}/docs/plans/PLAN-20260101-add-cache.md" > "${drift}/docs/plans/PLAN-20260101-open-step.md"
sed 's/^id: .*/id: SPEC-20260101-open-criteria/; s/^status: .*/status: implemented/' \
  "${drift}/docs/specs/SPEC-20260101-a-need.md" > "${drift}/docs/specs/SPEC-20260101-open-criteria.md"
sed 's/^id: .*/id: SPEC-20260101-met-need/; s/^status: .*/status: implemented/; s/^- \[ \]/- [x]/' \
  "${drift}/docs/specs/SPEC-20260101-a-need.md" > "${drift}/docs/specs/SPEC-20260101-met-need.md"
echo "- SPEC-20260101-met-need — implemented — A met need" >> "${drift}/docs/specs/README.md"
# A conforming `done` plan: a `- Files:` filled by a nested list, a numbered box
# outside `## Steps` (no sub-lines needed), and an unticked box in fenced code.
{ awk '/^id: /{print "id: PLAN-20260101-nested-files"; next} /^  - Files: /{print "  - Files:"; print "    - a.sh"; next} {print}' \
    "${drift}/docs/plans/PLAN-20260101-add-cache.md"
  # shellcheck disable=SC2016 # the backticks are a literal Markdown fence
  printf -- '- [x] 1. checks pass\n\n```markdown\n- [ ] example\n```\n'
} > "${drift}/docs/plans/PLAN-20260101-nested-files.md"
echo "- PLAN-20260101-nested-files — done — Nested files" >> "${drift}/docs/plans/README.md"
# A conforming spec whose `- Out:` is filled by a nested list; a `done` plan
# with an unnumbered `*` step lacking its sub-lines (a checkpoint needs none).
sed 's/^id: .*/id: SPEC-20260101-nested-out/; s/^- Out: .*/- Out:\
  - a thing/' "${drift}/docs/specs/SPEC-20260101-a-need.md" > "${drift}/docs/specs/SPEC-20260101-nested-out.md"
echo "- SPEC-20260101-nested-out — draft — Nested out" >> "${drift}/docs/specs/README.md"
awk '/^id: /{print "id: PLAN-20260101-star-step"; next}
  /^## Steps$/{st=1} st && /^## Risks$/{print "* [ ] Unnumbered step"; print "- [x] Checkpoint: it holds"; print ""; st=0}
  {print}' "${drift}/docs/plans/PLAN-20260101-add-cache.md" > "${drift}/docs/plans/PLAN-20260101-star-step.md"
doctor_out="$(bash "${DOCTOR}" "${drift}")"
for expect in "WRONG_LAYOUT docs/adrs/0003-old-layout/" "BAD_NAME docs/adrs/0004-bare.md" \
  "INVALID_VALUE docs/adrs/ADR-20260101-bad-one.md — status" "MISSING_FIELD docs/adrs/ADR-20260101-bad-one.md" \
  "UNFILLED_PLACEHOLDER docs/adrs/ADR-20260101-raw-binds.md — still contains template text: Binds:" \
  "INVALID_VALUE docs/adrs/ADR-20260101-raw-binds.md — \`summary:\`" "BAD_NAME docs/adrs/adr-20260101-lower-case.md" \
  "MISSING_FRONT_MATTER docs/adrs/ADR-20260101-unclosed.md" "NUMBERED_ID docs/adrs/ADR-0008-legacy.md" \
  "INDEX_FORMAT docs/adrs/README.md — expected \`- ADR-YYYYMMDD-slug — status — one-line summary\`: - ADR-0008-legacy" \
  "INVALID_VALUE docs/adrs/ADR-20260101-wrong-id.md — id 'ADR-20260101-other' must be the file stem" \
  "INVALID_VALUE docs/adrs/ADR-20260202-wrong-date.md — date '2026-01-01' does not match" \
  "BAD_NAME docs/adrs/ADR-20261301-bad-month.md — '20261301' in the name is not a YYYYMMDD date" \
  "INVALID_VALUE docs/adrs/ADR-20260101-old-ref.md — status superseded needs" \
  "BAD_NAME docs/adrs/ADR-202601011-typo.md" \
  "BAD_NAME docs/adrs/ADR-20260231-feb-thirty.md — '20260231' in the name is not a YYYYMMDD date" \
  "INVALID_VALUE docs/plans/PLAN-20260101-old-refs.md — spec 'SPEC-0001-old' is not a SPEC-YYYYMMDD-slug id" \
  "INDEX_FORMAT docs/learnings/README.md — LRN-20260101-a-lesson: drop the old date column" \
  "UNFILLED_PLACEHOLDER docs/specs/SPEC-20260101-raw-scope.md — still contains template text: - In: <what this covers>" \
  "UNFILLED_PLACEHOLDER docs/specs/SPEC-20260101-raw-criteria.md — still contains template text: - [ ] <specific, testable condition>" \
  "MISSING_SECTION docs/specs/SPEC-20260101-no-out.md — no filled-in \`- Out:\` line" \
  "MISSING_SECTION docs/plans/PLAN-20260101-no-verify.md — no filled-in \`- Verify:\` line under the item at line" \
  "UNTICKED_BOX docs/plans/PLAN-20260101-open-step.md — status done" \
  "UNTICKED_BOX docs/specs/SPEC-20260101-open-criteria.md — status implemented" \
  "MISSING_SECTION docs/plans/PLAN-20260101-star-step.md — no filled-in \`- Files:\` line under the item at line" \
  "UNTICKED_BOX docs/plans/PLAN-20260101-star-step.md — status done"; do
  case "${doctor_out}" in
    *"] ${expect}"*) echo "ok: doctor reports ${expect}" ;;
    *) fail "doctor did not report ${expect}: ${doctor_out}" ;;
  esac
done
case "${doctor_out}" in
  *ADR-20260101-use-x*|*MEM-20260101-a-fact*|*PLAN-20260101-add-cache*|*SPEC-20260101-a-need*|*SPEC-20260101-met-need*|*PLAN-20260101-nested-files*|*SPEC-20260101-nested-out*) fail "doctor flagged a conforming record: ${doctor_out}" ;;
esac
rm -r "${adrs}/ADR-20260101-bad-one.md" "${adrs}/0003-old-layout" "${adrs}/0004-bare.md" \
  "${adrs}/ADR-20260101-raw-binds.md" "${adrs}/adr-20260101-lower-case.md" "${adrs}/ADR-20260101-unclosed.md" \
  "${adrs}/ADR-0008-legacy.md" "${adrs}/ADR-20260101-wrong-id.md" "${adrs}/ADR-20260202-wrong-date.md" \
  "${adrs}/ADR-20261301-bad-month.md" "${adrs}/ADR-20260101-old-ref.md" "${adrs}/ADR-202601011-typo.md" \
  "${adrs}/ADR-20260231-feb-thirty.md" "${drift}/docs/plans/PLAN-20260101-old-refs.md" \
  "${drift}/docs/specs/SPEC-20260101-raw-scope.md" "${drift}/docs/specs/SPEC-20260101-raw-criteria.md" \
  "${drift}/docs/specs/SPEC-20260101-no-out.md" "${drift}/docs/plans/PLAN-20260101-no-verify.md" \
  "${drift}/docs/plans/PLAN-20260101-open-step.md" "${drift}/docs/specs/SPEC-20260101-open-criteria.md" \
  "${drift}/docs/plans/PLAN-20260101-star-step.md"
sed -i.bak '/^- ADR-0008-legacy /d' "${adrs}/README.md" && rm "${adrs}/README.md.bak"
sed -i.bak 's/^- LRN-20260101-a-lesson — 2026-01-01 — /- LRN-20260101-a-lesson — /' "${drift}/docs/learnings/README.md" \
  && rm "${drift}/docs/learnings/README.md.bak"
if LC_ALL=C bash "${DOCTOR}" "${drift}" >/dev/null; then
  echo "ok: tree conforms once the record findings are resolved (abandoned pointer stub allowed)"
else
  fail "doctor still reports findings after --fix and the record fixes: $(bash "${DOCTOR}" "${drift}")"
fi

# --- 6. Injected context stays within its word budget ------------------------
# context/docs-structure.md is added to every session of every consuming repo;
# CLAUDE.md requires it to stay a thin pointer. The budget is a ratchet against
# creep — if a change genuinely needs more room, raise it deliberately here.
note "injected context word budget"
check_word_budget() { # $1 = context file, $2 = budget in words, $3 = where detail goes instead
  local file="$1" budget="$2" words label
  label="${file#"${REPO_ROOT}/plugins/"}"
  if [ ! -f "${file}" ]; then
    fail "injected context file is missing (was it moved without updating checks.sh?): ${file}"
    return
  fi
  # wc -w is the same command CLAUDE.md documents for the manual check.
  words="$(( $(wc -w < "${file}") ))"
  if [ "${words}" -le "${budget}" ]; then
    echo "ok: ${label} is ${words} words (budget ${budget})"
  else
    fail "${label} is ${words} words, over the ${budget}-word budget — it is injected into every session of every consuming repo; trim it or move detail into $3"
  fi
}
check_word_budget "${CONTEXT_FILE}" 200 "the folder READMEs"
check_word_budget "${SDLC_CONTEXT_FILE}" 80 "the workflow.md template"

# --- 7. Every plugin has an up-to-date root visual map -----------------------
# Per CLAUDE.md: each plugin under plugins/ has <name>.md at the repository root
# (Mermaid diagrams), linked from README.md, and updated with every plugin
# change. As a cheap drift guard, every skill, hook handler, agent, and command
# the plugin ships must be mentioned in its map.
note "plugin visual maps"
for pdir in "${REPO_ROOT}"/plugins/*/; do
  pdir="${pdir%/}"
  name="$(basename "${pdir}")"
  map="${REPO_ROOT}/${name}.md"
  if [ ! -f "${map}" ]; then
    fail "plugin ${name} has no visual map at the repository root: ${name}.md"
    continue
  fi
  grep -q '^```mermaid' "${map}" || fail "${name}.md contains no mermaid diagram"
  grep -qF "(${name}.md)" "${REPO_ROOT}/README.md" || fail "README.md does not link ${name}.md"
  missing_items=""
  for item in "${pdir}"/skills/*/ "${pdir}"/hooks-handlers/*.sh "${pdir}"/agents/*.md "${pdir}"/commands/*.md; do
    [ -e "${item}" ] || continue
    item="$(basename "${item}")"
    case "${item}" in *.md) item="${item%.md}" ;; esac
    grep -qF "${item}" "${map}" || missing_items="${missing_items} ${item}"
  done
  if [ -n "${missing_items}" ]; then
    fail "${name}.md does not mention:${missing_items} — update the map with the plugin"
  else
    echo "ok: ${name}.md exists, is linked, and covers the plugin's artifacts"
  fi
done

# --- 7b. The generated workflow page is up to date ---------------------------
# stella-agentic-workflow-sdlc.html is built from the plugins' own files, so a
# plugin change that is not followed by a rebuild shows up here.
note "generated workflow page"
if page="$(bash "${REPO_ROOT}/scripts/build-workflow-html.sh" --stdout)"; then
  if [ -f "${REPO_ROOT}/${SDLC_FOLDER}.html" ] \
    && [ "${page}" = "$(tr -d '\r' < "${REPO_ROOT}/${SDLC_FOLDER}.html")" ]; then
    echo "ok: ${SDLC_FOLDER}.html matches the plugin files"
  else
    fail "${SDLC_FOLDER}.html is out of date — run: bash scripts/build-workflow-html.sh"
  fi
  # Every hook command in both hooks.json files must appear on the page.
  expected_hooks="$(cat "${PLUGIN_DIR}/hooks/hooks.json" "${SDLC_DIR}/hooks/hooks.json" | grep -c '"command"[[:space:]]*:')"
  shown_hooks="$(printf '%s\n' "${page}" | grep -c '<details class="hook">')"
  if [ "${expected_hooks}" -eq "${shown_hooks}" ] && [ "${shown_hooks}" -gt 0 ]; then
    echo "ok: the page shows all ${shown_hooks} hooks"
  else
    fail "the page shows ${shown_hooks} hooks, hooks.json registers ${expected_hooks} — fix the parsing in build-workflow-html.sh"
  fi
  # Matched in the shell: piped into grep -q, a page larger than a pipe buffer
  # fails the pipeline under pipefail when grep leaves at the first match.
  if [[ "${page}" == *'<div class="lane">'* ]]; then
    echo "ok: the page draws the track chains from workflow.md"
  else
    fail "the page has no track lanes — the section 2 bullets of workflow.md no longer parse"
  fi
else
  fail "build-workflow-html.sh exited non-zero"
fi

# --- 8. Plugin dependencies are installable ----------------------------------
# A dependency on another marketplace installs only if marketplace.json lists
# that marketplace in allowCrossMarketplaceDependenciesOn. Declared only in
# plugin.json, a non-allowlisted one is skipped silently and the plugin then
# fails to load; declared in the marketplace entry too, the install is refused
# with an error. So both lists must exist and match.
note "plugin dependencies"
MARKETPLACE_JSON="${REPO_ROOT}/.claude-plugin/marketplace.json"
# Every jq output read below goes through tr: a native Windows jq.exe ends its lines with CRLF.
MARKETPLACE_NAME="$(jq -r '.name // empty' "${MARKETPLACE_JSON}" | tr -d '\r')" \
  || fail "cannot read the marketplace name from .claude-plugin/marketplace.json"
# Normalises "name", "name@marketplace", and {name, marketplace, version} to one
# "name[@marketplace][ version]" string each.
DEPS_JQ='[(.dependencies // [])[] | if type == "object" then .name + (if .marketplace then "@" + .marketplace else "" end) + (if .version then " " + .version else "" end) else . end] | sort | .[]'
for pdir in "${REPO_ROOT}"/plugins/*/; do
  name="$(basename "${pdir%/}")"
  failures_before=${failures}
  # A jq failure must fail the check: its empty output would read as "no dependencies".
  if ! manifest_deps="$(jq -r "${DEPS_JQ}" "${pdir}.claude-plugin/plugin.json" | tr -d '\r')"; then
    fail "${name}: cannot read the dependencies in plugin.json"
    continue
  fi
  if ! entry_deps="$(jq -r --arg n "${name}" ".plugins[] | select(.name == \$n) | ${DEPS_JQ}" "${MARKETPLACE_JSON}" | tr -d '\r')"; then
    fail "${name}: cannot read the dependencies in its marketplace.json entry"
    continue
  fi
  if [ "${manifest_deps}" != "${entry_deps}" ]; then
    fail "${name}: dependencies in plugin.json and in its marketplace.json entry differ"
  fi
  while IFS= read -r dep; do
    dep="${dep%% *}" # the version constraint plays no part in where it installs from
    # Qualified with this marketplace's own name, it must be one of its plugins.
    case "${dep}" in *@"${MARKETPLACE_NAME}") dep="${dep%@*}" ;; esac
    case "${dep}" in
      *@*)
        if ! jq -e --arg m "${dep#*@}" '(.allowCrossMarketplaceDependenciesOn // []) | index($m)' \
            "${MARKETPLACE_JSON}" >/dev/null; then
          fail "${name}: dependency ${dep} is in a marketplace missing from allowCrossMarketplaceDependenciesOn"
        fi
        ;;
      "") : ;;
      *)
        if ! jq -e --arg n "${dep}" '.plugins | map(.name) | index($n)' "${MARKETPLACE_JSON}" >/dev/null; then
          fail "${name}: dependency ${dep} is not a plugin of this marketplace"
        fi
        ;;
    esac
  done <<< "${manifest_deps}"
  [ "${failures}" -eq "${failures_before}" ] \
    && echo "ok: ${name} ($(printf '%s' "${manifest_deps}" | grep -c . || true) dependencies)"
done

# --- summary -----------------------------------------------------------------
echo
if [ "${failures}" -gt 0 ]; then
  echo "${failures} check(s) FAILED." >&2
  exit 1
fi
echo "All checks passed."
