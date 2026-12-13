#!/bin/sh

set -eu

fail() {
    printf 'install-delta.sh: %s\n' "$1" >&2
    exit 1
}

if ! command -v delta >/dev/null 2>&1; then
    os=$(uname -s)
    if [ "$os" != Linux ] || ! command -v apt >/dev/null 2>&1; then
        printf 'Skipping delta installation (requires Linux with apt).\n'
        exit 0
    fi

    printf 'Install delta? [y/N] '
    if ! IFS= read -r answer || [ "$answer" != y ]; then
        printf 'Skipping delta installation.\n'
        exit 0
    fi

    command -v git >/dev/null 2>&1 || fail 'git is required to configure delta'
    if [ "$(id -u)" -eq 0 ]; then
        apt install git-delta
    else
        command -v sudo >/dev/null 2>&1 || fail 'run as root or install sudo'
        sudo apt install git-delta
    fi
fi

git config --global --replace-all core.pager delta
git config --global --replace-all interactive.diffFilter 'delta --color-only'
git config --global --replace-all delta.navigate true
git config --global --replace-all delta.side-by-side true
git config --global --replace-all delta.line-numbers true
printf 'Delta Git settings configured.\n'
