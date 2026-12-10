#!/usr/bin/env bash
# Builds stella-agentic-workflow-sdlc.html: one self-contained page showing how
# the development workflow works and what reaches a session's context.
# Everything on the page except its short section intros is read from the
# plugins' own files (manifests, hooks.json, hook handlers, injected context,
# skills, the workflow.md and config.md templates), so the page cannot drift:
# scripts/checks.sh rebuilds it and fails when the committed file differs.
# Usage: build-workflow-html.sh [--stdout]   (default: write the file)
# Needs only bash, awk, sed, grep, wc, sort — no jq, no network.
set -euo pipefail
# Every filter here reads its whole input: one that stopped early (head, awk's
# exit) would kill the writer with SIGPIPE, and pipefail would end the build.
export LC_ALL=C

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOCS="${REPO_ROOT}/plugins/stella-agentic-workflow-docs"
SDLC="${REPO_ROOT}/plugins/stella-agentic-workflow-sdlc"
FOLDER="stella-agentic-workflow-sdlc"
TMPL="${SDLC}/templates/${FOLDER}"
OUT="${REPO_ROOT}/${FOLDER}.html"

text() { tr -d '\r' < "$1"; }
# Whitespace-separated words, counted by awk: wc -w disagrees between platforms
# on a word that is a lone non-ASCII character (an em dash, an arrow).
count_words() { awk '{ n += NF } END { print n + 0 }'; }
words() { text "$1" | count_words; }
esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
# Inline Markdown on already-joined lines: links become their text, then code,
# bold, and a whole-line _placeholder_.
inline() {
  # shellcheck disable=SC2016 # the backticks are Markdown, not a command substitution
  esc | sed -E \
    -e 's/\[([^]]*)\]\([^)]*\)/\1/g' \
    -e 's/`([^`]*)`/<code>\1<\/code>/g' \
    -e 's/\*\*([^*]*)\*\*/<strong>\1<\/strong>/g' \
    -e 's/^(P	)_([^_]+)_$/\1<em>\2<\/em>/'
}
version() { text "$1/.claude-plugin/plugin.json" | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed -n '1p'; }

# Markdown -> one block per line, "TYPE<tab>text" (H1.., P, LI, OL, TH, TR).
# Fenced blocks (the Mermaid diagram) and HTML comments are dropped.
md_blocks() {
  awk '
    function flush() { if (type != "") { print type "\t" buf; type = ""; buf = "" } }
    /^```/ { flush(); fence = !fence; next }
    fence { next }
    /^<!--/ { flush(); if ($0 !~ /-->/) comment = 1; next }
    comment { if ($0 ~ /-->/) comment = 0; next }
    /^#+ / { flush(); n = index($0, " ") - 1; print "H" n "\t" substr($0, n + 2); table = 0; next }
    /^\|/ { flush(); if ($0 ~ /^\|[ :|-]+$/) next; print (table ? "TR" : "TH") "\t" $0; table = 1; next }
    { table = 0 }
    /^[ \t]*$/ { flush(); next }
    /^- / { flush(); type = "LI"; buf = substr($0, 3); next }
    /^[0-9]+\. / { flush(); type = "OL"; sub(/^[0-9]+\. /, ""); buf = $0; next }
    { sub(/^[ \t]+/, ""); if (type == "") { type = "P"; buf = $0 } else buf = buf " " $0 }
    END { flush() }
  '
}

# Blocks -> HTML. With lanes=1, a list item "<strong>Name</strong>: a → b → c"
# becomes a lane of steps, so the track chains are drawn from the text itself.
blocks_html() {
  awk -v lanes="${1:-0}" '
    function shut() {
      if (open == "ul") print "</ul>"
      else if (open == "ol") print "</ol>"
      else if (open == "table") print "</tbody></table></div>"
      else if (open == "lanes") print "</div>"
      open = ""
    }
    function want(x) {
      if (open == x) return
      shut(); open = x
      if (x == "ul") print "<ul>"
      else if (x == "ol") print "<ol>"
      else if (x == "lanes") print "<div class=\"lanes\">"
    }
    function row(line, tag,    n, i, c, cells) {
      sub(/^\|[ \t]*/, "", line); sub(/[ \t]*\|[ \t]*$/, "", line)
      n = split(line, cells, /[ \t]*\|[ \t]*/)
      printf "<tr>"
      for (i = 1; i <= n; i++) { c = cells[i]; printf "<%s>%s</%s>", tag, c, tag }
      print "</tr>"
    }
    {
      t = $0; sub(/\t.*/, "", t)
      s = substr($0, length(t) + 2)
    }
    t == "H1" { next }
    t ~ /^H/ { shut(); l = substr(t, 2) + 1; print "<h" l ">" s "</h" l ">"; next }
    t == "P" { shut(); print "<p>" s "</p>"; next }
    t == "OL" { want("ol"); print "<li>" s "</li>"; next }
    t == "TH" { shut(); open = "table"; print "<div class=\"tablewrap\"><table><thead>"; row(s, "th"); print "</thead><tbody>"; next }
    t == "TR" { row(s, "td"); next }
    t == "LI" {
      if (lanes && s ~ /^<strong>[^<]*<\/strong>[^:]*: / && index(s, " → ")) {
        match(s, /^<strong>[^<]*<\/strong>/)
        name = substr(s, 9, RLENGTH - 17)
        rest = substr(s, RLENGTH + 1); sub(/^[^:]*: /, "", rest)
        n = split(rest, steps, " → ")
        want("lanes")
        print "<div class=\"lane\"><div class=\"lane-name\">" name "</div><ol class=\"steps\">"
        for (i = 1; i <= n; i++) print "<li>" steps[i] "</li>"
        print "</ol></div>"
        next
      }
      want("ul"); print "<li>" s "</li>"; next
    }
    END { shut() }
  '
}
render_md() { text "$1" | md_blocks | inline | blocks_html "${2:-0}"; }

# hooks.json -> "event<tab>matcher<tab>handler" per command, without jq.
hook_rows() {
  text "$1/hooks/hooks.json" | awk '
    /^[ \t]*"[A-Za-z]+"[ \t]*:[ \t]*\[/ {
      k = $0; sub(/^[ \t]*"/, "", k); sub(/".*/, "", k)
      if (k != "hooks") { ev = k; m = "" }
      next
    }
    /"matcher"/ { m = $0; sub(/.*"matcher"[ \t]*:[ \t]*"/, "", m); sub(/".*/, "", m); next }
    /"command"[ \t]*:/ { h = $0; sub(/.*hooks-handlers\//, "", h); sub(/\.sh.*/, ".sh", h); print ev "\t" (m == "" ? "every time" : m) "\t" h; next }
    /^[ \t]*\]/ { m = "" }
  '
}
# A script describes itself in the comment block under its shebang.
header_comment() { text "$1" | awk 'NR == 1 || past { next } /^#/ { sub(/^# ?/, ""); print; next } { past = 1 }' | esc; }

hooks_section() {
  local plugin dir ev matcher handler
  for dir in "${DOCS}" "${SDLC}"; do
    plugin="$(basename "${dir}")"
    while IFS=$'\t' read -r ev matcher handler; do
      [ -n "${ev}" ] || continue
      printf '<details class="hook"><summary><span class="ev">%s</span><span class="when">%s</span><code>%s</code><span class="plugin">%s</span></summary><pre>' \
        "${ev}" "$(printf '%s' "${matcher}" | esc)" "${handler}" "${plugin#stella-agentic-workflow-}"
      header_comment "${dir}/hooks-handlers/${handler}"
      printf '</pre></details>\n'
    done < <(hook_rows "${dir}")
  done
}

# The lines the sdlc hook can add to a session: every echo to stdout in its two
# scripts that starts with the plugin's name (or NOTE:).
messages() {
  local f
  for f in "${SDLC}/hooks-handlers/session-start.sh" "${SDLC}/scripts/deploy-workflow.sh"; do
    text "${f}" | grep -E '^[[:space:]]*echo "(NOTE: )?stella-agentic-workflow-sdlc: ' | grep -v '>&2' || true
  done | sed -E -e 's/^[[:space:]]*echo "//' -e 's/"[[:space:]]*$//' -e 's/\\"/"/g' -e "s/\\\$\\{FOLDER\\}/${FOLDER}/g" \
    | esc | sed -e 's/^/<li>/' -e 's/$/<\/li>/'
}

# One always-loaded piece of context: a bar sized against the largest one.
ctx_card() { # $1 title, $2 how it gets there, $3 file, $4 widest word count
  local w; w="$(words "$3")"
  printf '<article class="ctx"><header><h3>%s</h3><span class="count">%s words, about %s tokens</span></header>\n' "$1" "${w}" "$(( w * 4 / 3 ))"
  printf '<div class="bar"><span style="width:%s%%"></span></div><p class="how">%s</p>\n<pre>' "$(( w * 100 / $4 ))" "$2"
  text "$3" | grep -v '^<!--' | esc
  printf '</pre></article>\n'
}

skills_rows() {
  local d name
  for d in "${DOCS}"/skills/*/ "${SDLC}"/skills/*/; do
    [ -f "${d}SKILL.md" ] || continue
    name="$(basename "${d}")"
    printf '<tr><td><code>%s</code></td><td>%s</td><td>%s</td></tr>\n' "${name}" \
      "$(text "${d}SKILL.md" | sed -n 's/^description: //p' | sed -n '1p' | count_words)" "$(words "${d}SKILL.md")"
  done
}

deps_items() {
  text "${SDLC}/.claude-plugin/plugin.json" | awk '
    /"dependencies"/ { on = 1; next }
    on && /\]/ { on = 0; next }
    on { gsub(/[", \t]/, ""); if ($0 != "") print }
  ' | while IFS= read -r dep; do
    case "${dep}" in
      *@*) printf '<li><code>%s</code><span>%s</span></li>\n' "${dep%@*}" "${dep#*@}" ;;
      *) printf '<li><code>%s</code><span>this marketplace</span></li>\n' "${dep}" ;;
    esac
  done
}

build() {
  local w_block w_docs w_sdlc widest v_sdlc v_docs
  w_block="$(words "${DOCS}/templates/claude-md-block.md")"
  w_docs="$(words "${DOCS}/context/docs-structure.md")"
  w_sdlc="$(words "${SDLC}/context/dev-workflow.md")"
  widest="$(printf '%s\n' "${w_block}" "${w_docs}" "${w_sdlc}" | sort -n | tail -n 1)"
  v_sdlc="$(version "${SDLC}")"
  v_docs="$(version "${DOCS}")"

  cat <<'HTML'
<!DOCTYPE html>
<!-- Generated by scripts/build-workflow-html.sh from the plugins' own files. Do not edit: change the plugin, then rebuild. -->
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>stella.agentic.workflow.sdlc: how it works</title>
<style>
:root {
  --bg: #f6f5f1; --surface: #ffffff; --ink: #1d2024; --muted: #5e6670; --line: #dcd9d0;
  --accent: #0b6e6a; --accent-soft: #dcefed; --warm: #a4511c; --warm-soft: #f7e6d8; --code: #efede6;
}
@media (prefers-color-scheme: dark) {
  :root {
    --bg: #14171a; --surface: #1c2024; --ink: #e6e8ea; --muted: #9aa3ad; --line: #2e343a;
    --accent: #5cc7c0; --accent-soft: #17302f; --warm: #e8a06c; --warm-soft: #33241a; --code: #262b30;
  }
}
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--ink); font: 16px/1.55 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }
main { max-width: 1040px; margin: 0 auto; padding: 0 20px 80px; }
.hero { padding: 56px 0 28px; border-bottom: 1px solid var(--line); }
.hero h1 { margin: 0 0 8px; font-size: clamp(1.7rem, 4vw, 2.5rem); line-height: 1.15; letter-spacing: -0.02em; }
.hero p { margin: 0; max-width: 62ch; color: var(--muted); }
.meta { display: flex; flex-wrap: wrap; gap: 8px; margin-top: 18px; }
.meta span { font-size: 0.82rem; padding: 3px 10px; border: 1px solid var(--line); border-radius: 999px; color: var(--muted); background: var(--surface); }
nav { display: flex; flex-wrap: wrap; gap: 6px 18px; padding: 14px 0; font-size: 0.9rem; }
nav a { color: var(--accent); text-decoration: none; }
nav a:hover { text-decoration: underline; }
section { padding-top: 44px; }
section > h2 { margin: 0 0 6px; font-size: 1.45rem; letter-spacing: -0.01em; }
section > .lead { margin: 0 0 20px; max-width: 70ch; color: var(--muted); }
h3 { margin: 28px 0 8px; font-size: 1.08rem; }
h4 { margin: 20px 0 6px; font-size: 1rem; }
p, li { max-width: 78ch; }
code { font: 0.88em ui-monospace, "Cascadia Code", Consolas, monospace; background: var(--code); padding: 1px 5px; border-radius: 4px; overflow-wrap: anywhere; }
pre { margin: 0; padding: 12px 14px; background: var(--code); border-radius: 8px; font: 0.82rem/1.5 ui-monospace, "Cascadia Code", Consolas, monospace; white-space: pre-wrap; overflow-wrap: anywhere; }
.grid { display: grid; gap: 14px; grid-template-columns: repeat(auto-fit, minmax(290px, 1fr)); }
.ctx, .card { background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 16px; min-width: 0; }
.ctx header { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: baseline; gap: 4px 12px; }
.ctx h3, .card h3 { margin: 0; }
.count { font-size: 0.82rem; color: var(--muted); font-variant-numeric: tabular-nums; }
.bar { height: 6px; margin: 10px 0; background: var(--code); border-radius: 3px; overflow: hidden; }
.bar span { display: block; height: 100%; background: var(--accent); }
.how { margin: 0 0 10px; font-size: 0.9rem; color: var(--muted); }
.timeline { list-style: none; margin: 0; padding: 0; display: grid; gap: 10px; counter-reset: step; }
.timeline > li { position: relative; max-width: none; padding: 12px 16px 12px 52px; background: var(--surface); border: 1px solid var(--line); border-radius: 12px; counter-increment: step; }
.timeline > li::before { content: counter(step); position: absolute; left: 14px; top: 12px; width: 26px; height: 26px; border-radius: 50%; background: var(--accent-soft); color: var(--accent); font-weight: 600; font-size: 0.85rem; display: grid; place-items: center; }
.timeline strong { display: block; }
.timeline span { color: var(--muted); font-size: 0.93rem; }
.hook { background: var(--surface); border: 1px solid var(--line); border-radius: 10px; margin-bottom: 8px; }
.hook summary { display: flex; flex-wrap: wrap; align-items: center; gap: 6px 12px; padding: 10px 14px; cursor: pointer; }
.hook pre { margin: 0 14px 14px; }
.ev { font-weight: 600; min-width: 108px; }
.when { font-size: 0.85rem; color: var(--muted); min-width: 96px; }
.plugin { margin-left: auto; font-size: 0.78rem; padding: 2px 9px; border-radius: 999px; background: var(--accent-soft); color: var(--accent); }
.lanes { display: grid; gap: 12px; margin: 16px 0; }
.lane { background: var(--surface); border: 1px solid var(--line); border-left: 4px solid var(--accent); border-radius: 12px; padding: 14px 16px; }
.lane-name { font-weight: 700; margin-bottom: 10px; }
.steps { list-style: none; margin: 0; padding: 0; display: flex; flex-wrap: wrap; gap: 8px 26px; counter-reset: s; }
.steps li { position: relative; max-width: 34ch; padding: 8px 12px; background: var(--code); border-radius: 8px; font-size: 0.92rem; }
.steps li:not(:last-child)::after { content: "\2192"; position: absolute; right: -20px; top: 50%; transform: translateY(-50%); color: var(--muted); }
.tablewrap { overflow-x: auto; margin: 14px 0; border: 1px solid var(--line); border-radius: 10px; background: var(--surface); }
table { border-collapse: collapse; width: 100%; font-size: 0.93rem; }
th, td { text-align: left; vertical-align: top; padding: 9px 12px; border-bottom: 1px solid var(--line); }
tr:last-child td { border-bottom: 0; }
th { font-size: 0.8rem; text-transform: uppercase; letter-spacing: 0.04em; color: var(--muted); }
td:nth-child(n+2):not(:last-child) { font-variant-numeric: tabular-nums; }
.owner { display: inline-block; margin: 6px 0 10px; font-size: 0.78rem; padding: 2px 9px; border-radius: 999px; }
.owner.plugin-owned { background: var(--accent-soft); color: var(--accent); }
.owner.repo-owned { background: var(--warm-soft); color: var(--warm); }
.msgs { margin: 10px 0 0; padding-left: 20px; }
.msgs li { margin-bottom: 8px; font-size: 0.9rem; max-width: none; }
.deps { list-style: none; margin: 0; padding: 0; display: grid; gap: 8px; grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); }
.deps li { display: flex; flex-direction: column; gap: 2px; max-width: none; padding: 12px 14px; background: var(--surface); border: 1px solid var(--line); border-radius: 10px; }
.deps span { font-size: 0.82rem; color: var(--muted); }
.doc { background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 4px 20px 16px; }
.doc .tablewrap { background: transparent; }
footer { margin-top: 56px; padding-top: 16px; border-top: 1px solid var(--line); font-size: 0.85rem; color: var(--muted); }
</style>
</head>
<body>
<main>
HTML

  cat <<HTML
<div class="hero">
<h1>How the development workflow works</h1>
<p>What the <code>stella-agentic-workflow-sdlc</code> plugin puts into a repository and into each Claude Code session, and the path a code change takes from request to close-out.</p>
<div class="meta"><span>sdlc plugin v${v_sdlc}</span><span>docs plugin v${v_docs}</span><span>generated from the plugin files</span></div>
</div>
<nav><a href="#session">A session, step by step</a><a href="#context">What is in context</a><a href="#hooks">Hooks</a><a href="#files">Files in the repository</a><a href="#workflow">The workflow</a><a href="#config">Repository settings</a><a href="#requires">Required plugins</a></nav>

<section id="session">
<h2>A session, step by step</h2>
<p class="lead">Nothing about the workflow is loaded in full up front. A session starts with short pointers and reads the rest only when it is about to change code.</p>
<ol class="timeline">
<li><strong>Session starts</strong><span>Claude Code loads the repository's <code>CLAUDE.md</code>, which carries the docs plugin's managed block (${w_block} words).</span></li>
<li><strong>SessionStart hooks run</strong><span>The docs plugin injects its pointer to <code>docs/</code> (${w_docs} words). The sdlc plugin injects its pointer to the workflow (${w_sdlc} words) and makes sure <code>docs/${FOLDER}/</code> holds a current <code>workflow.md</code> and a <code>config.md</code>.</span></li>
<li><strong>The user asks for something</strong><span>Questions and reviews change no code, so the workflow is never read and costs nothing more.</span></li>
<li><strong>Before changing code</strong><span>The session reads <code>workflow.md</code> ($(words "${TMPL}/workflow.md") words) and <code>config.md</code>, then proposes a track and waits for the answer.</span></li>
<li><strong>The track runs</strong><span>Each tool in the chain loads its own instructions only when it is invoked.</span></li>
<li><strong>Session ends</strong><span>The docs plugin's Stop hook asks once whether anything durable should be recorded in <code>docs/</code>.</span></li>
</ol>
</section>

<section id="context">
<h2>What is in context</h2>
<p class="lead">These three texts are in every session of a repository that uses both plugins, shown here word for word. Everything else on this page is loaded on demand.</p>
<div class="grid">
HTML
  ctx_card "CLAUDE.md block" "Kept in the repository's <code>CLAUDE.md</code> by the docs plugin, so it also reaches sessions where the plugins are not installed." "${DOCS}/templates/claude-md-block.md" "${widest}"
  ctx_card "Docs pointer" "Printed by the docs plugin's SessionStart hook." "${DOCS}/context/docs-structure.md" "${widest}"
  ctx_card "Workflow pointer" "Printed by the sdlc plugin's SessionStart hook, only where the docs framework is set up." "${SDLC}/context/dev-workflow.md" "${widest}"
  cat <<HTML
</div>
<h3>Skills: a name and description always, the body on demand</h3>
<p>Each skill adds its name and one-line description to every session. Its body is read only when the skill is invoked. The sdlc plugin ships no skills of its own; it drives these and the tools of the plugins it requires.</p>
<div class="tablewrap"><table><thead><tr><th>Skill</th><th>Description, words (every session)</th><th>Whole file, words (when invoked)</th></tr></thead><tbody>
HTML
  skills_rows
  cat <<HTML
</tbody></table></div>
</section>

<section id="hooks">
<h2>Hooks</h2>
<p class="lead">Every hook the two plugins register, read from their <code>hooks.json</code>. Open one to see how its handler describes itself.</p>
HTML
  hooks_section
  cat <<HTML
</section>

<section id="files">
<h2>Files in the repository</h2>
<p class="lead">The sdlc plugin writes two files, both in <code>docs/${FOLDER}/</code>, and nothing else.</p>
<div class="grid">
<article class="card"><h3><code>workflow.md</code></h3><span class="owner plugin-owned">owned by the plugin</span>
<p class="how">$(words "${TMPL}/workflow.md") words. First line: <code>$(text "${TMPL}/workflow.md" | sed -n '1p' | sed -E 's/^<!-- ([^.]*\.[^.]*\.[^.]*)\..*/\1/' | esc)</code></p></article>
<article class="card"><h3><code>config.md</code></h3><span class="owner repo-owned">owned by the repository</span>
<p class="how">$(words "${TMPL}/config.md") words as created. Sections: $(text "${TMPL}/config.md" | sed -n 's/^## //p' | esc | sed -e 's/^/<code>/' -e 's/$/<\/code>/' | paste -sd ' ' -)</p></article>
</div>
<h3>How the deploy script describes itself</h3>
<pre>
HTML
  header_comment "${SDLC}/scripts/deploy-workflow.sh"
  cat <<HTML
</pre>
<h3>What the hook can tell the session</h3>
<p>Besides the pointer, these are all the lines the sdlc hook can add to a session's context. In a repository that is set up and current it adds none.</p>
<ul class="msgs">
HTML
  messages
  cat <<HTML
</ul>
</section>

<section id="workflow">
<h2>The workflow</h2>
<p class="lead">The content of <code>workflow.md</code> as deployed, with each track's chain drawn from its own text.</p>
<div class="doc">
HTML
  render_md "${TMPL}/workflow.md" 1
  cat <<HTML
</div>
</section>

<section id="config">
<h2>Repository settings</h2>
<p class="lead">The <code>config.md</code> a repository starts from. It is created once and never overwritten, and it wins where it disagrees with <code>workflow.md</code>.</p>
<div class="doc">
HTML
  render_md "${TMPL}/config.md" 0
  cat <<HTML
</div>
</section>

<section id="requires">
<h2>Required plugins</h2>
<p class="lead">Installing the sdlc plugin installs these with it, and it does not load without them.</p>
<ul class="deps">
HTML
  deps_items
  cat <<HTML
</ul>
</section>

<footer>Generated by <code>scripts/build-workflow-html.sh</code>. Do not edit this file: change the plugin and rebuild. <code>scripts/checks.sh</code> fails when it is out of date.</footer>
</main>
</body>
</html>
HTML
}

if [ "${1:-}" = "--stdout" ]; then
  build
else
  build > "${OUT}.tmp"
  mv "${OUT}.tmp" "${OUT}"
  echo "Wrote ${OUT#"${REPO_ROOT}/"}"
fi
