# Commits

Part of the orchestrate skill; its role and escalation rules apply. `$slug` is the feature slug given to that skill.

Every gate, every task and the documentation at the end get one commit each, on the branch the user has checked out. Make them only with `orchestraude-commit`: it commits the step's change and the feature's files under `docs/orchestraude/`, and leaves other changes of the user alone. Do not run `git add` or `git commit` yourself, do not push, and do not commit between those steps: a commit while a task is in progress shows up in its reviewers' diffs.

## Message

One subject line that says what the step produced, not that it was finished: for a gate what was decided or planned, for a task what the code does now. Take it from the task table and the children's final messages. Follow the commit convention in `CLAUDE.md`; without one, follow the style and language of `git log -10 --format=%s`. The command adds an `Orchestraude-Step: <slug>/<step>` trailer itself.

When the flow created or changed `CLAUDE.md`, name it after the message of the next gate's command, which commits it too.

## Result

- Exit 0: committed, or there was nothing to commit. Look through the `added: <path>` lines, the new files outside `docs/orchestraude/`. When one does not belong in the history (dependencies, build output, caches, coverage, a `.env` or other secrets), or files are only counted ("more files"), tell the user before the next step and offer to take them out. On their yes, add them to `.gitignore`, then run `orchestraude-commit drop <path>...` with the paths as the `added:` lines print them; a directory stands for every file the commit added under it. The files leave that commit and stay on disk, and `.gitignore` is committed with it. Exit 1 means nothing was changed and says why. Otherwise go on.
- No exit code, because the call was cut off (a slow hook and the Bash timeout): run the same command again. When the hooks are known to be slow, use `run_in_background` as for `orchestraude-verify`.
- Exit 1: not committed; the reason is in the output. A task is still open and the completion is not recorded, so running the same command again is safe.
  - A hook refused the message: correct the message and run the command again.
  - Anything else (a hook that checks the code, a merge in progress, a missing snapshot): show the user the output and ask how to go on. If a hook wants a task's code changed, record the last round N first, `orchestraude-findings-history round $T.md N`, so that the fix gets a review round of its own; then continue the implementer (4.4 in the orchestrate skill) with the hook's output and go on from 4.2. In 4.4 the reason for the attempt is "commit hook failed", and the implementer's response goes into the history as after review findings.
  - When the user commits a task's change themselves or goes on without a commit, close the task with `orchestraude-task done $T.md`; for the completion, append `- done <date>` to `docs/orchestraude/$slug/gates.md`.
- Exit 2: the command was called wrongly. Correct the call.
