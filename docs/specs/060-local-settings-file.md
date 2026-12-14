---
status: draft
date: 2026-12-14
---

# 060 — A settings file for one machine

## What

`just` loads `.env.backbone` from the project root into the environment of every recipe. The file is git-ignored. It holds the per-machine settings the recipes read from the environment: `WORKER`, `WORKER_BIN`, `WORKER_MODEL`, `DELEGATE_SANDBOX` and the like.

## Why

Those settings can be exported in a shell profile or set in a tracked file, and nothing else. On native Windows (spec 055) there is no profile to export from, so a person sets them again in every terminal. A tracked file would put one machine's choice into everyone's clone.

Why here: the loading is a `just` setting, and the `Justfile` is where settings live. The recipes already read the environment, so nothing else changes.

Measured on just 1.59.0 (Git Bash, Windows 11), with a fixture `Justfile`:

- `set dotenv-load` with `set dotenv-filename := ".env.backbone"` puts the file's variables into a recipe, and into a recipe that comes from an `import?`ed file.
- A variable already set in the shell is not replaced by the file (tested with `USERNAME`).
- `just --no-dotenv` loads nothing.

The name starts with `.env.`, so `.gitignore` (`.env.*`), the secret scan (`.env.*`) and the worker sandboxes (which hide `.env`-named files) treat it like a `.env`. There is no `.env.example`: `.gitignore` allows only that name, and the file holds no secret, so its lines are in `docs/01-getting-started.md`.

## Not doing

- Chat and brain language. They are read from `AGENTS.md` section 0, not from the environment.
- Editing `.ai-backbone/core.just`, or a migration of existing projects' `Justfile`: it is theirs. The docs say which two lines to add.
- Secrets. The file is for settings; secrets stay in `brain/secrets/` (AGENTS.md section 7).

## Acceptance

- [x] `WORKER=claude` in `.env.backbone` reaches a recipe with no shell export.
- [x] The shell's own value wins over the file.
- [x] `git status` does not show the file.
- [ ] `just self-test` and `just doctor` are green (see the pull request for what ran).

## Tasks

- [x] The two `set` lines in `Justfile` and `.ai-backbone/seed/Justfile`.
- [x] A paragraph in `docs/01-getting-started.md`, a line in `CHANGELOG.md`.
