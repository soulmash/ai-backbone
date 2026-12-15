---
status: approved
approved: 2026-12-09 (the owner: "I want to support the backbone on Windows too; if it makes sense to you, what do you suggest? Run it on your own." (translated)) — the desk's recommendation below is the approved plan
date: 2026-12-09
---

# 055 — Windows, native and through WSL2

## What

The backbone runs on Windows again, in two tiers:

1. **WSL2: supported, the full backbone.** It is the Linux path. A
   contributor on Windows measures it before each release (`just self-test`
   in WSL2, Debian or Ubuntu) and the release notes say so.
2. **Native Windows (Git Bash): the person's daily commands.** `just
   session-start`, `session-end`, `save`, `publish`, `spec`, `recall`,
   `inbox`, `doctor`, `sync-rules`, `template-update`, `update-map` and the
   quota reading work in Git Bash with Git for Windows, `just`, `uv` and
   Python. Everything else still unported (the fleet's dispatcher, the
   keystore move, the vault copy) says in one line that it needs WSL2 on
   Windows, instead of failing halfway. `delegate` gates itself instead
   (spec 061): without the written unfenced opt-in it exits 2 with one line
   naming WSL2 and the opt-in.

A `windows-latest` CI lane runs only the checks of tier 2 (a smoke lane, at
most 15 minutes). It is informational until it has been green on ten runs in
a row; then it gates promotion like Linux and macOS.

## Why

The owner's friend, the first outside contributor, works on Windows and has
started (PR #16, a quota provider that does not need CodexBar). Many of the
people a public backbone reaches are on Windows; "use WSL2" alone loses the
ones who will not install it.

Why not as before: until 2026-11-21 the whole suite ran on `windows-latest`.
It took about 40 minutes a lane, failed on Git Bash differences unrelated to
any change, and held promotion for days; the owner dropped Windows that day
(CHANGELOG, "Windows is no longer supported"). This spec keeps what was
useful (the Git Bash fixes already in the code, the doctor's pipe fix) and
avoids the cost: a small lane over the commands a person types, not the
whole suite, and no gate until it has shown it is steady.

Why not PowerShell: two implementations of every recipe would drift.
Git Bash is already what Claude Code on Windows runs its commands in.

## Not doing

- A sandbox for `delegate` workers on native Windows. There is none there
  like macOS's or Linux's; an unsandboxed worker with repository write access
  is not a default we ship. Spec 061 is the later spec: fenced `delegate`
  work goes through WSL2; an unfenced worker on Windows runs only under the
  written opt-in in 061's Decisions (`DELEGATE_SANDBOX=off` plus the typed
  sentence in `DELEGATE_UNFENCED`); the fleet is ported there task by task.
- The keystore move on native Windows (Credential Manager): later spec.
- The full suite on `windows-latest`.
- Windows on ARM measurements.

## Decided

- Order: CI issue #15 (Linux and macOS red) is fixed first; a third system on
  a red suite measures nothing.
- PR #16 is merged on its own merits once its checks are green and its
  author ticks the "read every line" box; it helps every system without
  CodexBar, not only Windows.
- The outside contributor owns the `windows` label: issues and PRs for it go
  to them first; the maintainer's desk reviews and merges.
- Line endings: the repository keeps LF (`.gitattributes`), and a check
  refuses a CRLF shell file.

## Tasks

1. `docs/`, README, CONTRIBUTING, AGENTS.md: the two tiers, the install line
   for Git Bash, "needs WSL2" for the rest. Issue and PR templates add
   "Windows (Git Bash)".
2. A `requires_wsl` guard in the recipes outside tier 2: one line, exit 2.
3. The tier-2 recipes pass in Git Bash: the contributor runs them, each
   failure becomes an issue with the `windows` label.
4. `checks.yml`: the `windows-latest` smoke lane over tier 2, 15-minute cap,
   `continue-on-error` until the tenth green run in a row; then a one-line
   change makes it gate. `self-test` stops asserting that no Windows lane
   exists.
5. Release notes name the WSL2 measurement and the smoke lane's state.

## Acceptance

- [ ] Every tier-2 recipe runs in Git Bash on Windows 11 and on
      `windows-latest`; the smoke lane is green.
- [ ] A recipe still guarded on native Windows (outside tier 2 and not yet
      ported by spec 061) prints "needs WSL2" and exits 2 without changing a
      file.
- [ ] `just self-test` in WSL2 has the same failures as on Linux, measured
      and written in the release notes.
- [ ] The docs say which tier each command is in.
- [ ] The smoke lane gates promotion after ten green runs in a row.
