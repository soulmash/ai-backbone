---
status: approved
approved: 2026-12-10 (the maintainer: "I approve the backbone proposals. WSL2 is optional; I want the backbone to run natively in Windows' own VS Code. Remove what is not needed in the next version, through issues and pull requests, and hand this work to the other maintainer." (translated))
date: 2026-12-10
---

# 058 — A lean core that runs natively on Linux, macOS and Windows

## What

The backbone's default branch is something a GitHub runner on each of the
three systems can check in one sitting, and every piece a project uses every
day runs natively on each: the hooks, save and publish, the session
commands, the watchers, the quota reading and the tool tracking. What no
longer earns its place leaves the core.

Three parts, in this order:

1. **Lean.** Every recipe, skill and rule is measured against use. What the
   current models do on their own, what no project ran in 30 days, and what
   only one project needs moves out of the core: to an opt-in module
   (`just module add <name>`), to the project that needs it, or to
   `.archive/`. Spec 056 cleaned the wording; this cleans the inventory.
2. **One surface per concern, OS-neutral.** Each concern has one recipe
   family and one adapter per system, chosen at run time:
   - watchers and timers: launchd (macOS), systemd user units (Linux), Task
     Scheduler (Windows);
   - secrets: Keychain, Secret Service, Credential Manager;
   - quota and limits: one reader per provider (Claude Code's meter,
     CodexBar, others), one `quota-state` line out;
   - tools: every CLI and every developer console the projects lean on
     (gh, App Store Connect, Google Play, cloud CLIs, the agent CLIs) is one
     row in `docs/upstream.toml` with its pin, its health check and its
     update path; `just doctor` and `freshness` read only that list.
3. **Three systems in CI.** The suite runs on `ubuntu-latest`,
   `macos-latest` and `windows-latest` (Git Bash) and all three gate
   promotion. Before that, part 1 brings the suite under 20 minutes a lane.

## Why

The maintainer (2026-12-10): the backbone should run natively on all three
systems, hooks included; it should fit the agents' way of working as they
improve, without skills and docs that went stale or cost tokens; and
`main` should be what GitHub's machines can pass.

Measured today: `.ai-backbone/core.just` is about 11,100 lines with 182
recipes, the skills are 125 KB, and a full suite lane takes 25 to 40
minutes. Windows was dropped on 2026-11-21 because the whole suite on it took
40 minutes a lane and failed on Git Bash differences (spec 055). A smaller
core is what makes a third required lane affordable; a third lane is what
keeps the core honest about being portable.

## Changes spec 055

055 makes WSL2 the full backbone and native Windows the daily commands. This
spec makes **native Windows the target**: the backbone runs in Git Bash from
Windows' own VS Code, hooks, watchers, keystore, quota and tool tracking
included. **WSL2 is optional**: it is the Linux path, and since the suite is
green on Debian and Ubuntu it is expected to pass there too, but nobody needs
it. The one exception is the fleet's `delegate` workers: there is no sandbox
on native Windows like macOS's or Linux's, and an unsandboxed worker with
write access is not a default we ship. Spec 061 decides it: fenced work goes
through WSL2, where the Linux sandbox applies; an unfenced worker on native
Windows runs only when the person opts in in writing (`DELEGATE_SANDBOX=off`
plus the typed sentence in `DELEGATE_UNFENCED`), after a warning naming what
it can reach. The contributor who owns the `windows` label keeps it.

## Who does it

The outside maintainer who owns the `windows` label leads this spec; each
task is an issue, each change a pull request. The maintainer's desk reviews,
merges and answers questions, and takes few of these tasks itself: its own
focus is elsewhere for now.

## Not doing

- A PowerShell version of any recipe.
- Unsandboxed workers on native Windows by default (the written opt-in of
  spec 061 is the only way to one).
- Removing a rule from §7 (safety) or any ask-first rule, whatever its use.

## Tasks

1. Inventory: a script lists each recipe and skill with its size, its last
   use across the projects that report (journal and `routine-log`), and the
   tests that cover it. Published as `docs/inventory.md`.
2. The maintainer's desk marks each line keep / module / project / archive;
   the maintainer sees the list before anything moves.
3. Move, one module per pull request; `template-update` offers the module to
   a project that used it in the last 30 days.
4. Adapters for watchers, secrets and quota, each behind one recipe; the
   Windows ones are issues with the `windows` label.
5. `docs/upstream.toml` gains the consoles and CLIs (health check, update
   path); `doctor` and `freshness` read it.
6. CI: suite per lane under 20 minutes; `windows-latest` full lane,
   informational until ten green runs in a row, then gating.
7. Before and after: tokens a session start reads, suite minutes per lane,
   recipes and skills counted. Kept only if no project's work got slower.

## Acceptance

- [ ] `docs/inventory.md` exists and every recipe and skill has a verdict.
- [ ] The core is at most half of today's recipes; each move is a PR.
- [ ] Watchers, secrets and quota have an adapter on each system.
- [ ] Every tool the projects use is in `docs/upstream.toml` with a check.
- [ ] Three gating CI lanes, each under 20 minutes, ten green runs in a row.
- [ ] Before and after numbers in the release notes.
