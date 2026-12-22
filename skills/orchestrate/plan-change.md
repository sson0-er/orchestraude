# Changing the plan after gate 3

Part of the orchestrate skill; its role and escalation rules apply. `$slug` is the feature slug given to that skill.

Design model: when `orchestraude-status $slug` also prints `design-model: fable`, set the Agent tool's `model` to `fable` every time you launch `orchestraude:designer` or `orchestraude:planner`. Without that line pass no `model`: each agent's definition decides.

The user approved the task table at gate 3, so a change to it is the user's decision: a task to add, or a task that is not done to revise. A request from the user is that decision. When you see the need yourself (a problem the task it was found in cannot fix within its scope, a task definition that turned out wrong), ask first, and put into the question what would be added or revised, where it runs and why.

Work that is done or in progress keeps its place. A done task is not revised: what must change in its result is a task to add. An added task runs after the task in progress (between tasks: after the last done task) or later; what the task in progress cannot end without is a revision of that task.

1. A new requirement goes into the design before the plan. When the user asks for something the feature did not have to do before, launch `orchestraude:designer`. Prompt: "slug is $slug. Apply these answers to 03-design/ (move them to Resolved questions) and record the decisions: <the user's decisions>." When it returns, read "Open questions" in `docs/orchestraude/$slug/03-design/questions.md`; while it lists any, ask the user each one and relaunch the designer with the answers. For every other change (a problem that gets a task of its own, a task whose definition is reworked), start at step 2.
2. Launch `orchestraude:planner`. Prompt: "slug is $slug. Change the plan: <one sentence per change>." A sentence is "add a task after <task id> that <what it must achieve>" or "revise <task id> so that <what changes>". When a file describes the problem, name it in the sentence; for a review finding, "see "<finding title>" in docs/orchestraude/$slug/tasks/<task>.findings.md".
3. When the planner's final message says the design does not cover a change, the planner made no change for it: do step 1 with what that change must achieve as the decision, then step 2 again.
4. Show the user the rows the planner added or changed in the task table of `04-plan.md`.
5. For each change you asked the planner for, append one line to `docs/orchestraude/$slug/notes.md`: today's date, the problem or request, and the id of the task that now handles it. Reviewers of the other tasks read it and do not report the problem again.
6. Return to the task loop at the step where you left it. A task in progress still ends the usual way: the verify gate, then a review round without high or medium findings. If the planner revised it, prepend to the next message you send its implementer: "The definition of this task changed. Read docs/orchestraude/$slug/tasks/<task>.md again before you continue." An added task runs when the execution order in `04-plan.md` reaches it.
