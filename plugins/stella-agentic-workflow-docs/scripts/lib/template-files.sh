#!/usr/bin/env bash
# Single definition of the framework files that make up the docs/ structure.
# scripts/init-docs.sh (which copies them), scripts/doctor-docs.sh, and every
# hook in hooks-handlers/ (which check whether they are present) source this
# file, so the bootstrapper and the bootstrap checks can never disagree about
# what is required.

# Only *.md files count as framework files — the framework repo's checks.sh
# rejects anything else in templates/docs so nothing is silently skipped here.
# Prints one path per line, relative to the templates/docs/ tree.
# Usage: template_files <templates_dir>
template_files() {
  local templates_dir="$1" src
  find "${templates_dir}" -type f -name '*.md' | sort | while IFS= read -r src; do
    printf '%s\n' "${src#"${templates_dir}/"}"
  done
}

# Succeeds when every framework file is present under <docs_dir>. Zero
# enumerable framework files means a broken install: "cannot check" counts as
# not bootstrapped, so hooks never point the agent at READMEs that do not exist.
# Usage: docs_bootstrapped <templates_dir> <docs_dir>
docs_bootstrapped() {
  local rel total=0
  [ -d "$1" ] || return 1
  while IFS= read -r rel; do
    total=$((total + 1))
    [ -f "$2/${rel}" ] || return 1
  done < <(template_files "$1")
  [ "${total}" -gt 0 ]
}
