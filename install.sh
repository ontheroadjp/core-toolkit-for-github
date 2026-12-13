#!/bin/sh

set -eu

fail() {
    printf 'install.sh: %s\n' "$1" >&2
    exit 1
}

command -v git >/dev/null 2>&1 || fail "git is required but was not found"

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
HOOKS_DIR="$SCRIPT_DIR/hooks"

[ -d "$HOOKS_DIR" ] || fail "hooks directory was not found at $HOOKS_DIR"

git config --global core.hooksPath "$HOOKS_DIR"

CONFIGURED_PATH=$(git config --global --get core.hooksPath)
[ "$CONFIGURED_PATH" = "$HOOKS_DIR" ] ||
    fail "core.hooksPath was not configured as expected"

printf 'Global Git hooks installed.\n'
printf 'core.hooksPath: %s\n' "$CONFIGURED_PATH"

"$SCRIPT_DIR/scripts/install-delta/install-delta.sh"
