#!/bin/sh

set -eu

fail() {
    printf 'install-delta.sh: %s\n' "$1" >&2
    exit 1
}

os=$(uname -s)
[ "$os" = Linux ] || fail "unsupported operating system: $os"
command -v apt >/dev/null 2>&1 || fail 'apt is required to install git-delta'

if [ "$(id -u)" -eq 0 ]; then
    exec apt install git-delta
fi

command -v sudo >/dev/null 2>&1 || fail 'run as root or install sudo'
exec sudo apt install git-delta
