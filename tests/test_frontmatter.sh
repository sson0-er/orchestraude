#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# Prints the YAML frontmatter block only (POSIX awk; works on BSD and GNU).
frontmatter() { awk 'NR==1 && $0!="---"{exit 1} NR>1 && $0=="---"{exit} NR>1{print}' "$1"; }
field() { frontmatter "$1" | awk -v k="$2" -F': *' '$1==k{sub(/^[^:]*: */,""); print; exit}'; }

files="$(ls "$ROOT"/agents/*.md "$ROOT"/skills/*/SKILL.md 2>/dev/null)"
[ -n "$files" ] && pass || fail "at least one agent or skill exists"

for f in $files; do
  rel="${f#$ROOT/}"
  head -n1 "$f" | grep -q '^---$' && pass || fail "$rel starts with frontmatter"
  [ -n "$(field "$f" name)" ] && pass || fail "$rel has name"
  [ -n "$(field "$f" description)" ] && pass || fail "$rel has description"
  # claude.ai reads an angle bracket in a description as an XML tag: it warns
  # when it syncs the plugin and stores the description without the brackets.
  case "$(field "$f" description)" in *"<"*|*">"*) fail "$rel has an angle bracket in its description" ;; *) pass ;; esac
  effort="$(field "$f" effort)"
  case "$effort" in ""|low|medium|high|xhigh|max) pass ;; *) fail "$rel effort '$effort' not allowed" ;; esac
done

# Skills and agents that must exist (extended by later tasks)
assert_file_exists "$ROOT/skills/record-evidence/SKILL.md" "record-evidence skill"
assert_file_exists "$ROOT/skills/define-requirements/SKILL.md" "define-requirements skill"
assert_file_exists "$ROOT/skills/orchestrate/SKILL.md" "orchestrate skill"
assert_file_exists "$ROOT/skills/review-rules/SKILL.md" "review-rules skill"
# The variants change which models a run uses, so only the user starts one:
# the model must never pick it on its own.
for v in fable super; do
  assert_file_exists "$ROOT/skills/orchestrate-$v/SKILL.md" "orchestrate-$v skill"
  assert_eq "true" "$(field "$ROOT/skills/orchestrate-$v/SKILL.md" disable-model-invocation)" "orchestrate-$v is user-invoked only"
done
# The severity calibration lives only in review-rules; a reviewer that does not
# preload it would review without any calibration.
for r in quality security spec tests; do
  assert_eq "[review-rules]" "$(field "$ROOT/agents/reviewer-$r.md" skills)" "reviewer-$r preloads review-rules"
done
assert_eq "[review-rules]" "$(field "$ROOT/agents/security-auditor.md" skills)" "security-auditor preloads review-rules"
# The agents that write README, changelog and UI text get the human-facing
# rules only through this preload; nothing else points them to the skill.
assert_file_exists "$ROOT/skills/human-facing-output/SKILL.md" "human-facing-output skill"
for a in doc-writer implementer; do
  assert_eq "[human-facing-output]" "$(field "$ROOT/agents/$a.md" skills)" "$a preloads human-facing-output"
done

# The Opus/Sonnet split is the point of this plugin, so each role's model and
# effort is pinned here: a change must be deliberate, not a stray edit.
while read -r agent model effort; do
  f="$ROOT/agents/$agent.md"
  assert_file_exists "$f" "agent $agent"
  [ -e "$f" ] || continue
  assert_eq "$model" "$(field "$f" model)" "$agent model"
  assert_eq "$effort" "$(field "$f" effort)" "$agent effort"
done <<'EOF'
researcher        claude-sonnet-5-6 medium
designer          claude-opus-5-6 high
design-reviewer   claude-opus-5-6 high
planner           claude-opus-5-6 high
implementer       claude-sonnet-5-6 high
reviewer-quality  claude-sonnet-5-6 medium
reviewer-security claude-opus-5-6 high
reviewer-spec     claude-opus-5-6 high
reviewer-tests    claude-sonnet-5-6 medium
security-auditor  claude-opus-5-6 high
triage            claude-opus-5-6 medium
doc-writer        claude-sonnet-5-6 low
EOF
assert_eq 12 "$(ls "$ROOT"/agents/*.md | wc -l | tr -d ' ')" "every agent has a pinned model"

test_summary
