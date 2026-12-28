# core-toolkit-for-github

A growing collection of Git hooks and scripts for everyday GitHub workflows.

Each script lives in its own directory under `scripts/` with a dedicated README.

## Scripts

| Script | Description |
|---|---|
| [check-sensitive](scripts/check-sensitive/) | Detect secrets, credentials, and sensitive data before committing |
| [clean-workspace](scripts/clean-workspace.sh) | Confirm staged files (or pass `--yes`), split into logical commits via an agent, and deliver to `main` via PR |
| [install-delta](scripts/install-delta/install-delta.sh) | Optionally install delta and configure it as Git's pager |

## Hooks

| Hook | Script | Description |
|---|---|---|
| pre-commit | check-sensitive | Blocks commits containing sensitive information |

## Deployment (Global Git Hooks)

To apply all hooks globally across every repository on your machine:

```bash
./install.sh
```

The installer resolves this repository's `hooks/` directory and sets its absolute
path as the global `core.hooksPath`.

It also creates `~/.local/bin/cws` as a symlink to this repository's
`scripts/clean-workspace.sh` (creating `~/.local/bin` if needed). If the same
symlink already exists, it skips it; if another entry (including a dangling
symlink) exists at `~/.local/bin/cws`, it prints a warning and leaves it
untouched.

It then runs the delta installer. If delta is missing on a Linux system with
apt, enter `y` at `Install delta? [y/N]` to install the `git-delta` package.
The delta installer applies the global Git settings when delta is already
available or after installation succeeds.

Rerunning from the same checkout sets the same hooks path and delta settings.
The delta settings replace existing values for the corresponding Git keys.

To verify:

```bash
git config --global core.hooksPath
```

To revert to per-repository hooks:

```bash
git config --global --unset core.hooksPath
```

## Design Principles

- **Zero external dependencies**: Requires only Python 3.10+. No package managers, no additional binaries.
- **Single source of truth**: All hooks, scripts, and detection rules live in this repository. Rule changes go through code review.
- **Global-first deployment**: Hooks are applied machine-wide via `core.hooksPath`, not per-repository.
- **Standalone usability**: Scripts run independently of the hook infrastructure for manual scans.
- **Opt-out over opt-in**: Use `.check-sensitive-ignore` to suppress false positives rather than weakening the default ruleset.

## Requirements

- Git 2.9+ (for `core.hooksPath` support)
- Python 3.10+
