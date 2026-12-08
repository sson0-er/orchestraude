---
name: human-facing-output
description: Rules for text and UI that people read - README, changelog, user docs, UI copy and styling, CLI messages. Preloaded by the doc-writer and the implementer.
user-invocable: false
---

# Writing for people

These rules cover what a person reads: README, CHANGELOG, user docs, UI text and styling, CLI output and error messages. They do not cover files under `docs/orchestraude/`, reports or findings. A style guide or design system in the project, or a convention in its `CLAUDE.md`, takes precedence over them.

## Principle
Generated text drifts toward what is statistically common: praise that fits any project, decoration that fits any screen. Write the specific fact instead. A sentence that would be just as true of another project says nothing; replace it with what this one does, or delete it. A visual element must show state, hierarchy or the next action; remove one that does none of these.

## Keep your instructions out of the output
The requirements, design, task notes and findings you read are written for you, not for the reader.
- Leave out internal IDs and process terms: task, decision and evidence IDs, "Definition of Done", "as designed", "as required".
- Leave out how it is built (the stack, "runs locally", "no mocks") unless it changes what the reader does.
- Do not report what you left unchanged or avoided ("existing behavior preserved", "without breaking X"). That restates your instructions.
- Name things as the user sees them, not by field, table or flag names.
- Describe the user's situation, not the system's: what they can do or should expect, not which queue their request is in.

## Prose
- State things plainly: "X is Y", "X does Y". Avoid "serves as", "stands as", "represents".
- Cut trailing clauses that claim significance ("..., ensuring reliability", "..., highlighting its flexibility").
- No "not just X, but Y" against a claim nobody made, and no marketing verbs or adjectives (elevate, unlock, seamless, powerful, robust).
- List as many items as there are; do not group in threes by habit.
- No vague authority ("widely used", "experts recommend") without a source.
- No closing sentence or section that restates what came before, and no generic outlook section.
- No chat phrasing: "Here is", "Let me know", "I hope this helps".
- Headings in sentence case. Bold only a term the reader must not miss. No `- **Label**: text` lists where a sentence or a table works. No emoji in headings or list items. Prose for reasoning, lists for parallel items.
- No unfilled placeholders.
- A changelog line says what changed for the user, in one line.

The same patterns appear in other languages; in Japanese, for example 「〜だけでなく〜も」, 「〜を実現します」, 「シームレスな」.

These are patterns to rewrite, not words to ban: swapping a word for a synonym fixes nothing, so rebuild the sentence around the fact. Formal tone, correct grammar and ordinary transitions are fine. Do not chop prose into terse fragments to sound less generated.

## UI
- Copy: short nouns and verbs that say what happens. A button keeps its action label even when disabled. No hint text that repeats the label, and no slogans or greetings on working screens.
- Badges and status: only for a state that is not the default or is changing (error, offline, syncing 3 items). None for a state that is always true. Animate only work in progress.
- Decoration: no small uppercase or monospace labels above headings, no numbered section tags, no glow, blur, or gradient backgrounds and borders unless the design asks for them.
- Layout: separate content with spacing, type size and rules before reaching for borders and cards. No cards inside cards.
- Icons: one consistent icon set, used only where the icon makes an item easier to recognize. No emoji as icons.
- Colour and type: take them from the project. Without a design system, use neutral colours with one accent, and fit the look to the product's domain rather than a current trend.
