#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(make_tmp)" && pwd)"
# The identity must not depend on the machine the tests run on.
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$TMP/gitconfig"
printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$TMP/gitconfig"

mkdir -p "$TMP/proj/scripts"
git -C "$TMP/proj" init -q
cp "$ROOT/tests/fixtures/verify-pass.sh" "$TMP/proj/scripts/verify.sh"

"$ROOT/scripts/orchestraude-preflight" --cwd "$TMP/proj" >/dev/null
assert_exit 0 $? "all prerequisites present exits 0"

# Verify script present but not executable: the gate could not run it.
chmod -x "$TMP/proj/scripts/verify.sh"
out="$("$ROOT/scripts/orchestraude-preflight" --cwd "$TMP/proj")"
assert_exit 1 $? "non-executable verify script exits 1"
assert_contains "$out" "scripts/verify.sh" "the missing verify script is named"
chmod +x "$TMP/proj/scripts/verify.sh"

# No verify script at all is not an error: orchestraude-init writes a
# failing placeholder, which is how a new, empty repository gets started.
mkdir -p "$TMP/blank"
git -C "$TMP/blank" init -q
git -C "$TMP/blank" symbolic-ref HEAD refs/heads/work
out="$("$ROOT/scripts/orchestraude-preflight" --cwd "$TMP/blank")"
assert_exit 0 $? "a project without scripts/verify.sh passes"
assert_contains "$out" "branch: work" "the branch the commits go to is named, also before its first commit"

# Commits on a detached HEAD belong to no branch.
git -C "$TMP/blank" commit -q --allow-empty -m "initial"
git -C "$TMP/blank" checkout -q --detach
out="$("$ROOT/scripts/orchestraude-preflight" --cwd "$TMP/blank")"
assert_exit 1 $? "a detached HEAD exits 1"
assert_contains "$out" "detached" "the missing branch is named"
git -C "$TMP/blank" checkout -q work

# Without an identity git refuses the commit at the first gate, after the user
# has already worked through the requirements.
printf '[user]\n\tuseConfigOnly = true\n' > "$TMP/noident"
out="$(env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL -u EMAIL \
  GIT_CONFIG_GLOBAL="$TMP/noident" "$ROOT/scripts/orchestraude-preflight" --cwd "$TMP/blank")"
assert_exit 1 $? "a missing git identity exits 1"
assert_contains "$out" "git identity" "the missing git identity is named"

# Not a git repository. $TMP lives under this project's own repo, so use a
# directory outside any repo.
notgit="$(mktemp -d "${TMPDIR:-/tmp}/orchestraude-preflight-notgit.XXXXXX")"
trap 'rm -rf "$notgit"' EXIT
mkdir -p "$notgit/scripts"
cp "$ROOT/tests/fixtures/verify-pass.sh" "$notgit/scripts/verify.sh"
out="$("$ROOT/scripts/orchestraude-preflight" --cwd "$notgit")"
assert_exit 1 $? "outside a git repository exits 1"
assert_contains "$out" "git repository" "the missing git repository is named"
rm -rf "$notgit"
trap - EXIT

# jq not on PATH (an empty PATH also hides git; only the jq line is asserted).
mkdir -p "$TMP/emptybin"
out="$(PATH="$TMP/emptybin" "$BASH" "$ROOT/scripts/orchestraude-preflight" --cwd "$TMP/proj")"
assert_exit 1 $? "missing jq exits 1"
assert_contains "$out" "missing: jq" "missing jq is named"

"$ROOT/scripts/orchestraude-preflight" --cwd >/dev/null 2>&1
assert_exit 2 $? "missing --cwd value exits 2"

test_summary
