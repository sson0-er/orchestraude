#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(make_tmp)"

mkdir -p "$TMP/tasks"

cat > "$TMP/tasks/01-a.findings.quality.json" <<'EOF'
{"summary":"quality","findings":[
 {"severity":"low","title":"Duplicated helper.","location":"src/a.go:10","detail":"consolidate the two copies","evidence":""},
 {"severity":"low","title":"Overly clever one-liner","location":"src/b.go:5","detail":"simplify","evidence":""}
]}
EOF
cat > "$TMP/tasks/02-b.findings.quality.json" <<'EOF'
{"summary":"quality","findings":[
 {"severity":"low","title":"duplicated  helper","location":"src/c.go:20","detail":"","evidence":""}
]}
EOF
cat > "$TMP/tasks/02-b.findings.spec.json" <<'EOF'
{"summary":"spec","findings":[
 {"severity":"low","title":"design ambiguity: retention window","location":"","detail":"design is silent on the TTL","evidence":""}
]}
EOF
cat > "$TMP/tasks/03-c.findings.tests.json" <<'EOF'
{"summary":"tests","findings":[
 {"severity":"medium","title":"Missing boundary case","location":"t.go:1","detail":"add test","evidence":""},
 {"severity":"high","title":"Flaky test","location":"t.go:2","detail":"fix flake","evidence":""}
]}
EOF

line="$("$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/tasks" --out "$TMP/out.md")"
assert_exit 0 $? "triage exits 0"
assert_eq "raw: 4 merged: 3" "$line" "stdout summary line"

out="$(cat "$TMP/out.md")"
assert_contains "$out" "raw: 4, merged: 3, by role (merged): quality 2, security 0, spec 1, tests 0" "header counts"
assert_contains "$out" "L001" "id L001 assigned"
assert_contains "$out" "L002" "id L002 assigned"
assert_contains "$out" "L003" "id L003 assigned"
assert_contains "$out" "(2 occurrences; tasks: 01-a, 02-b)" "duplicated-helper merge across tasks"
assert_contains "$out" "## Pre-assigned B (design ambiguity)" "pre-assigned B section present"
assert_contains "$out" "design ambiguity: retention window" "B item rendered"
assert_contains "$out" "## To triage" "to-triage section present"
assert_contains "$out" "### quality" "quality role heading present"
case "$out" in
  *"### tests"*) fail "no ### tests heading (tests role contributed no lows)" ;;
  *) pass ;;
esac

# The B item's id (L003) appears exactly once: only under the B section,
# never repeated in the To-triage section (the merged summary lists no ids).
b_id_count="$(printf '%s' "$out" | grep -o 'L003' | wc -l | tr -d ' ')"
assert_eq "1" "$b_id_count" "B item id appears exactly once"

# Empty tasks dir: no findings files at all.
mkdir -p "$TMP/empty"
line2="$("$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/empty" --out "$TMP/out2.md")"
assert_exit 0 $? "empty dir exits 0"
assert_eq "raw: 0 merged: 0" "$line2" "empty dir stdout summary"
out2="$(cat "$TMP/out2.md")"
assert_contains "$out2" "raw: 0, merged: 0, by role (merged): quality 0, security 0, spec 0, tests 0" "empty dir header counts"
assert_contains "$out2" "No low findings." "empty dir body"

# Invalid findings JSON exits 2 and does not write the output file.
mkdir -p "$TMP/bad"
echo 'not json' > "$TMP/bad/01-x.findings.quality.json"
"$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/bad" --out "$TMP/out3.md" 2>/dev/null
assert_exit 2 $? "invalid findings json exits 2"
[ ! -e "$TMP/out3.md" ] && pass "output file not written on error" || fail "output file should not exist after error"

# Missing --out is a usage error.
"$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/tasks" 2>/dev/null
assert_exit 2 $? "missing --out exits 2"

# Missing --tasks-dir is a usage error.
"$ROOT/scripts/orchestraude-findings-triage" --out "$TMP/out4.md" 2>/dev/null
assert_exit 2 $? "missing --tasks-dir exits 2"

# Nonexistent tasks dir exits 2.
"$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/does-not-exist" --out "$TMP/out5.md" 2>/dev/null
assert_exit 2 $? "nonexistent tasks dir exits 2"

# First non-empty detail wins: the first occurrence has an empty detail,
# the second (merged) occurrence has text, so the text must appear.
mkdir -p "$TMP/detail"
cat > "$TMP/detail/01-a.findings.quality.json" <<'EOF'
{"summary":"q","findings":[
 {"severity":"low","title":"Sparse helper","location":"a","detail":"","evidence":""}
]}
EOF
cat > "$TMP/detail/02-b.findings.quality.json" <<'EOF'
{"summary":"q","findings":[
 {"severity":"low","title":"Sparse helper","location":"b","detail":"here is the real detail","evidence":""}
]}
EOF
"$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/detail" --out "$TMP/detail-out.md" >/dev/null
detail_out="$(cat "$TMP/detail-out.md")"
assert_contains "$detail_out" "here is the real detail" "first non-empty detail is used"

# More than 5 unique locations: exactly 5 are shown, the rest are counted.
mkdir -p "$TMP/locs"
for i in 1 2 3 4 5 6 7; do
  cat > "$TMP/locs/0$i-t.findings.spec.json" <<EOF
{"summary":"s","findings":[{"severity":"low","title":"Many locations","location":"loc$i.go:1","detail":"d","evidence":""}]}
EOF
done
"$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/locs" --out "$TMP/locs-out.md" >/dev/null
locs_out="$(cat "$TMP/locs-out.md")"
assert_contains "$locs_out" "(+2 more)" "extra locations counted"
loc_line="$(printf '%s\n' "$locs_out" | grep 'Many locations')"
shown="$(printf '%s' "$loc_line" | grep -o 'loc[0-9]\.go:1' | wc -l | tr -d ' ')"
assert_eq "5" "$shown" "exactly 5 locations rendered"

# A finding with a null title must not crash the pipeline; the header stays
# well-formed (merged count is digits).
mkdir -p "$TMP/nulltitle"
cat > "$TMP/nulltitle/01-a.findings.quality.json" <<'EOF'
{"summary":"q","findings":[
 {"severity":"low","title":null,"location":"a","detail":"d","evidence":""}
]}
EOF
"$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/nulltitle" --out "$TMP/nulltitle-out.md" >/dev/null
assert_exit 0 $? "null title exits 0"
nulltitle_out="$(cat "$TMP/nulltitle-out.md")"
case "$nulltitle_out" in
  *"merged: "[0-9]*) pass "merged count is digits" ;;
  *) fail "merged count line malformed" ;;
esac

# An unknown role (not quality/security/spec/tests) is kept, not dropped:
# it gets its own header count and its own "### <role>" section.
mkdir -p "$TMP/perf"
cat > "$TMP/perf/01-a.findings.perf.json" <<'EOF'
{"summary":"p","findings":[
 {"severity":"low","title":"Slow query","location":"a","detail":"d","evidence":""}
]}
EOF
"$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/perf" --out "$TMP/perf-out.md" >/dev/null
perf_out="$(cat "$TMP/perf-out.md")"
assert_contains "$perf_out" "perf 1" "unknown role counted in header"
assert_contains "$perf_out" "### perf" "unknown role gets its own section"

# A title with an embedded newline renders on a single output line.
mkdir -p "$TMP/newline"
printf '{"summary":"q","findings":[{"severity":"low","title":"Multi\\nline title","location":"a","detail":"d","evidence":""}]}' \
  > "$TMP/newline/01-a.findings.quality.json"
"$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/newline" --out "$TMP/newline-out.md" >/dev/null
assert_contains "$(cat "$TMP/newline-out.md")" "Multi line title" "embedded newline collapsed to one line"
newline_lines="$(grep -c '^- L' "$TMP/newline-out.md")"
assert_eq "1" "$newline_lines" "exactly one item line for the newline-title finding"

# Findings files are named by round. The lows of every round are read (a low
# from round 1 is not lost when the task needed a fix round), the task id
# carries no round suffix, and a low repeated in a later round counts once.
mkdir -p "$TMP/rounds"
cat > "$TMP/rounds/01-a.round-1.findings.quality.json" <<'EOF'
{"summary":"q","findings":[
 {"severity":"low","title":"Only in round one","location":"a.go:1","detail":"d","evidence":""},
 {"severity":"low","title":"Repeated low","location":"a.go:2","detail":"d","evidence":""}
]}
EOF
cat > "$TMP/rounds/01-a.round-2.findings.quality.json" <<'EOF'
{"summary":"q","findings":[
 {"severity":"low","title":"Repeated low","location":"a.go:3","detail":"d","evidence":""}
]}
EOF
line_r="$("$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/rounds" --out "$TMP/rounds-out.md")"
assert_eq "raw: 2 merged: 2" "$line_r" "a low repeated across rounds of one task counts once"
rounds_out="$(cat "$TMP/rounds-out.md")"
assert_contains "$rounds_out" "Only in round one (1 occurrences; tasks: 01-a)" "round-1 low is kept and its task id has no round suffix"
assert_contains "$rounds_out" "Repeated low (1 occurrences; tasks: 01-a)" "repeated low is one occurrence"
assert_contains "$rounds_out" "a.go:2; a.go:3" "locations from both rounds are listed"

# Reviewers of different roles often report one problem each in their own
# words. Such items are linked, never merged or dropped: every one keeps its
# id and its line, so nothing a reviewer raised can disappear here.
mkdir -p "$TMP/same"
cat > "$TMP/same/01-a.round-1.findings.quality.json" <<'EOF'
{"summary":"q","findings":[
 {"severity":"low","title":"Raw characters","location":"src/a.go:10","detail":"d","evidence":""},
 {"severity":"low","title":"Second quality point","location":"src/a.go:10","detail":"d","evidence":""},
 {"severity":"low","title":"No location given","location":"","detail":"d","evidence":""}
]}
EOF
cat > "$TMP/same/01-a.round-1.findings.security.json" <<'EOF'
{"summary":"s","findings":[
 {"severity":"low","title":"Invisible characters","location":"src/a.go:10","detail":"d","evidence":""},
 {"severity":"low","title":"Also no location","location":"","detail":"d","evidence":""}
]}
EOF
cat > "$TMP/same/01-a.round-1.findings.tests.json" <<'EOF'
{"summary":"t","findings":[
 {"severity":"low","title":"Elsewhere in the file","location":"src/a.go:99","detail":"d","evidence":""}
]}
EOF
cat > "$TMP/same/02-b.round-1.findings.spec.json" <<'EOF'
{"summary":"s","findings":[
 {"severity":"low","title":"Other task same string","location":"src/a.go:10","detail":"d","evidence":""}
]}
EOF
line_s="$("$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/same" --out "$TMP/same-out.md")"
assert_eq "raw: 7 merged: 7" "$line_s" "linking same-place items removes none of them"
assert_eq "7" "$(grep -c '^- L' "$TMP/same-out.md")" "every item still has its own line"
item() { grep -- "] $1 (" "$TMP/same-out.md"; }
assert_contains "$(item 'Raw characters')" "same place as: L005 [security]" "an item names the other role's item at its location"
assert_contains "$(item 'Second quality point')" "same place as: L005 [security]" "each item at the location is linked"
assert_contains "$(item 'Invisible characters')" "same place as: L002 [quality], L003 [quality]" "the link goes both ways and lists every item"
no_link() { case "$(item "$1")" in *"same place as"*) fail "$2" ;; *) pass ;; esac; }
no_link 'Elsewhere in the file' "another line of the same file is not the same place"
no_link 'Other task same string' "the same location string in another task is not the same place"
no_link 'No location given' "an empty location never links"
no_link 'Also no location' "an empty location never links (other role)"
case "$(item 'Raw characters')" in *"L003"*) fail "items of one role are not linked to each other" ;; *) pass ;; esac

# Security audit files have no round in their name ("audit-<component>.findings.security.json");
# their lows are read like a task's, with the component as the task id.
mkdir -p "$TMP/audit"
cat > "$TMP/audit/audit-auth.findings.security.json" <<'EOF'
{"summary":"a","findings":[
 {"severity":"high","title":"Session replay","location":"src/s.ts:1","detail":"d","evidence":""},
 {"severity":"low","title":"Verbose error","location":"src/e.ts:2","detail":"d","evidence":""}
]}
EOF
line_a="$("$ROOT/scripts/orchestraude-findings-triage" --tasks-dir "$TMP/audit" --out "$TMP/audit-out.md")"
assert_eq "raw: 1 merged: 1" "$line_a" "only the audit's low is carried to the triage"
assert_contains "$(cat "$TMP/audit-out.md")" "[security] Verbose error (1 occurrences; tasks: audit-auth)" "audit file parsed as role security, task audit-auth"

test_summary
