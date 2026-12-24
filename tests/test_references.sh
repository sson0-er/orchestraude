#!/usr/bin/env bash
# The prompts name agents, skills, commands and plugin files by string. Nothing
# else fails when one of them is renamed or removed, so the names are checked here.
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

refs() { grep -rhoE "$1" "$ROOT/skills" "$ROOT/agents" | sort -u; }

names="$(refs 'orchestraude:[a-z][a-z-]*')"
[ -n "$names" ] && pass || fail "the prompts reference at least one orchestraude: agent or skill"
for ref in $names; do
  name="${ref#orchestraude:}"
  if [ -e "$ROOT/agents/$name.md" ] || [ -e "$ROOT/skills/$name/SKILL.md" ]; then pass
  else fail "$ref is referenced but is neither an agent nor a skill"; fi
done

commands="$(refs 'orchestraude-[a-z][a-z-]*')"
[ -n "$commands" ] && pass || fail "the prompts reference at least one orchestraude- command"
for cmd in $commands; do
  [ -x "$ROOT/scripts/$cmd" ] && pass || fail "$cmd is referenced but scripts/$cmd is missing or not executable"
done
# The other direction: a command no prompt mentions is never run.
for f in "$ROOT"/scripts/*; do
  cmd="$(basename "$f")"
  case " $(echo $commands) " in
    *" $cmd "*) pass ;;
    *) fail "scripts/$cmd is not referenced by any skill or agent" ;;
  esac
  # The skills run a command as `bash <path>`, which works whether or not the
  # file kept its executable bit on the way to the session, but only for bash.
  assert_eq "#!/usr/bin/env bash" "$(head -n 1 "$f")" "scripts/$cmd is a bash script"
done

# The commands are not on PATH (test_plugin_manifest.sh says why), so a skill
# has to say where they are. The orchestrate skill says it once, for itself and
# for the files next to it.
grep -qF 'bash "${CLAUDE_PLUGIN_ROOT}/scripts/' "$ROOT/skills/orchestrate/SKILL.md" && pass || fail "the orchestrate skill does not say how to run the orchestraude- commands"
# Claude Code fills in ${CLAUDE_PLUGIN_ROOT} and ${CLAUDE_SKILL_DIR} in the
# body of a SKILL.md. A file the skill reads later arrives as it is on disk,
# so a placeholder in it would reach the shell as an unset variable.
for f in "$ROOT"/skills/*/*.md; do
  [ "$(basename "$f")" = "SKILL.md" ] && continue
  grep -qE '\$\{CLAUDE_(PLUGIN_ROOT|SKILL_DIR)\}' "$f" && fail "${f#$ROOT/} is read as a file, where placeholders are not filled in" || pass
done
# Every other skill can start without that sentence in context, so it writes
# the path where it runs a command: at the start of a line, after "&& " or
# after "Run `".
for skill in "$ROOT"/skills/*/SKILL.md; do
  [ "$skill" = "$ROOT/skills/orchestrate/SKILL.md" ] && continue
  bare="$(grep -nE '(^|&& |Run `)orchestraude-[a-z]' "$skill")"
  [ -z "$bare" ] && pass || fail "${skill#$ROOT/} runs a command without its path: $bare"
done
# And always through bash, see the scripts loop above.
named="$(grep -rhoF '${CLAUDE_PLUGIN_ROOT}/scripts/' "$ROOT/skills" "$ROOT/agents" | wc -l | tr -d ' ')"
viabash="$(grep -rhoF 'bash "${CLAUDE_PLUGIN_ROOT}/scripts/' "$ROOT/skills" "$ROOT/agents" | wc -l | tr -d ' ')"
assert_eq "$named" "$viabash" "every command named by its path is run through bash"

paths="$(refs '\$\{CLAUDE_PLUGIN_ROOT\}/[A-Za-z0-9_./-]+')"
[ -n "$paths" ] && pass || fail "the prompts reference at least one plugin file"
for ref in $paths; do
  rel="${ref#\$\{CLAUDE_PLUGIN_ROOT\}/}"
  rel="${rel%.}"   # a sentence-ending period is not part of the path
  [ -e "$ROOT/$rel" ] && pass || fail "$ref is referenced but $rel does not exist"
done

# Skills an agent preloads through its frontmatter.
for f in "$ROOT"/agents/*.md; do
  for skill in $(awk -F': *' '$1=="skills"{print $2; exit}' "$f" | tr -d '[],'); do
    [ -e "$ROOT/skills/$skill/SKILL.md" ] && pass || fail "$(basename "$f") preloads the missing skill $skill"
  done
done

# Files a skill points to with ${CLAUDE_SKILL_DIR}, and the other direction:
# a file next to SKILL.md that it never names is never read.
for skill in "$ROOT"/skills/*/SKILL.md; do
  dir="$(dirname "$skill")"
  for ref in $(grep -oE '\$\{CLAUDE_SKILL_DIR\}/[A-Za-z0-9_./-]+' "$skill" | sort -u); do
    rel="${ref#\$\{CLAUDE_SKILL_DIR\}/}"
    [ -e "$dir/$rel" ] && pass || fail "${skill#$ROOT/} points to the missing file $rel"
  done
  for f in "$dir"/*.md; do
    name="$(basename "$f")"
    [ "$name" = "SKILL.md" ] && continue
    grep -qF "\${CLAUDE_SKILL_DIR}/$name" "$skill" && pass || fail "${f#$ROOT/} is not referenced from its SKILL.md"
  done
done

# In a variant of the flow, orchestraude-status prints `model` lines and the
# orchestrator sets the Agent tool's model from them. It does so only where a
# rule tells it to, so every skill file that launches an agent must carry the
# rule; in a file without it the agents would run on their own models.
agents="$(ls "$ROOT"/agents/*.md | sed -e 's#.*/##' -e 's#\.md$##' | tr '\n' '|')"
launch_files="$(grep -rlE "orchestraude:(${agents%|})" "$ROOT/skills")"
[ -n "$launch_files" ] && pass || fail "at least one skill file launches an agent"
for f in $launch_files; do
  grep -qF '`model <name>: <agents>`' "$f" && pass || fail "${f#$ROOT/} launches an agent but lacks the rule about the model lines"
done
assert_contains "$launch_files" "skills/orchestrate/SKILL.md" "the task loop is among the files checked for the rule"

# The documentation language is recorded by the requirements skills and read by
# the doc-writer through human-facing-output, all by the same line name.
for f in templates/requirements.md skills/define-requirements/SKILL.md skills/orchestrate/SKILL.md skills/human-facing-output/SKILL.md; do
  grep -q 'Documentation language' "$ROOT/$f" && pass || fail "$f names the Documentation language line"
done

# Launch prompts are fixed, so what the orchestrator learns during a run
# (an instruction from the user, a decision) reaches the children only through
# the feature's notes file. An agent that does not read it works without them.
for f in "$ROOT"/agents/*.md; do
  grep -qF 'docs/orchestraude/<slug>/notes.md' "$f" && pass || fail "$(basename "$f") does not read the feature's notes"
done
grep -qF 'docs/orchestraude/$slug/notes.md' "$ROOT/skills/orchestrate/SKILL.md" && pass || fail "the orchestrate skill does not say where notes for the children go"

# The planner has a mode for follow-up tasks and one for changing the plan, and
# picks it by the words of its prompt. With the wrong mode a task added in the
# middle of the implementation is numbered and placed as a follow-up.
while IFS='|' read -r file prompt mode; do
  grep -qF "$prompt" "$ROOT/skills/orchestrate/$file" && pass || fail "$file does not launch the planner with \"$prompt\""
  grep -qF "When the prompt $mode" "$ROOT/agents/planner.md" && pass || fail "the planner has no mode for a prompt that $mode"
done <<'MODES'
phase-4.8-to-5.md|Append tasks to 04-plan.md|asks you to append follow-up tasks
plan-change.md|Change the plan:|asks you to change the plan
MODES

# scripts/verify.sh is the one verify command: the prompts, the task template
# and the placeholder all name it. An override read from the environment
# would make the gate run a command that none of them know.
left="$(grep -rl 'ORCHESTRAUDE_VERIFY_CMD' "$ROOT/scripts" "$ROOT/skills" "$ROOT/agents" "$ROOT/templates" "$ROOT"/README*.md)"
[ -z "$left" ] && pass || fail "the verify command is not configurable, but these still name an override: $(echo $left)"

# After context compaction Claude Code re-attaches only the first 5,000 tokens
# of an invoked skill. This file measured 2.7 bytes per token (input-token
# difference of `claude -p` with and without it, 2026-11-10), so 11,000 bytes
# is about 4,100 tokens: under the limit with margin. The phases that do not
# have to stay in context live in the phase-*.md files next to it.
size="$(wc -c < "$ROOT/skills/orchestrate/SKILL.md" | tr -d ' ')"
[ "$size" -le 11000 ] && pass || fail "skills/orchestrate/SKILL.md is $size bytes; keep it at or under 11000"

test_summary
