---
status: draft
date: 2026-12-14
---

# 060 — A settings file for one machine

## What

`.ai-backbone/core.just` reads `.env.backbone` from the project root and exports an allowlist of its names into every recipe. The file is git-ignored. It holds the per-machine settings the recipes read from the environment: `WORKER`, `WORKER_BIN`, `WORKER_MODEL`, `DELEGATE_SANDBOX` and the like.

## Why

Those settings can be exported in a shell profile or set in a tracked file, and nothing else. On native Windows (spec 055) there is no profile to export from, so a person sets them again in every terminal. A tracked file would put one machine's choice into everyone's clone.

Why here: every recipe comes through `core.just`, so reading the file there reaches them all, and the recipes already read the environment, so nothing else changes. Not `just`'s own dotenv: see below.

Measured on just 1.59.0 (Linux), one fixture `Justfile` per case, run from the child folder:

- `set dotenv-load` + `dotenv-filename := ".env.backbone"` also loads a parent folder's `.env.backbone` when the project has none, so a parent's `DELEGATE_SANDBOX=off` would reach a child project.
- `set dotenv-path := ".env.backbone"` stops that, but when the project has no `.env.backbone` it falls back to the default search for `.env`, parents included, so a project's secrets would reach every recipe.
- So no `just` dotenv at all. `core.just` reads `justfile_directory()/.env.backbone` once (`shell('cat …')`, inside the 1.29.0 floor) and exports `WORKER`, `WORKER_BIN`, `WORKER_MODEL` and `DELEGATE_SANDBOX` from it with `env(name, value from the file)`, so a variable already set in the shell wins. The file is `KEY=value` lines: `#` starts a comment line, nothing is expanded, a value may hold `=`, the last line wins, a Windows `\r` is dropped. A name in neither place is exported empty; every reader of those four takes empty as unset (`${NAME:-}`, `environ.get(NAME, "")`).
- The path is the root `Justfile`'s folder, whatever `-d` says, so a fixture run with `-d` elsewhere reads the backbone's file, not the fixture's.

The name starts with `.env.`, so `.gitignore` (`.env.*`), the secret scan (`.env.*`) and the worker sandboxes (which hide `.env`-named files) treat it like a `.env`. There is no `.env.example`: `.gitignore` allows only that name, and the file holds no secret, so its lines are in `docs/01-getting-started.md`.

## Not doing

- Chat and brain language. They are read from `AGENTS.md` section 0, not from the environment.
- A migration of existing projects' `Justfile`: nothing to add, `just template-update` brings the new `core.just`.
- Secrets. The file is for settings; secrets stay in `brain/secrets/` (AGENTS.md section 7).

## Acceptance

- [x] `WORKER=claude` in `.env.backbone` reaches a recipe with no shell export.
- [x] The shell's own value wins over the file.
- [x] `git status` does not show the file.
- [ ] A parent's `.env.backbone` and a project's `.env` are never read; the project's own file is, comments skipped and only the allowlist exported; a value with `=` survives; the shell's value wins (self-test).
- [ ] `just self-test` and `just doctor` are green (see the pull request for what ran).

## Tasks

- [x] The reader and the allowlist in `.ai-backbone/core.just`; no `set dotenv` line in `Justfile` or `.ai-backbone/seed/Justfile`.
- [x] A paragraph in `docs/01-getting-started.md`, a line in `CHANGELOG.md`.
