#!/usr/bin/env bash
# Tests for check-description.sh, with the cases of cronai-labs/vaultore's
# footer-wrap.test.mjs and breaking-footer tests: #253's footer as GitHub
# wrapped it, and the probes of what git-cliff 2.14.2 reads as a new footer.
#
# Usage: check-description_test.sh
set -euo pipefail
export LC_ALL=C.UTF-8

script="$(dirname "$0")/check-description.sh"
failed=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; failed=$((failed + 1)); }
same() { # name, got, want
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1"; fi
}
contains() { # name, text, part
  if [[ "$2" == *"$3"* ]]; then pass "$1"; else fail "$1: $2"; fi
}
expect() { # name, expected exit (0/1), command...
  local name="$1" want="$2" got=0
  shift 2
  "$@" > /dev/null 2>&1 || got=$?
  if [ "$got" -eq "$want" ]; then pass "$name"; else fail "$name (exit $got, want $want)"; fi
}

# The backticks are text of the note, not commands.
# shellcheck disable=SC2016
NOTE_253='Upgrade-Note: VaultOre now keeps one lock file per running note outside the vault, in `~/.config/vaultore/locks` (`%APPDATA%\vaultore\locks` on Windows), shared by the Obsidian plugin and the CLI: a note that is running in one is refused in the other, with a message naming who runs it. A run is also refused when its note changed between being read and the run starting; run it again. A runner must be able to create that directory: under a user with no home directory, as a container may run, every run is refused with a message saying so.'
# shellcheck disable=SC2016
WRAPPED_253='Upgrade-Note: VaultOre now keeps one lock file per running note outside
the vault, in `~/.config/vaultore/locks` (`%APPDATA%\vaultore\locks` on
Windows), shared by the Obsidian plugin and the CLI: a note that is
running in one is refused in the other, with a message naming who runs
it. A run is also refused when its note changed between being read and
the run starting; run it again. A runner must be able to create that
directory: under a user with no home directory, as a container may run,
every run is refused with a message saying so.'
REWORDED_253="${NOTE_253/create that directory: under/create that directory. Under}"
description() { printf '## What changed and why\n\n- The lock\n\n## Definition of done\n\n- [x] The gate above was actually run\n\n%s' "$1"; }

# Wrapping, as GitHub wraps a description into the squash body.
got="$(LINE="$NOTE_253" "$script" wrap-line)"
same "#253's footer wraps as in its squash commit" "$got" "$WRAPPED_253"
same "a short line stays" "$(LINE=short "$script" wrap-line)" short
emoji="🔗 $(printf 'x%.0s' $(seq 69))"
same "an emoji counts as one character" "$(LINE="$emoji" "$script" wrap-line)" "$emoji"
seventy="$(printf 'a%.0s' $(seq 70))"
same "72 characters stay one line" "$(LINE="$seventy b" "$script" wrap-line)" "$seventy b"
same "73 characters wrap" "$(LINE="$seventy bb" "$script" wrap-line)" "$seventy
bb"
long="$(printf 'y%.0s' $(seq 80))"
same "a word longer than the width keeps its own line" "$(LINE="a $long b" "$script" wrap-line)" "a
$long
b"

# The wrap check.
expect "#253's note fails" 1 env BODY="$(description "$NOTE_253")" "$script" wrap
msg="$(BODY="$(description "$NOTE_253")" "$script" wrap 2>&1 || true)"
contains "the failure names the word" "$msg" "Upgrade-Note footer so that a line starts with 'directory:'"
expect "#253's note reworded passes" 0 env BODY="$(description "$REWORDED_253")" "$script" wrap
msg="$(BODY="$(description "${NOTE_253/Upgrade-Note:/BREAKING CHANGE:}")" "$script" wrap 2>&1 || true)"
contains "a BREAKING CHANGE footer is checked the same way" "$msg" "BREAKING CHANGE footer"
expect "no footer passes" 0 env BODY="$(description '- [x] Fixes: a colon in the last item')" "$script" wrap
expect "an empty description passes" 0 env BODY='' "$script" wrap
expect "a line the author broke passes" 0 env BODY="$(description $'Upgrade-Note: one thing.\nRefs: #12')" "$script" wrap
crlf="$(description "$REWORDED_253")"
expect "CRLF line ends pass" 0 env BODY="${crlf//$'\n'/$'\r\n'}" "$script" wrap

# What git-cliff 2.14.2 reads as the start of a footer (vaultore's probes).
while IFS='|' read -r line cuts; do
  expect "starts a footer: '$line'" "$([ "$cuts" = yes ] && echo 0 || echo 1)" env LINE="$line" "$script" starts-footer
done <<'EOF'
directory: under a user|yes
issue #171 decided it|yes
BREAKING CHANGE: x|yes
Closes #12 later|yes
under_score: y|yes
1st: y|yes
co-author: y|yes
Übergabe: y|yes
word:y|yes
a.b: y|yes
path/x: y|yes
`code`: y|yes
**bold**: y|yes
https://example.com x|yes
C:\path x|yes
word #y|yes
e.g. x: y|no
word : y|no
two words: y|no
#12 y|no
word#12 y|no
word  #12 y|no
plain words, then: y|no
EOF

# The breaking check.
expect "not breaking passes" 0 env TITLE='docs(spec): a change' BODY='' "$script" breaking
expect "breaking without the footer fails" 1 env TITLE='feat(spec)!: a change' BODY="$(description '- [x] done')" "$script" breaking
expect "breaking with the footer passes" 0 env TITLE='feat(spec)!: a change' BODY="$(description 'BREAKING CHANGE: a note without x is now invalid.')" "$script" breaking
expect "BREAKING-CHANGE passes" 0 env TITLE='fix!: a change' BODY="$(description 'BREAKING-CHANGE: x is gone.')" "$script" breaking
expect "a footer that is not last fails" 1 env TITLE='feat!: a change' BODY="$(printf 'BREAKING CHANGE: x\n\n- [x] done')" "$script" breaking

echo
if [ "$failed" -eq 0 ]; then echo "all passed"; else echo "$failed failed"; exit 1; fi
