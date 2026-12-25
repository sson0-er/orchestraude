# orchestraude

English | [日本語](README.ja.md)

A Claude Code plugin that takes a feature from requirements to reviewed code and updated docs. Your Claude Code session acts as the orchestrator and hands each step (research, design, design review, planning, implementation, review) to a role-specific subagent on Opus 5.6 or Sonnet 5.6, stopping for your approval at four points.

![A 56-second intro: a feature goes from requirements to reviewed code, drawn as sheet music with four approval gates](assets/intro-en.gif)

## Prerequisites

- Claude Code, `git` and `jq`
- An organization or workspace with 30-day data retention. Opus 5.6 and Fable 5.2 require it: under zero data retention every request to them returns a 400 unless Anthropic has authorized the organization, so the roles on Opus cannot run. On a cloud platform, 30-day retention may need turning on. Sonnet 5.6 has no such requirement
- macOS or Linux (bash 3.2 or newer)
- The target project is a git repository: each review round diffs snapshots of the working tree
- In the target project: `scripts/verify.sh`, one executable that runs lint, type checks, build, tests and prints a coverage summary (must be executable). A project without one, such as a new repository, gets a placeholder that always fails: the design names the real checks and the first planned task writes them
- In the target project: `CLAUDE.md` with the project conventions; every subagent reads it
- A git identity (`user.name` and `user.email`): every gate and every task ends in a commit
- A session whose permission mode lets subagents edit files and run `scripts/verify.sh`: the implementer writes to the working tree directly

## Install

This repository is also a plugin marketplace. Inside a Claude Code session:

```
/plugin marketplace add sson0-er/orchestraude
/plugin install orchestraude@orchestraude
```

Pick up new versions with `/plugin marketplace update orchestraude`. To remove it, run `/plugin uninstall orchestraude@orchestraude`.

While developing, you can instead load the repo directly for one session:

```
claude --plugin-dir /path/to/orchestraude
```

## Usage

From the target project root, inside a Claude Code session:

```
/orchestraude:orchestrate <feature-slug>
```

Plugin skills are always namespaced with the plugin name, so the short form `/orchestrate` does not exist.

### The flow

It stops at each "approval" and waits for your explicit approval.

1. Requirements (interactive) → **approval 1**
2. Research, design, design review → **approval 2**
3. Plan → **approval 3**
4. Per task: implementation, verify gate, four parallel reviews and a bounded fix loop
5. Security audit, low-findings triage → **approval 4**
6. Documentation

**At the design approval (approval 2)** you can have the designer fix the low findings of the design review before you approve. Left in, they tend to come back as review findings in the code.

**The security audit** runs one auditor per design component over the whole system, for vulnerabilities that no single task's diff shows. It tries to reproduce each high and medium finding.

The audit's findings are not fixed automatically. You choose which to fix at approval 4, together with the triage.

### Interrupting and resuming

Running the same command again resumes an interrupted feature, also from a new session.

`orchestraude-status` reads where the feature stands from the files under `docs/orchestraude/<feature-slug>/`, including the approvals and design revisions recorded in `gates.md`.

### Documentation language

The documentation follows the language of the project's existing docs.

To have it written in another language, say so at any point during the run (for example, "write the docs in Japanese"). The language is recorded in the requirements.

A document that already exists in another language is not rewritten. It gets a separate version, such as `README.ja.md`, linked from the original.

### Commits

Each of these steps makes one commit on the branch you have checked out. Nothing is pushed.

| Step | What the commit holds |
|---|---|
| You approve a gate | The feature's files under `docs/orchestraude/` |
| A task has passed its reviews | The same, plus what the task changed |
| The documentation is updated at the end | The feature's files and the updated documentation |

#### Before you start

- **Branch**: create a branch first if you do not want the commits on the current one.
- **`.gitignore`**: ignore dependencies, build output and secrets first. Untracked files that your `.gitignore` does not cover are committed too.

#### What counts as a task's change

- Whatever changes in the repository while a task runs counts as that task's change.
- Changes you had made before the task started stay out of its commit, staged or not. If the task edits the same file, though, that file is committed as a whole.
- The orchestrator is told which files a commit added, and asks you about those that do not belong in the history. The ones you name go into `.gitignore` and leave that commit again; they stay on disk, and what you have staged is not touched.

#### Messages and hooks

The messages follow your project's commit convention. An `Orchestraude-Step: <feature-slug>/<step>` trailer names the step.

Your commit hooks run. When one refuses a commit, the task stays open and the orchestrator goes back to the implementer or asks you.

#### Before you push to a public repository

The committed files include the security findings. Those you decided at approval 4 not to fix are there too, with their location and how to reproduce them, so check them before you push.

To commit only the code, ignore `docs/orchestraude` in your project's own `.gitignore`.

Snapshot files and verify logs are already left out by `docs/orchestraude/.gitignore`, which you can edit.

### Changing the plan during a run

The plan you approved can still change while the tasks run. Ask the orchestrator for one of these:

- add a task
- revise a task that is not done

The planner makes the change, and you are shown the new and changed rows of the task table. These rules apply:

- **Task ids**: an added task takes the number of the task it follows plus a letter (`05a-<name>`), so no existing task is renumbered.
- **Done tasks**: they are not revised. What must change in their result becomes a new task.
- **Order**: a new task runs after the task in progress at the earliest, because a task run in between would show up in that task's review as its own change.
- **New requirements**: a request that adds a requirement goes to the designer first and becomes a task after that.
- **Removing a task**: not supported.

When a task cannot fix a problem within its scope, the orchestrator proposes such a change itself and asks you before it makes it.

### How the subagents work

Each task is implemented by one `implementer` subagent, and every fix round continues that same agent, so it fixes with the context of its own implementation.

The orchestrator does not read the deliverables. It decides the next step from exit codes, the counts line of each findings file and the subagents' short final messages, so a long feature does not fill your session's context.

#### What a subagent knows

A subagent does not see your conversation with the orchestrator. It starts from its task and the feature's files.

What it must also know, the orchestrator writes into `docs/orchestraude/<feature-slug>/notes.md`, one line per note, and every subagent reads that file before it starts. For example:

- an instruction you gave during the run
- a decision
- a known problem and where it is handled

You can add lines to it yourself.

## Layout

| Path | Role |
|---|---|
| `scripts/orchestraude-preflight` | Checks the prerequisites (jq, git repository, a checked-out branch, git identity, a verify script that can run if there is one) before any work starts |
| `scripts/orchestraude-status` | Prints the next step of a feature from its files, to start, resume or re-orient |
| `scripts/orchestraude-verify` | Verify gate: runs the target project's `scripts/verify.sh` and keeps the log |
| `scripts/orchestraude-report-check` | Validates an implementer report against the schema and prints its status |
| `scripts/orchestraude-report-clear` | Deletes a task's old implementer report before the implementer runs again, so a run that writes none is caught; a command instead of `rm` so sessions that ask before every `rm` are not interrupted |
| `scripts/orchestraude-task` | Keeps a task file's bookkeeping: marks the task done, or counts a fix attempt (five before the user decides) and logs it under History |
| `scripts/orchestraude-commit` | Commits a finished step: the feature's files after a gate, a task's change when it is marked done, or the documentation at the end. It leaves your other changes and your staging area alone, and a refused commit leaves the task open. It also takes files out of the commit it made last, when that commit added something that does not belong in the history |
| `scripts/orchestraude-round` | Prints which review round of a task is next and what is left of it (a new round, reviewers that have not written yet, a reviewed round that was never merged, or a round whose fix was cut off), so a resumed task neither repeats a round nor skips one |
| `scripts/orchestraude-findings-merge` | Merges review findings and applies a severity threshold |
| `scripts/orchestraude-findings-history` | Appends to a task's findings history, which the reviewers of later rounds read: the merged findings of a round, and the implementer's summary after its fix. A round is recorded only once, because `orchestraude-round` reads its heading as the mark that the round went to the implementer, and the heading of the summary as the mark that the fix came back |
| `scripts/orchestraude-findings-triage` | Merges leftover low findings across all tasks of a feature, deterministically, before the triage agent classifies them; items that different reviewers reported at the same place are linked, not merged, so none is dropped |
| `scripts/orchestraude-init` | Creates the `docs/orchestraude/` layout in the target project, and a failing placeholder `scripts/verify.sh` there when it has no verify script |
| `scripts/orchestraude-snapshot` | Snapshots the working tree as a commit object so each review round diffs only the task's change (round 1) or the fix (later rounds). The project's `docs/orchestraude/` is left out, also when the project is a subdirectory of the repository |
| `agents/` | researcher, designer, design-reviewer, planner, implementer, reviewer-{quality,security,spec,tests}, security-auditor, triage, doc-writer |
| `skills/` | orchestrate (full flow), orchestrate-fable (the same flow with the design roles on Fable 5.2), orchestrate-super (the same flow with every role one model up), define-requirements (interactive), record-evidence (recording rules), review-rules (findings shape, severity calibration and later rounds, shared by the four reviewers and the security auditor), human-facing-output (rules for README, changelog, docs and UI text that people read, including the documentation language and Japanese writing; preloaded by the implementer and doc-writer) |
| `templates/` | Artifact templates |
| `schemas/` | JSON Schemas for findings and reports |

The commands are in `scripts/` and the skills run them by path. They are not in `bin/`, which Claude Code would put on PATH, because claude.ai does not install a plugin that has a top-level `bin/`.

Artifacts live under `docs/orchestraude/` in the target project. Evidence (recorded external facts) and decisions (recorded design choices) accumulate across features.

## Models

Roles whose mistakes carry into every later task run on Opus; high-volume roles that follow a fixed procedure run on Sonnet. Spec and security review use a different model from the implementer, so the reviewer is less likely to share the implementer's blind spots. The orchestrator itself runs on whatever model the session uses.

| Agent | Model | Effort |
|---|---|---|
| designer, design-reviewer, planner | `claude-opus-5-6` | high |
| reviewer-spec, reviewer-security, security-auditor | `claude-opus-5-6` | high |
| triage | `claude-opus-5-6` | medium |
| implementer | `claude-sonnet-5-6` | high |
| reviewer-quality | `claude-sonnet-5-6` | medium |
| researcher, reviewer-tests | `claude-sonnet-5-6` | medium |
| doc-writer | `claude-sonnet-5-6` | low |

Each agent sets its model and effort in its frontmatter; `tests/test_frontmatter.sh` pins this table.

### Fable and super variants

Two more commands run the same flow on other models, each role at the same effort. Only the user can start them; Claude never picks one on its own.

```
/orchestraude:orchestrate-fable <feature-slug>
```

runs designer, design-reviewer and planner on Fable 5.2 instead of Opus 5.6. Every other role keeps the model in the table.

```
/orchestraude:orchestrate-super <feature-slug>
```

runs every role one model up: the roles the table has on Opus 5.6 run on Fable 5.2, and the roles on Sonnet 5.6 run on Opus 5.6. No role is left on Sonnet, so this is the most expensive of the three commands.

The choice is stored in `docs/orchestraude/<feature-slug>/variant` and holds for the life of the feature: resuming with `/orchestraude:orchestrate` keeps it, and the other variant's command replaces it. Delete that file to go back to the models in the table. A feature that an earlier version of the Fable command started keeps the choice in `design-model` in the same directory; that file is still read when `variant` is missing, so delete it too.

Both commands name the model by Claude Code's alias (`fable`, `opus`), not by a pinned ID, so these roles move when the alias moves to a new version.

## Tests

```
bash tests/run.sh
```

No external dependencies beyond `git` and `jq`. GitHub Actions runs the suite on macOS and Linux for every push to `main` and every pull request.
To run the same suite on Linux with Docker:

```
docker run --rm -v "$PWD":/w -w /w alpine:3 sh -c 'apk add -q bash jq git && bash tests/run.sh'
```
