#!/bin/sh

set -eu

fail() {
    printf 'install-delta.sh: %s\n' "$1" >&2
    exit 1
}

os=$(uname -s)
if [ "$os" != Linux ] || ! command -v apt >/dev/null 2>&1; then
    printf 'Skipping delta installation (requires Linux with apt).\n'
    exit 0
fi

if command -v delta >/dev/null 2>&1; then
    printf 'Delta is already installed.\n'
    exit 0
fi

printf 'Install delta? [y/N] '
if ! IFS= read -r answer || [ "$answer" != y ]; then
    printf 'Skipping delta installation.\n'
    exit 0
fi

if [ "$(id -u)" -eq 0 ]; then
    exec apt install git-delta
fi

command -v sudo >/dev/null 2>&1 || fail 'run as root or install sudo'
exec sudo apt install git-delta
