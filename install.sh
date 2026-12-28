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

# Install ~/.local/bin/cws pointing to scripts/clean-workspace.sh without overwriting other entries.
install_cws_symlink() {
    cws_target="$SCRIPT_DIR/scripts/clean-workspace.sh"
    [ -f "$cws_target" ] || fail "clean-workspace.sh was not found at $cws_target"
    [ -n "${HOME:-}" ] || fail "HOME is not set"

    local_bin_dir="$HOME/.local/bin"
    cws_link="$local_bin_dir/cws"
    mkdir -p "$local_bin_dir"

    if [ -L "$cws_link" ]; then
        existing_target=$(readlink "$cws_link")
        if [ "$existing_target" = "$cws_target" ]; then
            printf 'cws: %s -> %s (already installed)\n' "$cws_link" "$cws_target"
            return 0
        fi
        printf 'install.sh: warning: %s already exists (symlink to %s); skipping\n' \
            "$cws_link" "$existing_target" >&2
        return 0
    fi

    if [ -e "$cws_link" ]; then
        printf 'install.sh: warning: %s already exists; skipping\n' "$cws_link" >&2
        return 0
    fi

    ln -s "$cws_target" "$cws_link"
    printf 'cws: %s -> %s\n' "$cws_link" "$cws_target"
}

install_cws_symlink

"$SCRIPT_DIR/scripts/install-delta/install-delta.sh"
