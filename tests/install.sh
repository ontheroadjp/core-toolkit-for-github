#!/bin/sh

set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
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

mkdir "$TEMP_DIR/home"

(
    cd "$TEMP_DIR"
    HOME="$TEMP_DIR/home" \
        GIT_CONFIG_GLOBAL="$TEMP_DIR/gitconfig" \
        "$INSTALLER" >"$TEMP_DIR/output"
)

EXPECTED_PATH="$ROOT_DIR/hooks"
CONFIGURED_PATH=$(
    GIT_CONFIG_GLOBAL="$TEMP_DIR/gitconfig" \
        git config --global --get core.hooksPath
)

[ "$CONFIGURED_PATH" = "$EXPECTED_PATH" ] ||
    fail "expected $EXPECTED_PATH, got $CONFIGURED_PATH"
grep -F "core.hooksPath: $EXPECTED_PATH" "$TEMP_DIR/output" >/dev/null ||
    fail "installer did not print the configured path"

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
