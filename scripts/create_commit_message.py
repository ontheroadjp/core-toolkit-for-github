#!/usr/bin/env python3
"""Generate a Conventional Commits message from git diff using Claude Code CLI."""

import argparse
import os
import subprocess
import sys
from pathlib import Path


def find_git_root(start: Path) -> Path | None:
    current = start.resolve()
    while True:
        if (current / ".git").exists():
            return current
        parent = current.parent
        if parent == current:
            return None
        current = parent


def git(args: list[str], cwd: Path) -> str:
    result = subprocess.run(
        ["git"] + args, cwd=cwd, capture_output=True, text=True, encoding="utf-8"
    )
    if result.returncode != 0:
        print(f"git error: {result.stderr.strip()}", file=sys.stderr)
        sys.exit(1)
    return result.stdout


def get_diff(root: Path, staged: bool) -> str:
    return git(["diff", "--staged"] if staged else ["diff"], root)


def generate_commit_message(diff: str, lang: str) -> str:
    lang_instruction = (
        "コミットメッセージは日本語で生成してください。"
        if lang == "ja"
        else "Generate the commit message in English."
    )

    prompt = (
        "You are a git commit message generator. Analyze the following git diff and "
        "produce a concise, accurate commit message following the Conventional Commits specification.\n\n"
        "Format:\n"
        "<type>(<scope>): <subject>\n\n"
        "<body>\n\n"
        "Rules:\n"
        "- type: feat, fix, docs, style, refactor, test, chore\n"
        "- scope: optional, the affected module or directory\n"
        "- subject: imperative mood, no period at the end, max 72 chars\n"
        "- body: optional bullet points (- prefix) explaining what changed and why\n"
        "- Output ONLY the commit message, no explanation or markdown fences\n\n"
        f"{lang_instruction}\n\n"
        "Git diff:\n\n"
        f"```diff\n{diff}\n```"
    )

    nvm_dir = os.environ.get("NVM_DIR", os.path.expanduser("~/.nvm"))
    nvm_sh = os.path.join(nvm_dir, "nvm.sh")

    env = os.environ.copy()
    env["_CLAUDE_PROMPT"] = prompt
    script = (
        f'[ -s {nvm_sh} ] && . {nvm_sh} >/dev/null 2>&1; '
        'command claude --print "$_CLAUDE_PROMPT"'
    )
    result = subprocess.run(
        ["zsh", "--no-rcs", "-c", script],
        capture_output=True,
        text=True,
        encoding="utf-8",
        env=env,
    )

    if result.returncode != 0:
        print(f"claude error: {result.stderr.strip()}", file=sys.stderr)
        sys.exit(1)

    return result.stdout.strip()


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generate a Conventional Commits message using Claude Code CLI."
    )
    parser.add_argument(
        "--staged", "-s",
        action="store_true",
        help="Use staged diff (git diff --staged). Default: git diff",
    )
    parser.add_argument(
        "--lang", "-l",
        choices=["en", "ja"],
        default="en",
        help="Language for the commit message (default: en)",
    )
    args = parser.parse_args()

    git_root = find_git_root(Path.cwd())
    if git_root is None:
        print("Error: not inside a git repository.", file=sys.stderr)
        sys.exit(1)

    diff = get_diff(git_root, args.staged)
    if not diff.strip():
        mode = "staged" if args.staged else "unstaged"
        print(f"No {mode} changes found.", file=sys.stderr)
        sys.exit(1)

    message = generate_commit_message(diff, args.lang)
    print(message)
    if not sys.stdout.isatty():
        with open("/dev/tty", "w") as tty:
            print(message, file=tty)


if __name__ == "__main__":
    main()
