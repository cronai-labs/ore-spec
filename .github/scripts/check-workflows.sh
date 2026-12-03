#!/usr/bin/env bash
# Hold the workflows to what makes the two required checks mean something.
# The default-branch ruleset requires the check runs named `policy` and
# `code`, the jobs of policy.yml and code.yml. A ruleset reads the latest check
# run of a name on the head commit, a job skipped by a false `if:` reports
# success, and a workflow left out by a filter leaves its check pending
# forever. So:
#
#   - policy.yml has one job, `policy`; code.yml has one job, `code`;
#   - no other workflow has a job of either name;
#   - neither job has a job-level `if:`;
#   - neither workflow filters pull requests by branch or path.
#
# Usage: check-workflows.sh [workflow directory]   (default .github/workflows)
set -euo pipefail

dir="${1:-.github/workflows}"
failed=0
fail() { echo "::error::$*"; failed=1; }

# The job ids: the two-space keys after `jobs:`.
job_ids() {
  awk '/^jobs:[[:space:]]*$/ { on = 1; next }
       on && /^[^[:space:]#]/ { on = 0 }
       on && /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { sub(/^  /, ""); sub(/:.*/, ""); print }' "$1"
}

# The pull_request trigger's block, up to the next trigger or top-level key.
pull_request_block() {
  awk '/^on:[[:space:]]*$/ { on = 1; next }
       on && /^[^[:space:]#]/ { on = 0 }
       on && /^  pull_request:/ { pr = 1; next }
       on && pr && /^  [A-Za-z_]/ { pr = 0 }
       on && pr { print }' "$1"
}

for pair in policy.yml:policy code.yml:code; do
  file="$dir/${pair%%:*}"
  job="${pair#*:}"
  if [ ! -f "$file" ]; then
    fail "$file is missing; it emits the required check '$job'"
    continue
  fi
  ids="$(job_ids "$file" | tr '\n' ' ')"
  [ "$ids" = "$job " ] || fail "$file must have exactly one job, '$job'; it has: ${ids:-none}"
  if grep -nE '^    if:' "$file"; then
    fail "$file: a job-level if: can report a skip as success"
  fi
  if pull_request_block "$file" | grep -nE '^[[:space:]]+(branches|branches-ignore|paths|paths-ignore):'; then
    fail "$file: a branch or path filter on pull_request leaves the required check pending"
  fi
done

for file in "$dir"/*.yml "$dir"/*.yaml; do
  [ -f "$file" ] || continue
  case "$(basename "$file")" in policy.yml | code.yml) continue ;; esac
  for job in policy code; do
    if job_ids "$file" | grep -qx "$job"; then
      fail "$file has a job '$job', which would report a check run the ruleset could read in place of the required one"
    fi
  done
done

[ "$failed" -eq 0 ] && echo "ok: policy and code are single, unconditional, unfiltered jobs"
exit "$failed"
