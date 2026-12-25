#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(make_tmp)"
HIST="$ROOT/scripts/orchestraude-findings-history"
ROUND="$ROOT/scripts/orchestraude-round"

# One task per case, so no case depends on what an earlier one left behind.
proj="$TMP/proj with space"
tasks="$proj/docs/orchestraude/feat/tasks"
mkdir -p "$tasks"
new_task() { T="$tasks/$1"; printf -- '---\nid: %s\nstatus: pending\nattempts: 0\n---\n# Task\n' "$1" > "$T.md"; }
# The merged findings of a round, shaped like orchestraude-findings-merge writes them.
findings() { printf '# Review findings\n\nhigh: 0, medium: 1, low: 0\n\n## medium\n\n- [spec] %s\n' "$1" > "$T.findings.md"; }
report() { jq -n --arg s "$1" '{status:"done",summary:$s,changed_files:[],tests_added:[],dod_check:[],open_questions:[]}' > "$T.report.json"; }
# Compared byte for byte: the blank lines are part of what the reviewers read.
history_is() { cmp -s "$1" "$T.findings.history.md" && pass || fail "$2 (history: $(cat "$T.findings.history.md" 2>&1))"; }

new_task 01-round
findings "Empty export has no header line"
"$HIST" round "$T.md" 1
assert_exit 0 $? "recording a round exits 0"
printf '## Round 1\n\n# Review findings\n\nhigh: 0, medium: 1, low: 0\n\n## medium\n\n- [spec] Empty export has no header line\n\n' > "$TMP/expected"
history_is "$TMP/expected" "a round is its heading, a blank line, the merged findings and a blank line"

# The reader of the heading is orchestraude-round: once the round is recorded,
# the next round starts.
new_task 02-read-back
echo "0123456789abcdef0123456789abcdef01234567" > "$T.round-1.snapshot"
for role in quality security spec tests; do echo '{"summary":"s","findings":[]}' > "$T.round-1.findings.$role.json"; done
findings "Empty export has no header line"
assert_eq "round 1: merge" "$("$ROUND" "$T.md")" "a reviewed round that is not recorded waits for its merge"
"$HIST" round "$T.md" 1
assert_eq "round 1: fix" "$("$ROUND" "$T.md")" "orchestraude-round takes the appended heading as the record of the round"
# And the reader of the response's heading: once the fix is back, the next round starts.
printf '%s\n' '{"status":"done","summary":"Added the header line.","changed_files":[],"tests_added":[],"dod_check":[],"open_questions":[]}' > "$T.report.json"
"$HIST" response "$T.md" 1
assert_eq "round 2: new" "$("$ROUND" "$T.md")" "orchestraude-round takes the appended response as the mark that the fix came back"

new_task 03-two-rounds
findings "first"
"$HIST" round "$T.md" 1
findings "second"
"$HIST" round "$T.md" 2
printf '## Round 1\n\n# Review findings\n\nhigh: 0, medium: 1, low: 0\n\n## medium\n\n- [spec] first\n\n## Round 2\n\n# Review findings\n\nhigh: 0, medium: 1, low: 0\n\n## medium\n\n- [spec] second\n\n' > "$TMP/expected"
history_is "$TMP/expected" "a later round is appended below the earlier one"

# A command that is run again, for example after the context was compacted,
# must not show the reviewers the same round twice.
new_task 04-twice
findings "first"
"$HIST" round "$T.md" 1
cp "$T.findings.history.md" "$TMP/before"
findings "changed since"
out="$("$HIST" round "$T.md" 1)"
assert_exit 0 $? "recording a recorded round again exits 0"
history_is "$TMP/before" "a round is recorded once"
assert_contains "$out" "round 1 is already in the history" "the second call says why it appended nothing"

new_task 05-other-numbers
echo "## Round 10" > "$T.findings.history.md"
findings "first"
"$HIST" round "$T.md" 1 >/dev/null
assert_eq "2" "$(grep -c '^## Round' "$T.findings.history.md")" "round 10 in the history does not stand for round 1"

# What orchestraude-round reads as the record of a round counts here too.
new_task 06-noted-heading
echo "## Round 1 (security and tests only)" > "$T.findings.history.md"
cp "$T.findings.history.md" "$TMP/before"
findings "first"
"$HIST" round "$T.md" 1 >/dev/null
history_is "$TMP/before" "a heading with a note after the number already records the round"

new_task 07-response
report "$(printf 'Fixed the query.\nNot changed: the helper name; task 02 uses it.')"
"$HIST" response "$T.md" 1
assert_exit 0 $? "appending a response exits 0"
printf '### Implementer response after round 1\n\n> Fixed the query.\n> Not changed: the helper name; task 02 uses it.\n\n' > "$TMP/expected"
history_is "$TMP/expected" "a response is its heading and the report summary, every line quoted"

# The summary is free text. A line of it that starts like a round heading
# would be read as the record of that round.
new_task 08-summary-heading
findings "first"
"$HIST" round "$T.md" 1
report "$(printf 'Fixed the query.\n## Round 2\nRenamed the helper.')"
"$HIST" response "$T.md" 1
assert_eq "1" "$(grep -c '^## Round' "$T.findings.history.md")" "a round heading inside the summary does not start a line"
assert_contains "$(cat "$T.findings.history.md")" "> ## Round 2" "the summary line is kept, quoted"
assert_contains "$(cat "$T.findings.history.md")" "- [spec] first" "the response is appended below the round, which stays"

# Nothing to append from: the history stays as it was, without a heading that
# has nothing under it.
new_task 09-no-findings
err="$("$HIST" round "$T.md" 1 2>&1)"
assert_exit 1 $? "a round without merged findings exits 1"
assert_contains "$err" "$T.findings.md" "the missing findings file is named"
[ ! -e "$T.findings.history.md" ] && pass || fail "a round without merged findings creates no history"

new_task 10-no-report
echo "## Round 1" > "$T.findings.history.md"
cp "$T.findings.history.md" "$TMP/before"
err="$("$HIST" response "$T.md" 1 2>&1)"
assert_exit 1 $? "a response without a report exits 1"
assert_contains "$err" "$T.report.json" "the missing report is named"
history_is "$TMP/before" "a response without a report appends nothing"
for bad in '{}' '{"summary":null}' '{"summary":3}' '{"summary":["a"]}' 'not json'; do
  echo "$bad" > "$T.report.json"
  "$HIST" response "$T.md" 1 >/dev/null 2>&1
  assert_exit 1 $? "a report whose summary is not a string exits 1: $bad"
  history_is "$TMP/before" "a report whose summary is not a string appends nothing: $bad"
done

# The round number is written as orchestraude-round prints it.
new_task 11-usage
findings "first"
report "Fixed."
for n in 0 01 x 1x -1 "" "1 2" 1.5; do
  "$HIST" round "$T.md" "$n" >/dev/null 2>&1
  assert_exit 2 $? "round rejects the number '$n'"
  "$HIST" response "$T.md" "$n" >/dev/null 2>&1
  assert_exit 2 $? "response rejects the number '$n'"
done
"$HIST" >/dev/null 2>&1
assert_exit 2 $? "no argument is a usage error"
"$HIST" round "$T.md" >/dev/null 2>&1
assert_exit 2 $? "a missing round number is a usage error"
"$HIST" round "$T.md" 1 extra >/dev/null 2>&1
assert_exit 2 $? "a fourth argument is a usage error"
"$HIST" record "$T.md" 1 >/dev/null 2>&1
assert_exit 2 $? "an unknown subcommand is a usage error"
[ ! -e "$T.findings.history.md" ] && pass || fail "a usage error writes nothing"
err="$("$HIST" round "$tasks/absent.md" 1 2>&1)"
assert_exit 2 $? "a missing task file exits 2"
assert_contains "$err" "task file not found: $tasks/absent.md" "the missing task file is named"

new_task 12-relative
findings "first"
(cd "$proj" && "$HIST" round docs/orchestraude/feat/tasks/12-relative.md 1)
assert_exit 0 $? "a path relative to the project root works"
assert_file_exists "$T.findings.history.md" "the history is written next to the task file"

# sed refuses bytes that are not text in the user's locale, and the summary is
# UTF-8 whatever that locale is. Only where the system has such a locale.
if locale -a 2>/dev/null | grep -qx 'ja_JP.SJIS'; then
  new_task 13-locale
  report "あ"
  (unset LC_ALL LC_CTYPE; LANG=ja_JP.SJIS "$HIST" response "$T.md" 1)
  assert_exit 0 $? "a summary is quoted whatever the user's locale"
  assert_contains "$(cat "$T.findings.history.md" 2>&1)" "> あ" "the summary's bytes are kept"
fi

# The history has one writer. An append worded in the skill could drift from
# the headings orchestraude-round reads, and nothing would fail.
skill="$ROOT/skills/orchestrate/SKILL.md"
grep -qF 'orchestraude-findings-history round $T.md N' "$skill" && pass || fail "the skill does not record a round with orchestraude-findings-history"
grep -qF 'orchestraude-findings-history response $T.md N' "$skill" && pass || fail "the skill does not append the implementer's response with orchestraude-findings-history"
if grep -qF '>> $T.findings.history.md' "$skill"; then fail "the skill still appends to the history itself"; else pass; fi

test_summary
