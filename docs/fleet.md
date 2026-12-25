# The fleet

An optional queue that keeps many `just delegate` workers busy on one machine,
across every repository on it, without a managing session starting each one
(spec 050). Off until a project writes its config. What runs today is all six
tasks of that spec: the queue, the dispatcher, the lane, the gate rules, regate,
the status page, the quota governor, effort and its ceiling, the system monitor,
the event watcher, the mobile devices hook, the refill planner, the timers
that run the dispatcher and the monitor every minute and the governor every
five, and the desk skill for the session that manages it (below).

## Commands

| Command | What it does |
|---|---|
| `just panel` | the maintainer's one screen, in `brain_lang` (below): lanes, each pool's next jobs, limits, what waits for the maintainer, the last 24 hours, one suggestion; `--json` too. It works with no fleet as well |
| `just fleet` | one page: the machine (hot or not, and why), the jobs running now, each pool's usage, forecast and allowance, its queue and free slots, today's events |
| `just fleet init` | writes `.ai-backbone/fleet.conf` from the backbone's example, once, and the refill planner's prompt `refill-prompt.md` beside it |
| `just fleet dispatch` | one pass of the dispatcher: starts queued jobs while their pool has free slots and the governor allows |
| `just fleet govern` | one pass of the quota governor: reads each pool's usage and writes how many of its jobs may start |
| `just fleet monitor` | one pass of the system monitor: reads load, memory and disk and writes whether the machine is hot |
| `just fleet refill <pool>` | one refill now, when it is due: a planner writes new jobs for a pool whose queue is low (below) |
| `just fleet-watch` | waits for the next event a managing session must see, prints that line and exits (below) |
| `just fleet regate <repo> <branch> [gate]` | gates a kept branch again, on today's main, and accepts it on green |
| `just fleet wait <job>` | returns when that job's lane has ended |
| `just fleet-install` | runs the dispatcher and the system monitor every minute and the governor every five, for this user (launchd on macOS, systemd user timers on Linux, Task Scheduler on Windows) |
| `just fleet watch:<name>` | one run of a watcher of the project's own (below) |
| `just fleet-uninstall` | removes exactly what `fleet-install` wrote |

## Where things live

- **Config:** `.ai-backbone/fleet.conf`, the project's own file, next to
  `project.toml`. `FLEET_CONF` names another.
- **Jobs and state:** `~/.cache/ai-backbone/fleet/` (`FLEET_HOME`): one fleet a
  machine, never synced. `jobs/<pool>/` is the queue, `jobs/started/<date>/`
  what was started, `jobs/refused/` what was refused, `run/<job>` each running
  lane with its process id, `bin/fleet.sh` the copy the lanes and the timers
  run, `timers.installed` the files `just fleet-install` wrote, `quota/` the
  governor's readings: `<pool>.json` the provider's last answer, `<pool>.hist`
  the samples of the last eight hours, `<pool>.state` the forecast the
  dispatcher reads; `monitor.state` the system monitor's last reading;
  `refill/` the refill's: `<pool>.last` when a planner last started for a pool,
  `<pool>.prompt` the prompt it read, `<pool>.stage/` the only folder it writes;
  `ports/<job>` the ports a running lane or regate holds, under its process id.
- **Logs:** `brain/logs/fleet/` of the project that holds the config (never
  committed): `fleet.log` has one line per event; each job has `<job>.log`, the
  worker's output in `<job>.out` and the gate's in `<job>.gate`; a refill has
  `refill-<pool>.log` and the planner's output in `refill-<pool>.out`. A timer's own
  output, which is only an error, goes to `timer-<name>.log` beside them.

## The timers

`just fleet-install`, run in the project that holds the config, installs three
timers for this user: the dispatcher, every 60 seconds, the quota governor,
every 300 seconds, and the system monitor, every 60 seconds. It prints each file it wrote and where the logs go. Running
it again rewrites only what changed and says `unchanged` for the rest.

| System | Files | Loaded with |
|---|---|---|
| macOS | `~/Library/LaunchAgents/ai-backbone.fleet.dispatch.plist`, `ai-backbone.fleet.govern.plist` and `ai-backbone.fleet.monitor.plist` | `launchctl bootstrap gui/<uid>` |
| Linux | `~/.config/systemd/user/ai-backbone-fleet-dispatch.service` and `.timer`, `ai-backbone-fleet-govern.service` and `.timer`, `ai-backbone-fleet-monitor.service` and `.timer` | `systemctl --user enable --now` |
| Windows (Git Bash) | `timers/ai-backbone-fleet-dispatch.sh` and `.xml`, `ai-backbone-fleet-govern.sh` and `.xml`, `ai-backbone-fleet-monitor.sh` and `.xml`, in the fleet's state | `schtasks /Create /TN ai-backbone-fleet-<name> /XML` |

- Each timer runs `bin/fleet.sh` in the fleet's state with the config's path,
  the `PATH` of the shell that installed it, and `FLEET_SRC`: the project's
  own `.ai-backbone/fleet.sh`. A pass that finds the project's copy changed (a
  backbone update) installs it, renamed into place, for the lanes it starts.
- The lanes a pass starts outlive it: the agent sets `AbandonProcessGroup`,
  since launchd otherwise kills what is left in a job's process group; the
  service sets `KillMode=process`, since systemd otherwise stops what is left
  in a oneshot service's group.
- On Windows each task runs its `.sh` through Git Bash's `bash.exe` under
  `conhost --headless`, so no window opens. The script sets what launchd's and
  systemd's environment lines set. The task runs on battery too, and its
  instances run in parallel: a pass's lanes keep its task running, and Task
  Scheduler's default would skip every later pass; `dispatch`, `govern` and
  `monitor` each take their own lock instead. The `.xml` kept is UTF-8; a
  UTF-16 copy, which is what `schtasks` reads, is made and removed at install.
  `schtasks /Query /TN ai-backbone-fleet-dispatch` shows one. The dispatcher's
  lanes still need WSL2 on Windows (spec 058), so a native pass with jobs
  queued for a worker is not yet a supported setup.
- A job file dropped in a queue starts at the next dispatcher pass, so within
  a minute while the machine is awake: the first pass comes one interval after
  the timer is loaded (systemd's `OnActiveSec`, launchd's first `StartInterval`
  firing), the next ones an interval apart. The self-test reads both values
  from the files install wrote and fails above 120 seconds.
- A systemd user timer and a Windows task run while their user is logged in. To keep a
  systemd timer running after logging out: `loginctl enable-linger`. A Windows task has no
  such switch here; it stops at log-off.
- `just fleet-uninstall` unloads and removes the files `timers.installed`
  lists, and, without that list, only files with the fleet's own names that
  carry the line install writes into each. Running lanes finish on their own;
  queued jobs wait for the next `just fleet dispatch`.

## Your own watchers

A watcher kept inside a chat session costs tokens each time it wakes the agent,
and it dies with the session. Give it to the system's scheduler instead:

```text
WATCHERS="
inbox 1800 just inbox --new
"
```

- One line each: a name (a-z, 0-9 and -), the seconds between runs (60 or more)
  and a command, run in the project's folder. Then `just fleet-install`, again
  after every change; a line taken out loses its timer.
- Each line the command prints becomes `<date> <time> <name> WATCH <line>` in
  `fleet.log`. Print only what somebody must see: a run that prints nothing
  writes nothing and wakes nobody.
- To read them: `grep ' WATCH ' brain/logs/fleet/fleet.log | tail`, during a
  round, or `just fleet-watch` in the background, which the next one ends.
- `just fleet` shows each watcher's last run and exit code, and `LATE` when it
  has not run for three intervals. One that starts to fail writes one WATCH line;
  its error output is in `timer-watch-<name>.log`.
- No worker queue is needed: with `POOLS=""` the fleet only runs watchers and
  the load monitor.

Keep a wait inside the session only for something it started itself and needs
in this same turn, such as its own build.

## A job

One small text file in `jobs/<pool>/`: header lines, a line `---`, then the
task exactly as `just delegate` would take it.

```text
repo=~/projects/shop
gate=just lint && just test
mode=merge
prio=1
effort=high
---
Title: the basket keeps its items after a reload
The basket empties when the page reloads. Keep it in local storage ...
```

| Line | Meaning |
|---|---|
| `repo=` | the repository, an absolute path or one starting with `~/`. A repository at `<shell>/repos/<name>` of a group or forks shell runs through that shell. |
| `gate=` | the command that must pass before main moves. Required: a job without one is refused. |
| `mode=` | `merge` (default): a green gate moves main. `keep`: the branch stays for a pull request. |
| `prio=` | a number; higher starts first. Equal ones start oldest first. |
| `effort=` | `low`, `medium`, `high`, `xhigh` or `max`; without it, the pool's `EFFORT_<pool>`. Never above `EFFORT_CEILING`. |

The file's name, without a leading number, names the job: `012-basket.job` in
the `claude` pool is the job `claude--basket` and its branch `fleet/basket`.

## What a pass of the dispatcher does

For each pool in `POOLS`, while the pool has a free slot (`MAX_<pool>` minus its
running lanes, and never more than `DAY_MAX_<pool>` starts a day) and the quota
governor allows one (below), it takes the next job. It refuses, with a line in `fleet.log` and the file moved to
`jobs/refused/`, a job with an empty `gate=`, a `mode=` other than merge or
keep, a `repo=` that is not an absolute path or not a repository, and one whose
path contains an entry of `DENY_<pool>`. A job whose repository is full waits in
the queue: at most `MAX_PER_REPO` jobs a repository, one for a repository in
`SERIAL_REPOS`. Two lanes of one repository never share a `just delegate` lock:
each is its own worktree, and the lock is keyed by the worktree. Starts are at
least `STAGGER_SEC` apart, and none starts while the system monitor says the
machine is hot (below). Last, it looks whether a pool's queue needs a refill
(below) and starts at most one planner, in the background.

## What a lane does

One job, start to end, in its own worktree on the branch `fleet/<job>`. While it
runs it holds the machine awake: `caffeinate -s -w <lane>` on macOS,
`systemd-inhibit --what=sleep` on Linux, both ending with the lane, a killed one
too. `just fleet regate` does the same.

1. Its own free port for each port variable the project declares (below), then
   a worktree from main, with its own copy of every `node_modules` folder (a
   clone where the disk can make one) and links to `.env` files. A copy follows
   the worktree's lockfile: when the folder's `package.json` or lockfile
   (`package-lock.json`, `bun.lock`/`bun.lockb`, `pnpm-lock.yaml`, `yarn.lock`)
   is not what the copy was installed from (the main checkout's, or nothing when
   main's `node_modules` is older than main's own lockfile), the lane runs that
   tool's frozen install (`npm ci`, `bun install --frozen-lockfile`,
   `pnpm install --frozen-lockfile`, `yarn install --immutable`) in the
   worktree's folder only, as its own child, its output in `<job>.log`. It looks
   when the lane starts and again before each gate, since the worker may have
   changed them. A failed install is one line,
   `node_modules: <dir>: <tool> install failed, see log`, and the gate runs and
   fails as it would. The main checkout's folder is never installed into.
   Reference checkouts a gate reads (below) are linked in, never copied. In a group or
   forks shell the shell's other checkouts are linked beside it, in the shell
   worktree's `repos/` and `.wt/`, so a path dependency on `../<sibling>`
   resolves; a sandboxed worker reads through those links and never writes, and
   the lane's end removes only them. A sandboxed worker's worktree is a git
   worktree of the shell's main checkout, whose `.git` folder its sandbox reads
   and writes only where this worktree's commits go (the sandbox paragraph in
   `docs/01-getting-started.md`): it commits on its own branch, never into
   another lane's worktree, branch or index, nor the main checkout's.
2. `just delegate` with the pool's worker and model (`DELEGATE_WAIT=1`, the
   machine's build cap) and the job's effort as `DELEGATE_EFFORT` (below).
3. No commit: STOP. Work left uncommitted, by a worker that stopped or was
   killed, or a lane that was stopped: kept as a `wip:` commit on the job's
   branch, never removed with the worktree. Two more refusals come before any
   rebase or gate, each one STOP line that keeps the worktree for the desk:
   - `STOP: the worker named commit <id>, which this repository does not hold`:
     the worker's output (`<job>.out`) names a commit, as `commit <hex>` or
     git's `[<branch> <hex>]`, that `git cat-file -e <id>^{commit}` does not
     find. A hash in a URL or a test name is not read as a claim.
   - `STOP: the branch holds no commit beyond <main> (see <job>.out); worktree
     kept at <path>`: the worker's branch moved, yet `git rev-list --count
     <main>..<branch>` is 0, as when main moved during the run and the worker
     ended on a new branch at it, or moved its own branch onto it. A dirty tree
     is kept as a `wip:` commit on that branch first, and the line says so.

   `just fleet regate` refuses such a branch too, before its worktree:
   `STOP <branch>: the branch holds no commit beyond <main>; nothing to gate`.
4. Under the repository's lock: a rebase on main when main moved, then the gate.
   Red: STOP, the branch kept, and the line names `just fleet regate`. Before
   the gate each pinned reference checkout is read; one at another commit
   refuses the gate with a REF-DRIFT line, the branch kept (below).
5. Main moves by a fast-forward, and is read back: the lane says ACCEPTED only
   when main holds the gated commit, else STOP. `PUSH=publish` then runs
   `just publish`.
6. Whatever the end: the CPU-load helpers the job started (`yes`, `stress`;
   `LOAD_HELPERS`) are stopped by process id, found by the folder they were
   started in, their environment or their parent; the simulators and emulators
   the job booted are shut by the last lane to end; the last job on a mobile
   repository runs the devices hook (below); the worktree goes.

Before each gate (the lane's, the one after a rebase, regate's) whose environment
builds through sccache (`RUSTC_WRAPPER`, or `rustc-wrapper` in cargo's config, names
it), the lane checks the server on `SCCACHE_SERVER_PORT` (4226 by default): it must answer
`sccache --show-stats` within `SCCACHE_CHECK_SEC` (5 s), and the temp folder it was
started with (its `TMPDIR`, read with `ps -E` on macOS, `/proc/<pid>/environ` on Linux)
must still exist. A broken one is stopped and started again through
`just _sccache-stable`, the way `just delegate` starts it, outside any sandbox with
`TMPDIR=~/.cache/sccache-tmp`, and one line is written:
`SCCACHE-RESTART: <port> <reason>`. A healthy server is left alone. The check holds a
lock per port, since another repository's gate may use the same server, and stops only a
server no gate can build through.

The events a lane writes to `fleet.log`: START, STOP, READY, ACCEPTED, LANE DONE,
REF-DRIFT, REF-WRITE, SCCACHE-RESTART, PUSH-WARN, HELPERS-STOPPED, DEVICES-OFF; the dispatcher's: DISPATCH, REFUSED,
DAY-CAP, DISK-RESERVE; the system monitor's: HOT, COOL, DISK-LOW; the governor's: QUOTA-HOLD,
QUOTA-SPARE, QUOTA-STOP, QUOTA-OK, QUOTA-UNREAD; the refill's: REFILL. Each is the word after the date,
the time and the job: `2026-11-27 09:14 claude--basket STOP: gate red on ...`.

### Reference checkouts

A gate may read another repository checked out, and ignored, inside the main
checkout: a fork's conformance suite reads `target/refs/<upstream>`. A fresh worktree
lacks it, so the lane links each one in from the main checkout: a link, never a
copy, removed when the lane ends. A repository names its references in its
`.ai-backbone/project.toml`; one in a group or forks shell that carries no backbone
files of its own uses the shell's, under `[repos.<name>.fleet_refs]`:

```toml
[fleet_refs]
google-A2UI = "36725ee"     # a name alone is target/refs/<name>, pinned to a commit
"vendor/spec" = ""          # a path from the repository's root; "" links it with no pin
```

Without the table, every folder in `target/refs/` is linked, with no pin.

- **Read only.** The gate reads through the link and writes none of it. On macOS
  it runs under a Seatbelt profile that denies writes inside each linked
  reference. Where no such sandbox applies (Linux today), a file the gate wrote
  or changed in a reference is found after the gate, and the lane stops with
  `REF-WRITE: the gate wrote into the reference checkout <ref> (<file>); branch <b>
  kept for the desk, main not moved`.
- **Pinned.** Before each gate (the lane's, the one after a rebase, regate's) a
  pinned reference's `git -C <ref> rev-parse HEAD` is compared with its pin
  (7 to 40 hex digits, a prefix of the commit). At another commit the gate is
  refused with one line, `REF-DRIFT: <ref> pinned at <pin>, found <commit>; gate
  refused, branch <b> kept for the desk`, and the gate is recorded, so
  `just fleet regate <repo> <branch>` runs it once the reference is back at its
  pin. The lane never moves the reference checkout itself.

### Ports

Two lanes of one web repository start two dev servers, and their tests read one
fixed port: the second gate goes red on the first lane's server, not on its code.
A project names the environment variables its tests read a port from, in its
`.ai-backbone/project.toml`; a repository in a group or forks shell with no such
key uses the shell's `[repos.<name>]` table:

```toml
[fleet]                                  # the repository's own project.toml
ports = ["E2E_PORT", "VITE_PORT"]

[repos.web]                              # or the shell's, for repos/web
kind = "own"
fleet_ports = ["E2E_PORT", "VITE_PORT"]
```

- **Its own.** For each name a lane takes, when it starts, the lowest port in
  `PORT_RANGE` (`fleet.conf`, default `20000-29999`) that nothing listens on
  (what `lsof`, else `ss`, shows, and a connection tried on 127.0.0.1 and ::1)
  and no other live lane or regate holds. It records them in `ports/<job>` under
  its process id and exports each to the worker, the prepare command and every
  gate of the job. `<job>.log` says
  `PORT: E2E_PORT=20000, free and held for this job until it ends`.
- **Regate too.** `just fleet regate` takes ports of its own the same way: the
  lane's went when it ended, and the project's default may be another lane's.
- **Freed.** The record goes at the lane's end. A lane killed before its end
  leaves one, removed once its process is gone, by the next look at the running
  lanes (every dispatcher pass) or the next pick.
- **Names.** A name is an upper-case shell variable name (`A-Z`, `0-9`, `_`, no
  digit first) and none the shell, git or the fleet reads (`PATH`, `HOME`,
  `GIT_*`, `FLEET_*`, ...). Anything else is refused with one `PORT:` line in the
  job's log, and nothing is set for it. A range with no free port left stops the
  lane: `STOP: no free port in <low>-<high> for <name>`.
- **Nothing declared**, nothing set: the lane runs as it did before.

The project's own test setup reads the variables (a Vite config's `server.port`
from `VITE_PORT`, a Playwright config's `webServer.port` from `E2E_PORT`, each
with its old default when unset). The backbone declares no product's names:
declaring them is the product's step, or the desk's in its shell's
`[repos.<name>]` table.

## Effort

A job runs at its `effort=` line, else at its pool's `EFFORT_<pool>`, never above
`EFFORT_CEILING`, the level the project allows (the managing session's own). The
order is `low` < `medium` < `high` < `xhigh` < `max`: a job with `effort=max` under
a ceiling of `xhigh` runs at `xhigh`, and its log says so once. A value that is no
level is said once and ignored. The lane hands the level to `just delegate` as
`DELEGATE_EFFORT`; the claude worker runs `claude --effort <level>` (the levels
`claude --help` lists on 2.1.332). The other workers run at their own default.
With neither a line nor a default, no effort is passed.

## The quota governor

Every five minutes (`just fleet govern` by hand) it reads each pool's usage
through the pool's provider and writes how many of its jobs may start now. The
dispatcher starts at most the lower of the free slots and that allowance. The
governor never stops a running job; it only holds new starts back.

**Providers.** A provider is a command whose JSON the forecast reads:

| `PROVIDER_<pool>` | What it runs |
|---|---|
| `none`, or unset | nothing: the pool has no quota rule and is never held |
| `codexbar <id>` | `codexbar usage --provider <id> --json` (CodexBar, macOS) |
| `claude` | Claude Code's own usage meter, on any system Claude Code runs on: `claude -p /usage` refreshes it without a model call, then `~/.claude.json` (`$CLAUDE_CONFIG_DIR/.claude.json` when set) is read; a meter older than 20 minutes is no reading |

The forecast reads, from the first entry's `usage`, two windows with a
`usedPercent` and a `resetsAt`: the short one (about five hours) and the long
one (about a week). `WINDOWS_<pool>` names them, `primary secondary` by default;
`extra:<id>` takes one of `extraRateWindows`, `none` leaves one out. A provider
that fails, hangs past 120 seconds or prints no usage is a QUOTA-UNREAD line
once, and until it reads again the pool runs on its slots alone. Linux has no
provider yet; its pools run with `none`.

**The forecast.** Each reading is a sample: the time, each window's use and
reset, and how many of the pool's jobs run. For each window:

1. **Burn per job and minute**, measured over the samples of the same window:
   at least 10 and at most 60 minutes back for the short window, 60 to 360 for
   the long one, the use it gained divided by the minutes and by the jobs that
   ran on average. Without a measurement, the last one; without any,
   `QUOTA_RATE_SHORT` and `QUOTA_RATE_LONG`. The managing session's own burn
   is charged to the jobs, which errs on the side of fewer.
2. **Room:** 100 minus the use and `QUOTA_RESERVE` (kept for the managing
   session), minus what the running jobs will still burn (burn × jobs ×
   `QUOTA_TAIL_MIN`, or the minutes to the reset when fewer).
3. **New jobs:** room ÷ (burn × `QUOTA_JOB_MIN`, or the minutes to the reset).
4. **Even pace,** the long window only: at most `QUOTA_WEEK_PACE` × the jobs the
   rest of the window carries at once until its reset, minus those running.

The allowance is the lower window's. A window used past `QUOTA_HOLD_SHORT` or
`QUOTA_HOLD_LONG` percent holds the pool; past `QUOTA_STOP` it is QUOTA-STOP, the
last-resort line, and still nothing is stopped. Within `QUOTA_SPARE_MIN` minutes
of the short window's reset its hold percent does not apply: what is left above
the reserve would be lost at the reset, so the forecast may spend it
(QUOTA-SPARE). A held pool starts nothing until a reading gives room again.

**Lines.** On each change of state the governor writes one line to `fleet.log`:
`QUOTA-HOLD <pool> <reason>`, `QUOTA-SPARE <pool> <reason>`, `QUOTA-STOP <pool>
<reason>`, `QUOTA-OK <pool> <n> may start` when room comes back, and
`QUOTA-UNREAD <pool> <reason>`. `just fleet` shows each pool's state, how many
may start, both windows' use, reset, burn and room, and the reason.

## Refill

When a pool's queue runs low, a planner writes new jobs for it from the
project's own focus list. Off by default: `REFILL=on` in the config turns it on.

**When.** At the end of each pass the dispatcher starts a planner for the first
pool that is due, in the background, so the pass ends at once. A pool is due when:

- `REFILL` is `on`, and the pool is on (a `WORKER_<pool>`, `MAX_<pool>` above 0);
- its queue holds `REFILL_LOW` jobs or fewer (1);
- no planner started for it in the last `REFILL_EVERY_MIN` minutes (60), whatever
  that one wrote or whether it failed;
- the quota governor says neither STOP nor HOLD, the low line, for the pool, nor
  for `REFILL_QUOTA_POOL`, the pool whose quota the planner spends. A pool with
  no provider has no quota rule here either;
- no other planner runs: one at a time, on the whole machine.

None starts while the machine is hot. `just fleet refill <pool>` runs one now,
by the same rules, and says why not when it is not due.

**The prompt.** `refill-prompt.md` beside `fleet.conf` (`REFILL_PROMPT` names
another), which `just fleet init` copies from the backbone's
`.ai-backbone/examples/refill-prompt.md` for the project to fill in. Each time a
planner starts, the fleet fills its placeholders and leaves out the comment that
opens it:

| Placeholder | Filled with |
|---|---|
| `{{POOL}}`, `{{WORKER}}` | the pool whose queue is low, and its worker |
| `{{COUNT}}` | `REFILL_COUNT`, the most jobs to write (4) |
| `{{FOCUS}}` | `REFILL_FOCUS`, the project's ordered focus list, as written |
| `{{JOB_FORMAT}}` | the job file the fleet takes: its header lines, `---`, the task |
| `{{RULES}}` | what the fleet refuses, and the paths the pool may not touch |
| `{{STAGE}}`, `{{QUEUE}}`, `{{STARTED}}`, `{{PROJECT}}` | the staging folder, the pool's queue, the started jobs, the project |

**The planner.** `REFILL_PLANNER` is the command that runs it: the filled prompt
on its stdin, `FLEET_REFILL_PROMPT`, `FLEET_REFILL_STAGE`, `FLEET_REFILL_POOL` and
`FLEET_REFILL_COUNT` in its environment, the project as its folder. Empty, the
default runs the claude CLI headless (`claude -p`, the flags `claude --help` lists
on 2.1.332) in the staging folder, with `--tools Read,Glob,Grep,Write`, so it has
no Edit, no shell (so no git commit or push) and no Agent;
`--permission-mode acceptEdits` takes a write inside that folder, and
`--permission-prompts none` refuses anything that would ask, a write anywhere
else among them. `REFILL_MODEL` picks its model. A planner still running after
`REFILL_TIMEOUT_MIN` minutes (20) is stopped. The self-test replaces the planner
with a stand-in that writes fixed files, so no check calls a model.

**The checks.** Nothing the planner writes reaches the queue unchecked. Each file
in the staging folder is checked as the dispatcher checks a queued job, after its
own shape:

1. a plain `.job` file, with a `---` line;
2. header lines only `repo=`, `gate=`, `mode=`, `prio=` and `effort=`, and a task
   after `---`;
3. a gate that is not empty, a mode of `merge` or `keep`, a `repo=` that is an
   absolute path (or `~/`) to a git repository, none of the pool's `DENY_<pool>`
   in its path;
4. at most `REFILL_COUNT` taken; the rest are refused.

A good file moves into the pool's queue, named as the planner named it. Each other
one is moved to `jobs/refused/refill-<pool>--<file>`, never queued, with one line:
`REFILL <pool>: refused <file>: <reason>`. One line ends the refill:
`REFILL <pool>: done, <n> added`. A planner that failed or timed out is a line too,
and what it staged is still checked. No REFILL line wakes the event watcher.

## The system monitor

Every minute (`just fleet monitor` by hand) it reads three numbers and writes
`monitor.state`, which the dispatcher reads before it starts anything:

| Reading | macOS | Linux | Hot when |
|---|---|---|---|
| the 5-minute load average, and the CPUs | `sysctl -n vm.loadavg`, `getconf _NPROCESSORS_ONLN` | `/proc/loadavg`, `getconf _NPROCESSORS_ONLN` | above `LOAD_PER_CPU_MAX` a CPU (2) |
| free memory, in percent | `sysctl -n kern.memorystatus_level`, else `vm_stat`'s free, inactive and speculative pages | `MemAvailable` of `/proc/meminfo` | under `MEM_MIN_PCT` (10) |
| free disk of HOME, in GB | `df -Pk` | `df -Pk` | under `DISK_MIN_GB` (60) |

While the machine is hot, no new job starts; a running one is never stopped.
The monitor writes one `HOT <reasons>` line when it turns hot, not one a minute,
and one `COOL <readings>` line when it clears. A disk under `DISK_MIN_GB` also
writes `DISK-LOW: <n> GB free ...`, at most once in 30 minutes. A reading it cannot
take holds nothing back. Without the monitor's timer (its state older than three
minutes) the dispatcher takes one reading itself, so a pass run by hand is still
held on a full disk. `just fleet` shows the machine's line first: `calm` with
the readings, or `HOT` and why.

### The disk a running lane is still going to fill

Free disk alone came too late for Rust: each worktree lane of one repository
builds its own `target/` (about 60 GB), and a lane started a minute ago has not
written it yet. On 2026-11-28 three lanes took the disk from 79 to 53 GB in 40
minutes while every start had seen enough (backlog n-467806). So:

- When a lane ends, it measures its worktree's build folders with `du -sk` and
  keeps the largest size seen per repository in `build-peak` in `FLEET_HOME`
  (`<repo key> <KB>` a line). The peak only grows, and only a measurement is
  written: a lane with no build folder, or one that is a link, writes nothing.
  The build folders are `target/` when the repository has a `Cargo.toml`; for
  another stack, or a target elsewhere, `build_dirs = ["build", ".dart_tool"]`
  under `[fleet]` in the repository's `.ai-backbone/project.toml` names them
  instead (paths inside the worktree only).
- Before it starts a job of a repository with a peak, the dispatcher counts what
  the running lanes will still write: for each lane of a repository with a
  peak, that peak minus what its worktree's build folders hold now, never below
  zero. A lane started under two minutes ago with no worktree yet is making one
  and counts its whole peak; a lane whose worktree is gone counts nothing. The
  job starts only while free disk minus that minus its own repository's peak
  stays at `DISK_MIN_GB` or above. Otherwise it waits, untouched in the queue,
  as it does behind `MAX_PER_REPO`, and one `DISK-RESERVE: <job> waits: <free>
  GB free, <reserved> GB reserved ... <peak> GB for its own ... under
  DISK_MIN_GB=<floor>` line is written, at most every 30 minutes. A job of a
  repository with no peak starts as before. `DISK_MIN_GB=0` turns the
  reservation off with the floor.
- A lane's reading is cached a minute (`sizes/<job>`), `du` reads the build
  folders only, and no reading is taken under a lock a gate waits on: at the
  lane's end after it dropped the repository's lock, in the dispatcher under its
  own pass lock.
- `just fleet` shows the figure beside the free one (`disk 120 GB free, 110 GB
  reserved for running builds`) once a repository has a peak, and `just panel`
  adds it to its disk row (`disk_reserved_gb` in `--json`).

Lanes still build their own targets; sharing one target per profile between the
lanes of a repository is the other half of the note and waits on the maintainer.

## The event watcher

`just fleet-watch` (or `just fleet watch`) waits for the next line in
`fleet.log` a managing session must see, prints it and exits, so a session that
runs it in the background is woken by its end. These events wake it:

STOP, READY, LANE DONE, PUSH-WARN, QUOTA-STOP, QUOTA-SPARE, QUOTA-HOLD, DISK-LOW,
and WATCH, a line of a watcher of the project's own.

Every other event is informational and wakes nothing: START, ACCEPTED, DISPATCH, DISK-RESERVE,
QUOTA-OK, QUOTA-UNREAD, HOT, COOL, DEVICES-OFF, REFILL (a refused staged job too). The watcher
starts from the log's size when it starts, so an older line never wakes it, and
it reads only whole lines. It matches the event word at its place (after the
date, the time and the job), so a task title that holds the word STOP is not a
stop. It never reads a process list, so it cannot match its own command line
(backlog note n-8e0eb9).

## The panel

`just panel` is the screen the maintainer
reads when they ask for the admin table: the same short markdown tables every
time, in `brain_lang` (Turkish headings when it is `tr`, English otherwise),
about 40 lines. Each list is capped and says how many more there are; when the
page would pass 40 lines, the blank lines between sections go.

| Section | What it reads |
|---|---|
| Lanes | the running lanes (`run/<job>` with a live PID): the job's `Title:`, pool, repository, time running |
| Up next | each pool: running of `MAX`, queued, the first five in the dispatcher's order, a priority job marked ★ |
| Limits | each pool with a provider: its `quota/<pool>.state` (state, the 5-hour and the weekly window's share left and when each resets, how many jobs may start now); the disk (`monitor.state`, else measured) against `DISK_MIN_GB`; the machine, HOT or COOL |
| Waiting for your approval | specs whose front matter says `status: draft` (`docs/specs/`, and `repos/*/docs/specs/` in a group shell); brain notes whose `status:` is `karar-bekliyor`, `decision` or `needs-decision`; open backlog lines that say "karar bekliyor" or "decision waits" |
| Waiting for you | the open items of `brain/owner-tasks.md` (a ticked `- [x]` is left out); its plain lines when it has no list; nothing when it is missing |
| Last 24 hours | `fleet.log`: how many jobs were ACCEPTED and how many STOPped, and the newest eight by their title |
| Suggestion | one line, the first that applies: a hot machine, a disk under 1.5 times its floor, a pool the quota holds, an empty queue (REFILL off), three or more jobs waiting on one repository past `MAX_PER_REPO`, jobs stopped in the last day, something waiting for approval, the first owner task |

If `FLEET_CONF` (by default `.ai-backbone/fleet.conf`) is missing or does not load, the panel
still checks `$FLEET_HOME/run` (by default `~/.cache/ai-backbone/fleet/run`)
for live lanes. It names both paths and omits queues, quota, machine and
history. In JSON, live lanes count as a fleet, with `queues` and `last_24h`
set to `null` until a config is available.
`just panel --json` prints the same as one object (`lanes`, `queues`,
`limits`, `approvals`, `owner_tasks`, `last_24h`, `suggestion`, `extra`).
A project adds sections of its own with a `panel-extra` recipe in its
`Justfile`: its output goes at the end, and into `extra`.

## Mobile devices

A mobile project's tests boot simulators and emulators and leave them up for the
next test. `MOBILE_REPOS` lists those repositories by folder name. When the last
running job on one of them ends, its lane runs `DEVICES_OFF_CMD`, and without one:

- `xcrun simctl shutdown all` on macOS, when `xcrun` is there;
- `adb -s <serial> emu kill` for each running emulator, when `adb` is there.

A missing tool is skipped without a word. Nothing runs while another job on a
mobile repository still runs; a job on another repository does not count. The
lane writes `DEVICES-OFF` when it shut something down. Apart from this hook, the
last lane to end shuts the simulators and emulators its jobs booted, whatever
the repository.

## The desk

A managing session that runs the fleet, and writes no product code itself, is
the desk. The skill `.agents/skills/desk/SKILL.md` says in plain English what it
does: reads `just fleet` and the logs, waits on `just fleet-watch`, handles each
event that wakes it, checks a branch before accepting it, and writes a dated
hand-off into the journal at half context.

The skill reaches every project, and is off until the project turns it on:
`DESK=on` in `fleet.conf`, then `just sync-rules`. On, sync-rules copies it
into `.claude/skills/desk/` and records it in `.claude/skills/.ai-backbone-owned`,
like the other skills, and says `desk skill on`. Off (the default in the
example), no copy is made, and a copy sync-rules made earlier is removed. The
commit check names a copy that is missing or left over.

## The config

A shell file the dispatcher reads on every pass; the example in the backbone
(`.ai-backbone/examples/fleet.conf`) explains each line.

| Key | Meaning |
|---|---|
| `POOLS` | the pools, by name (lowercase letters, digits, `_`) |
| `WORKER_<pool>`, `MODEL_<pool>` | the worker `just delegate` runs and its model |
| `MAX_<pool>`, `DAY_MAX_<pool>` | jobs at once (0: off) and starts a day |
| `EFFORT_<pool>`, `EFFORT_CEILING` | a pool's default effort, and the level no job goes above |
| `PROVIDER_<pool>`, `WINDOWS_<pool>` | where the governor reads the pool's usage, and which two windows |
| `QUOTA_HOLD_SHORT`, `QUOTA_HOLD_LONG` | percent used of a window from which no new job starts (80) |
| `QUOTA_STOP` | the last-resort percent: a QUOTA-STOP line, nothing stopped (95) |
| `QUOTA_RESERVE` | percent of each window kept for the managing session (15) |
| `QUOTA_WEEK_PACE` | how many times its even pace the long window may burn (1.2) |
| `QUOTA_SPARE_MIN` | minutes before the short reset when what would be lost may be used (45) |
| `QUOTA_JOB_MIN`, `QUOTA_TAIL_MIN` | minutes a new job, and a running one, is expected to burn (60, 30) |
| `QUOTA_RATE_SHORT`, `QUOTA_RATE_LONG` | percent a job burns a minute until measured (0.25, 0.005) |
| `DENY_<pool>` | path fragments that pool may not touch |
| `MAX_PER_REPO`, `SERIAL_REPOS` | jobs at once on one repository |
| `DISK_MIN_GB`, `LOAD_PER_CPU_MAX`, `MEM_MIN_PCT` | when the machine is hot: free disk in GB (60), the 5-minute load a CPU (2), percent of memory free (10); `DISK_MIN_GB` is also the floor the running lanes' builds are reserved against (above; 0 turns both off) |
| `STAGGER_SEC`, `BUILD_CAP` | seconds between starts, cargo builds at once (workers and gates together) |
| `MOBILE_REPOS`, `DEVICES_OFF_CMD` | the mobile repositories, and the command the last job on one runs (empty: the defaults above) |
| `PUSH` | `publish` runs `just publish` after an accept; `off` (default) does not |
| `TASK_RULES` | a paragraph added to every task |
| `REFILL` | `on` lets the dispatcher run the refill planner; `off` (default) never |
| `REFILL_EVERY_MIN`, `REFILL_COUNT`, `REFILL_LOW` | minutes between two planners for a pool (60), jobs a planner may add (4), the queue length that is low (1) |
| `REFILL_FOCUS` | the project's ordered focus list, plain text: the only source of new jobs |
| `REFILL_PROMPT`, `REFILL_PLANNER`, `REFILL_MODEL` | the prompt template (empty: `refill-prompt.md` beside the config), the command that runs the planner (empty: the claude CLI), its model |
| `REFILL_QUOTA_POOL`, `REFILL_TIMEOUT_MIN` | the pool whose quota the planner spends, and the minutes after which a planner is stopped (20) |
| `WATCHERS` | the project's own watchers, `<name> <seconds> <command>` a line (above) |
| `DESK` | `on` lets `just sync-rules` copy the desk skill for Claude Code; `off` (default) leaves it out (above) |
| `LOG_DIR` | where the logs go, when not `brain/logs/fleet/` |
| `fleet_prepare` | a function: the command a repository needs in a fresh worktree |

## Lessons the code keeps

Each has a check in `.ai-backbone/fleet-test.sh`:

- An empty gate is refused by the dispatcher, the lane and regate.
- A worktree never shares the main checkout's `node_modules`: one gate's
  `npm ci` through a shared link emptied it under every other job.
- A worktree's `node_modules` follows its own lockfile: after main gained a
  dependency, every lane cloned main's stale folder and its gate failed with
  "Cannot find package" until someone reinstalled main (2026-11-27).
- A reference checkout pinned by commit is checked before the gate: google/A2UI,
  pinned at 36725ee, had drifted to 496df0e in `target/refs`, and conformance
  ran against the wrong upstream and went red on main (2026-11-27).
- A lane says ACCEPTED only after main really holds the gated branch.
- A lane writes its log file first; a terminal that is gone costs it nothing.
- A wait reads a process id from a file. `pgrep -f <script>` run from a wrapper
  matches the wrapper's own command line and waits forever.
- The event watcher reads the log from the byte it started at and matches the
  event word at its place in the line: matched anywhere, an old line or a task
  title holding STOP would wake a session for nothing, and like the wait it
  never reads a process list.
- A hot machine only holds new starts back, as the quota governor does.
- A start reserves the disk the running lanes' builds will still write: free
  disk alone let three Rust lanes start minutes apart and fill 26 GB before the
  monitor saw it (2026-11-28; the checks are in `.ai-backbone/fleet-disk-test.sh`,
  `just self-test-lane fleetdisk`).
- The lanes run `bin/fleet.sh`, installed as a new file renamed into place: bash
  reads a script while it runs it, and a file rewritten under it runs the new
  text from the old offset.
- The quota governor never stops a running job: a forecast that once stopped
  workers at a threshold cut their work off mid-task, so the limit now only
  holds new starts back, and QUOTA-STOP is a line, not a kill.
- A planner never writes the queue: it writes into a staging folder, and every
  file there is checked like a queued job before it moves in, so a job with no
  gate or on a closed path that a planner made up is refused, never run.
- A running lane holds the machine awake. On 2026-11-26 a Mac on AC power slept
  after one idle minute and a night's lanes froze for eight hours, because only
  the managing session's own turn held it awake.
