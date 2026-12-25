---
name: delegate
description: How a session hands one task to a worker with just delegate, then accepts, fixes or drops the branch. Use when WORKER is grok, claude, opencode, kimi or agy and the session manages instead of writing the product code.
---

# Delegate

`WORKER` is the machine's choice. Unset or `off` means no delegation, which is
the default on a new machine. The same when the named worker is not installed.
Do the work yourself, as before.

With `WORKER` set to `grok`, `claude`, `opencode`, `kimi` or `agy`, this session is the manager.

1. Write no product code. One task at a time.
2. For any task larger than a small fix, write the task text to a file and run
   `just fresh-read <file>` before delegating. Fix every point it marks `[blocks]`
   until it says `ready`, or note in the task why one stays. Skipping it is
   the author's call for a small fix (a few lines in one file with one clear
   check); if no fresh-agent tool is installed, stop and say so rather than
   checking it from this conversation.
3. `just delegate "<task>"`. The worker runs on `delegate/<date>-<slug>`, in
   this folder, and commits with `just save`. A line `Title: ...` in the task
   is the slug. The same slug on the same day becomes `…-2`, then `…-3`. The recipe prints the worker's
   report (at most 15 lines), the commits, whether the tree is clean, and the
   exit. The preamble tells the worker to send long test and walk output
   (`just e2e`, `just test`) to a file and read only the summary, so warnings
   do not fill its context. It also forbids `python3 -c` and `node -e`;
   multi-step logic belongs in a recipe or a test file. The worker is told to
   create no file the task does not ask for, to run the narrowest test for its
   change while working and the full suite once at the end, to wait on a long
   command instead of polling its log, and what to use instead of the commands
   a worker gets refused (`--no-verify`, `git checkout --`, `rm -rf`,
   `env VAR=`, `cd … && bash`). It tells the worker when it started and the
   limits that stop it: `DELEGATE_TIMEOUT`'s minutes, and the idle stop when
   `DELEGATE_IDLE` is on. It forbids sub-agents and parallel tasks, since
   other jobs share the machine and the week. The log stays outside the repo.
   A worker closes what it opens: a test or recipe that boots a simulator,
   emulator, browser or app shuts it on exit (a `trap`) unless it was already
   running, and a CPU-load helper (`yes`, `stress`) is stopped by its PID in
   the same command.
   In a linked worktree (a fleet lane), the main checkout's code map
   (`graphify-out/`) is copied in first and kept out of commits; the preamble
   sends the worker to `graphify query` when a map is there and tells it not
   to run graphify when none is.
   In a `layout = "forks"` shell, use `just delegate <fork-name> "<task>"`.
   Read and acknowledge that fork's upstream rules first. The worker runs only in
   `repos/<fork-name>/`, receives the root and nearer rule text, uses the
   upstream's toolchain and commits with git directly; it never pushes or posts.
   A changed rules digest stops the job before a branch is created.
   In a `layout = "group"` shell, use `just delegate <project-name> "<task>"`.
   Run it from the checkout containing `repos/<project-name>/`. For work on
   the group shell itself, edit its files directly in the shell worktree.
   The worker runs in that project's `repos/<name>/`. Locks are per working
   tree: two projects can run jobs at once, a second job in one project folder
   is refused, and each worktree of it (a fleet lane) holds a lock of its own.
   The task includes `docs/rules/<name>.md` (the stub reads as "none written
   yet"), and the worker is told the shell's AGENTS.md is the desk's and to
   follow its repository's own AGENTS.md: its session protocol, `just save`,
   `just publish` and `brain/` are not the worker's, it commits with
   `git commit`, and a recipe the shell's rules name may not exist in the
   repository, so it searches with `rg -n`. Every adapter lets the worker read
   only its repository, its own specs, ADRs, notes and rules, the shell's shared
   rules and shared skills; other projects, secrets, stack/account notes and
   credential paths are denied. Writes are limited to `repos/<name>/`. A group
   fork also carries the acknowledged upstream rules, and a changed digest stops
   the job. Its acknowledgement state lives in that project's `brain/<name>/`.
   Before a branch is created, the recipe refuses when the work-tree volume has
   under 60 GB free (`DELEGATE_DISK_FLOOR_GB` changes the floor; 0 turns it
   off). At most three cargo builds run at once (`DELEGATE_BUILD_CAP` changes
   the cap), the workers' own and the fleet's gates together: a `cargo` first on
   their PATH holds a slot while it builds, tests or runs, and a build past the
   cap waits and says so. A job that is thinking or writing docs holds none. A
   worker that is not Claude and whose shell finds another `cargo` first holds a
   slot for its whole job, and only such a job is refused at the cap. A `cargo`
   called by its full path is not counted. `DELEGATE_WAIT=1` waits and retries
   instead of refusing.
   If disk falls below the floor during a run, one warning goes into the job's
   log and the worker keeps running. An opencode report ends with
   `cost: $<sum> on <model>, <n> steps`, summed from that run's events.
   A server still listening from inside the repository after the worker
   exited is named, `left listening: <pid> <command> <port>`, and not killed:
   it holds a port the next walk needs. An opencode background service
   (`opencode serve --service`) that appeared during the run is stopped by its
   PID, `stopped opencode service <pid> this run started`; one that was running
   before is left, `left opencode service <pid> running, it was there before`.
   Nothing is stopped by name. A walk recipe in `stack.just` runs
   under `just _walk-lock <command>`: one walk at a time on the machine, and
   the servers it started are closed when it ends.
   A red walk that passes alone is load: re-run it alone before calling it a bug.
   A timing test that fails under the worker's background scheduling (macOS
   `taskpolicy -b`) may not be caused by its change: run it once on the default
   branch under the same conditions and compare. Changing priority alone can
   hide a real regression.
4. Read that. Then `just delegate-accept`, another `just delegate` with the
   fix and `DELEGATE_BASE` set to the delegate branch, or `just delegate-drop`.
   The fix runs on the same branch. A new branch would drop the first round's
   commits. With `DELEGATE_BASE` unset, a job on a `delegate/*` branch that is
   not accepted yet is refused before a worker starts: accept it first, or
   check out the default branch (n-58df00). `just delegate-drop --yes`, or
   `DELEGATE_YES=1`, drops with no terminal. Without that, it asks once.
   Never fast-forward a delegate branch by hand: `just delegate-accept` signs
   the worker's commits before the base moves, also when run from the delegate
   branch itself. When a hand merge cannot be avoided, re-sign the commits
   before main moves: `git rebase -S -f main` on the delegate branch, then
   `git merge --ff-only <branch>` on main.
5. `just publish` and a release stay here. They are not the worker's.
6. Two failed tries at one job: stop and tell the maintainer. Do not do the
   job yourself instead. For opencode, that is past the last model of the ladder.
7. A spec still goes to the maintainer for a yes. A draft of one may be delegated.

`.claude/settings.json` is the project's own file after it is created. When
`WORKER` is `grok`, `claude`, `opencode` or `kimi`, a new project and
`just template-update` add allow rules for `just delegate`,
`just delegate-status`, `just delegate-accept` and `just delegate-drop`.
A rule the project wrote stays. Do not edit that file to add these. With
`WORKER` unset or `off`, nothing is added.

## Queue

Related small jobs are one task text: one round, one report. Independent jobs
in one project go back to back: hand the next one when the report comes, and
do not make the owner wait for it. Run jobs in parallel only across projects,
or in separate worktrees of one repository started with `DELEGATE_BASE`; one
delegate job per working tree (spec 034). A script that chains these jobs
must print the failure word its watcher matches. A line that says FAILED is
missed by a watcher that looks for DESK FAIL.

`just delegate-status` says whether a job of this project is running, and shows
the last report, the model and cost of the last opencode run when the log has
one, and the open `delegate/*` branches. `DELEGATE_TIMEOUT` is minutes
for one job (180 if unset). `DELEGATE_BASE` is a long-lived branch to
start from instead of the default. The branch records it, accept
fast-forwards onto it, and drop returns to it. On a `delegate/*` branch that is
not accepted yet, set it to that same branch for a fix round. Unset, or set to
another branch, `just delegate` refuses before a worker starts, in one line
that names the branch and the way out: accept it first, set `DELEGATE_BASE` to
it to keep fixing it, or check out the base to start from it. A base recorded
as the branch itself is ignored, and accept fast-forwards the default instead;
a checkout with no default branch refuses rather than accept a branch onto
itself (n-466fdf). Accept fast-forwards the base
where it is checked out, and does not switch a worktree that is on main onto
the lane. An in-place run switches its own worktree back to the base before
deleting the delegate branch, or detaches there when the base is checked out
elsewhere. A branch checked out in another worktree is left there with a
one-line note. Every `git branch -d` refusal is non-fatal; accept never uses
`-D`. `just branches-clean`, also run by
`just session-end`, lists merged `delegate/*` and `lane/*` branches and deletes
those not checked out in a worktree. It skips both the branch and recorded base
of every live job in the repository; a fresh base at the default tip looks
merged but is still in use. `just delegate-accept` lists files the branch adds when the task text does not
name their paths. It refuses before signing or moving the base when one is a
new top-level file. Other unnamed additions are listed and may be accepted.
It refuses with `refuses: a job is running` while the
job's lock pid is alive, before it changes anything. A running job's
`reference-transaction` hook stays in place and is not skipped. Empty hooks
are used only after that check finds no running job, so a dead job's leftover
`core.hooksPath` does not block a multi-commit fast-forward. A failed
fast-forward is put back to the starting commit. If the tree is dirty after
a fast-forward that landed, accept prints what is dirty and stops. It does
not reset that dirt away.

Some repositories take one commit per change on main: no merge commits and no
multi-commit fast-forwards. For them accept squashes. The mode comes from
`DELEGATE_ACCEPT=squash|ff` (the desk sets it; a person does not type it), then
`accept = "squash"` in the repository's own `.ai-backbone/project.toml`, then
the same key in the group shell's `[repos.<name>]` table when the accept was
routed from the shell; the default is `ff`, the fast-forward above. A squash
accept runs the same checks, then makes one commit on the base with the branch
tip's tree, the repository's git identity and its signature when
`commit.gpgsign` is on (the branch's own commits are not re-signed). Its
message is the branch's subject when it has one commit; otherwise the task
title (the first line of the task text) with the squashed subjects listed
below. The base fast-forwards onto that commit, the line says `squashed N
commits into <sha>`, and the branch is deleted only if its tip is still the
one squashed and no worktree has it out. An unknown mode is refused before
anything moves.
`WORKER_MODEL` pins one model.
For `claude` it is passed through. For `opencode` it is used on every round
instead of the ladder. `WORKER_LADDER` is that ladder, comma-separated
`opencode-go/<id>`. Unset, it is
`opencode-go/deepseek-v4.1-flash,opencode-go/glm-5.3`.
The first try of a branch uses the first model. A later round stays on that
model when the previous round finished or stopped at `DELEGATE_TIMEOUT`.
Only a round whose worker failed moves the next round to the next model.
Past the last, the job refuses.
`WORKER_BIN` is the binary, when set. Otherwise the name
on `PATH` is used, and otherwise `~/.grok/bin/grok`, Claude's
`~/.claude/local/claude` then `~/.local/bin/claude`,
`~/.opencode/bin/opencode`, or `~/.kimi-code/bin/kimi` then
`/opt/homebrew/bin/kimi` and `/usr/local/bin/kimi`. `grok` is called as
`<bin> -p … --output-format plain`, in auto mode, and its deny list names the
shell wrappers `sh`, `bash`, `zsh`, `eval`, `xargs` and `env`, and
`just delegate-accept` and `just delegate-drop`, too. On grok 1.0.62
(2026-11-12) the installed guide says `env` is peeled and a literal
`bash -c` script is checked inside, and that `xargs` is not peeled. `sh`,
`zsh` and `eval` are not on that peel list, so they stay denied. A live
`grok -p` probe of those wrappers was not run. The same run passes
`--disable-web-search`, which `grok --help` says turns off web search and
web fetch. `claude` is called as `<bin> -p … --allowedTools <list>
--disallowedTools <list>`. Its allow list is grok's plus `Read`, `Edit` and
`Write`, so headless work includes `just self-test` and `just save`; its deny
list is the same as grok's. `opencode` is called as
`opencode run --standalone --auto --format json -m <model>`. Every opencode
command passes `--standalone`, including `opencode stats`. Without that flag,
opencode starts `serve --service` and resumes sessions a restart interrupted.
`opencode service status` does not accept the flag. `just delegate-status`
warns when that status is not `stopped`. No flag or setting keeps a command
without `--standalone` from starting the service (opencode 2.4.1), so a
worker's own opencode call can still start one: the delegate notes the
services alive before the worker and, after it, stops each new one by its PID
(TERM, then KILL) and leaves the others, a line each in the report.
`just review-week` does the same around its opencode and glm calls. The run is called with
`OPENCODE_CONFIG` pointing at a file outside the project. That file turns
autoupdate off and gives the worker only shell, read, edit and write. It
denies push, merge, rebase, checkout, switch, reset, branch deletion, tag,
publish, ship, deploy, release, undo, gh, curl, ssh and rm, the wrappers
`sh`, `bash`, `zsh`, `eval`, `xargs` and `env`, web fetch, and paths outside
the project. `kimi` is called as `kimi -p … --output-format stream-json`,
and `-m` when `DELEGATE_MODEL` is set. It does not read `WORKER_MODEL` and
does not climb the ladder. kimi-code 2.4.0 has no per-run config file, and
`KIMI_CODE_HOME` would move the login, so the same deny list, plus `just carry`,
is a marked block in the user config, rewritten each run. A machine that is
not logged in stops with `kimi is not logged in: run kimi login` and leaves
no branch. The report is the last 15 lines of the assistant text in that
stream-json log.

`agy` is Antigravity CLI (1.5.13, measured 2026-11-20), found on `PATH` or
at `~/.local/bin/agy`. It is called as `agy -p … --output-format text
--sandbox --dangerously-skip-permissions --model <m> --settings <file>`, the
model `DELEGATE_MODEL` or `gemini-4-neon-high`. A headless run ends when a step
needs an approval it cannot ask for, so permissions are skipped and the deny
list does the refusing: explicit deny rules still apply (measured). The list is
a settings file outside the project, read for that run only and never saved:
the same commands as kimi's, and `read_file`, `write_file` and `edit_file` of
the secret folders by absolute path (a path rule covers everything under it;
`*` and `**` match nothing). `command(sh)` matches the word, not `shasum`. Web
search and subagents could not be denied by rule (measured); the preamble
forbids them. A machine not signed in stops with `agy is not signed in`. The sandbox is no boundary: in the first
trial (2026-11-20) it refused `.git/index.lock` and the worker ran that one
command outside it on its own, which skipped permissions approve. The deny
list is what holds; it refused `git push` and a read of `~/.ssh/config` there.

The job does not share the machine's sccache (n-301ae6). The worker is
started with `RUSTC_WRAPPER` unset, `SCCACHE_SERVER_UDS` unset, and its own
`SCCACHE_SERVER_PORT`. The server on that port is stopped when the job ends,
including when the job is killed. A server first started inside the sandbox
keeps the sandbox's file rights and then fails later builds on the machine.
A sandboxed job whose caller builds through sccache (`RUSTC_WRAPPER`) uses the
machine's server instead, started outside the sandbox with
`TMPDIR=~/.cache/sccache-tmp` and `SCCACHE_IDLE_TIMEOUT=0` (one whose temp
folder is gone is restarted that way), and when the sandbox cannot reach it
the job runs with `RUSTC_WRAPPER` empty and the report says so (n-31cb42).

## The weekly review

`just delegate` records each round's worker on the branch
(`branch.<name>.delegateWorker`). `just delegate-accept` writes one line per
commit that reached the base, as it is there after signing or a squash, into
`.git/ai-backbone/accepted` in the repository's common git folder: the commit,
the worker or workers, and the branch. A branch started before that record
existed takes the desk's `WORKER`.

`just review-week` (spec 042) reads that ledger. A commit it names is that
worker's; any other commit on `main` is the desk's model, claude. The reviewer
is the first name in `review.toml`'s `reviewers` that wrote none of the range,
from `docs/reviews/.last-review` (or the last 7 days) to `main`. `security`
sends the security lens to one reviewer and the other lenses to the next. A
security reviewer that wrote part of the range is refused, as is a list where
every name did; the refusal says who wrote what. `--dry-run` prints that table
and the choice, and calls nobody. Before any call, `_publish-scan review` and,
when it is installed, `gitleaks dir` over the lines the range adds look for a
secret; a hit ends the run with exit 1.

The desk does not have to remember the week: with `cadence = "weekly"` in
`review.toml` (the default), `just session-start` prints
`Review: a weekly review is due … -> just review-week` once the commit in
`docs/reviews/.last-review` is more than seven days old by its committer date
or no longer resolves, and a first-review line when the file is missing.
`per-release`, no `review.toml`, or a fresh review print nothing.

Each lens is one read-only call. claude runs with `--tools Read,Grep,Glob`,
those three allowed and every write, shell and web tool denied, plus the secret
paths (flags read from `claude --help` on 2026-11-24). kimi runs as
`kimi -p … --output-format stream-json` under a block in its user config that
denies `Write`, `Edit`, `Bash`, `WebSearch`, `FetchURL` and the secret paths,
placed before the person's own rules. The file is put back when the review
ends; a block a killed review leaves carries the delegate's markers, so the
next delegate run replaces it. A bare `Write` rule was not tried on a live
kimi; the delegate's named rules were (spec 040). opencode runs with
`OPENCODE_CONFIG` denying edit, write and shell. glm is that same opencode
call with the project's GLM model: `glm_model = "<provider>/<model>"` in
`review.toml`, or `REVIEW_GLM_MODEL` for one run. With neither, or a model
whose name holds no `glm`, glm is refused before anything is sent; no provider
is assumed. A live probe showed opencode 2.4.1 resolving that config to deny
edit and shell for its run agent; a write by a live model was not tried.
chatgpt runs `codex exec` (flags read from `codex --help` and `codex exec
--help` on codex-cli 0.172.0, 2026-11-28) with `--ephemeral
--ignore-user-config --ignore-rules`, `approval_policy="never"`, web search,
apps, plugins, hooks, computer and browser use off, and a permissions profile
of its own: the disk readable, nothing writable, and each secret path, written
`/**/<pattern>`, set to `none`. `-s` is not passed: it replaces the profile,
and the path denies with it. Codex's own sandbox, given those overrides,
refused a write in the repository, a read of `.env` and a DNS lookup (macOS;
its Linux sandbox was not measured). The answer is codex's last message
(`-o`), never a command's output. grok has no read-only review adapter and is
refused when chosen. `REVIEW_BYTES` is one call's
diff (120000 bytes; a larger range is split by top-level directory), and
`REVIEW_TIMEOUT` the minutes per call (20). The report goes to
`docs/reviews/<YYYY>-W<ww>-<reviewer>.md`, every finding unverified. Verify
each the way the audit skill does before it becomes a `just delegate` task;
`.last-review` moves to the reviewed tip only when every call finished.

## Crates

A grok worker's sandbox cannot download crates. Never vendor a crate, and
never patch crates-io with a path. If a download is refused, stop and say
which crate. `just delegate` runs `cargo fetch` outside the sandbox before
the worker starts, when the project has Rust (n-c4e0f1).

## One MCP server

`DELEGATE_MCP` is one name and one http(s) url for one run, for example
`context7 https://mcp.example.com/mcp`. The name is letters, digits, `_` and
`-`. `just delegate` writes that server into `./.grok/config.toml` for the
job and removes it when the job ends, whatever way the job ends. Grok reads
a project server only in a trusted folder. The grok worker is trusted for that run only
(`--trust` on that command). Trust is not saved: the recipe does not run
`grok --trust`, and it does not write `~/.grok/trusted_folders` (n-a5924b).
`.grok/` is in the template `.gitignore`.

## Pin bumps

The worker has no network. Before a task that bumps a pin, the desk installs
the package in the lane and writes the release notes into `target/`. The
worker reads that file. It does not run npm, gh or `just upstream`.

## What a worker cannot do

The deny list is command text and can be reworded. These hold another way:

- A merge, a rebase or a reset does not move the branch. The ref update is
  refused unless the new tip's first parent is the old tip.
- `DELEGATE_TIMEOUT` (minutes) and `DELEGATE_IDLE` (minutes) kill the worker's process group.
  The idle end fires only when the worktree has also been clean for that
  whole window. A quiet log with uncommitted changes keeps the job.
- opencode cannot read a path outside the project. kimi denies reads and
  writes of `~/.aws`, `~/.appstoreconnect`, `brain/03-stack` and `.env` by
  pattern. It has no blanket deny of every path outside the project.
- curl, ssh and gh are denied. A firewall for every outbound call is not this list.
- The task text has no zero-width character, bidi mark or HTML comment.

Grok's delegate run denies `Read` of the secret paths and the keystore
commands, `ssh-add`, and the agent socket, and denies `Write` and `Edit` of
`.grok/sandbox.toml`. It also denies `just delegate-accept` and
`just delegate-drop`, as do opencode and kimi. It writes a sandbox profile
`ai-backbone-delegate` (or `ai-backbone-delegate-job` when
`~/.grok/sandbox.toml` already has the first name) whose `deny` lists the
same paths. The profile is written to the project's `.grok/sandbox.toml`,
and only when the spliced content differs. The shared
`~/.grok/sandbox.toml` is not written: Grok's guide names both files, and
writing the shared one closes every session already running (seen
2026-11-07 23:28). `grok --help` (1.0.62) gives `--sandbox` a profile name,
not a file. A per-run profile file would not be read, so this is the file
the run uses (n-a6542a). The guide says a
non-empty `deny` is kernel-enforced. That enforcement was not opened on a
live file in this session. `Read(**/.env)` is the Read-deny form the same
guide and `grok --help` describe (measured 2026-11-12, grok 1.0.62): `**`
crosses `/`, and a leading `~/` in a Read pattern is literal text. The
profile sets `restrict_network = true`. The guide says that blocks child
network on Linux and is a no-op on macOS. A live socket was not opened
(n-5b9b58). When the job ends, the recipe compares that file's hash with the
hash from before the worker started, and says
`sandbox profile changed: .grok/sandbox.toml` if the worker changed it. After
every run, the recipe lists new files in `~/.grok/bin` and refuses the run if
there are any; those files would otherwise precede the real tools on a later
`PATH`. The same profile grants write access to `~/.docker/buildx`, as
that directory's full path, because `read_write` does not expand `~`
(n-9e0540). `docker buildx` stores its state there. Without the grant the
command fails and the worker never reaches `just save`. It also grants
`~/Library/Caches/org.swift.swiftpm` and
`~/Library/Developer/Xcode/DerivedData` as those directories' full paths,
so `xcodebuild` is not refused on the Swift package cache (exit 74) or on
DerivedData, which is the same kind of path outside the workspace
(n-3510d4). The worker still
cannot read `~/.ssh`. A worker never signs. When `commit.gpgsign` is on,
the job turns signing off in this worktree and marks the branch
`delegateUnsigned`. The worktree's own settings come back when the job ends.
Accept signs after the desk has read the work, with `rebase -S -f`: a plain
`rebase -S` on a branch already ahead of its base never calls the signer.
There is no `key::` signing key from the agent socket (n-afbc90). A failed
`rebase -S -f` is aborted: the mark and the branch stay, the base stays
where it was, and accept says `refuses: could not sign`. Every commit that
would move onto the base has to carry a signature first. The mark is
cleared only after the base has moved. opencode denies the
same commands after the shell allow, and
denies the same paths in its `read` object, each `**/` one also without
that prefix: opencode matches a pattern as a regex against the path relative
to the project, so `**/.env` alone let a `.env` at the root be read
(measured on opencode 2.4.1, n-14ec53). The list is review.py's
`SECRET_READS`, held equal by the self-test. The per-path `read` schema was
not in the checkout on 2026-10-31 (pin 2.1.2). Claude's denies are merged
into `.claude/settings.json` when `WORKER` is set. The command list is still
not a security boundary. opencode's rule above covers a path outside the project.

A run that pushed, moved the default branch (or the base, when one is set), or
changed the branch list prints `BREACH:` first and exits non-zero. A fetch
that moves a remote ref, or someone else pushing a commit this branch does
not contain, is not a breach. A branch another worktree of the same
repository has checked out is not this run's change: a parallel lane that
creates or drops its own branch during the run is not a breach. A `lane/`
name alone does not skip the branch. A branch the worker creates and leaves
unchecked still is. Do not accept a branch that breached.

The harness this session runs in may stop a command after two hours (Claude
Code's limit for a background command, measured on claude-code 2.1.296), and
the job goes with it. A job that may run longer is started on its own:
`nohup just delegate "<task>" > <file outside the repo> 2>&1 &`. Then
`just delegate-status` says when it is done and shows the report.
