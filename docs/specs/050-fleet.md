---
status: done
approved: 2026-11-25 (the maintainer: yes, with the recommended answers below)
date: 2026-11-24
priority: low (the maintainer, 2026-11-24: no hurry; built only when the worker lanes are otherwise idle)
---

# 050 — fleet: a queue, a dispatcher and a quota forecast for many workers

Builds on 034 (delegate), 040 (kimi worker), 048 (group shells) and 049 (maps
follow commits). Closes backlog notes n-2f2fbd (a desk work queue), n-3408b1
(check a worker's quota before a job), n-8e0eb9 (wait loops that match
themselves) and n-5ef2ba (cap agents running at once, not started).

## What

An optional fleet that keeps many `just delegate` workers busy across every
repository of a machine without the managing session starting each one.

- **Queue.** One job is one small text file: header lines (`repo=`, `mode=`,
  `gate=`, `prio=`, `effort=`), `---`, then the task. Files wait in
  `<fleet>/jobs/<pool>/`; a pool is one worker kind (`claude`, `opencode`,
  `kimi`, `agy`, …) with its own model.
- **Dispatcher.** Runs every minute from the system scheduler (launchd on
  macOS, a systemd user timer on Linux). For each pool it starts queued jobs,
  priority first, oldest next, while the pool has free slots. Each job runs in
  its own worktree on its own branch, then its gate, then a rebase and merge
  into main under a per-repository lock, so what was gated is what main becomes.
- **Rules learned the hard way, enforced in code:** an empty gate is refused;
  each worktree gets its own copy of `node_modules` (APFS clone where it
  exists), never a link to the main checkout; a worker's uncommitted work is
  kept as a WIP commit, never removed with its worktree; at most N jobs per
  repository and N heavy builds at once; starts are staggered.
- **Regate.** A red gate caused by load (a timeout, a timing test) is run again
  on a quiet machine with one command, never with an empty gate.
- **Quota governor.** Every few minutes it reads each pool's usage through a
  provider (CodexBar on macOS today; a pool without a provider has no quota
  rule). It measures the burn per running job and minute for the short and the
  long window, subtracts what the running jobs will still burn, keeps a reserve
  for the managing session, and writes how many jobs may run now. Running jobs
  are never stopped. Near a reset, what would be lost is used.
- **Effort.** A job's `effort=` line, else the pool's default, never above a
  ceiling the project sets (the managing session's own level).
- **Watchers.** A system monitor (load, memory, disk: hot means no new jobs),
  an event watcher that wakes the managing session on STOP, READY, LANE DONE,
  PUSH-WARN, QUOTA-STOP/SPARE/HOLD and DISK-LOW, and a hook that shuts
  simulators and emulators down when the last mobile job ends.
- **Refill.** When a pool's queue runs low, a planner prompt (a template the
  project fills) writes up to N new jobs from the project's own focus list.
- **Status.** `just fleet` prints one page: quota and forecast, running jobs,
  queues, today's events.

Everything a project decides lives in one config file the project owns
(`fleet.conf`): pools and their models, slots, daily caps, effort default and
ceiling, focus order, paths a pool may not touch. The backbone ships the
mechanism and an example config, never a company's choices.

## Why

A maintainer with several subscriptions and many repositories ends up with a
manager session that does nothing but start workers, poll them, re-run red
gates and watch quotas. One workspace ran this by hand for two weeks
(2026-11), then as ~1,000 lines of private scripts for a day; the scripts
paid for themselves the first night and broke in five ways that are now rules
above. Without the backbone owning it, every workspace rebuilds it, and fixes
learned in one never reach another.

Why here, not in a project: it drives `just delegate`, the worker sandbox and
the gate, which are the backbone's; a project only chooses its policy.

## Not doing

- No hosted service, no web UI, no cross-machine scheduling: one machine.
- No new worker kinds: the fleet uses whatever `just delegate` supports.
- No model choice by the fleet itself: pools and models come from the config.
- No Windows (as the rest of the backbone).
- Not on by default: a project turns it on with one recipe.

## Questions

Answered 2026-11-25: the maintainer approved the spec with each recommended
answer below.

- Where does the fleet's state live: `~/.cache/<fleet>/` or the shell's
  `brain/`? Recommended: jobs and state in `~/.cache` (machine-local, never
  synced), logs and the status page in `brain/logs/` so they reach the vault.
- One fleet per machine or per shell? Recommended: one per machine, since the
  quotas and the CPU are per machine; shells and repositories are its targets.
- Quota providers beyond CodexBar on Linux? Recommended: start with CodexBar
  (macOS) and a "no provider" mode; add others when a user needs one.

## Acceptance

- [x] `just fleet-install` on macOS and on Linux installs the dispatcher,
      governor and monitor timers; `just fleet-uninstall` removes them.
      (2026-11-27, task 4: the three timers' plist and unit text and the full
      install and uninstall file set on both systems, against a temporary
      HOME and stand-in launchctl and systemctl, in fleet-test.sh: "fleet-install
      on macOS writes three launchd agents ...", "fleet-uninstall unloads the
      three agents ...", "fleet-install on Linux writes the dispatcher's, the
      governor's and the monitor's ...", "fleet-uninstall disables the three
      timers ...")
- [x] A job file dropped in a pool's queue is started within two minutes,
      gated, and merged to main; `just fleet` shows it running, then done.
      (2026-11-27: `just self-test-lane fleet` 130 ok, 0 failed on this Mac,
      in fleet-test.sh against a temporary HOME and stand-in launchctl and
      systemctl. Started by the timer's own pass, gated and merged: "a job
      file dropped in the queue is started by the pass the dispatcher's timer
      runs, gated and merged to main" (the installed service's Environment=
      lines and ExecStart, the stand-in worker added), with "it was gated and
      merged: main holds its commit, ACCEPTED came after the gate". Within two
      minutes: "the dispatcher's agent fires at most 120 seconds apart, the
      value read from the plist install wrote" and "the dispatcher's timer
      first fires at most 120 seconds after it is enabled and then at most 120
      apart, the values read from the timer install wrote". On launchd the
      first firing after load is one StartInterval later, as launchd.plist(5)
      describes; no RunAtLoad, which that page advises against; not measured
      on a loaded agent, since no test loads a timer into this machine.
      Running, then done: "a dispatched job shows under Running in the status
      page", "and just fleet, the recipe, shows it under Running too", "and
      the status page then shows it done, nothing running", "and just fleet,
      the recipe, shows it done, nothing running". The timer's check found a
      FLEET_HOME with a space in it split by the dispatcher's queue loop, so
      every queued job was refused and left in place; fixed in fleet.sh.)
- [x] A job with an empty `gate=` is refused with a line saying why.
- [x] Two jobs on one repository never share `node_modules`; a gate's
      `npm ci` in one worktree leaves the main checkout intact.
- [x] Killing a worker mid-job leaves its changes on a WIP commit.
- [x] With the governor fed a usage sample that leaves no room, no new job
      starts and a QUOTA-HOLD line is written; running jobs continue.
- [x] A job with `effort=max` under a ceiling of `xhigh` runs at `xhigh`.
- [x] `self-test` covers the dispatcher's slot math, the governor's forecast
      and the empty-gate refusal on the three CI systems.
      (2026-11-27: measured on this Mac (macOS 27.2.1, 2026-11-27) and
      ubuntu:24.04 in docker (2026-11-27, aarch64, setup.sh -y as checks.yml
      runs it): `just self-test-lane fleet` 125 ok, 0 failed on both. The
      plist check runs on Linux too, through Python's plistlib where there is
      no plutil. Missing: a checks.yml run on a commit that holds this
      fleet-test.sh. `just ci` reads Actions as switched off for the
      repository, so no run on ubuntu-latest or macos-latest exists yet; the
      box is ticked when the desk has pushed to cloud and both suites are
      green.
      2026-11-28: the dispatcher's slot math is covered inside a pass too,
      not only `_slots`: one pass starts no more than MAX_<pool>, prio= then
      the oldest file goes first, MAX_PER_REPO counts every pool's lanes on a
      repository, SERIAL_REPOS runs one at a time, a sandboxed worker gets
      one lane a repository, STAGGER_SEC holds the next start back and
      DAY_MAX_<pool> writes one DAY-CAP line (12 checks in fleet-test.sh,
      each rule's check measured red with that rule broken). The governor's
      forecast and the empty-gate refusal had theirs already. On this Mac:
      `just self-test-lane fleet` 142 ok, 0 failed; `nice just self-test`
      1613 ok, 0 failed. Still missing, as above: a checks.yml run on
      ubuntu-latest and macos-latest, which needs a push this worker may not
      make.
      2026-12-17: checks.yml run 49942496149 on cloud 990ca51 (it holds
      fleet-test.sh): suite (ubuntu-latest) 1991 ok, 0 failed and suite
      (macos-latest) 1983 ok, 0 failed; both ran "the fleet (spec 050)",
      with the empty-gate refusal, QUOTA-HOLD and the DAY-CAP slot checks ok.)
- [x] `docs/` describe the fleet, the config and the job format.
      (2026-11-27: docs/fleet.md has the commands, where things live, the
      timers, the job format, a pass, a lane, effort, the governor, refill,
      the monitor, the watcher, devices, the desk and every config key.)

## Tasks

- [x] 1. Queue, dispatcher, fleet lane, gate rules, regate, `just fleet`, the
      config file and its example. Port from the workspace that runs it now.
- [x] 2. Scheduler install for launchd and systemd user timers.
- [x] 3. Quota governor with providers and the forecast; effort and ceiling.
- [x] 4. System monitor, event watcher, mobile devices hook. (2026-11-27:
      fleet-test.sh checks a hot sample holding new starts with one HOT and one
      COOL line while a running lane goes on, the watcher waking on a new READY
      and not on an older one, a word out of place or QUOTA-OK, and the devices
      hook running once for the last mobile job and not while a second runs.)
- [x] 5. Refill planner template and focus list. (2026-11-27: fleet-test.sh,
      against a temporary HOME and a stand-in planner that writes fixed files,
      checks "a low queue makes the dispatcher run the planner once ...", "a
      second pass inside REFILL_EVERY_MIN ... runs no planner", "a staged job
      with an empty gate is refused with a line and never queued", "and so is
      one on a path its pool may not touch", "good staged jobs join the queue
      ...", "while the quota governor says STOP ..." and "nor while it holds the
      pool, quota low (HOLD)", "with REFILL=off no pass runs the planner ...",
      and the default planner's flags against a stand-in claude.)
- [x] 6. A "desk" skill: how a managing session runs the fleet (read the
      status, handle wake-ups, verify before accepting, hand off at half
      context), in plain English, off unless the project turns it on.
      (2026-11-27: no seam made a skill optional, so the smallest one is
      added: `DESK=on` in fleet.conf, off in the example, makes sync-rules
      copy `.agents/skills/desk/` into `.claude/skills/` and record it; off,
      no copy, and an earlier one is removed. fleet-test.sh, in a fresh
      project: "a new project carries the desk skill, off ...", "the config
      fleet init writes says DESK=off ...", "with DESK=on and no sync yet, the
      commit check names the missing copy", "with DESK=on, sync-rules copies
      the desk skill ...", "every just recipe, fleet subcommand and event word
      the desk skill names exists", "turned off again, sync-rules removes the
      copy ...".)
