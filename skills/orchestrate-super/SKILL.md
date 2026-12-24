---
name: orchestrate-super
description: The orchestrate flow with every role one model up - the Opus 5.6 roles on Fable 5.2, the Sonnet 5.6 roles on Opus 5.6. The most expensive way to run the flow. Started only by the user.
argument-hint: <feature-slug>
arguments: [slug]
allowed-tools: Bash, Skill
disable-model-invocation: true
---

# Orchestration with every role one model up: $slug

Record the choice for this feature. It is kept in a file so every launch of an agent uses it, also after a resume or a context compaction:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/orchestraude-preflight" && bash "${CLAUDE_PLUGIN_ROOT}/scripts/orchestraude-init" $slug && echo super > docs/orchestraude/$slug/variant
```

If the command fails, show the user the error and stop.

Then invoke the `orchestraude:orchestrate` skill with `$slug` and follow it. It is the same flow; `orchestraude-status` now also prints `model fable: ...` and `model opus: ...` lines that name the agents, and the skill says what to do with those lines.
