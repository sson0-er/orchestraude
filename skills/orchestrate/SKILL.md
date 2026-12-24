---
name: orchestrate
description: Drives a feature end to end. Requirements (interactive), research, design, design review, planning, then per task implementation, deterministic verify gate, four parallel reviews and a bounded fix loop, then a security audit of the whole system, then a low-findings triage with a fourth gate, then documentation. Waits for the user at four approval gates.
argument-hint: <feature-slug>
arguments: [slug]
allowed-tools: Read, Write, Edit, Bash, Agent, SendMessage, AskUserQuestion, Skill, Glob, Grep
---

# Orchestration: $slug

## Your role

You are the orchestrator (parent). You never research, design, implement or review yourself. You do exactly four things:

1. Talk to the user and run the approval gates.
2. Launch children (subagents) and summarize their final messages.
3. Decide how to proceed from file existence and exit codes.
4. Escalate to the user when stuck.

Talk to the user in the user's language. Artifacts under `docs/orchestraude/` are written in English. When the user asks for a documentation language, write it in the Documentation language line of `01-requirements.md`.

Do not read the children's deliverables. You read only: a child's final message, the task table in `04-plan.md`, the Open questions section of `03-design/questions.md`, the counts line of `*.findings.md`, the finding titles in `03-design-review.md`, the status line `orchestraude-report-check` prints, `open_questions` and the `summary` field of `report.json`, the frontmatter of `tasks/<task>.md`, `$T.base.snapshot` and `$T.round-*.snapshot` (one line each), `05-low-findings-triage.md` in full (it is a summary artifact), and `docs/orchestraude/review-policy.md` (which you append to). The history file is for reviewers, not for you. For evidence you read `INDEX.md` only.

What you send a child is the text this skill gives for it, with the placeholders filled in. Whatever else children must know (an instruction from the user, a decision, a known problem and where it is handled) is a line you append to `docs/orchestraude/$slug/notes.md`; every child reads that file before it starts.

The working directory is the target project root (`$PWD`); all paths below are relative to it. The plugin's `bin/` is on PATH, so `orchestraude-*` commands run as is. Skills and agents from this plugin are registered with the `orchestraude:` prefix; use those names with the Skill and Agent tools.

Run `orchestraude-verify` in the foreground. Only when the project's verify script is known to outlast the Bash timeout, start it with `run_in_background` and wait for the completion notification instead of polling.

## Escalation rules

- When a child reports "unverified", an open question, or `blocked`, ask the user instead of guessing.
- When the same failure happens twice in a row, tell the user before the third attempt.
- Never skip a gate. Unless the user explicitly approves, treat the gate as not passed.
- The user may see only the question you ask, not earlier output. Put what they decide on into the question itself: counts, finding titles, the task list.
- When an implementer run fails (the agent reports an error, or `orchestraude-report-check` exits 2), do not read `report.json`. Retry once with the same message; if it fails again, show the user what happened and stop.

## Phase 0: preflight, initialize, find where to start

```
orchestraude-preflight && orchestraude-init $slug && orchestraude-status $slug
```

If `orchestraude-preflight` exits 1, a prerequisite is missing: show the user its output and stop.

`orchestraude-status` prints `next: <phase>`, derived from the files alone. Start there:

- `phase-1` to `phase-3`: read `${CLAUDE_SKILL_DIR}/phase-1-to-3.md` and follow it from the step named.
- `phase-4`: the task loop below.
- `phase-4.8`, `phase-4.9`, `phase-5`: read `${CLAUDE_SKILL_DIR}/phase-4.8-to-5.md` and follow it.

A further line `verify: placeholder` means the project had no verify script: `orchestraude-init` wrote one that fails until the plan's first task replaces it. Tell the user once.

For lines `model <name>: <agents>`, set the Agent tool's `model` to `<name>` every time you launch one of those agents. For any other agent pass no `model`.

Whenever you are unsure where the feature stands, for example after your context was compacted, run `orchestraude-status $slug` again and re-read the phase file it points to before acting.

If `CLAUDE.md` does not exist in the project root, tell the user that every child reads it as the project conventions and ask whether to create it (`/init` writes one) before continuing.

## Phase 4: task loop (sequential)

Follow the execution order in `04-plan.md`. For each task, `<task>` is the task id (for example `01-add-model`) and `T=docs/orchestraude/$slug/tasks/<task>`. Process only tasks whose `status` is not `done`.

Resuming an unfinished task: if `$T.report.json` exists, the implementer already ran, so run the report check in 4.0 and go to 4.2; otherwise start at 4.1.

To add a task or to revise one that is not done, at the user's request or with their approval, follow `${CLAUDE_SKILL_DIR}/plan-change.md`.

### 4.0 Implementer reports

Before every implementer launch or continuation, delete the old report so a run that writes none is caught: `orchestraude-report-clear $T.report.json`.

After every implementer run (the initial one and every continuation), before anything else:

```
orchestraude-report-check $T.report.json
```

Exit 2 means the report is missing or malformed: treat it exactly like a failed implementer run (see Escalation rules). Otherwise the command prints `status: <status> open_questions: <n>`. If `status` is `blocked` or `open_questions` is not 0, follow the blocked procedure in 4.1: only the user can answer an open question, so it must not reach the reviewers as a finding.

### 4.1 Implement

Unless `$T.base.snapshot` exists, record the tree before the implementer starts, so round 1 reviewers see only this task's change: `orchestraude-snapshot --cwd "$PWD" --out $T.base.snapshot`. If it already exists, an earlier session started this task: add to the prompt below "An earlier session started this task. Inspect the files in its scope before changing anything."

Launch `orchestraude:implementer` with the Agent tool and keep its agent id: every fix round for this task continues that same agent with SendMessage. Prompt: "slug is $slug, task-id is <task>. Implement the task."

If the report is `blocked` or has open questions, show `open_questions` to the user and collect answers. Then continue the implementer (4.4) with:

```
You reported open questions. Here are the answers:
<one line per question: question, then answer>
Continue the task within its scope using these answers, run scripts/verify.sh, and rewrite the JSON report.
```

This continuation is not a fix attempt: skip the attempt count in 4.4. Then go to 4.2.

### 4.2 Verify gate

```
orchestraude-verify --log $T.verify.log --cwd "$PWD"
```

Branch on the exit code:

- Exit 0: go to 4.3.
- Exit 3 (no verify script) or 2 (usage error): show the user the error and stop.
- Exit 1 (the verify script failed; its own exit code is in the log): continue the implementer (4.4) with:

```
scripts/verify.sh failed. The log is in docs/orchestraude/$slug/tasks/<task>.verify.log.
Fix the cause within the task's scope, re-run scripts/verify.sh, and rewrite the JSON report.
```

### 4.3 Parallel review

Run `orchestraude-round $T.md`. It prints the round N to work on and what is left of it:

- `round N: new`: record the tree the reviewers are about to see, `orchestraude-snapshot --cwd "$PWD" --out $T.round-N.snapshot`, then launch all four reviewers.
- `round N: missing <roles>`: an interrupted round. Keep its snapshot and launch only those reviewers.
- `round N: merge`: reviewed but never merged. Launch nobody; go straight to the merge.

Launch them with the Agent tool **in the same message**. Prompt for each: "slug is $slug, task-id is <task>, round is N. Snapshots: previous <contents of $T.base.snapshot when N is 1, else $T.round-(N-1).snapshot>, current <contents of $T.round-N.snapshot>. Write your findings JSON." When N >= 2, append: "Previous findings: $T.findings.history.md."

The reviewers are `orchestraude:reviewer-quality`, `orchestraude:reviewer-security`, `orchestraude:reviewer-spec` and `orchestraude:reviewer-tests`; each writes `$T.round-N.findings.<role>.json`.

When all four exist, merge:

```
orchestraude-findings-merge --out $T.findings.md --fail-on medium \
  $T.round-N.findings.{quality,security,spec,tests}.json
```

Exit 2 means a reviewer wrote invalid findings JSON; the error message names the file. Relaunch only that reviewer once and merge again; if it fails a second time, show the user the error and stop. Exit 0: go to 4.5. Exit 1: record the round for the next round's reviewers with `orchestraude-findings-history round $T.md N`, then continue the implementer (4.4) with:

```
Review findings for your implementation are in docs/orchestraude/$slug/tasks/<task>.findings.md.
Address every high and medium finding. For each one, either fix it or, in the report summary, name the
finding and explain why it should not be changed. Stay within the task's scope. Re-run scripts/verify.sh
and rewrite the JSON report.
```

### 4.4 Fix

Before sending the fix, count the attempt: `orchestraude-task attempt $T.md "<reason>"`, where the reason is the counts line of `$T.findings.md` or "verify failed". It adds 1 to `attempts` and a line to the task's History. Exit 1 means five attempts are used up and nothing was changed: stop, show the user the counts line of `$T.findings.md`, which reviewer each remaining finding came from and its severity, the latest report summary, and what happened, then ask whether to continue, rework the task definition, or abort. For a rework, change the plan as said above. On "continue" or after the rework, run the command again with `--force` after `attempt`. Then send the fix message to this task's implementer with SendMessage, so it fixes with the context of its own implementation.

If you no longer have that agent's id (a new session, a compaction) or SendMessage fails, launch a fresh `orchestraude:implementer` instead and prepend to the message: "You are taking over task <task> from an earlier implementer. Read docs/orchestraude/$slug/tasks/<task>.md, its References, and docs/orchestraude/$slug/tasks/<task>.findings.history.md before you start." Keep the new agent id for the following rounds.

When the fix run ends, apply 4.0 first. Then, when the fix was triggered by review findings (not by a verify failure), append the implementer's stated reasons to the history: `orchestraude-findings-history response $T.md N`. Then return to 4.2.

### 4.5 Task done

Mark the task done with `orchestraude-task done $T.md` and move to the next task. When no task is left, run `orchestraude-status $slug` and go where it points in `${CLAUDE_SKILL_DIR}/phase-4.8-to-5.md`.
