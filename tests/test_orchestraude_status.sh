#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(make_tmp)"
D="$TMP/docs/orchestraude/feat"

status() { "$ROOT/scripts/orchestraude-status" feat --cwd "$TMP"; }
task() { printf -- '---\nid: %s\ndepends_on: []\nstatus: %s\nattempts: 0\n---\n# Task\n' "$1" "$2" > "$D/tasks/$1.md"; }

# The project in this fixture has its own verify script; the placeholder
# case is at the end.
mkdir -p "$TMP/scripts" && cp "$ROOT/tests/fixtures/verify-pass.sh" "$TMP/scripts/verify.sh"

# Walks one feature through the whole flow; each step adds the one file or
# line that completes the phase, and the status must move on by exactly that.
assert_eq "next: phase-1 (requirements, gate 1)" "$(status)" "nothing exists yet"
"$ROOT/scripts/orchestraude-init" feat --cwd "$TMP" >/dev/null
assert_eq "next: phase-1 (requirements, gate 1)" "$(status)" "requirements not approved yet"

printf 'Status: approved (2026-11-10)\n# Requirements: feat\n' > "$D/01-requirements.md"
assert_eq "next: phase-2 step 1 (research)" "$(status)" "gate 1 passed, no research"

echo "research" > "$D/02-research.md"
assert_eq "next: phase-2 step 2 (design)" "$(status)" "research done, no design"

mkdir -p "$D/03-design" && echo "design" > "$D/03-design/README.md"
assert_eq "next: phase-2 step 3 (open questions, design review, gate 2)" "$(status)" "design written, gate 2 not passed"

# A review round that was written is merged (again) before anything else: with
# no high or medium finding that leads to gate 2, so a feature that waited at
# the gate is not reviewed once more when it is resumed.
echo '{"summary":"s","findings":[]}' > "$D/03-design-review.round-1.json"
assert_eq "next: phase-2 step 5 (merge design review round 1, then gate 2 or a revision)" "$(status)" "a reviewed round is merged, not reviewed again"
echo "merged" > "$D/03-design-review.md"
assert_eq "next: phase-2 step 5 (merge design review round 1, then gate 2 or a revision)" "$(status)" "the merged file does not close the round: the gate or the revision is still open"
# Once the designer has revised after it, the next review is due.
echo "- design revised after round 1 2026-11-10" >> "$D/gates.md"
assert_eq "next: phase-2 step 3 (open questions, design review, gate 2)" "$(status)" "a revised design is reviewed again"
echo '{"summary":"s","findings":[]}' > "$D/03-design-review.round-2.json"
assert_eq "next: phase-2 step 5 (merge design review round 2, then gate 2 or a revision)" "$(status)" "the latest round is the one that counts"
# Rounds are compared as numbers, and a revision after round 1 is not one after round 10.
for n in 3 4 5 6 7 8 9 10; do echo '{"summary":"s","findings":[]}' > "$D/03-design-review.round-$n.json"; done
assert_eq "next: phase-2 step 5 (merge design review round 10, then gate 2 or a revision)" "$(status)" "round 10 comes after round 9, and the note for round 1 does not close it"
rm "$D"/03-design-review.round-*.json
echo "notes" > "$D/03-design-review.round-x.json"
assert_eq "next: phase-2 step 3 (open questions, design review, gate 2)" "$(status)" "a file that is not a round is not taken for one"
rm "$D/03-design-review.round-x.json" "$D/03-design-review.md"
echo '{"summary":"s","findings":[]}' > "$D/03-design-review.round-1.json"
echo '{"summary":"s","findings":[]}' > "$D/03-design-review.round-2.json"

echo "- gate 2 approved 2026-11-10" >> "$D/gates.md"
assert_eq "next: phase-3 step 1 (plan)" "$(status)" "gate 2 passed, no plan"

echo "plan" > "$D/04-plan.md"
assert_eq "next: phase-3 step 1 (plan)" "$(status)" "a plan without task files is not finished"

task 01-a pending
task 02-b pending
assert_eq "next: phase-3 step 2 (gate 3)" "$(status)" "plan and tasks written, gate 3 not passed"

echo "- gate 3 approved 2026-11-10" >> "$D/gates.md"
assert_eq "next: phase-4 (pending tasks: 2)" "$(status)" "gate 3 passed, no task done"

# Per-task artifacts sit next to the task files and are not tasks themselves.
task 01-a done
echo "# Review findings" > "$D/tasks/01-a.findings.md"
echo "## Round 1" > "$D/tasks/01-a.findings.history.md"
assert_eq "next: phase-4 (pending tasks: 1)" "$(status)" "one task done; findings files are not counted as tasks"

# A task the planner adds after gate 3 has a letter after the number.
task 01a-c pending
assert_eq "next: phase-4 (pending tasks: 2)" "$(status)" "a task with a lettered id is counted"
task 01a-c done
assert_eq "next: phase-4 (pending tasks: 1)" "$(status)" "a done task with a lettered id is not pending"

task 02-b done
assert_eq "next: phase-4.8 (security audit)" "$(status)" "all tasks done, no security audit yet"

echo "# Review findings" > "$D/05-audit-findings.md"
assert_eq "next: phase-4.9 (low-findings triage, gate 4)" "$(status)" "security audit merged, gate 4 not passed"

echo "- gate 4 approved 2026-11-10" >> "$D/gates.md"
assert_eq "next: phase-5 (documentation)" "$(status)" "gate 4 passed"

# Follow-up tasks appended after gate 4 go back to the task loop, and from
# there straight to phase 5: gate 4 is on record, so no second security
# audit and no second triage.
task 03-c pending
assert_eq "next: phase-4 (pending tasks: 1)" "$(status)" "follow-up task pending after gate 4"
task 03-c done
assert_eq "next: phase-5 (documentation)" "$(status)" "follow-up tasks done, no second triage"
mv "$D/05-audit-findings.md" "$D/05-audit-findings.md.bak"
assert_eq "next: phase-5 (documentation)" "$(status)" "a feature past gate 4 never returns to the security audit"
mv "$D/05-audit-findings.md.bak" "$D/05-audit-findings.md"

echo "- done 2026-11-10" >> "$D/gates.md"
assert_eq "next: done" "$(status)" "feature complete"

# A triage with no low findings records gate 4 as skipped; that counts as passed.
D2="$TMP/docs/orchestraude/other"
"$ROOT/scripts/orchestraude-init" other --cwd "$TMP" >/dev/null
printf 'Status: approved (2026-11-10)\n' > "$D2/01-requirements.md"
echo "research" > "$D2/02-research.md"
mkdir -p "$D2/03-design" && echo "design" > "$D2/03-design/README.md"
echo "plan" > "$D2/04-plan.md"
printf -- '---\nid: 01-a\nstatus: done\n---\n' > "$D2/tasks/01-a.md"
printf -- '- gate 2 approved 2026-11-10\n- gate 3 approved 2026-11-10\n- gate 4 skipped 2026-11-10: no low findings\n' > "$D2/gates.md"
assert_eq "next: phase-5 (documentation)" "$("$ROOT/scripts/orchestraude-status" other --cwd "$TMP")" "skipped gate 4 counts as passed"

# A task's state is the status in its frontmatter. The body is the planner's
# prose and may start a line with the same word.
printf -- '---\nid: 01-a\nstatus: done\n---\n# Task\n\nstatus: pending until the migration ran\n' > "$D2/tasks/01-a.md"
assert_eq "next: phase-5 (documentation)" "$("$ROOT/scripts/orchestraude-status" other --cwd "$TMP")" "a done task stays done whatever its body says"
printf -- '---\nid: 01-a\nstatus: pending\n---\n# Task\n\nstatus: done once the migration ran\n' > "$D2/tasks/01-a.md"
assert_eq "next: phase-4 (pending tasks: 1)" "$("$ROOT/scripts/orchestraude-status" other --cwd "$TMP")" "a pending task stays pending whatever its body says"

# A variant command records its name in the feature directory. The status
# repeats on every call which agents that puts on which model, so a resumed
# or compacted orchestrator still launches them on it.
D3="$TMP/docs/orchestraude/fab"
"$ROOT/scripts/orchestraude-init" fab --cwd "$TMP" >/dev/null
variant_status() { "$ROOT/scripts/orchestraude-status" fab --cwd "$TMP"; }
NEXT1="next: phase-1 (requirements, gate 1)"
FABLE="model fable: designer design-reviewer planner"
SUPER="$(printf '%s\n%s' \
  "model fable: designer design-reviewer planner reviewer-security reviewer-spec security-auditor triage" \
  "model opus: researcher implementer reviewer-quality reviewer-tests doc-writer")"

# Before the variant file existed, the Fable variant recorded its choice in
# design-model. A feature started then has only that file.
echo fable > "$D3/design-model"
assert_eq "$(printf '%s\n%s' "$NEXT1" "$FABLE")" "$(variant_status)" "a feature started by the earlier Fable variant keeps its design roles on fable"
echo something-else > "$D3/design-model"
assert_eq "$NEXT1" "$(variant_status)" "an unknown earlier record is not reported"

echo fable > "$D3/variant"
assert_eq "$(printf '%s\n%s' "$NEXT1" "$FABLE")" "$(variant_status)" "the Fable variant puts the design roles on fable, after the next step"
echo super > "$D3/variant"
assert_eq "$(printf '%s\n%s' "$NEXT1" "$SUPER")" "$(variant_status)" "the super variant names a model for every agent"
echo something-else > "$D3/variant"
echo fable > "$D3/design-model"
assert_eq "$NEXT1" "$(variant_status)" "an unknown variant is not reported, whatever the earlier record says"

# The super variant runs every agent one model above the one its definition
# names. An agent added later, or one whose model changes, must change the
# lines too: left out, it would keep its own model without any error.
echo super > "$D3/variant"
for f in "$ROOT"/agents/*.md; do
  agent="$(basename "$f" .md)"
  case "$(awk 'NR>1 && $0=="---"{exit} $1=="model:"{print $2; exit}' "$f")" in
    claude-opus-*) up=fable ;;
    claude-sonnet-*) up=opus ;;
    *) up="no rule for this model" ;;
  esac
  on="$(variant_status | awk -v a="$agent" '$1=="model"{for(i=3;i<=NF;i++) if($i==a) print $2}')"
  assert_eq "$up:" "$on" "the super variant runs $agent one model up"
done

# Each variant command writes its name into the variant file. For a name the
# status does not know it prints no model line, and the feature would run on
# the default models without any error. A misspelled agent name would do the
# same to that one agent.
for skill in "$ROOT"/skills/orchestrate-*/SKILL.md; do
  name="$(sed -n 's/.*echo \([a-z]*\) > docs\/orchestraude\/\$slug\/variant.*/\1/p' "$skill")"
  echo "$name" > "$D3/variant"
  named="$(variant_status | awk '$1=="model"{for(i=3;i<=NF;i++) print $i}')"
  [ -n "$named" ] && pass || fail "${skill#$ROOT/} records the variant \"$name\", for which orchestraude-status prints no model line"
  for agent in $named; do
    assert_file_exists "$ROOT/agents/$agent.md" "the variant \"$name\" names the agent $agent"
  done
done

# The same slug rules as orchestraude-init; its test gives the reasons.
for bad in "Bad Slug" Bad bad_slug -x evidence decisions; do
  "$ROOT/scripts/orchestraude-status" "$bad" --cwd "$TMP" >/dev/null 2>&1
  assert_exit 2 $? "the invalid slug '$bad' exits 2"
done
LC_ALL=en_US.UTF-8 "$ROOT/scripts/orchestraude-status" UserLogin --cwd "$TMP" >/dev/null 2>&1
assert_exit 2 $? "an uppercase slug exits 2 in a UTF-8 locale"
"$ROOT/scripts/orchestraude-status" >/dev/null 2>&1
assert_exit 2 $? "missing slug exits 2"

# While scripts/verify.sh is the placeholder orchestraude-init wrote, every
# call says so, so the orchestrator can tell the user in any session.
P="$TMP/newproj"
mkdir -p "$P"
"$ROOT/scripts/orchestraude-init" feat --cwd "$P" >/dev/null
assert_eq "$(printf 'next: phase-1 (requirements, gate 1)\nverify: placeholder')" "$("$ROOT/scripts/orchestraude-status" feat --cwd "$P")" "the placeholder is reported"
echo fable > "$P/docs/orchestraude/feat/variant"
assert_eq "$(printf '%s\n%s\nverify: placeholder' "$NEXT1" "$FABLE")" "$("$ROOT/scripts/orchestraude-status" feat --cwd "$P")" "it is reported after the model lines"
cp "$ROOT/tests/fixtures/verify-pass.sh" "$P/scripts/verify.sh"
assert_eq "$(printf '%s\n%s' "$NEXT1" "$FABLE")" "$("$ROOT/scripts/orchestraude-status" feat --cwd "$P")" "a replaced script is no longer reported"

test_summary
