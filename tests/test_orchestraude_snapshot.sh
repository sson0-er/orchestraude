#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(make_tmp)" && pwd)"

# Set up a repo with one committed file, a .gitignore, and later some
# tracked/untracked/ignored changes to snapshot.
mkdir -p "$TMP/repo"
git -C "$TMP/repo" init -q
git -C "$TMP/repo" config user.email "test@example.com"
git -C "$TMP/repo" config user.name "Test"
echo "one" > "$TMP/repo/a.txt"
echo "*.log" > "$TMP/repo/.gitignore"
echo "kept" > "$TMP/repo/keep.log"
git -C "$TMP/repo" add a.txt .gitignore
git -C "$TMP/repo" add -f keep.log
git -C "$TMP/repo" commit -q -m "initial"

head_before="$(git -C "$TMP/repo" rev-parse HEAD)"

echo "two" > "$TMP/repo/a.txt"
echo "untracked" > "$TMP/repo/b.txt"
echo "ignored" > "$TMP/repo/c.log"

status_before="$(git -C "$TMP/repo" status --porcelain)"
sha1="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo")"
assert_exit 0 $? "snapshot exits 0"
case "$sha1" in
  [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f])
    pass ;;
  *) fail "snapshot did not print 40 hex chars: '$sha1'" ;;
esac

diffnames="$(git -C "$TMP/repo" diff --name-only HEAD "$sha1")"
assert_contains "$diffnames" "a.txt" "snapshot diff includes modified tracked file"
assert_contains "$diffnames" "b.txt" "snapshot diff includes untracked file"
case "$diffnames" in
  *c.log*) fail "snapshot diff must not include ignored file" ;;
  *) pass ;;
esac
# A force-added file that matches .gitignore is tracked and must survive the snapshot.
case "$diffnames" in
  *keep.log*) fail "ignored-but-tracked file must not appear as changed" ;;
  *) pass ;;
esac
assert_contains "$(git -C "$TMP/repo" ls-tree -r --name-only "$sha1")" "keep.log" "ignored-but-tracked file is kept in the snapshot"

head_after="$(git -C "$TMP/repo" rev-parse HEAD)"
assert_eq "$head_before" "$head_after" "HEAD unchanged after snapshot"

status_after="$(git -C "$TMP/repo" status --porcelain)"
assert_eq "$status_before" "$status_after" "working tree status unchanged after snapshot (byte-identical)"

# Change only b.txt and take a second snapshot: SHA differs, and the diff
# between the two snapshots is exactly the one changed file.
echo "changed again" > "$TMP/repo/b.txt"
sha2="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo")"
assert_exit 0 $? "second snapshot exits 0"
if [ "$sha1" != "$sha2" ]; then pass; else fail "second snapshot must differ from first"; fi
diffnames2="$(git -C "$TMP/repo" diff --name-only "$sha1" "$sha2")"
assert_eq "b.txt" "$diffnames2" "diff between snapshots is exactly the changed file"

# A subdirectory --cwd still captures the whole tree.
mkdir -p "$TMP/repo/sub" && echo "x" > "$TMP/repo/sub/x.txt"
sha_sub="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo/sub")"
tree_sub="$(git -C "$TMP/repo" ls-tree -r --name-only "$sha_sub")"
assert_contains "$tree_sub" "a.txt" "subdir cwd captures files outside the subdir"
assert_contains "$tree_sub" "sub/x.txt" "subdir cwd captures the subdir's untracked file"

# The project may be a subdirectory of the repository. Its docs/orchestraude
# is then below --cwd, and what is written there between two snapshots must
# stay out of the reviewers' diff there too.
mkdir -p "$TMP/repo/sub/docs/orchestraude/feat/tasks"
p1="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo/sub")"
echo '{}' > "$TMP/repo/sub/docs/orchestraude/feat/tasks/01-a.report.json"
echo "y" > "$TMP/repo/sub/y.txt"
p2="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo/sub")"
assert_eq "sub/y.txt" "$(git -C "$TMP/repo" diff --name-only "$p1" "$p2")" "a subdirectory project's docs/orchestraude stays out of the diff"
rm -rf "$TMP/repo/sub/docs" "$TMP/repo/sub/y.txt"

# The command reviewers run in later rounds (snapshot-to-snapshot diff) must show
# changes to files that were never committed, which plain `git diff <sha>` cannot.
echo "def f(): return 1" > "$TMP/repo/impl.py"
s1="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo")"
echo "def f(): return 2" > "$TMP/repo/impl.py"
echo "x = 1" > "$TMP/repo/added.py"
s2="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo")"
expected="$(printf 'A\tadded.py\nM\timpl.py')"
assert_eq "$expected" "$(git -C "$TMP/repo" diff --name-status "$s1" "$s2")" "snapshot-to-snapshot diff shows added and modified untracked files"

# Orchestration artifacts under docs/orchestraude (reports, logs, findings) are
# written between snapshots; a reviewer's diff must not contain them.
mkdir -p "$TMP/repo/docs/orchestraude/feat/tasks"
a1="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo")"
echo "report" > "$TMP/repo/docs/orchestraude/feat/tasks/01-x.report.json"
echo "guide" > "$TMP/repo/docs/guide.md"
a2="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo")"
assert_eq "docs/guide.md" "$(git -C "$TMP/repo" diff --name-only "$a1" "$a2")" "docs/orchestraude is left out of the snapshot diff, other docs are kept"

# A project may ignore docs/orchestraude to keep it out of its history.
mkdir -p "$TMP/ignoring/docs/orchestraude/feat"
git -C "$TMP/ignoring" init -q
echo "docs/orchestraude" > "$TMP/ignoring/.gitignore"
echo "note" > "$TMP/ignoring/docs/orchestraude/feat/notes.md"
echo "code" > "$TMP/ignoring/code.txt"
sha_ign="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/ignoring" 2>/dev/null)"
assert_exit 0 $? "a project that ignores docs/orchestraude can be snapshotted"
assert_eq "$(printf '.gitignore\ncode.txt')" "$(git -C "$TMP/ignoring" ls-tree -r --name-only "$sha_ign")" "its snapshot holds everything else"

# A project on its first feature may have no commit yet, so there is no HEAD
# to start the snapshot from.
mkdir -p "$TMP/fresh"
git -C "$TMP/fresh" init -q
echo "first" > "$TMP/fresh/first.txt"
sha_fresh="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/fresh")"
assert_exit 0 $? "a repository without commits can be snapshotted"
assert_eq "first.txt" "$(git -C "$TMP/fresh" ls-tree -r --name-only "$sha_fresh")" "its snapshot holds the working tree"

# --out records the SHA in a file. The orchestrator keeps snapshots that way,
# and a file that exists counts as a recorded snapshot, so a failed run must
# not leave one behind (a shell redirect creates the file before the command
# has run).
printed="$("$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo" --out "$TMP/recorded.snapshot")"
assert_exit 0 $? "--out exits 0"
assert_eq "$printed" "$(cat "$TMP/recorded.snapshot")" "--out writes the SHA it prints, on one line"
assert_eq "commit" "$(git -C "$TMP/repo" cat-file -t "$printed")" "the recorded SHA names a commit object"
# A relative --out is the caller's path, not one under --cwd.
mkdir -p "$TMP/caller"
(cd "$TMP/caller" && "$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo" --out rel.snapshot >/dev/null)
assert_file_exists "$TMP/caller/rel.snapshot" "a relative --out is resolved from the caller's directory"
[ ! -e "$TMP/repo/rel.snapshot" ] && pass || fail "a relative --out must not land under --cwd"
# git cannot add a nested repository that has no commit, so this snapshot fails.
mkdir -p "$TMP/broken"
git -C "$TMP/broken" init -q
echo "one" > "$TMP/broken/a.txt"
git init -q "$TMP/broken/nested"
"$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/broken" --out "$TMP/broken.snapshot" >/dev/null 2>&1
[ $? -ne 0 ] && pass || fail "a snapshot that git cannot take exits non-zero"
[ ! -e "$TMP/broken.snapshot" ] && pass || fail "a failed snapshot leaves no --out file"
"$ROOT/scripts/orchestraude-snapshot" --out >/dev/null 2>&1
assert_exit 2 $? "missing --out value exits 2"
# A SHA that could not be recorded is a failure too: the orchestrator would go
# on to read a snapshot file that is not there.
"$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo" --out "$TMP/no-such-dir/x.snapshot" >/dev/null 2>&1
[ $? -ne 0 ] && pass || fail "an --out file that cannot be written exits non-zero"
# The option protects nothing unless the skill uses it for both snapshots.
skill="$ROOT/skills/orchestrate/SKILL.md"
for name in base round-N; do
  grep -qF "orchestraude-snapshot --cwd \"\$PWD\" --out \$T.$name.snapshot" "$skill" && pass || fail "SKILL.md does not record the $name snapshot with --out"
done
grep -q 'orchestraude-snapshot[^`]*> ' "$skill" && fail "SKILL.md still redirects a snapshot into a file" || pass

# Non-git directory exits 3. $TMP itself lives under this project's own
# repo (tests/.tmp/...), so use a directory outside any repo instead.
notgit="$(mktemp -d "${TMPDIR:-/tmp}/orchestraude-snapshot-notgit.XXXXXX")"
trap 'rm -rf "$notgit"' EXIT
"$ROOT/scripts/orchestraude-snapshot" --cwd "$notgit" >/dev/null 2>&1
assert_exit 3 $? "non-git directory exits 3"
"$ROOT/scripts/orchestraude-snapshot" --cwd "$notgit" --out "$TMP/notgit.snapshot" >/dev/null 2>&1
[ ! -e "$TMP/notgit.snapshot" ] && pass || fail "outside a repository --out writes nothing"
rm -rf "$notgit"
trap - EXIT

# Missing option value exits 2.
"$ROOT/scripts/orchestraude-snapshot" --cwd >/dev/null 2>&1
assert_exit 2 $? "missing --cwd value exits 2"

# The private index directory is removed on exit (checked on one more run).
before="$(ls "${TMPDIR:-/tmp}" | grep -c '^orchestraude-snapshot\.')"
"$ROOT/scripts/orchestraude-snapshot" --cwd "$TMP/repo" >/dev/null
after="$(ls "${TMPDIR:-/tmp}" | grep -c '^orchestraude-snapshot\.')"
assert_eq "$before" "$after" "no orchestraude-snapshot temp file leaked"

test_summary
