#!/usr/bin/env bash
# Lint commit messages as Conventional Commits, with the error rules of
# commitlint's config-conventional that this repository relied on:
#
#   - the header is `type(scope)!: subject`, with a known lower-case type;
#   - the subject is not empty, does not start with a capital letter and does
#     not end with a full stop;
#   - the header is at most 100 characters.
#
# A longer line in the body is a warning, not an error, and a line with a URL
# is exempt, as in commitlint: a branch's commits are replaced by the squash
# commit, whose body is the description GitHub wraps, and nothing reads a
# body in a way that needs short lines (#47).
#
# Merge, revert and fixup/squash commits are skipped, as commitlint does.
#
# Usage: lint-commits.sh <revision range>   e.g. origin/main..HEAD
#        lint-commits.sh --last             the commit at HEAD only
set -euo pipefail

# Count characters, not bytes, whatever the caller's locale.
export LC_ALL=C.UTF-8

types='build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test'
header_re="^(${types})(\([a-z0-9._/-]+\))?!?: (.*)$"
max=100

case "${1:-}" in
  --last) shas="$(git rev-parse HEAD)" ;;
  -* | '') echo "usage: $0 <revision range> | --last" >&2; exit 2 ;;
  *) shas="$(git rev-list --reverse "$1")" ;;
esac

failed=0
checked=0
for sha in $shas; do
  msg="$(git log -1 --format=%B "$sha")"
  header="${msg%%$'\n'*}"
  short="${sha:0:7}"
  if [[ "$header" =~ ^(Merge\ |Revert\ \"|(fixup|squash|amend)!\ ) ]]; then
    echo "skip $short: $header"
    continue
  fi
  checked=$((checked + 1))
  errors=()
  if [[ "$header" =~ $header_re ]]; then
    subject="${BASH_REMATCH[3]}"
    [ -n "$subject" ] || errors+=("the subject is empty")
    [[ "$subject" =~ ^[A-Z] ]] && errors+=("the subject starts with a capital letter")
    [[ "$subject" == *. ]] && errors+=("the subject ends with a full stop")
  else
    errors+=("the header is not 'type(scope): subject' with a type of ${types//|/, }")
  fi
  if [ "${#header}" -gt "$max" ]; then
    errors+=("the header has ${#header} characters, more than $max")
  fi
  n=0
  while IFS= read -r line; do
    n=$((n + 1))
    if [ "$n" -gt 1 ] && [ "${#line}" -gt "$max" ] && ! [[ "$line" =~ https?://[^[:space:]]+ ]]; then
      echo "::warning::commit $short: line $n has ${#line} characters, more than $max"
    fi
  done <<< "$msg"
  if [ "${#errors[@]}" -gt 0 ]; then
    failed=$((failed + 1))
    echo "::error::commit $short: $header"
    printf '  - %s\n' "${errors[@]}"
  else
    echo "ok $short: $header"
  fi
done

echo "$checked checked, $failed failed"
[ "$failed" -eq 0 ]
