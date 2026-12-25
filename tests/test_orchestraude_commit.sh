#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(make_tmp)" && pwd)"
COMMIT="$ROOT/scripts/orchestraude-commit"

# A project with one commit and an initialized feature "feat".
make_project() {
  mkdir -p "$1"
  git -C "$1" init -q
  git -C "$1" config user.email "test@example.com"
  git -C "$1" config user.name "Test"
  git -C "$1" config commit.gpgsign false
  echo "one" > "$1/a.txt"
  echo "mine" > "$1/user.txt"
  echo "old" > "$1/gone.txt"
  git -C "$1" add -A
  git -C "$1" commit -q -m "initial"
  "$ROOT/scripts/orchestraude-init" feat --cwd "$1" >/dev/null
}
make_task() { # id
  printf -- '---\nid: %s\nstatus: pending\nattempts: 0\n---\n# Task\n' "$1" > "docs/orchestraude/feat/tasks/$1.md"
}
status_of() { awk '$1=="status:"{print $2; exit}' "docs/orchestraude/feat/tasks/$1.md"; }
files_in() { git show --format= --name-status "${1:-HEAD}"; }
lacks() { case "$1" in *"$2"*) fail "$3 (found '$2')" ;; *) pass ;; esac; }
F=docs/orchestraude/feat

make_project "$TMP/p"
cd "$TMP/p"

# --- gate ---
# What the user has open before the feature: one unstaged change, one staged.
echo "edited by the user" > user.txt
echo "staged by the user" > staged.txt
git add staged.txt
echo "log" > "$F/tasks/01-a.verify.log"
echo "abc" > "$F/tasks/01-a.base.snapshot"
mkdir -p docs/orchestraude/other && echo "x" > docs/orchestraude/other/notes.md
out="$("$COMMIT" gate feat 1 "docs: agree on the requirements")"
assert_exit 0 $? "a gate is committed"
assert_contains "$out" "docs: agree on the requirements" "the commit is named"
files="$(files_in)"
assert_contains "$files" "$F/01-requirements.md" "the feature's files are committed"
assert_contains "$files" "docs/orchestraude/review-policy.md" "the files features share are committed"
assert_contains "$files" "docs/orchestraude/.gitignore" "the ignore rules are committed"
lacks "$files" "user.txt" "a change of the user is left out"
lacks "$files" "staged.txt" "what the user staged is left out"
lacks "$files" ".verify.log" "verify logs are left out"
lacks "$files" ".snapshot" "snapshot files are left out"
lacks "$files" "orchestraude/other" "another feature's files are left out"
lacks "$files" "scripts/verify.sh" "a gate commits no project file"
assert_eq "staged.txt" "$(git diff --cached --name-only)" "the user's staging area holds exactly what it held"
assert_eq "user.txt" "$(git diff --name-only)" "the user's change is still there, unstaged"
assert_eq "docs: agree on the requirements" "$(git log -1 --format=%s)" "the message is the subject"
assert_eq "Orchestraude-Step: feat/gate-1" "$(git log -1 --format=%b | sed '/^$/d')" "a trailer names the step"

before="$(git rev-parse HEAD)"
out="$("$COMMIT" gate feat 1 "again")"
assert_exit 0 $? "nothing to commit is not an error"
assert_eq "nothing to commit" "$out" "nothing to commit is said"
assert_eq "$before" "$(git rev-parse HEAD)" "and makes no commit"

echo "rules" > CLAUDE.md
echo "- gate 4 approved" >> "$F/gates.md"
"$COMMIT" gate feat 4 "docs: triage" CLAUDE.md >/dev/null
assert_contains "$(files_in)" "CLAUDE.md" "a named path is committed with the gate"

# --- task ---
make_task 01-a
rm "$F/tasks/01-a.base.snapshot"
"$ROOT/scripts/orchestraude-snapshot" --out "$F/tasks/01-a.base.snapshot" >/dev/null
echo "two" > a.txt
rm gone.txt
mkdir -p "src dir" && echo "new" > "src dir/ü [x].txt"
printf '#!/bin/sh\n' > run.sh && chmod +x run.sh
"$COMMIT" task "$F/tasks/01-a.md" "feat: add a

Co-Authored-By: Someone <someone@example.com>" >/dev/null
assert_exit 0 $? "a task is committed"
assert_eq "done" "$(status_of 01-a)" "the task is marked done"
assert_contains "$(git show "HEAD:$F/tasks/01-a.md")" "status: done" "the commit holds the task as done"
files="$(git -c core.quotePath=false show --format= --name-status HEAD)"
assert_contains "$files" "$(printf 'M\ta.txt')" "a modified file is committed"
assert_contains "$files" "$(printf 'D\tgone.txt')" "a deletion is committed"
assert_contains "$files" "src dir/ü [x].txt" "a new file with an unusual name is committed"
assert_contains "$(git ls-tree HEAD run.sh)" "100755" "the executable bit is kept"
lacks "$files" "user.txt" "a file the user changed before the task is left out"
lacks "$files" "staged.txt" "what the user staged before the task is left out"
assert_eq "staged.txt" "$(git diff --cached --name-only)" "a task leaves the user's staging area as it was"
assert_eq "Co-Authored-By: Someone <someone@example.com>
Orchestraude-Step: feat/01-a" "$(git log -1 --format=%b | sed '/^$/d')" "the trailer joins those of the message"

# The next task's commit holds only its own change.
make_task 02-b
"$ROOT/scripts/orchestraude-snapshot" --out "$F/tasks/02-b.base.snapshot" >/dev/null
echo "b" > b.txt
out="$("$COMMIT" task "$F/tasks/02-b.md" "feat: add b")"
assert_eq "added: b.txt" "$(printf '%s\n' "$out" | grep '^added')" "new files outside docs/orchestraude are listed, and only those"
assert_eq "A	b.txt" "$(git show --format= --name-status HEAD -- . ':(exclude)docs')" "one task, one commit"

# --- a refused commit leaves the step open, so a resumed feature repeats it ---
make_task 03-c
"$ROOT/scripts/orchestraude-snapshot" --out "$F/tasks/03-c.base.snapshot" >/dev/null
echo "c" > c.txt
mkdir -p .git/hooks
printf '#!/bin/sh\necho "lint failed"\nexit 1\n' > .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit
before="$(git rev-parse HEAD)"
staged="$(git diff --cached --name-only)"
out="$("$COMMIT" task "$F/tasks/03-c.md" "feat: add c" 2>&1)"
assert_exit 1 $? "a commit the hook refuses exits 1"
assert_contains "$out" "lint failed" "the hook's output is shown"
assert_eq "$before" "$(git rev-parse HEAD)" "no commit is made"
assert_eq "pending" "$(status_of 03-c)" "the task stays open"
assert_eq "$staged" "$(git diff --cached --name-only)" "a refused commit leaves the staging area alone"
touch "$F/gates.md"
"$ROOT/scripts/orchestraude-snapshot" --out "$F/05-docs.base.snapshot" >/dev/null
"$COMMIT" finish feat "docs: describe feat" >/dev/null 2>&1
assert_exit 1 $? "a refused completion exits 1"
grep -q '^- done ' "$F/gates.md" && fail "a refused completion must not be on record" || pass
rm .git/hooks/pre-commit
"$COMMIT" task "$F/tasks/03-c.md" "feat: add c" >/dev/null
assert_exit 0 $? "the same command works once the hook passes"
assert_contains "$(files_in)" "c.txt" "and commits the task's change"

# A commit made during a merge would conclude the merge.
make_task 04-d
"$ROOT/scripts/orchestraude-snapshot" --out "$F/tasks/04-d.base.snapshot" >/dev/null
git rev-parse HEAD > .git/MERGE_HEAD
"$COMMIT" task "$F/tasks/04-d.md" "feat: add d" >/dev/null 2>&1
assert_exit 1 $? "nothing is committed while a merge is open"
assert_eq "pending" "$(status_of 04-d)" "and the task stays open"
rm .git/MERGE_HEAD

# A commit on no branch would be lost from sight at the next checkout.
git checkout -q --detach
before="$(git rev-parse HEAD)"
"$COMMIT" gate feat 2 "docs: x" >/dev/null 2>&1
assert_exit 1 $? "nothing is committed on a detached HEAD"
assert_eq "$before" "$(git rev-parse HEAD)" "and HEAD stays"
git checkout -q -

# Without the snapshot the task's change cannot be told from the user's.
rm "$F/tasks/04-d.base.snapshot"
"$COMMIT" task "$F/tasks/04-d.md" "feat: add d" >/dev/null 2>&1
assert_exit 1 $? "a missing base snapshot exits 1"
echo 0123456789012345678901234567890123456789 > "$F/tasks/04-d.base.snapshot"
"$COMMIT" task "$F/tasks/04-d.md" "feat: add d" >/dev/null 2>&1
assert_exit 1 $? "a pruned base snapshot exits 1"
assert_eq "pending" "$(status_of 04-d)" "the task stays open in both cases"

# --- finish ---
"$ROOT/scripts/orchestraude-snapshot" --out "$F/05-docs.base.snapshot" >/dev/null
echo "# p" > README.md
"$COMMIT" finish feat "docs: describe feat" >/dev/null
assert_exit 0 $? "the completion is committed"
assert_contains "$(files_in)" "README.md" "with the documentation"
assert_eq "1" "$(git show "HEAD:$F/gates.md" | grep -c '^- done [0-9-]*$')" "and with the completion on record"

# Dependencies nobody ignored: the list stays short but says there is more.
make_task 05-e
"$ROOT/scripts/orchestraude-snapshot" --out "$F/tasks/05-e.base.snapshot" >/dev/null
mkdir node_modules
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32; do echo x > "node_modules/$i.js"; done
out="$("$COMMIT" task "$F/tasks/05-e.md" "feat: add e")"
assert_eq "31" "$(printf '%s\n' "$out" | grep -c '^added: ')" "at most 30 added files are listed"
assert_contains "$out" "added: 2 more files" "and the rest is counted"

# --- other projects ---
# A project that ignores docs/orchestraude still gets its tasks committed.
make_project "$TMP/ign"
cd "$TMP/ign"
echo "docs/orchestraude" > .gitignore
git add .gitignore && git commit -q -m "ignore"
"$COMMIT" gate feat 1 "docs: x" >/dev/null
assert_exit 0 $? "a gate in a project that ignores the feature's files exits 0"
make_task 01-a
"$ROOT/scripts/orchestraude-snapshot" --out "$F/tasks/01-a.base.snapshot" >/dev/null
echo "two" > a.txt
"$COMMIT" task "$F/tasks/01-a.md" "feat: a" >/dev/null
assert_eq "$(printf 'M\ta.txt')" "$(files_in)" "its task commit holds only the code"

# A new repository: the first gate makes the first commit.
mkdir -p "$TMP/fresh" && cd "$TMP/fresh"
git init -q
git config user.email "test@example.com" && git config user.name "Test" && git config commit.gpgsign false
echo "x" > x.txt
"$ROOT/scripts/orchestraude-init" feat >/dev/null
"$COMMIT" gate feat 1 "docs: start" >/dev/null
assert_exit 0 $? "a repository without commits gets its first one"
lacks "$(files_in)" "x.txt" "which leaves the user's files out"

# The project may be a subdirectory of the repository.
make_project "$TMP/mono/pkg"
rm -rf "$TMP/mono/pkg/.git" && cd "$TMP/mono"
git init -q
git config user.email "test@example.com" && git config user.name "Test" && git config commit.gpgsign false
git add pkg/a.txt && git commit -q -m "initial"
cd pkg
"$COMMIT" gate feat 1 "docs: start" >/dev/null
assert_contains "$(files_in)" "pkg/$F/01-requirements.md" "a gate is committed from a subdirectory"
make_task 01-a
"$ROOT/scripts/orchestraude-snapshot" --out "$F/tasks/01-a.base.snapshot" >/dev/null
echo "two" > a.txt
"$COMMIT" task "$F/tasks/01-a.md" "feat: a" >/dev/null
assert_contains "$(files_in)" "$(printf 'M\tpkg/a.txt')" "a task is committed from a subdirectory"

# --- drop ---
# A task's commit took along build output and a secret. The orchestrator has
# added them to .gitignore; the user has a file of their own staged.
cd "$TMP/p"
make_task 09-drop
"$ROOT/scripts/orchestraude-snapshot" --out "$F/tasks/09-drop.base.snapshot" >/dev/null
mkdir -p "build/sub dir" && echo "out" > "build/sub dir/o ut.bin"
echo "SECRET=1" > .env
echo "kept" > kept.txt
echo "one more" >> a.txt
"$COMMIT" task "$F/tasks/09-drop.md" "feat: keep one file" >/dev/null
echo "the user's" > mine.txt && git add mine.txt
staged_before="$(git diff --cached --name-only)"
subject="$(git log -1 --format=%B)"

before="$(git rev-parse HEAD)"
out="$("$COMMIT" drop build .env 2>&1)"
assert_exit 1 $? "files that are not ignored yet are not dropped"
assert_contains "$out" "not ignored: " "and one of them is named"
assert_eq "$before" "$(git rev-parse HEAD)" "which leaves the commit as it was"

printf 'build/\n.env\n' >> .gitignore
out="$("$COMMIT" drop nosuch 2>&1)"
assert_exit 1 $? "a path the commit did not add is refused"
out="$("$COMMIT" drop a.txt 2>&1)"
assert_exit 1 $? "a file the commit only changed is refused: dropping it would delete it"
assert_eq "$before" "$(git rev-parse HEAD)" "both leave the commit as it was"

out="$("$COMMIT" drop build .env)"
assert_exit 0 $? "ignored files are dropped"
assert_contains "$out" "dropped: build/sub dir/o ut.bin" "a dropped file is listed, also under a directory"
assert_contains "$out" "dropped: .env" "every path is dropped"
files="$(files_in)"
lacks "$files" "build/" "the commit no longer holds the directory"
lacks "$files" ".env" "nor the secret"
assert_contains "$files" "$(printf 'A\tkept.txt')" "the other file it added stays"
assert_contains "$files" "$(printf 'M\ta.txt')" "and so does the file it changed"
assert_contains "$files" "$(printf 'A\t.gitignore')" ".gitignore is committed with it"
lacks "$files" "mine.txt" "what the user staged is not taken along"
assert_eq "$staged_before" "$(git diff --cached --name-only)" "and is still staged, with nothing else"
assert_eq "$subject" "$(git log -1 --format=%B)" "the message and its trailer are kept"
assert_eq "$(git rev-parse "$before^")" "$(git rev-parse HEAD^)" "the commit is rewritten, not followed by another"
assert_file_exists "build/sub dir/o ut.bin" "a dropped file stays on disk"
assert_file_exists ".env" "the secret stays on disk"
assert_eq "" "$(git status --short -- build .env .gitignore)" "git no longer lists what was dropped"
assert_eq "done" "$(status_of 09-drop)" "the task stays done"

# Only a commit of this command is rewritten.
git reset -q mine.txt
echo "user" > theirs.txt && git add theirs.txt && git commit -q -m "the user's own commit"
echo 'theirs.txt' >> .gitignore
before="$(git rev-parse HEAD)"
out="$("$COMMIT" drop theirs.txt 2>&1)"
assert_exit 1 $? "a commit of the user's is not rewritten"
assert_eq "$before" "$(git rev-parse HEAD)" "it is left as it was"
git checkout -q .gitignore

# PATHs are the ones the "added:" lines print, relative to the top of the repository.
cd "$TMP/mono/pkg"
make_task 02-b
"$ROOT/scripts/orchestraude-snapshot" --out "$F/tasks/02-b.base.snapshot" >/dev/null
echo "dep" > dep.bin
out="$("$COMMIT" task "$F/tasks/02-b.md" "feat: b")"
assert_contains "$out" "added: pkg/dep.bin" "a subdirectory project's file is listed from the top"
echo 'dep.bin' >> .gitignore
"$COMMIT" drop pkg/dep.bin >/dev/null
assert_exit 0 $? "and dropped by that path"
lacks "$(files_in)" "dep.bin" "which takes it out of the commit"
assert_contains "$(files_in)" "pkg/.gitignore" "with the project's .gitignore"

# --- usage ---
cd "$TMP/p"
"$COMMIT" >/dev/null 2>&1; assert_exit 2 $? "no arguments is a usage error"
"$COMMIT" gate feat 5 "x" >/dev/null 2>&1; assert_exit 2 $? "there is no gate 5"
"$COMMIT" drop >/dev/null 2>&1; assert_exit 2 $? "drop needs a path"
"$COMMIT" gate feat 2 "" >/dev/null 2>&1; assert_exit 2 $? "an empty message is a usage error"
"$COMMIT" gate nope 2 "x" >/dev/null 2>&1; assert_exit 2 $? "an unknown feature exits 2"
"$COMMIT" gate feat 2 "x" absent.md >/dev/null 2>&1; assert_exit 2 $? "a named path that is missing exits 2"
"$COMMIT" task "$F/tasks/absent.md" "x" >/dev/null 2>&1; assert_exit 2 $? "a missing task file exits 2"
"$COMMIT" task a.txt "x" >/dev/null 2>&1; assert_exit 2 $? "a path that is no task file exits 2"

# --- the skills commit every step ---
S="$ROOT/skills/orchestrate"
for n in 1 2 3; do
  grep -qF "orchestraude-commit gate \$slug $n " "$S/phase-1-to-3.md" && pass || fail "gate $n is not committed"
done
# Gate 4 is either approved or skipped.
assert_eq "2" "$(grep -cF 'orchestraude-commit gate $slug 4 ' "$S/phase-4.8-to-5.md")" "gate 4 is committed on both ways out"
grep -qF 'orchestraude-commit task $T.md ' "$S/SKILL.md" && pass || fail "a finished task is not committed"
grep -qF 'orchestraude-commit finish $slug ' "$S/phase-4.8-to-5.md" && pass || fail "the documentation is not committed"
grep -qF -- '--out docs/orchestraude/$slug/05-docs.base.snapshot' "$S/phase-4.8-to-5.md" && pass || fail "the tree before the documentation is not recorded"

cd "$ROOT"
assert_eq "0" "$(ls "${TMPDIR:-/tmp}" | grep -c '^orchestraude-commit\.')" "no temp directory leaked"

test_summary
