#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(make_tmp)"

out="$("$ROOT/scripts/orchestraude-init" user-login --cwd "$TMP")"
assert_exit 0 $? "init exits 0"
assert_file_exists "$TMP/docs/orchestraude/user-login/tasks" "feature tasks dir"
assert_file_exists "$TMP/docs/orchestraude/user-login/01-requirements.md" "requirements from template"
assert_file_exists "$TMP/docs/orchestraude/evidence/INDEX.md" "evidence index"
assert_file_exists "$TMP/docs/orchestraude/decisions" "decisions dir"
assert_contains "$(cat "$TMP/docs/orchestraude/review-policy.md" 2>/dev/null)" "## Accepted low findings" "review policy from template"
assert_contains "$(cat "$TMP/docs/orchestraude/user-login/01-requirements.md")" "# Requirements: user-login" "slug substituted"
assert_contains "$(cat "$TMP/docs/orchestraude/.gitignore" 2>/dev/null)" "*.snapshot" "ignore rules from template"
# Every agent reads the feature's notes, so the file exists from the start.
assert_contains "$(cat "$TMP/docs/orchestraude/user-login/notes.md" 2>/dev/null)" "# Notes: user-login" "notes file from template, slug substituted"

# idempotent: existing content untouched
echo "edited" > "$TMP/docs/orchestraude/user-login/01-requirements.md"
echo "policy edited" > "$TMP/docs/orchestraude/review-policy.md"
echo "*.json" > "$TMP/docs/orchestraude/.gitignore"
echo "- a note" >> "$TMP/docs/orchestraude/user-login/notes.md"
"$ROOT/scripts/orchestraude-init" user-login --cwd "$TMP" >/dev/null
assert_eq "edited" "$(cat "$TMP/docs/orchestraude/user-login/01-requirements.md")" "does not overwrite"
assert_eq "policy edited" "$(cat "$TMP/docs/orchestraude/review-policy.md")" "does not overwrite the review policy"
assert_eq "*.json" "$(cat "$TMP/docs/orchestraude/.gitignore")" "does not overwrite the ignore rules"
assert_eq "- a note" "$(tail -n 1 "$TMP/docs/orchestraude/user-login/notes.md")" "keeps the notes already written"

# A project without a verify script, typically a new repository, gets a
# placeholder so the flow can start. The placeholder must fail: one that
# passed would let every task through the verify gate unchecked.
[ -x "$TMP/scripts/verify.sh" ] && pass || fail "a placeholder verify script is created and is executable"
assert_contains "$out" "created scripts/verify.sh" "init says that it created the placeholder"
"$TMP/scripts/verify.sh" >/dev/null 2>"$TMP/placeholder.err"
assert_exit 1 $? "the placeholder fails"
assert_contains "$(cat "$TMP/placeholder.err")" "placeholder" "the placeholder says what it is"
"$ROOT/scripts/orchestraude-verify" --log "$TMP/gate.log" --cwd "$TMP" 2>/dev/null
assert_exit 1 $? "the verify gate fails on the placeholder"

# The designer and the planner recognize the placeholder by its second line,
# and orchestraude-status reports it from the same line.
marker="orchestraude placeholder"
assert_contains "$(sed -n 2p "$ROOT/templates/verify.sh")" "$marker" "the second line of the placeholder carries the marker"
for f in agents/designer.md agents/design-reviewer.md agents/planner.md scripts/orchestraude-status; do
  grep -q "$marker" "$ROOT/$f" && pass || fail "$f does not know the placeholder marker"
done

# A verify script the project already has is never replaced, whatever it is.
mkdir -p "$TMP/own/scripts"
printf '#!/bin/sh\nexit 0\n' > "$TMP/own/scripts/verify.sh"
out_own="$("$ROOT/scripts/orchestraude-init" feat --cwd "$TMP/own")"
assert_eq "$(printf '#!/bin/sh\nexit 0')" "$(cat "$TMP/own/scripts/verify.sh")" "an existing verify script is left alone"
case "$out_own" in *"created scripts/verify.sh"*) fail "init must not claim to create an existing script" ;; *) pass ;; esac

# Slug validation. A slug becomes a directory name and a file prefix, and
# orchestraude-report-clear accepts only [a-z0-9-] in it, so a slug that got
# through here would stop the flow at the first task.
S="$TMP/slugs"
mkdir -p "$S"
rejects() { # slug, what the case shows
  "$ROOT/scripts/orchestraude-init" "$1" --cwd "$S" >/dev/null 2>&1
  assert_exit 2 $? "$2"
}
rejects "Bad Slug" "a slug with a space is rejected"
rejects "Bad" "an uppercase slug is rejected"
rejects "bad_slug" "an underscore is rejected"
rejects "" "an empty slug is rejected"
rejects "-x" "a slug that starts with a dash is rejected"
rejects "--help" "an option-like slug is rejected"
rejects "evidence" "the shared evidence directory is not a slug"
rejects "decisions" "the shared decisions directory is not a slug"
# In a UTF-8 locale bash 3.2 (macOS) reads [a-z] as a collation range that
# also holds uppercase and accented letters.
LC_ALL=en_US.UTF-8 "$ROOT/scripts/orchestraude-init" UserLogin --cwd "$S" >/dev/null 2>&1
assert_exit 2 $? "an uppercase slug is rejected in a UTF-8 locale"
LC_ALL=en_US.UTF-8 "$ROOT/scripts/orchestraude-init" "Résumé" --cwd "$S" >/dev/null 2>&1
assert_exit 2 $? "an accented slug is rejected in a UTF-8 locale"
[ ! -e "$S/docs" ] && pass || fail "a rejected slug creates nothing"
"$ROOT/scripts/orchestraude-init" 2fa-v2 --cwd "$S" >/dev/null
assert_exit 0 $? "digits and inner dashes are accepted"

test_summary
