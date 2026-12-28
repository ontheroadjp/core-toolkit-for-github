#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
SCRIPT="$ROOT_DIR/scripts/clean-workspace.sh"
TEMP_DIR=$(mktemp -d)

cleanup() {
    rm -rf "$TEMP_DIR"
}

fail() {
    printf 'tests/clean-workspace.sh: %s\n' "$1" >&2
    exit 1
}

trap cleanup EXIT HUP INT TERM

# Create isolated mock binaries for external agent CLIs, gh, and sleep.
MOCK_BIN="$TEMP_DIR/bin"
mkdir -p "$MOCK_BIN"

cat >"$MOCK_BIN/claude" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'claude\n' >>"$MOCK_LOG"
cat >/dev/null
printf '%s\n' "$MOCK_AGENT_JSON"
EOF

cat >"$MOCK_BIN/codex" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'codex\n' >>"$MOCK_LOG"
cat >/dev/null
printf '%s\n' "$MOCK_AGENT_JSON"
EOF

cat >"$MOCK_BIN/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'gh %s\n' "$*" >>"$MOCK_LOG"
case "${1:-} ${2:-}" in
    "pr list")
        ;;
    "pr create")
        echo "pr-1"
        ;;
    "pr checks")
        echo "pass"
        ;;
    "pr merge")
        git --git-dir="$MOCK_ORIGIN" branch -f main clean-workspace
        ;;
    *)
        printf 'unexpected gh invocation: %s\n' "$*" >&2
        exit 1
        ;;
esac
EOF

cat >"$MOCK_BIN/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

chmod +x "$MOCK_BIN/claude" "$MOCK_BIN/codex" "$MOCK_BIN/gh" "$MOCK_BIN/sleep"

setup_case() {
    local name=$1
    CASE_DIR="$TEMP_DIR/$name"
    ORIGIN_DIR="$CASE_DIR/origin.git"
    WORK_DIR="$CASE_DIR/work"
    HOME_DIR="$CASE_DIR/home"
    MOCK_LOG="$CASE_DIR/mock.log"

    mkdir -p "$CASE_DIR" "$HOME_DIR"
    : >"$MOCK_LOG"

    git init --bare --quiet --initial-branch=main "$ORIGIN_DIR"
    git clone --quiet "$ORIGIN_DIR" "$WORK_DIR"
    (
        cd "$WORK_DIR"
        git config user.name "tester"
        git config user.email "tester@local"
        git config core.hooksPath "$CASE_DIR/no-hooks"
        printf 'initial\n' >tracked.txt
        git add tracked.txt
        git commit --quiet -m "chore: initial commit"
        git push --quiet -u origin main
    )
}

run_script() {
    local workdir=$1
    shift
    (
        cd "$workdir"
        HOME="$HOME_DIR" \
            GIT_CONFIG_GLOBAL="$CASE_DIR/gitconfig" \
            GIT_CONFIG_NOSYSTEM=1 \
            PATH="$MOCK_BIN:$PATH" \
            MOCK_LOG="$MOCK_LOG" \
            MOCK_ORIGIN="$ORIGIN_DIR" \
            MOCK_AGENT_JSON="${MOCK_AGENT_JSON:-}" \
            "$SCRIPT" "$@"
    )
}

assert_contains() {
    local file=$1
    local expected=$2
    local label=$3
    grep -Fq -- "$expected" "$file" ||
        fail "$label: expected '$expected' in output ($(cat "$file"))"
}

assert_not_contains() {
    local file=$1
    local unexpected=$2
    local label=$3
    if grep -Fq -- "$unexpected" "$file"; then
        fail "$label: did not expect '$unexpected' in output ($(cat "$file"))"
    fi
}

assert_count() {
    local file=$1
    local pattern=$2
    local expected=$3
    local label=$4
    local actual
    actual=$(grep -Fc -- "$pattern" "$file" || true)
    [ "$actual" = "$expected" ] ||
        fail "$label: expected $expected occurrences of '$pattern', got $actual"
}

# 1. Lowercase n cancels cleanly from a subdirectory, shows repository-wide staged files only, preserves index.
setup_case "cancel_n"
(
    cd "$WORK_DIR"
    mkdir -p sub
    printf 'a\n' >alpha.txt
    printf 'b\n' >"sub/beta file.txt"
    printf 'c\n' >"日本語.txt"
    printf 'modified unstaged\n' >>tracked.txt
    printf 'untracked\n' >untracked.txt
    git add alpha.txt "sub/beta file.txt" "日本語.txt"
)
before_head=$(git -C "$WORK_DIR" rev-parse HEAD)
before_staged=$(git -C "$WORK_DIR" -c core.quotePath=false diff --cached --no-renames --name-only)

printf 'n\n' | run_script "$WORK_DIR/sub" >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"
assert_contains "$CASE_DIR/stdout" "Files to be committed:" "cancel_n"
assert_contains "$CASE_DIR/stdout" "  alpha.txt" "cancel_n"
assert_contains "$CASE_DIR/stdout" "  sub/beta file.txt" "cancel_n"
assert_contains "$CASE_DIR/stdout" "  日本語.txt" "cancel_n"
assert_contains "$CASE_DIR/stdout" "Commit these files? [y/n]: " "cancel_n"
assert_contains "$CASE_DIR/stdout" "Stopped. Nothing was committed." "cancel_n"
assert_not_contains "$CASE_DIR/stdout" "tracked.txt" "cancel_n"
assert_not_contains "$CASE_DIR/stdout" "untracked.txt" "cancel_n"
assert_not_contains "$CASE_DIR/stdout" "Asking claude" "cancel_n"
[ ! -s "$MOCK_LOG" ] || fail "cancel_n: external commands should not run ($(cat "$MOCK_LOG"))"
[ "$(git -C "$WORK_DIR" rev-parse HEAD)" = "$before_head" ] || fail "cancel_n: HEAD changed"
[ "$(git -C "$WORK_DIR" -c core.quotePath=false diff --cached --no-renames --name-only)" = "$before_staged" ] ||
    fail "cancel_n: staged index changed"

# 2. Lowercase y shows files and prompt before invoking agent, then commits and delivers.
setup_case "confirm_y"
(
    cd "$WORK_DIR"
    mkdir -p sub
    printf 'a\n' >alpha.txt
    printf 'b\n' >"sub/beta file.txt"
    git add alpha.txt "sub/beta file.txt"
)
MOCK_AGENT_JSON='{"stop":"","commits":[{"message":"feat: add alpha and beta","files":["alpha.txt","sub/beta file.txt"]}]}'
printf 'y\n' | run_script "$WORK_DIR" >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"
assert_contains "$CASE_DIR/stdout" "Files to be committed:" "confirm_y"
assert_contains "$CASE_DIR/stdout" "  alpha.txt" "confirm_y"
assert_contains "$CASE_DIR/stdout" "  sub/beta file.txt" "confirm_y"
assert_contains "$CASE_DIR/stdout" "Commit these files? [y/n]: " "confirm_y"
assert_contains "$CASE_DIR/stdout" "Asking claude to split the staged changes..." "confirm_y"
assert_contains "$CASE_DIR/stdout" "Done: pr-1" "confirm_y"
prompt_line=$(grep -Fn -- "Commit these files? [y/n]: " "$CASE_DIR/stdout" | head -n 1 | cut -d: -f1)
asking_line=$(grep -Fn -- "Asking claude to split the staged changes..." "$CASE_DIR/stdout" | head -n 1 | cut -d: -f1)
[ "$prompt_line" -le "$asking_line" ] || fail "confirm_y: confirmation prompt did not precede agent call"
assert_contains "$MOCK_LOG" "claude" "confirm_y"
assert_contains "$MOCK_LOG" "gh pr merge" "confirm_y"
git -C "$WORK_DIR" diff --cached --quiet || fail "confirm_y: index still has staged changes"
[ "$(git -C "$WORK_DIR" log -1 --format=%s)" = "feat: add alpha and beta" ] ||
    fail "confirm_y: unexpected commit message"

# 3. Invalid inputs (including uppercase Y, N, yes, empty line) retry until lowercase n.
setup_case "retry_then_n"
(
    cd "$WORK_DIR"
    printf 'a\n' >alpha.txt
    git add alpha.txt
)
before_head=$(git -C "$WORK_DIR" rev-parse HEAD)
printf 'Y\nN\nyes\n\nn\n' | run_script "$WORK_DIR" >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"
assert_count "$CASE_DIR/stdout" "Please enter y or n." 4 "retry_then_n"
assert_contains "$CASE_DIR/stdout" "Stopped. Nothing was committed." "retry_then_n"
[ ! -s "$MOCK_LOG" ] || fail "retry_then_n: external commands should not run"
[ "$(git -C "$WORK_DIR" rev-parse HEAD)" = "$before_head" ] || fail "retry_then_n: HEAD changed"

# 4. Invalid input retries until lowercase y.
setup_case "retry_then_y"
(
    cd "$WORK_DIR"
    printf 'a\n' >alpha.txt
    git add alpha.txt
)
MOCK_AGENT_JSON='{"stop":"","commits":[{"message":"feat: add alpha","files":["alpha.txt"]}]}'
printf 'Y\nfoo\ny\n' | run_script "$WORK_DIR" >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"
assert_count "$CASE_DIR/stdout" "Please enter y or n." 2 "retry_then_y"
assert_contains "$CASE_DIR/stdout" "Done: pr-1" "retry_then_y"
[ "$(git -C "$WORK_DIR" log -1 --format=%s)" = "feat: add alpha" ] ||
    fail "retry_then_y: commit was not created"

# 5. EOF fails safely without invoking agent or modifying index.
setup_case "eof_fails"
(
    cd "$WORK_DIR"
    printf 'a\n' >alpha.txt
    git add alpha.txt
)
before_head=$(git -C "$WORK_DIR" rev-parse HEAD)
if run_script "$WORK_DIR" </dev/null >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"; then
    fail "eof_fails: expected non-zero exit on EOF"
fi
assert_contains "$CASE_DIR/stderr" "clean-workspace: stopped, nothing was committed" "eof_fails"
[ ! -s "$MOCK_LOG" ] || fail "eof_fails: external commands should not run"
[ "$(git -C "$WORK_DIR" rev-parse HEAD)" = "$before_head" ] || fail "eof_fails: HEAD changed"
! git -C "$WORK_DIR" diff --cached --quiet || fail "eof_fails: staged index was lost"

setup_case "eof_after_invalid"
(
    cd "$WORK_DIR"
    printf 'a\n' >alpha.txt
    git add alpha.txt
)
before_head=$(git -C "$WORK_DIR" rev-parse HEAD)
if printf 'Y\n' | run_script "$WORK_DIR" >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"; then
    fail "eof_after_invalid: expected non-zero exit on EOF after invalid input"
fi
assert_contains "$CASE_DIR/stdout" "Please enter y or n." "eof_after_invalid"
assert_contains "$CASE_DIR/stderr" "clean-workspace: stopped, nothing was committed" "eof_after_invalid"
[ ! -s "$MOCK_LOG" ] || fail "eof_after_invalid: external commands should not run"
[ "$(git -C "$WORK_DIR" rev-parse HEAD)" = "$before_head" ] || fail "eof_after_invalid: HEAD changed"

# 6. --yes bypasses file list and confirmation only, works non-interactively.
setup_case "yes_flag"
(
    cd "$WORK_DIR"
    printf 'a\n' >alpha.txt
    git add alpha.txt
)
MOCK_AGENT_JSON='{"stop":"","commits":[{"message":"feat: add alpha with yes","files":["alpha.txt"]}]}'
run_script "$WORK_DIR" --yes </dev/null >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"
assert_not_contains "$CASE_DIR/stdout" "Files to be committed:" "yes_flag"
assert_not_contains "$CASE_DIR/stdout" "Commit these files? [y/n]: " "yes_flag"
assert_contains "$CASE_DIR/stdout" "Asking claude to split the staged changes..." "yes_flag"
assert_contains "$CASE_DIR/stdout" "Done: pr-1" "yes_flag"
[ "$(git -C "$WORK_DIR" log -1 --format=%s)" = "feat: add alpha with yes" ] ||
    fail "yes_flag: commit was not created"

# 7. --yes works together with --agent in either order.
setup_case "yes_before_agent"
(
    cd "$WORK_DIR"
    printf 'a\n' >alpha.txt
    git add alpha.txt
)
MOCK_AGENT_JSON='{"stop":"","commits":[{"message":"feat: codex first","files":["alpha.txt"]}]}'
run_script "$WORK_DIR" --yes --agent codex </dev/null >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"
assert_not_contains "$CASE_DIR/stdout" "Commit these files? [y/n]: " "yes_before_agent"
assert_contains "$MOCK_LOG" "codex" "yes_before_agent"
assert_not_contains "$MOCK_LOG" "claude" "yes_before_agent"
assert_contains "$CASE_DIR/stdout" "Done: pr-1" "yes_before_agent"

setup_case "agent_before_yes"
(
    cd "$WORK_DIR"
    printf 'a\n' >alpha.txt
    git add alpha.txt
)
MOCK_AGENT_JSON='{"stop":"","commits":[{"message":"feat: codex second","files":["alpha.txt"]}]}'
run_script "$WORK_DIR" --agent codex --yes </dev/null >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"
assert_not_contains "$CASE_DIR/stdout" "Commit these files? [y/n]: " "agent_before_yes"
assert_contains "$MOCK_LOG" "codex" "agent_before_yes"
assert_not_contains "$MOCK_LOG" "claude" "agent_before_yes"
assert_contains "$CASE_DIR/stdout" "Done: pr-1" "agent_before_yes"

# 8. No staged changes preserves existing rerun delivery and empty error behavior.
setup_case "no_staged_rerun"
(
    cd "$WORK_DIR"
    printf 'precommitted\n' >pre.txt
    git add pre.txt
    git commit --quiet -m "feat: precommitted change"
)
run_script "$WORK_DIR" </dev/null >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"
assert_not_contains "$CASE_DIR/stdout" "Files to be committed:" "no_staged_rerun"
assert_not_contains "$CASE_DIR/stdout" "Commit these files? [y/n]: " "no_staged_rerun"
assert_contains "$CASE_DIR/stdout" "Done: pr-1" "no_staged_rerun"
assert_not_contains "$MOCK_LOG" "claude" "no_staged_rerun"

setup_case "nothing_to_deliver"
if run_script "$WORK_DIR" </dev/null >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"; then
    fail "nothing_to_deliver: expected non-zero exit"
fi
assert_contains "$CASE_DIR/stderr" "clean-workspace: nothing to deliver, use git add first" "nothing_to_deliver"

if run_script "$WORK_DIR" --yes </dev/null >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"; then
    fail "nothing_to_deliver_yes: expected non-zero exit with --yes"
fi
assert_contains "$CASE_DIR/stderr" "clean-workspace: nothing to deliver, use git add first" "nothing_to_deliver_yes"

# 9. Usage output includes --yes.
setup_case "usage_help"
run_script "$WORK_DIR" --help >"$CASE_DIR/stdout" 2>"$CASE_DIR/stderr"
assert_contains "$CASE_DIR/stdout" "Usage: git add ... && clean-workspace.sh [--agent claude|codex|agy] [--yes]" "usage_help"

printf 'All clean-workspace tests passed.\n'
