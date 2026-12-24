#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(make_tmp)"

cat > "$TMP/1-foo.findings.quality.json" <<'EOF'
{"summary":"quality ok-ish","findings":[
 {"severity":"medium","title":"Reimplements str.strip","location":"src/a.py:10","detail":"Use built-in","evidence":""}]}
EOF
cat > "$TMP/1-foo.findings.security.json" <<'EOF'
{"summary":"one high","findings":[
 {"severity":"high","title":"Unpinned dependency hash","location":"requirements.txt","detail":"Pin with --hash","evidence":"2026-09-08-pip-hash-mode"}]}
EOF
cat > "$TMP/1-foo.findings.tests.json" <<'EOF'
{"summary":"clean","findings":[]}
EOF

"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/merged.md" \
  "$TMP/1-foo.findings.quality.json" "$TMP/1-foo.findings.security.json" "$TMP/1-foo.findings.tests.json"
assert_exit 0 $? "merge without --fail-on exits 0"
md="$(cat "$TMP/merged.md")"
assert_contains "$md" "high: 1" "count high"
assert_contains "$md" "medium: 1" "count medium"
assert_contains "$md" "low: 0" "count low"
assert_contains "$md" "[security] Unpinned dependency hash" "role label and title"
assert_contains "$md" "evidence: 2026-09-08-pip-hash-mode" "evidence id rendered"
assert_contains "$md" "[quality] Reimplements str.strip" "quality finding rendered"

"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m2.md" --fail-on high "$TMP/1-foo.findings.security.json"
assert_exit 1 $? "--fail-on high fails when a high exists"
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m3.md" --fail-on high "$TMP/1-foo.findings.quality.json"
assert_exit 0 $? "--fail-on high passes with only medium"
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m4.md" --fail-on medium "$TMP/1-foo.findings.quality.json"
assert_exit 1 $? "--fail-on medium fails with a medium"

# --fail-on names the lowest severity that blocks: that one and every higher
# one fail the merge, anything lower and a clean review pass. The task loop
# and the design review both run on "medium".
cat > "$TMP/1-foo.findings.spec.json" <<'EOF'
{"summary":"one low","findings":[
 {"severity":"low","title":"Typo in a log message","location":"src/a.py:3","detail":"recieve","evidence":""}]}
EOF
gate() { "$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/gate.md" --fail-on "$@"; }
gate medium "$TMP/1-foo.findings.security.json"
assert_exit 1 $? "--fail-on medium fails with only a high"
gate medium "$TMP/1-foo.findings.spec.json"
assert_exit 0 $? "--fail-on medium passes with only a low"
gate medium "$TMP/1-foo.findings.tests.json"
assert_exit 0 $? "--fail-on medium passes without findings"
gate low "$TMP/1-foo.findings.spec.json"
assert_exit 1 $? "--fail-on low fails with a low"
gate low "$TMP/1-foo.findings.security.json"
assert_exit 1 $? "--fail-on low fails with only a high"
gate low "$TMP/1-foo.findings.tests.json"
assert_exit 0 $? "--fail-on low passes without findings"
gate high "$TMP/1-foo.findings.spec.json"
assert_exit 0 $? "--fail-on high passes with only a low"

echo 'not json' > "$TMP/bad.json"
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m5.md" "$TMP/bad.json" 2>/dev/null
assert_exit 2 $? "invalid json exits 2"

# Test: missing option value exits 2
"$ROOT/scripts/orchestraude-findings-merge" --out 2>/dev/null
assert_exit 2 $? "missing --out value exits 2"

# Test: missing .findings array exits 2 and doesn't write output
cat > "$TMP/no-findings.json" <<'EOF'
{"summary":"x"}
EOF
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m6.md" "$TMP/no-findings.json" "$TMP/1-foo.findings.quality.json" 2>/dev/null
assert_exit 2 $? "missing findings array exits 2"
[ ! -e "$TMP/m6.md" ] && pass "output file not written on error" || fail "output file should not exist after error"

# Test: invalid severity value exits 2 and doesn't write output
cat > "$TMP/bad-severity.json" <<'EOF'
{"summary":"x","findings":[
 {"severity":"critical","title":"t","location":"l","detail":"d","evidence":""}]}
EOF
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m8.md" "$TMP/bad-severity.json" 2>/dev/null
assert_exit 2 $? "invalid severity value exits 2"
[ ! -e "$TMP/m8.md" ] && pass "output file not written on invalid severity" || fail "output file should not exist after invalid severity"

# Test: non-object element in findings (listed first) still aborts even though
# a later, valid file is also on the command line
cat > "$TMP/bad-element.json" <<'EOF'
{"summary":"x","findings":["x"]}
EOF
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m9.md" "$TMP/bad-element.json" "$TMP/1-foo.findings.quality.json" 2>/dev/null
assert_exit 2 $? "non-object findings element exits 2"
[ ! -e "$TMP/m9.md" ] && pass "output file not written on non-object element" || fail "output file should not exist after non-object element"

# A finding missing a required string field would otherwise render as "null".
cat > "$TMP/null-title.json" <<'EOF'
{"summary":"x","findings":[
 {"severity":"low","title":null,"location":"l","detail":"d","evidence":""}]}
EOF
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m10.md" "$TMP/null-title.json" 2>/dev/null
assert_exit 2 $? "null title exits 2"
cat > "$TMP/no-evidence.json" <<'EOF'
{"summary":"x","findings":[
 {"severity":"low","title":"t","location":"l","detail":"d"}]}
EOF
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m11.md" "$TMP/no-evidence.json" 2>/dev/null
assert_exit 2 $? "missing evidence field exits 2"
cat > "$TMP/no-summary.json" <<'EOF'
{"findings":[]}
EOF
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m12.md" "$TMP/no-summary.json" 2>/dev/null
assert_exit 2 $? "missing summary exits 2"

# A reviewer that never wrote its file is reported as missing, not as invalid JSON.
err="$("$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m13.md" "$TMP/absent.findings.spec.json" 2>&1)"
assert_exit 2 $? "missing findings file exits 2"
assert_contains "$err" "findings file not found: $TMP/absent.findings.spec.json" "missing file named in error"

# Findings files are named by round. The round is never part of the role label.
cp "$TMP/1-foo.findings.quality.json" "$TMP/1-foo.round-2.findings.quality.json"
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m14.md" "$TMP/1-foo.round-2.findings.quality.json"
assert_contains "$(cat "$TMP/m14.md")" "[quality] Reimplements str.strip" "round-named task findings keep their role"
cp "$TMP/1-foo.findings.quality.json" "$TMP/03-design-review.round-2.json"
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m15.md" "$TMP/03-design-review.round-2.json"
assert_contains "$(cat "$TMP/m15.md")" "[03-design-review] Reimplements str.strip" "round suffix is not part of the design-review label"

# The gates list findings from the merged file line by line, with the two
# commands below. Reviewers write free text, so no part of a finding may pass
# for a heading, another entry or the counts line.
mkdir -p "$TMP/multi"
cat > "$TMP/multi/audit-auth.findings.security.json" <<'EOF'
{"summary":"two highs","findings":[
 {"severity":"high","title":"Session token replay\nacross instances","location":"src/session.ts:41\nsrc/session.ts:77","detail":"Reproduced with the steps below.\n\n## Reproduction\n- [x] start two instances\n- [ ] replay the cookie\n  - location: not an entry\nhigh: 0, medium: 0, low: 0","evidence":"2026-12-01-replay\nlog"},
 {"severity":"high","title":"Admin export skips the permission check","location":"src/export.ts:12","detail":"GET /export returns all rows.\r\nNo session is needed.","evidence":""}]}
EOF
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/multi.md" "$TMP/multi/audit-auth.findings.security.json"
gate4_listing='/^## /{s=$2; next} (s=="high" || s=="medium") && /^(- \[|  - location:)/{print s ": " $0}'
expected="$(printf '%s\n' \
  'high: - [security] Session token replay across instances' \
  'high:   - location: src/session.ts:41 src/session.ts:77' \
  'high: - [security] Admin export skips the permission check' \
  'high:   - location: src/export.ts:12')"
assert_eq "$expected" "$(awk "$gate4_listing" "$TMP/multi.md")" "the gate-4 listing shows every high finding and nothing from a detail"
expected="$(printf '%s\n' \
  '- [security] Session token replay across instances' \
  '- [security] Admin export skips the permission check')"
assert_eq "$expected" "$(grep '^- \[' "$TMP/multi.md")" "the title listing shows one line per finding"
assert_eq "1" "$(grep -c '^high: ' "$TMP/multi.md")" "only the counts line looks like a counts line"
assert_eq "3" "$(grep -c '^## ' "$TMP/multi.md")" "the only headings are the three severity sections"
md="$(cat "$TMP/multi.md")"
assert_contains "$md" "## Reproduction" "a detail keeps its own lines"
assert_contains "$md" "- [ ] replay the cookie" "a detail keeps its list items"
assert_contains "$md" "No session is needed." "a detail keeps the line after a CRLF"
assert_contains "$md" "  - evidence: 2026-12-01-replay log" "an evidence value stays on one line"
assert_eq "0" "$(grep -c "$(printf '\r')" "$TMP/multi.md")" "carriage returns are not copied into the merged file"
# The file is committed with the project; a blank line of a detail stays empty.
assert_eq "0" "$(grep -c '[[:space:]]$' "$TMP/multi.md")" "no line of the merged file ends in whitespace"
# Only line breaks and the ASCII blanks around them are changed. Japanese text
# puts a full-width space (U+3000) inside a title and at the start of a paragraph.
cat > "$TMP/multi/ja.findings.security.json" <<'EOF'
{"summary":"one high","findings":[
 {"severity":"high","title":"認証　トークンの検証漏れ","location":"src/auth.ts:10","detail":"　期限切れのトークンが通る。\n\n　再現手順は次のとおり。","evidence":""}]}
EOF
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/ja.md" "$TMP/multi/ja.findings.security.json"
md="$(cat "$TMP/ja.md")"
assert_contains "$md" "- [security] 認証　トークンの検証漏れ" "a full-width space in a title is kept"
assert_contains "$md" "  - detail: 　期限切れのトークンが通る。" "a full-width space that opens a detail is kept"
assert_contains "$md" "    　再現手順は次のとおり。" "a full-width space that opens a later paragraph is kept"
# The listings above must stay the commands the skill files give the orchestrator.
grep -qF "$gate4_listing" "$ROOT/skills/orchestrate/phase-4.8-to-5.md" && pass || fail "phase-4.8-to-5.md no longer uses the gate-4 listing this test runs"
grep -qF "grep '^- \\['" "$ROOT/skills/orchestrate/phase-1-to-3.md" && pass || fail "phase-1-to-3.md no longer uses the title listing this test runs"

# Test: temp file cleanup on error (no leak)
before="$(ls "${TMPDIR:-/tmp}" 2>/dev/null | grep -c '^orchestraude-findings\.' || echo 0)"
echo 'invalid json' > "$TMP/leak.json"
"$ROOT/scripts/orchestraude-findings-merge" --out "$TMP/m7.md" "$TMP/leak.json" 2>/dev/null
after="$(ls "${TMPDIR:-/tmp}" 2>/dev/null | grep -c '^orchestraude-findings\.' || echo 0)"
assert_eq "$before" "$after" "temp file cleaned up on error"

test_summary
