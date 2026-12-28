#!/bin/sh

set -eu

ROOT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
INSTALLER="$ROOT_DIR/install.sh"
TEMP_DIR=$(mktemp -d)

cleanup() {
    rm -rf "$TEMP_DIR"
}

fail() {
    printf 'tests/install.sh: %s\n' "$1" >&2
    exit 1
}

trap cleanup EXIT HUP INT TERM

TEST_HOME="$TEMP_DIR/home"
TEST_BIN="$TEST_HOME/.local/bin"
mkdir "$TEST_HOME"

(
    cd "$TEMP_DIR"
    HOME="$TEST_HOME" \
        GIT_CONFIG_GLOBAL="$TEMP_DIR/gitconfig" \
        "$INSTALLER" </dev/null >"$TEMP_DIR/output" 2>"$TEMP_DIR/stderr"
)

EXPECTED_PATH="$ROOT_DIR/hooks"
EXPECTED_CWS_TARGET="$ROOT_DIR/scripts/clean-workspace.sh"
CWS_LINK="$TEST_BIN/cws"
CONFIGURED_PATH=$(
    GIT_CONFIG_GLOBAL="$TEMP_DIR/gitconfig" \
        git config --global --get core.hooksPath
)

[ "$CONFIGURED_PATH" = "$EXPECTED_PATH" ] ||
    fail "expected $EXPECTED_PATH, got $CONFIGURED_PATH"
grep -F "core.hooksPath: $EXPECTED_PATH" "$TEMP_DIR/output" >/dev/null ||
    fail "installer did not print the configured path"
[ -L "$CWS_LINK" ] ||
    fail "expected cws symlink at $CWS_LINK"
[ "$(readlink "$CWS_LINK")" = "$EXPECTED_CWS_TARGET" ] ||
    fail "expected cws symlink target $EXPECTED_CWS_TARGET, got $(readlink "$CWS_LINK")"
[ ! -e "$TEST_BIN/msg" ] ||
    fail "installer should not create msg"
[ ! -L "$TEST_BIN/msg" ] ||
    fail "installer should not create msg symlink"
[ ! -s "$TEMP_DIR/stderr" ] ||
    fail "unexpected stderr on first install: $(cat "$TEMP_DIR/stderr")"

# Re-running in the same HOME skips the existing identical symlink without warning.
(
    cd "$TEMP_DIR"
    HOME="$TEST_HOME" \
        GIT_CONFIG_GLOBAL="$TEMP_DIR/gitconfig" \
        "$INSTALLER" </dev/null >"$TEMP_DIR/output-second" 2>"$TEMP_DIR/stderr-second"
)
[ -L "$CWS_LINK" ] ||
    fail "second install removed cws symlink"
[ "$(readlink "$CWS_LINK")" = "$EXPECTED_CWS_TARGET" ] ||
    fail "second install altered cws symlink target"
grep -F "already installed" "$TEMP_DIR/output-second" >/dev/null ||
    fail "second install did not report already installed cws symlink"
[ ! -s "$TEMP_DIR/stderr-second" ] ||
    fail "unexpected stderr on second install: $(cat "$TEMP_DIR/stderr-second")"

# Invoke installed cws from a subdirectory of an isolated git repository.
mkdir -p "$TEMP_DIR/repo/sub"
(
    cd "$TEMP_DIR/repo"
    git init --quiet --initial-branch=main
    git config user.name "tester"
    git config user.email "tester@local"
    git config core.hooksPath "$TEMP_DIR/no-hooks"
    printf 'base\n' >base.txt
    git add base.txt
    git commit --quiet -m "chore: base"
    printf 'staged\n' >staged.txt
    printf 'nested\n' >sub/nested.txt
    git add staged.txt sub/nested.txt
)
(
    cd "$TEMP_DIR/repo/sub"
    printf 'n\n' | HOME="$TEST_HOME" \
        GIT_CONFIG_GLOBAL="$TEMP_DIR/repo-gitconfig" \
        GIT_CONFIG_NOSYSTEM=1 \
        PATH="$TEST_BIN:$PATH" \
        cws >"$TEMP_DIR/cws-output" 2>"$TEMP_DIR/cws-stderr"
)
grep -F "Files to be committed:" "$TEMP_DIR/cws-output" >/dev/null ||
    fail "cws from subdir did not list staged files"
grep -F "  staged.txt" "$TEMP_DIR/cws-output" >/dev/null ||
    fail "cws from subdir did not list root staged file"
grep -F "  sub/nested.txt" "$TEMP_DIR/cws-output" >/dev/null ||
    fail "cws from subdir did not list nested staged file"
grep -F "Commit these files? [y/n]: " "$TEMP_DIR/cws-output" >/dev/null ||
    fail "cws from subdir did not prompt for confirmation"
grep -F "Stopped. Nothing was committed." "$TEMP_DIR/cws-output" >/dev/null ||
    fail "cws from subdir did not cancel cleanly on n"

# Conflict: existing regular file at ~/.local/bin/cws is preserved with warning, and msg is untouched.
mkdir -p "$TEMP_DIR/home-file/.local/bin"
printf 'custom-cws\n' >"$TEMP_DIR/home-file/.local/bin/cws"
printf 'custom-msg\n' >"$TEMP_DIR/home-file/.local/bin/msg"
(
    cd "$TEMP_DIR"
    HOME="$TEMP_DIR/home-file" \
        GIT_CONFIG_GLOBAL="$TEMP_DIR/gitconfig-file" \
        "$INSTALLER" </dev/null >"$TEMP_DIR/file-out" 2>"$TEMP_DIR/file-err"
)
[ ! -L "$TEMP_DIR/home-file/.local/bin/cws" ] ||
    fail "installer replaced regular file at cws with a symlink"
[ "$(cat "$TEMP_DIR/home-file/.local/bin/cws")" = "custom-cws" ] ||
    fail "installer overwrote existing regular file at cws"
[ "$(cat "$TEMP_DIR/home-file/.local/bin/msg")" = "custom-msg" ] ||
    fail "installer modified existing msg"
grep -F "warning:" "$TEMP_DIR/file-err" >/dev/null ||
    fail "installer did not warn on existing regular file at cws"

# Conflict: existing directory at ~/.local/bin/cws is preserved with warning.
mkdir -p "$TEMP_DIR/home-dir/.local/bin/cws"
printf 'keep\n' >"$TEMP_DIR/home-dir/.local/bin/cws/marker"
(
    cd "$TEMP_DIR"
    HOME="$TEMP_DIR/home-dir" \
        GIT_CONFIG_GLOBAL="$TEMP_DIR/gitconfig-dir" \
        "$INSTALLER" </dev/null >"$TEMP_DIR/dir-out" 2>"$TEMP_DIR/dir-err"
)
[ -d "$TEMP_DIR/home-dir/.local/bin/cws" ] ||
    fail "installer removed existing directory at cws"
[ -f "$TEMP_DIR/home-dir/.local/bin/cws/marker" ] ||
    fail "installer altered contents of existing directory at cws"
grep -F "warning:" "$TEMP_DIR/dir-err" >/dev/null ||
    fail "installer did not warn on existing directory at cws"

# Conflict: symlink pointing elsewhere is preserved with warning.
mkdir -p "$TEMP_DIR/home-other-link/.local/bin"
printf 'other\n' >"$TEMP_DIR/other-script"
ln -s "$TEMP_DIR/other-script" "$TEMP_DIR/home-other-link/.local/bin/cws"
(
    cd "$TEMP_DIR"
    HOME="$TEMP_DIR/home-other-link" \
        GIT_CONFIG_GLOBAL="$TEMP_DIR/gitconfig-other-link" \
        "$INSTALLER" </dev/null >"$TEMP_DIR/other-link-out" 2>"$TEMP_DIR/other-link-err"
)
[ -L "$TEMP_DIR/home-other-link/.local/bin/cws" ] ||
    fail "installer removed symlink pointing elsewhere at cws"
[ "$(readlink "$TEMP_DIR/home-other-link/.local/bin/cws")" = "$TEMP_DIR/other-script" ] ||
    fail "installer overwrote symlink pointing elsewhere at cws"
grep -F "warning:" "$TEMP_DIR/other-link-err" >/dev/null ||
    fail "installer did not warn on symlink pointing elsewhere at cws"

# Conflict: dangling symlink at ~/.local/bin/cws is preserved with warning.
mkdir -p "$TEMP_DIR/home-dangling/.local/bin"
ln -s "$TEMP_DIR/nonexistent-target" "$TEMP_DIR/home-dangling/.local/bin/cws"
(
    cd "$TEMP_DIR"
    HOME="$TEMP_DIR/home-dangling" \
        GIT_CONFIG_GLOBAL="$TEMP_DIR/gitconfig-dangling" \
        "$INSTALLER" </dev/null >"$TEMP_DIR/dangling-out" 2>"$TEMP_DIR/dangling-err"
)
[ -L "$TEMP_DIR/home-dangling/.local/bin/cws" ] ||
    fail "installer removed dangling symlink at cws"
[ "$(readlink "$TEMP_DIR/home-dangling/.local/bin/cws")" = "$TEMP_DIR/nonexistent-target" ] ||
    fail "installer overwrote dangling symlink at cws"
grep -F "warning:" "$TEMP_DIR/dangling-err" >/dev/null ||
    fail "installer did not warn on dangling symlink at cws"

mkdir "$TEMP_DIR/without-hooks"
cp "$INSTALLER" "$TEMP_DIR/without-hooks/install.sh"
chmod +x "$TEMP_DIR/without-hooks/install.sh"

if HOME="$TEMP_DIR/home" \
    GIT_CONFIG_GLOBAL="$TEMP_DIR/missing-hooks-gitconfig" \
    "$TEMP_DIR/without-hooks/install.sh" \
    >"$TEMP_DIR/missing-hooks-output" 2>&1; then
    fail "installer succeeded without a hooks directory"
fi
grep -F "hooks directory was not found" "$TEMP_DIR/missing-hooks-output" >/dev/null ||
    fail "missing hooks error was not reported"

if PATH=/nonexistent /bin/sh "$INSTALLER" \
    >"$TEMP_DIR/missing-git-output" 2>&1; then
    fail "installer succeeded without git"
fi
grep -F "git is required but was not found" "$TEMP_DIR/missing-git-output" >/dev/null ||
    fail "missing git error was not reported"

printf 'All installer tests passed.\n'
