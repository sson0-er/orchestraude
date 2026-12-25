#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(make_tmp)"
ROUND="$ROOT/scripts/orchestraude-round"

# One task per case, so no case depends on what an earlier one left behind.
proj="$TMP/proj with space"
tasks="$proj/docs/orchestraude/feat/tasks"
mkdir -p "$tasks"
new_task() { T="$tasks/$1"; printf -- '---\nid: %s\nstatus: pending\nattempts: 0\n---\n# Task\n' "$1" > "$T.md"; }
snapshot() { echo "0123456789abcdef0123456789abcdef01234567" > "$T.round-$1.snapshot"; }
reviewed() { # round, then the roles that have written their findings
  local n="$1" role; shift
  for role in "$@"; do echo '{"summary":"clean","findings":[]}' > "$T.round-$n.findings.$role.json"; done
}
# What the history holds once a round's findings were handed to the implementer.
recorded() { printf '## Round %s\n\n# Review findings\n\nhigh: 0, medium: 1, low: 0\n\n' "$1" >> "$T.findings.history.md"; }
# The implementer's summary after a fix, appended the way the orchestrator does it.
responded() { "$ROOT/scripts/orchestraude-findings-history" response "$T.md" "$1"; }
# A finished fix for a round: the implementer's report, and its summary in the history.
fixed() {
  printf '%s\n' '{"status":"done","summary":"Fixed it.","changed_files":[],"tests_added":[],"dod_check":[],"open_questions":[]}' > "$T.report.json"
  responded "$1"
}
round() { "$ROUND" "$T.md"; }

new_task 01-first
assert_eq "round 1: new" "$(round)" "a task that was never reviewed starts round 1"
round >/dev/null
assert_exit 0 $? "printing the round exits 0"
assert_eq "round 1: new" "$(cd "$proj" && "$ROUND" docs/orchestraude/feat/tasks/01-first.md)" "a path relative to the project root works"

# A session that ended while the reviewers ran: the round keeps its snapshot
# and only the reviewers without a findings file run again.
new_task 02-interrupted
snapshot 1
assert_eq "round 1: missing quality security spec tests" "$(round)" "a round nobody finished is relaunched in full, not replaced by round 2"
reviewed 1 quality spec
assert_eq "round 1: missing security tests" "$(round)" "only the reviewers without a file are named"

# A session that ended after the last reviewer wrote and before the merge.
# Starting round 2 here would review an empty diff and drop this high finding.
new_task 03-unmerged
snapshot 1
reviewed 1 quality spec tests
echo '{"summary":"one high","findings":[{"severity":"high","title":"SQL built from user input","location":"src/q.py:4","detail":"d","evidence":""}]}' > "$T.round-1.findings.security.json"
assert_eq "round 1: merge" "$(round)" "a reviewed round that never reached the history is merged, not skipped"
"$ROOT/scripts/orchestraude-findings-merge" --out "$T.findings.md" --fail-on medium "$T".round-1.findings.{quality,security,spec,tests}.json
assert_exit 1 $? "the merge it asks for stops on the finding of that round"
: > "$T.findings.history.md"
assert_eq "round 1: merge" "$(round)" "a history file without the round does not record it"

new_task 04-fixed
snapshot 1
reviewed 1 quality security spec tests
recorded 1
# A session that ended while the implementer was fixing: the report was deleted
# before the fix started, so nothing else says that the findings are still open.
assert_eq "round 1: fix" "$(round)" "a round that went to the implementer and got no response is fixed first"
fixed 1
assert_eq "round 2: new" "$(round)" "a round with its response in the history is followed by the next round"

new_task 05-second
snapshot 1
reviewed 1 quality security spec tests
recorded 1
fixed 1
snapshot 2
reviewed 2 quality security spec tests
assert_eq "round 2: merge" "$(round)" "round 1 in the history does not stand for round 2"
recorded 2
assert_eq "round 2: fix" "$(round)" "the response to round 1 does not stand for one to round 2"
fixed 2
assert_eq "round 3: new" "$(round)" "round 3 follows the recorded and fixed round 2"

# Round numbers are compared as numbers and matched whole.
new_task 06-tenth
snapshot 9
reviewed 9 quality security spec tests
recorded 9
snapshot 10
assert_eq "round 10: missing quality security spec tests" "$(round)" "round 10 is later than round 9"
new_task 07-prefix
snapshot 1
reviewed 1 quality security spec tests
echo "## Round 10" >> "$T.findings.history.md"
assert_eq "round 1: merge" "$(round)" "round 10 in the history does not stand for round 1"

new_task 08-noted
snapshot 1
reviewed 1 quality security spec tests
echo "## Round 1 (security and tests only)" >> "$T.findings.history.md"
assert_eq "round 1: fix" "$(round)" "a heading with a note after the number still records the round"
echo "### Implementer response after round 10" >> "$T.findings.history.md"
assert_eq "round 1: fix" "$(round)" "a response to round 10 does not stand for one to round 1"

# Files of another task whose id starts the same, and files that only look
# like round snapshots, are not this task's rounds.
new_task 09-a-extra
snapshot 1
new_task 09-a
echo "not a round" > "$T.round-final.snapshot"
assert_eq "round 1: new" "$(round)" "another task's snapshot and a non-numeric name are ignored"
assert_eq "" "$(round 2>&1 >/dev/null)" "a name that is not a round is skipped without an error"

# The history also holds what the implementer wrote about its fix, and that is
# free text. Here it names round 2 at the start of a line before round 2 was
# merged; taken for the record of round 2, it would drop that round's findings.
new_task 10-summary
snapshot 1
reviewed 1 quality security spec tests
recorded 1
printf '%s\n' '{"status":"done","summary":"Fixed the query.\n## Round 2\nRenamed the helper.","changed_files":[],"tests_added":[],"dod_check":[],"open_questions":[]}' > "$T.report.json"
responded 1
snapshot 2
reviewed 2 quality security spec tests
assert_eq "round 2: merge" "$(round)" "a round heading inside the implementer's summary does not record the round"
assert_contains "$(cat "$T.findings.history.md")" "Renamed the helper." "the summary is still in the history"
# The same for the heading of a response: the summary of the fix for round 1
# quotes it for round 2, whose fix has not come back.
new_task 11-quoted
snapshot 1
reviewed 1 quality security spec tests
recorded 1
printf '%s\n' '{"status":"done","summary":"Fixed.\n### Implementer response after round 2","changed_files":[],"tests_added":[],"dod_check":[],"open_questions":[]}' > "$T.report.json"
responded 1
snapshot 2
reviewed 2 quality security spec tests
recorded 2
assert_eq "round 2: fix" "$(round)" "a response heading inside the implementer's summary is not a response"

err="$("$ROUND" "$tasks/absent.md" 2>&1)"
assert_exit 2 $? "a missing task file exits 2"
assert_contains "$err" "task file not found: $tasks/absent.md" "the missing task file is named"
"$ROUND" >/dev/null 2>&1
assert_exit 2 $? "no argument is a usage error"
"$ROUND" "$tasks/01-first.md" extra >/dev/null 2>&1
assert_exit 2 $? "two arguments are a usage error"

test_summary
