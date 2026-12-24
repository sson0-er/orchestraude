# Orchestration phases 4.8 to 5

Part of the orchestrate skill; its role and escalation rules apply. `$slug` is the feature slug given to that skill.

Gate 4 and the end of Phase 5 each end with a commit. `commit.md`, next to this file, says what the message is and what to do on exit 1; read it before the first one.

Models: when `orchestraude-status $slug` also prints lines of the form `model <name>: <agents>`, set the Agent tool's `model` to `<name>` every time you launch one of those agents. For an agent on no such line pass no `model`: its definition decides.

## Phase 4.8: security audit

Runs once, after every task is done and before the triage. Per-task security reviews see one task's diff; here one `orchestraude:security-auditor` per design component audits the whole system for what only shows when the parts work together. Its findings files sit in `tasks/` next to the tasks' own, so Phase 4.9 picks up their lows; high and medium findings go to gate 4.

Besides what the orchestrate skill lets you read, in Phases 4.8 and 4.9 you read the file names under `03-design/interfaces/` and, in `05-audit-findings.md`, the counts line and the title and location of each high and medium finding.

1. List the components: `find docs/orchestraude/$slug/03-design/interfaces -name '*.md'`. If it lists none (or the directory does not exist), record an empty result and go to Phase 4.9:

```
printf '# Review findings\n\nhigh: 0, medium: 0, low: 0\n' > docs/orchestraude/$slug/05-audit-findings.md
```

2. Launch one `orchestraude:security-auditor` per interface file with the Agent tool, all **in the same message**, skipping any whose findings file already exists (an earlier session ran it). Prompt: "slug is $slug, area is <interface file path>. Write your findings JSON." It writes `tasks/audit-<component>.findings.security.json`, where `<component>` is the file name without `.md`.
3. When every file exists, merge:

```
orchestraude-findings-merge --out docs/orchestraude/$slug/05-audit-findings.md \
  $(find docs/orchestraude/$slug/tasks -name 'audit-*.findings.security.json')
```

Exit 0: go to Phase 4.9. Exit 2 means invalid findings JSON in the file it names: relaunch that auditor once and merge again; if it fails a second time, show the user the error and stop. Fixes do not happen here: the user decides at gate 4 which high and medium findings to fix.

## Phase 4.9: low-findings triage → gate 4

Runs once, after every task is done and before documentation.

1. Merge the leftover lows deterministically:

```
orchestraude-findings-triage --tasks-dir docs/orchestraude/$slug/tasks --out docs/orchestraude/$slug/05-low-findings.md
```

The command prints `raw: <M> merged: <N>`. Read the counts line of `docs/orchestraude/$slug/05-audit-findings.md`. If N is 0 and its high and medium counts are both 0, record `echo "- gate 4 skipped $(date +%F): no low findings" >> docs/orchestraude/$slug/gates.md`, commit with `orchestraude-commit gate $slug 4 "<message>"` and skip to Phase 5. If N is 0 but the audit has high or medium findings, skip step 2 and ask only the question about them in step 3.

2. Launch `orchestraude:triage` with the Agent tool. Prompt: "slug is $slug. Read 05-low-findings.md and write 05-low-findings-triage.md."
3. When `05-audit-findings.md` has high or medium findings, ask about them first. List them with `awk '/^## /{s=$2; next} (s=="high" || s=="medium") && /^(- \[|  - location:)/{print s ": " $0}' docs/orchestraude/$slug/05-audit-findings.md`. Ask one question per finding (AskUserQuestion, options "Fix" and "Do not fix"; up to four questions per call) with its severity, title and location. A title starting with "unverified: " is one the auditor could not reproduce; say so. Auditors follow paths through each other's components, so two entries can be one problem in different words; say so when they look alike. Then show the user the summary table and the "Follow-up task candidates (from A)", "B. Decisions needed" and "D. Convention candidates" sections of `docs/orchestraude/$slug/05-low-findings-triage.md`, then ask, one question at a time (AskUserQuestion): each B question, which A candidates to implement now, which D conventions to adopt. This is gate 4; do not continue without the user's answers.
4. Act on the answers, in this order:
   - B answers: relaunch `orchestraude:designer` with "slug is $slug. Apply these answers to 03-design/questions.md (Resolved questions) and record the decisions: ...". Wait for it before launching the planner: recording an answer can raise a new question or change how a follow-up must be done. When it returns, read "Open questions" in `docs/orchestraude/$slug/03-design/questions.md`; while it lists any, ask the user each one and relaunch the designer with the answers.
   - C items, A candidates the user did not choose, and D items the user declined: append them to `docs/orchestraude/review-policy.md` under "## Accepted low findings", one line each with today's date and $slug.
   - High and medium audit findings the user did not choose: append them to `docs/orchestraude/review-policy.md` under "## Declined findings" (add that heading at the end if it is missing), one line each: `- [role] title — declined <date>, feature $slug`.
   - D conventions adopted: append each rule to `CLAUDE.md` and to "## Conventions adopted" in `docs/orchestraude/review-policy.md`.
   - Follow-up tasks are the audit's high and medium findings the user chose to fix, the A candidates the user chose, plus every B answer that changes what the code does today (each B entry states the current behavior), including answers to questions the designer raised in this step. If there are any, launch `orchestraude:planner`. Prompt: "slug is $slug. Append tasks to 04-plan.md and tasks/ for these follow-ups: from 05-audit-findings.md <chosen high and medium titles>; from 05-low-findings-triage.md <chosen A candidates; B items with the user's answers>."
   - Record the gate, after the planner has returned so chosen follow-ups cannot be lost: `echo "- gate 4 approved $(date +%F)" >> docs/orchestraude/$slug/gates.md`.
   - Commit: `orchestraude-commit gate $slug 4 "<message>"`, with `CLAUDE.md` as a further argument when you added a convention to it.
   - Run Phase 4 (the task loop in the orchestrate skill) for the new tasks. Gate 4 is on record, so Phase 5 follows them, not a second triage; the lows they leave are reported in the completion report.

## Phase 5: documentation and completion report

1. Unless `docs/orchestraude/$slug/05-docs.base.snapshot` exists, record the tree before the documentation changes: `orchestraude-snapshot --cwd "$PWD" --out docs/orchestraude/$slug/05-docs.base.snapshot`. Launch `orchestraude:doc-writer`. Prompt: "slug is $slug. Update the documentation."
2. Record completion and commit the documentation in one step: `orchestraude-commit finish $slug "<message>"`.
3. Report to the user: number of tasks, total fix iterations, the security audit's counts and the findings declined at gate 4, remaining low findings (with the triage result: merged lows per bucket and conventions adopted), documents updated, evidence and decision entries added, and what `git status --short` still lists, since no step committed it. Include the artifact paths.
