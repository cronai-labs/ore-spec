#!/usr/bin/env bash
# Check a pull request's description for what breaks the release notes once it
# becomes the squash commit's body. Ported from cronai-labs/vaultore's
# scripts/breaking-footer.mjs (#193) and scripts/footer-wrap.mjs (#261), which
# measured GitHub's wrapping and probed git-cliff 2.14.2, the version this
# repository runs.
#
#   breaking  A breaking pull request ('!' in the title) ends its description
#             with a `BREAKING CHANGE: <what breaks>` paragraph: cliff.toml
#             lists that text under "Breaking changes".
#   wrap      The last paragraph, if it is a footer, survives GitHub's
#             wrapping: GitHub wraps each line of the description at 72
#             characters (code points), greedily, into the squash body. A
#             wrapped line that starts like a footer (`word:`, `word #`) makes
#             git-cliff end the note there, and a published release note
#             cannot be corrected.
#
# Line length is not checked: GitHub wraps prose, and nothing reads the
# squash body in a way that needs short lines (#47).
#
# Usage: TITLE=<title> BODY=<description> check-description.sh breaking|wrap
set -euo pipefail

# Count characters, not bytes, whatever the caller's locale.
export LC_ALL=C.UTF-8

readonly WIDTH=72
# What git-cliff 2.14.2 reads as the start of a footer: a first run of
# non-space characters that contains a colon, `BREAKING CHANGE:`, or one word,
# one space and `#`. vaultore's footer-wrap.test.mjs holds the probes.
readonly FOOTER_START='^(BREAKING CHANGE:|[^[:space:]:]*:|[^[:space:]]+ #)'

# The last paragraph of the description, trimmed; paragraphs are separated by
# lines that hold only spaces or tabs.
last_paragraph() {
  printf '%s\n' "$1" | tr -d '\r' | awk '
    /^[ \t]*$/ { if (cur != "") last = cur; cur = ""; next }
    { cur = (cur == "" ? $0 : cur "\n" $0) }
    END { if (cur != "") last = cur; print last }' \
    | sed -e '1s/^[[:space:]]*//' -e '$s/[[:space:]]*$//'
}

# Print the lines GitHub makes of one line: split at single spaces, greedily
# joined up to WIDTH characters; a word longer than WIDTH keeps its own line.
wrap_line() {
  local line="$1" word current i
  local -a words
  if [ "${#line}" -le "$WIDTH" ]; then
    printf '%s\n' "$line"
    return
  fi
  # Split at every single space, keeping empty words as JavaScript's
  # split(" ") does: a non-blank separator does not collapse runs.
  IFS=$'\x1f' read -r -a words <<< "${line// /$'\x1f'}"
  current="${words[0]}"
  for ((i = 1; i < ${#words[@]}; i++)); do
    word="${words[i]}"
    if [ "$(( ${#current} + 1 + ${#word} ))" -le "$WIDTH" ]; then
      current="$current $word"
    else
      printf '%s\n' "$current"
      current="$word"
    fi
  done
  printf '%s\n' "$current"
}

check_breaking() {
  local last first
  if ! [[ "${TITLE:-}" =~ ^[a-z]+(\([a-z0-9._/-]+\))?!:\  ]]; then
    echo "ok: not a breaking change"
    return 0
  fi
  last="$(last_paragraph "${BODY:-}")"
  first="${last%%$'\n'*}"
  if [[ "$first" =~ ^BREAKING[\ -]CHANGE:\ [^[:space:]] ]]; then
    echo "ok: $first"
    return 0
  fi
  echo "::error::A breaking change ('!' in the title) needs 'BREAKING CHANGE: <what breaks and what to do>' as the last paragraph of the description, after the Definition of done."
  return 1
}

check_wrap() {
  local paragraph first token line wrapped n
  paragraph="$(last_paragraph "${BODY:-}")"
  first="${paragraph%%$'\n'*}"
  if ! [[ "$first" =~ $FOOTER_START ]]; then
    echo "ok: no footer"
    return 0
  fi
  token="${first%%:*}"
  token="${token%% #*}"
  while IFS= read -r line; do
    # Lines the author broke stay as they are; only the wrapping adds
    # surprises, so the first line of each is skipped.
    n=0
    while IFS= read -r wrapped; do
      n=$((n + 1))
      [ "$n" -gt 1 ] || continue
      if [[ "$wrapped" =~ $FOOTER_START ]]; then
        echo "::error::GitHub wraps the $token footer so that a line starts with '${BASH_REMATCH[0]}', which the release notes read as a new footer, cutting the note off before it. Reword or move that word, so that no line of the footer, wrapped at $WIDTH characters, starts with a word containing a colon, or a word followed by ' #'. The line: '$wrapped'"
        return 1
      fi
    done < <(wrap_line "$line")
  done <<< "$paragraph"
  echo "ok: the $token footer survives wrapping"
}

case "${1:-}" in
  breaking) check_breaking ;;
  wrap) check_wrap ;;
  # For the tests: one line as GitHub wraps it, and the footer-start rule.
  wrap-line) wrap_line "${LINE:-}" ;;
  starts-footer) [[ "${LINE:-}" =~ $FOOTER_START ]] ;;
  *) echo "usage: TITLE=... BODY=... $0 breaking|wrap" >&2; exit 2 ;;
esac
