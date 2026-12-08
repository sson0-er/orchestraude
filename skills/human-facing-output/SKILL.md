---
name: human-facing-output
description: Rules for text and UI that people read - README, changelog, user docs, UI copy and styling, CLI messages. Preloaded by the doc-writer and the implementer.
user-invocable: false
---

# Writing for people

These rules cover what a person reads: README, CHANGELOG, user docs, UI text and styling, CLI output and error messages. They do not cover files under `docs/orchestraude/`, reports or findings. A style guide or design system in the project, or a convention in its `CLAUDE.md`, takes precedence over them.

## Language
Write a document in the first language that applies:
1. The Documentation language line of the feature's `01-requirements.md`, when it is filled in.
2. A language convention in the project's `CLAUDE.md`.
3. The language of the document you are editing; for a new document, the language of the project's README.

Do not mix languages within one document. When the language to write in differs from an existing document's, add a version in that language next to it (`README.ja.md` beside `README.md`) and link the two, instead of translating the original. When the project already keeps a document in several languages, update every version so they say the same thing. UI text follows the language of the existing UI and its translation setup, not the documentation language.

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
- Start with the answer. No opening that announces the explanation, and no chat phrasing: "Here is", "Let me know", "I hope this helps".
- Headings in sentence case. Bold only a term the reader must not miss. No `- **Label**: text` lists where a sentence or a table works. No emoji in headings or list items. Prose for reasoning, lists for parallel items.
- No unfilled placeholders.
- Name the concrete thing: the file, option, version, limit or error ("`config.json` sets the timeout and the retry count", not "flexible configuration"). Prefer numbers to degree words.
- Do not restate code in prose. Explain why a behavior exists and what happens at the edges.
- A new README opens with one or two sentences saying what the project is, then prerequisites, installation and a minimal working example, before any concepts. State limitations and requirements explicitly.
- A changelog line says what changed for the user, in one line.

These are patterns to rewrite, not words to ban: swapping a word for a synonym fixes nothing, so rebuild the sentence around the fact. Formal tone, correct grammar and ordinary transitions are fine. Do not chop prose into terse fragments to sound less generated.

## Japanese
The rules above apply to Japanese as well (「〜だけでなく〜も」, 「シームレスな」「堅牢な」「包括的な」「直感的な」). Japanese generated text also tends toward translationese:
- Use the plain verb: 「〜を行うことができます」「〜を可能にします」→「〜できます」, 「〜という点において重要です」→「〜が重要です」, 「〜に関して検討する」→「〜を考える」.
- Avoid inanimate subjects carried over from English: 「この変更はパフォーマンスを向上させます」→「この変更で一覧の表示が速くなります」.
- Do not chain 「こと」: 「設定を変更することが可能です」→「設定を変えられます」.
- Drop 「それ」「これら」「あなた」 when the context makes them clear.
- No closing courtesies such as 「いかがでしたでしょうか」「ご参考になれば幸いです」, and no openings such as 「それでは〜について説明します」.
- Keep the existing document's style; for a new one, です・ます for READMEs and guides, だ・である for specs. Avoid heavy keigo such as 「〜でございます」「〜していただけますでしょうか」.
- Keep established technical terms in katakana or English (ビルド, マイグレーション, commit) rather than forcing a Japanese translation.

## UI
- Copy: short nouns and verbs that say what happens. A button keeps its action label even when disabled. No hint text that repeats the label, and no slogans or greetings on working screens.
- Badges and status: only for a state that is not the default or is changing (error, offline, syncing 3 items). None for a state that is always true. Animate only work in progress.
- Decoration: no small uppercase or monospace labels above headings, no numbered section tags, no glow, blur, or gradient backgrounds and borders unless the design asks for them.
- Layout: separate content with spacing, type size and rules before reaching for borders and cards. No cards inside cards.
- Icons: one consistent icon set, used only where the icon makes an item easier to recognize. No emoji as icons.
- Colour and type: take them from the project. Without a design system, use neutral colours with one accent, and fit the look to the product's domain rather than a current trend.
