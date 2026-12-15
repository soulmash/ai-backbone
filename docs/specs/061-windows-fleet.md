---
status: draft
date: 2026-12-14
---

# 061 — Windows native fleet and delegate

## What

On native Windows (Git Bash, no WSL2), `just fleet` (dispatch, status,
monitor, govern, watch), `just fleet-install` / `fleet-uninstall` timers,
`vault-sweep*`, `secrets-to-brain` / `secrets-to-keystore` and `just delegate`
(with `delegate-accept` / `delegate-drop`) run. Windows Task Scheduler
(`schtasks`) takes the place of launchd and systemd. A lane survives closing
the terminal. The worker sandbox is the one open decision (see Questions);
until it is answered, `delegate` stays refused on Windows.

## Why

Specs 055 and 058 made native Windows the target for the daily commands but
left the fleet, `delegate` and timers behind `_requires-wsl`. The maintainer
now works on Windows 11 with Git Bash and no WSL2, so delegation, the fleet
and unattended supervision are blocked there. Upstream has merged about 15
`windows` PRs and keeps the lane work open in #28 and #30; none covers the
fleet, `delegate` or timers. If we do nothing, "WSL2 is optional" (058) is
false for the one part of the backbone that runs unattended.

Why here, not in a project: the blocked recipes live in `core.just` and
`.ai-backbone/fleet.sh`, shared by every project.

Where the work is tracked: issue #28 (adapters: watcher, secret, quota, fleet
timer) and #30 (the `windows-latest` lane). Each task below is a comment or
sub-task there, not a new thread, and nothing here restates their text.

### What blocks each recipe (read from code; the Task Scheduler, `taskkill`, `cmdkey` and `powercfg` rows were checked on Windows 11 10.0.26300)

Call sites: `rg _requires-wsl` (`secrets-to-brain`, `secrets-to-keystore`,
`delegate`, `delegate-accept`, `delegate-drop`, `fleet`, `fleet-install`,
`fleet-uninstall`, `fleet-watch`, `vault-sweep`, `vault-sweep-install`,
`vault-sweep-remove`). The refusal is asserted at `self-test.sh:382-411` and
`fleet-test.sh:1002`.

| Blocked | Why it needs Linux or macOS | Native Windows replacement |
|---|---|---|
| Timers | `fleet.sh` ~2003-2136 writes launchd plists / systemd units | `Register-ScheduledTask` (or `schtasks /Create /XML`) on `ai-backbone-fleet-<name>`, with `/Delete` and `/Query` for the rest. `schtasks /Create` has no description flag, so the marker goes in the XML `<Description>`. The settings are explicit: start on battery, do not stop on battery, execution time limit set. The task has no stored password and runs only while the user is signed in |
| Stay awake | `fleet.sh` ~2148 uses `caffeinate` / `systemd-inhibit` | a small PowerShell `SetThreadExecutionState` helper tied to the lane PID, or the existing "AWAKE:" warning |
| Lane start | `fleet.sh` ~1118, 1167 use `nohup bash &`, which dies with the console | hidden `Start-Process` or `schtasks /Run` |
| Liveness, kill, load | `kill -0`, `kill -TERM -"$pid"`, `ps -o`, `/proc` (`fleet.sh` ~112, 461, 647-682, 1750; `core.just` ~3548-3712) | one helper set with a Windows branch: `taskkill /T /PID` with the Windows pid read from `/proc/<pid>/winpid` (`$!` is an MSYS id, and `cygpath -w` converts paths, not pids), run with `MSYS_NO_PATHCONV=1` so Git Bash does not rewrite `/T` and `/PID`; load and memory from `Get-CimInstance`. A test starts a child of a child and checks both are gone |
| Worker sandbox | `_sandbox` knows `sandbox-exec` and `bwrap` only (`core.just` ~3932-3955) | not a port; see Questions |
| Keystore | `keystore.sh` calls `security` / `secret-tool` | Credential Manager through `CredWrite` / `CredRead` from PowerShell, value on standard input. `cmdkey` cannot read a value back and takes the password as an argument; spec 041, 058 task 4 |

Locks are PID files and `mkdir` directories, already portable. No `tmux` or
`flock`.

## Changes specs 055 and 058

Both are approved, so their text changes only when this spec is approved and
its first PR lands, in the same commit as the code that makes the new
sentence true.

- **055 "Not doing"** (the fleet, `delegate` workers and their sandbox "run in
  WSL2", "a later spec may add them behind an explicit, loud opt-in"): this
  is that later spec. The line becomes: the fleet runs natively on Windows;
  `delegate` runs there only under the sandbox decision below.
- **055 tier table and task 2** (`requires_wsl` for everything outside tier
  2): the guard stays only on recipes that are still unported when each PR
  merges, and is removed per recipe.
- **058 "Changes spec 055"** (workers "run in WSL2 until a later spec finds a
  sandbox"): replaced by the answer to the Question.
- **055 acceptance** ("a recipe outside tier 2 on native Windows prints
  'needs WSL2'"): narrowed to the recipes still guarded.

## Not doing

- A PowerShell port of any recipe (058).
- Unsandboxed workers by default, on any system (055, 058, 059).
- Changing Linux or macOS behaviour: plist and unit paths, `kill` semantics
  and the existing fleet tests stay as they are.
- The local settings file (spec 060, PR #50), the `tools-update` WinError 5
  retry, the `cygpath`-from-PowerShell message, git `<rev>:<path>` (#17) and
  `doctor` (#22): separate work, listed only so nobody repeats it.
- A native Windows sandbox (Windows Sandbox, AppContainer, restricted token,
  a low-privilege user) built in this spec.

## Questions

- Workers need a sandbox before `delegate` is allowed. Which is acceptable on
  Windows: (a) refuse `delegate`, allow only the fleet's read-only roles;
  (b) an explicit, loud opt-in, `DELEGATE_SANDBOX=off` plus a typed
  confirmation, for the maintainer's own machine; (c) wait for a real
  Windows sandbox? Suggested answer: (b). Without the opt-in, `just delegate`
  exits 2 with one line saying how to opt in; with it, a banner says "no
  sandbox". The default on every system does not change.

## Acceptance

- [ ] `just fleet-install` on Windows 11 Git Bash creates tasks that
      `schtasks /Query /TN ai-backbone-fleet-<name>` finds; `just
      fleet-uninstall` removes only tasks carrying the backbone marker.
- [ ] A lane started on Windows keeps running after the launching Git Bash
      window closes, and `just fleet status` lists it.
- [ ] A running lane holds the machine awake and releases it when the lane
      ends; without PowerShell the "AWAKE:" warning prints and nothing fails.
      Checked by hand with `powercfg /requests` in an elevated prompt (it
      needs one, so it is not in the automatic test).
- [ ] Killing a lane on Windows removes a child of a child too (test starts
      one and checks both are gone).
- [ ] The timer task created by `fleet-install` starts on battery, is not
      stopped when the power is unplugged, and has an explicit execution
      time limit (read back from the task XML).
- [ ] `fleet.sh` has no `kill -TERM -"$pid"`, `ps -o` or `/proc` outside the
      process helpers (`rg -n`); the helpers pass in `fleet-test.sh` on Linux,
      macOS and `windows-latest`.
- [ ] `just delegate` on Windows follows the answer to the Question;
      `delegate-accept` and `delegate-drop` merge and clean a Windows worker
      branch.
- [ ] `secrets-to-brain` and `secrets-to-keystore` round-trip a test secret
      on Windows 11; the value never shows in logs or the process list.
- [ ] No recipe still named in `_requires-wsl` that this spec ported; the
      self-test assertions are replaced by "works" ones.
- [ ] Linux and macOS: existing fleet tests untouched and green.

## Tasks

One PR each, smallest valuable first. Task 5 waits for the answer above.

- [x] 1. Process layer: alive, kill tree, load, memory helpers in `fleet.sh`
      with a Windows branch; a test per helper. Comes with the
      `windows-latest` lane for the fleet tests (#30), informational, so every
      later PR is seen running on Windows.
- [x] 2. Lane start and detach: hidden `Start-Process`, found by
      `fleet status`.
- [ ] 3. Keep-awake helper (or keep the warning).
- [ ] 4. Task Scheduler adapter: `fleet-install` / `-uninstall` / `-watch`,
      `vault-sweep*`; update the refusal assertions.
- [ ] 5. Sandbox decision: `_sandbox` returns a Windows choice; amend 055 and
      058 in the same PR.
- [ ] 6. `delegate-accept` and `delegate-drop` on Windows (long paths, open
      files).
- [x] 7. `fleet` dispatch and monitor in Git Bash.
- [ ] 8. Keystore Windows backend.
- [ ] 9. Self-test assertions made system-aware; the `windows-latest` lane
      (added in task 1) turns blocking after ten greens.
