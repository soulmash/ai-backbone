# Changelog

What each backbone version changed, and why. Newest first.
`just template-check` tells a project which version it has and which is available.

Versions follow CalVer `YY.M.PATCH` (https://calver.org), which is also valid
Semantic Versioning: a two-digit year, the month without a leading zero, and a
patch from 0. October 2026 is `26.10.0`, then `26.10.1`; January 2027 is
`27.1.0`. A CalVer version is always higher than any `3.x` version before it.
Versions before the first public one were developed in private; their entries
are kept as the record. At 26.12.0, the first public version, the history was
made one commit again.

## [Unreleased]

**`just doctor` on Git Bash no longer sends a missing `* text=auto eol=lf` line to `just template-update` (part of issue #22).** `.gitattributes` is a seed file, copied once and never updated, so that advice changed nothing. The warning now says to add the line to `.gitattributes`, then check the files out again.
**The self-test check "the opencode service a delegate run started is stopped by its PID" waits for the right command line (n-1e9903, after #87).** The stand-in's background service is a `#!/usr/bin/env bash` script started through perl, so it passes through perl's command line, then `/usr/bin/env bash … serve --service`, then `bash … serve --service`; all three hold "serve --service", which is what #87's wait looked for, and only the last is a service to the guard. The wait now looks for that last one, so it no longer ends early. It still has its 30-second deadline, and what the check proves is unchanged.
**`docs/inventory.md` lists every recipe and skill with what can be measured (spec 058 task 1, part of issue #26).** `python .ai-backbone/inventory.py > docs/inventory.md` writes each recipe of `core.just` and each skill with its size in lines, the self-test sections and test scripts that call it and the CI lane they run in, the date of the last commit that touched it, and its last mention in `docs/routine-log.md`. It gives no verdict; keep / module / project / archive is task 2. The backbone records no per-recipe use, so "last use" is the scheduled agent's only. A suite check keeps the script listing every recipe and skill.
**The self-test's `just fleet-watch` check waits for the real condition (CI run 49910866438).** It failed on CI after exactly its 10-second wait. The check waited at most 10 s for the watcher to say where it started and 10 s for the wake, which `just` can overrun on a loaded runner; a watcher that starts after the STOP line was appended never sees it. Both waits now last up to 60 s and the second one fails the check unless the watcher said where it started; a failure prints what the watcher said and the end of the log. Nothing the check proves is weakened.
**The self-test's backlog-hub checks no longer write into the checkout they run from.** When the hub fixture clone was missing (a failed setup on Windows), `AI_BACKBONE` named nothing and the recipe under test fell back to the real checkout, so a test note landed in the real `docs/backlog.md`. The `online` helper now refuses to run without the fixture clone, and the checks fail instead.
**The fleet's calls to a native program get native paths under `MSYS_NO_PATHCONV=1` (Windows, Git Bash).** `fleet.sh` handed `just` a `/c/...` folder and `core.just` (the sccache restart, the gate's build slot, the code map after an accept, `_py`), and the forecast, usage and panel Python its files; the same os error 267 as the session recipes. A new `native_path` there uses the same `pwd -W` idiom as `core.just` (plain `pwd` elsewhere). Two checks in the fleet lane cover it.
**`just group-add` no longer refuses a fresh repo that already sits in `repos/` (backlog n-ecf0a4).** The clash check counted the project's own folder as a second project named the same and said "already in this group" when no `[repos.<name>]` table existed yet. A project already at its place in the group is now not a clash, and the apply step leaves it where it is instead of cloning or moving it. The way-back lines for such a project say it stayed where it was, and how to take back the strip commit. `just self-test-lane shell` has checks for the dry run and for `--apply` in place, with and without `origin`. A never-push project applied in place also drops its `origin`, as the move does; a check covers it.
**The sweep timer scripts and the hooks are renamed into place, never rewritten (n-2f9070).** `fleet.sh` already installed itself that way; `just freshness-sweep-install`, `just vault-sweep-install` and the hook writers in `core.just` copied over the file a timer or git may be running, and bash reads a script by byte offset. They now write a temp file beside it and `mv` it over (a new inode). `self-test.sh` checks the vault script's inode changes on a reinstall, and has a `sweep` lane of its own.
**`just publish` in a forks shell no longer refuses every fork on native Windows:** `forks.py` writes LF there too, so a fork name no longer reaches bash as `example\r`.
**A group shell on native Windows no longer reads project names and paths with a trailing `\r`:** `groups.py` writes LF there too, as `forks.py` does, so `just _group-names`, `kind` and the worker read and write lists reach bash clean.
**`just tools-update` on native Windows builds prek, graphify and a uv-installed just on the system Python `_py` finds (issue #60).** uv's own downloaded CPython can make `uv tool install` fail there with "os error 448 ... untrusted mount point", so on Windows the upgrade and reinstall pass `--python` with that Python in its Windows form; with no system Python found, and on macOS and Linux, nothing changes. Two checks in the `setup` lane cover it.
**`sh .ai-backbone/setup.sh` on native Windows installs prek, graphify and a too-old just's replacement on a system Python too (issue #60),** as `just tools-update` does: it asks `UV_PYTHON_PREFERENCE=only-system uv python find`, since `just` may not be there yet, and passes `--python` with that Python in its Windows form. None found, and on macOS and Linux, nothing changes. Two checks in the `setup` lane cover it.

**Two self-test checks for an opencode service that was already running wait for the real condition.** The delegate check and the review check started the stand-in service in the background and paused a fixed 0.3 s; on a slow runner the process was still the `perl` that starts it, so the service count taken next did not see it. Both now wait, up to 30 s, until the process shows `<opencode> serve --service` as its command line, as #80 did for two other timing-dependent checks. What the checks prove is unchanged.

**Fork drafts have a `comment` kind (issue #4).** `just fork-draft <name> comment <number> "" body.md` drafts a reply on an existing upstream issue or pull request; `fork-approve <name> comment <number>` and `fork-post <name> comment <number>` approve and send it like an issue or pull request, so the approval covers its exact body and repository, and a changed character refuses the post. The `shell` self-test lane covers it against the stand-in forge.

**`just save <project>` in a group shell no longer says "Nothing new to save" while the shell has changes it does not take (n-c1dac2).** A group save takes the project's repository and a fixed list of the shell's own files, so a changed file such as `src/tool.py` at the shell's root was left out, and the save said nothing new, as if all were saved. When nothing new is saved for the project and the shell holds other changes, the save now lists them and names `just save shell "<message>"`, which takes them; where a project is itself named `shell` (that name then means the project), it says so and names a path save with git instead. What a save commits does not change.

**`just fork-push <name> <branch>` pushes a branch without checking it out (n-241b57).** Pushing a pull-request branch used to mean checking it out in the fork's shared clone, which broke a fleet lane that started there meanwhile. The branch goes to `origin` after the rules check on that branch's own tip (its `AGENTS.md` and `CONTRIBUTING.md` files are read from the commit and compared with the acknowledged digest, nothing is checked out, so a rule changed only on the topic branch is refused until `just fork-rules-ack`; without a branch the tracked rule files are read from the work tree, with a branch from that branch's commit; untracked and ignored files count on neither side, so an ignored `node_modules/*/CONTRIBUTING.md` changes neither; a fork with ignored rule files or CRLF line endings needs one `fork-rules-ack` after updating, and an unknown or delegate branch is named before the rules check runs) and the same secret and private-name scan, run over that branch's range. Without a branch, `fork-push` behaves as before. `.ai-backbone/forks-test.sh` checks a refused token, a push that leaves HEAD alone, a nested rule changed only on the branch (refused, remote and checkout unchanged), an ignored `CONTRIBUTING.md` that must not block the push, and an unknown or delegate branch.

**A linked git worktree no longer gets a code map (backlog n-850bfc).** `_map-refresh` drew `graphify-out/` inside every linked worktree, and the folder it left made `git worktree remove` fail with "Directory not empty". It now exits early when the git dir differs from the common git dir; the main checkout's map is the one agents read. Two new checks cover it.

**`just doctor` names AppArmor only when bubblewrap's error says a user namespace was refused, and only that restriction skips the self-test's sandbox checks (review of #77).** The probe now keeps bubblewrap's error. With `kernel.apparmor_restrict_unprivileged_userns=1` and an error about the uid map, `RTM_NEWADDR` or a new namespace, doctor still gives the AppArmor profile; any other failure, such as a missing command, is a general warning with bubblewrap's first error line. In `just self-test` the restriction is a skip; any other probe failure is a FAIL with that line, so a broken probe can no longer leave the delegate, cache and build slot checks skipped and the suite green. The bwrap lane's stand-in bubblewrap prints an error, and three checks cover the general warning, the FAIL and the restriction being off.

**`just doctor` names the AppArmor rule that stops bubblewrap, and the self-test skips the sandbox checks there (backlog n-e12c25).** On Ubuntu 24.04 and later `kernel.apparmor_restrict_unprivileged_userns=1` keeps bubblewrap from starting a sandbox, and the sandbox checks failed with no reason given. Doctor now warns with the profile that allows it and the command that loads it; the self-test skips those checks while bubblewrap cannot start.

**The worker brief says a timing test that fails under background scheduling may not be the worker's change, and asks for one comparison on the default branch (issue #3).** On macOS an opencode worker can run under `taskpolicy -b`, which coalesces timers, so a 30 ms sleep wakes 100 ms or more late and a timing test may fail inside the job even on the default branch. `just delegate` now tells every worker to run such a test once on the default branch under the same conditions, compare, and name the test and the comparison in the report; changing priority alone could hide a real regression. The delegate skill says the same, and a `just self-test` check in the delegate lane reads the preamble opencode receives for the warning, the comparison and the reporting instruction.

**`just fleet-install` and `just fleet-uninstall` run on Windows in Git Bash, through Task Scheduler (part of issue #28).** They used to stop with "needs WSL2". On Git Bash, install writes one script and one task definition per timer under `timers/` in the fleet's state, and registers them with `schtasks`: the dispatcher and the monitor every minute, the governor every five, no window (`conhost --headless`), on battery too, and in parallel so a pass's lanes do not make Task Scheduler skip the next pass. Uninstall deletes exactly those tasks and files and the folder. macOS and Linux write what they wrote before. The fleet lane has a stand-in `schtasks` and checks the files, the UTF-16 copy `schtasks` gets, reinstalling and uninstalling. Measured on Windows 11 26200 with Git for Windows bash 5.3.20: all three tasks fired on their own with result 0, a reinstall changed nothing, and uninstall left no task behind.

**`just self-test-lane shell` runs its fixtures on native Windows with path conversion off.** With `MSYS_NO_PATHCONV=1` (Claude Code sets it) the suite handed POSIX `/tmp/...` paths to the native `just` and `git`, which read them as `C:\tmp\...`, and wrote a global git config that included `/c/Users/...`, which git cannot follow, so no commit had an author; the forks and groups fixtures were never built. The suite now puts Git Bash's path conversion back for its own run and writes the config's include paths natively (`cygpath -m`), and `ci-init`, `update-map`, the map refresh and `ci` hand `just` a native `JUST_JUSTFILE` the same way. Nothing changes where `cygpath` is absent. Measured on Windows 11, Git Bash, just 1.59.0: the shell lane went from 81 ok / 195 FAIL to 197 ok / 80 FAIL; the rest wait for WSL2 (`just delegate`) or are other Windows gaps.

**The self-test check "the opencode service a delegate run started is stopped by its PID" no longer fails now and then on a busy CI runner (n-1e9903).** The stand-in worker started its fake opencode service in the background and ended at once; for a moment that process still had perl's command line, so a delegate run that finished in that moment did not see it as a service and left it running. The stand-in now waits, with a deadline, until the process shows the command line the guard matches (`opencode serve --service`) before it ends, as the real service is up when the worker's call returns. What the check proves is unchanged.

**The session-start publish line says `just publish shell` in a group shell (n-842b0b).** When publish-on-save is off and `main` is ten or more commits ahead, the hint ended in `just publish`, which in a group shell sends one project and leaves the shell ahead. In a `layout = "group"` project on `main` it now ends in `just publish shell`; on another branch it says to switch to `main` first, and where a project is named `shell` it says the name is taken (`just publish shell` sends the checked-out branch, and that project wins the name). Every other project keeps `just publish`. `just self-test` lane `session` checks both.

**`just session-start` prints a project's own freshness lines (issue #5).** A recipe named `freshness-extra` in the project's `Justfile` runs (ten seconds at most, then the whole recipe and everything it started is stopped) and its output lands inside the FRESHNESS block; its `Behind:` line is the first job even when the built-in block said none; a failing or slow one is one line, no temporary file means it is skipped with one warning, and no recipe means nothing changes. The self-test checks all four cases.

**`just session-start` and the recipes that call `just` again work when `MSYS_NO_PATHCONV=1` is set (Windows, Git Bash).** Claude Code sets that variable, so the `--working-directory "$PWD"` these recipes passed to the native `just` stayed `/c/Users/...`, and `just` died with `could not run \`cygpath\` executable: ... (os error 267)`. They now pass `pwd -W` (a `C:/...` path; plain `pwd` where that is not available). Two checks in the session section of `self-test.sh` cover it.

**The opencode pin moves from 2.3.2 to 2.5.1, the version Homebrew ships (issue #31).** `just upstream` no longer reports the delegate worker's opencode as behind.

**`just self-test` finds Python on Git Bash when path conversion is off (issues #18, #19).** The suite asked `just -f "$root/Justfile" _py` with a POSIX path; `just` is a native program, so with `MSYS_NO_PATHCONV=1` set (Claude Code sets it) it read `C:\c\Users\...`, `$py` came out empty and every Python check failed. The suite now hands `just` the native form (`cygpath -m`, unchanged elsewhere) for that call and for the resolver checks, and a new check fails when `$py` is empty.

**The self-test's hourly vault hook check no longer fails on a machine that already has those hooks.** It started from the machine's own `.claude/settings.json`, so where the hourly vault hooks were already installed, the install-and-remove round trip could not tell its own hooks from the ones that were there. It now copies the settings, removes those hooks from the copy with `budget.py vault remove`, starts from the copy and compares the result with it.

**`just tools-update` upgrades a uv tool that was installed with an exact pin (backlog n-3951d2).** `uv tool upgrade` keeps an install pin such as `uv tool install graphifyy==0.9.128` and answers "Nothing to upgrade", so the tool stayed behind while FRESHNESS kept naming it. The recipe now reads uv's exact-pin answer and reinstalls that one tool with `uv tool install <package>@latest`; every other tool is upgraded as before, and the installed version is still written to `docs/upstream.toml`. The self-test runs it against a stand-in uv: the pinned tool is reinstalled, its recorded pin moves, and a second run does not reinstall it.

**Two self-test checks no longer fail now and then on a busy CI runner (backlog n-836117, n-e1b994).** "The listeners inside a folder are named with their port" picked a free port, released it, and then started a server on it, so the port could go elsewhere in between and a slow runner could read the listeners before the server was up; the server now binds a port of its own and reports it after it listens, and the check retries the listing for up to 60 seconds. "A repository with no recorded peak starts as before" could read a fleet lane's run record while the lane was rewriting it and return before the lane had finished; `fleet.sh` now writes each run record whole (a draft, then a rename), and the disk checks wait up to 60 seconds for `LANE DONE` and the worktree's removal.

**A delegated worker can no longer read or write `.env.backbone` (backlog n-a2a03b).** Pull request #50 makes every recipe load this git-ignored, per-machine file (just's `dotenv-load`), so a line a worker put there, `BASH_ENV=...` for one, would run inside the maintainer's own recipes and never show in a reviewed diff. It is now refused wherever `.env` and `.envrc` are: the claude and grok deny lists (Read, Write and Edit), grok's sandbox profile, opencode's read rules and, new, its edit and write rules (kept in a group shell, where groups.py rewrites them), kimi's rules, agy's paths, the macOS sandbox's regex, and bubblewrap, which hides the file at the job's root and in a fleet lane's view behind an empty read-only one. review.py's reviewer list follows the delegate's, as the self-test holds them equal. bubblewrap cannot refuse a file that is not there yet without making it, so `just delegate` also compares the file before and after the worker: one the worker wrote is a `BREACH` and is removed, one it changed is a `BREACH` that says to read it first. A fleet lane does not link the file into a worktree, and the keystore and the vault copy leave it where they did. Not measured on a live CLI: claude's Write and Edit rules on it, opencode's edit and write patterns, kimi and agy; the OS sandbox and the check after the run hold either way. The self-test checks each list, the bubblewrap profile, a stand-in worker inside the real sandbox (read and write refused, the file unchanged) and the three before-and-after cases.

**Windows install steps are in the docs, and the rules file says what works there today.** `CONTRIBUTING.md`, `README.md` and `docs/01-getting-started.md` now name the Git Bash prerequisites for the daily commands and list the recipes that still need WSL2, and the `Systems:` line of `AGENTS.md` no longer says Windows is not supported at all. The README's clone address points to the repository's current name, `yerly-tech`.

**The upstream cache and the advisory cache no longer stop on Windows when another process holds a cache file open.** `upstream.py` renamed those cache files with a bare `os.replace` / `rename`, which fails with WinError 5 while an editor or scanner has the file open. `just tools-update` never calls these renames; they run in the upstream and advisory lookups. On Windows the renames now retry up to six times (about three seconds in all) before giving up, and a permission error that stays is still raised; Linux and macOS make the same single call as before. `.ai-backbone/upstream-rename-test.py` holds a file open and renames over it, simulates a refused directory rename and expects the old advisory database to come back, and expects a non-Windows permission error to propagate without sleeping.

**`just doctor` on Git Bash says whether Python 3.11 or newer is there (issue #22).** It finds Python the way `upstream.py` does, so the Microsoft Store's `python3` stub does not count, and when none is found it warns with `winget install --id Python.Python.3.11 -e` or `uv python install 3.12`.

**`just carry <commit>` works in Git Bash (issue #17).** Git Bash rewrote `origin/main:.ai-backbone/gate.sh` into `origin\\main;.ai-backbone\\gate.sh` before git saw it, so the recipe found no gate.sh on main (measured on Git for Windows 2.56.1). That one `git show` now runs with `MSYS_NO_PATHCONV=1`, which does nothing on macOS and Linux. Fetch and push refspecs, `HEAD:` and `<sha>:` paths reached git unchanged and are left alone, and no flag is set on a call that takes a directory (`git -C`). `just self-test` lane `gate` runs `just carry <commit>` against a local remote.

**`just self-test` no longer changes the checkout it runs from.** The budget section works in the project the project section builds and relied on the shell still standing there; a lane that ran the budget alone ran it in the repository under test, where its skill-rename checks deleted `.agents/skills/audit/SKILL.md` and `.claude/skills/audit/SKILL.md` and rewrote `.claude/settings.json`. `budget` is now a lane that carries the project section, the budget section stops with a message instead of working in the wrong folder, and a last check compares the tree with how it started (so a developer's own unsaved work is not blamed).

**The delegate checks of `just self-test` no longer see a real `claude` next to `just`.** The checks that plant a fake `claude` built their PATH from the folders of `just` and `git`. Where `just` lives in `~/.local/bin` beside the real `claude` (the default of uv and of Claude's own installer), the real one shadowed the fake and two checks (\"claude is taken from ~/.claude/local/claude\", \"claude falls through to ~/.local/bin/claude\") failed on a machine that was fine. The PATH now holds a temporary folder with two links, `just` and `git`, and a check puts a fake `claude` beside a linked `just` and expects it not to be found.

**Two `just self-test` runs on one machine no longer break each other.** A delegate run and a review note the opencode background services alive on the machine and stop every new one (n-1e9903), and the suite's stand-in services are such processes: with four runs of one commit at once, the opencode service checks failed (an old service "left running" was stopped or named by a neighbour's run, a new one was stopped by the wrong run). The suite now sets `AI_BACKBONE_OPENCODE_SCOPE` to its own temp folder, and `core.just` and `review.py` count only the opencode that lives under it. Unset, as it is for everyone but the suite, the rule is the same as before. Two new checks start another suite's stand-in service and show that a delegate run and a review leave it alone.

**`_backbone-tag` works in Git Bash again (issue #17).** Git Bash rewrites an argument such as `origin/main:.ai-backbone/core.just` into a Windows path list (`origin\main;.ai-backbone\core.just`) before git sees it, so the recipe read no version from GitHub's main and never tagged the version there. It now runs that one `git show` from inside the clone with `MSYS_NO_PATHCONV=1`, which leaves the clone's own path converted; the variable does nothing on macOS and Linux. Measured on git 2.56.1 in Git Bash: only a revision with a slash followed by a path that starts with a dot or holds a slash was rewritten; `HEAD:path`, `<sha>:path`, `origin/cloud:docs/backlog.md`, `origin/main:STABLE` and the fetch refspecs reached git as typed, so those calls stay as they are. A new check removes the tag from a stand-in GitHub and from the clone, and expects the recipe to put it back.

- A fork's git hooks always name the shell's real folder, so a push still passes after a delegate job's temporary worktree is removed.

- `just delegate`: the worker's brief now says a worker shuts down the simulator, emulator, browser or load helper it started.

- `just publish shell` in a group shell now sends the shell to its own private remote with its `.ai-backbone/`, `.claude/` and `AGENTS.md`, and still refuses a secret or a private name there. The public leak check (`backbone-entry`, machine paths) is left out for the shell only when it is known private: `visibility = "private"` at the top of `.ai-backbone/project.toml` on a private remote, or the forge's answer; a shell marked public, on a public remote or not known gets the full check, as does every `repos/<name>` registered public.

**A linked worktree on Windows keeps its notes and its lock (issue #19).** Git for Windows answers `git rev-parse --git-dir` and `--git-path` with `C:/...` there, and `_backbone-level`, `_notes-send`, `backbone-note` and the rebase check of `delegate` took only a path starting with `/` as absolute, so the lock and the notes box were folders that do not exist and the first two left without a word; a drive letter is absolute now. The issue's other rows were measured in Git Bash and do not break there.

**The quota reading works in Git Bash (issue #23, spec 055).** `fleet.sh` counts a lane as alive by `kill -0` alone on Git Bash, whose `ps` knows no `-o` (every lane read dead and its record was deleted), stops a provider that gives no answer with one background `sleep` instead of one started five times a second, and `fleet-install` on Windows says it needs WSL2. PR #16's provider is not part of this change.

**One way to find Python 3.11 (issue #18).** `just _py` and the fleet's quota forecast asked for `python3` alone, and a Windows install has `python` and `py`, with `python3` often the Microsoft Store's stub that opens the Store and exits. `just _py` now asks uv, `python3`, `python` and `py -3` in turn, runs each answer once to see it is 3.11 or later, and prints a path the shell can run; `fleet.sh` asks `just _py` too; with no 3.11 anywhere, the first Python 3 that runs answers, as before. Nothing changes where `python3` already was 3.11 or later.

**`just doctor` speaks Git Bash on Windows (issue #22, spec 055).** On Git Bash it gives `winget` install lines (and so does `setup.sh`, which no longer sends Windows to `curl … | sh`), says to run from Git Bash when `find` or `sort` is not Git's, and warns when perl has no `Encode` (publish refuses without it), `core.longpaths` is off, `.gitattributes` has no `* text=auto eol=lf` line, or a shell file has CRLF line endings. The background map refresh and the build trim start `nohup` and `nice` only where they exist, and `_skill-sum` sorts in the C locale so every machine hashes a skill the same. Other systems see no change.

**Letter case in paths no longer splits one folder in two (issue #24).** On a disk that ignores case (Windows, and macOS in its default setup) `repo/` and `Repo/` are one folder. `just save` compared a named path with the shell's folder as plain text, so a path typed in another case went to the shell's save and failed; and a skill folder renamed by case alone made `sync-rules` take its copy for one whose source was gone, and delete it. Both comparisons now ignore case when the disk does, which `_fs-ci` asks of the disk with a small probe file and not of the system's name. A disk that tells case apart behaves as before.

**Three Python scripts behave the same on Windows (issue #20).** `upstream.py` finds npm through PATH and PATHEXT, so the npm block of the session start is no longer empty where npm is `npm.cmd` (a bare `npm` never starts a `.cmd`; the 26.10.1 fix had gone). `groups.py` and `forks.py` write every text file with LF, as `budget.py` has since 3.27.5, so a group's layout is not CRLF on Windows. `budget.py` writes the day's subagent cap to the folder `agent-cap.sh` reads: with `TMPDIR` unset, Python took `\tmp` of the current drive and the hook Git Bash's `/tmp`, so the cap the session line stated was not the one enforced; both now take `TMPDIR`, then `TEMP`, then `TMP`, then `/tmp`. `just self-test` has a `budget` lane (the budget section with the project section it builds on) and checks for each of the three.

- The fleet's quota governor reads Claude Code's own usage meter with `PROVIDER_<pool>=claude`, so a pool of Claude workers is held at its quota lines without CodexBar, on Linux and Windows too.

- On native Windows (Git Bash), `just delegate`, `delegate-accept`, `delegate-drop`, `fleet`, `fleet-install`, `fleet-uninstall`, `fleet-watch`, `secrets-to-keystore`, `secrets-to-brain` and `vault-sweep` (with `-install` and `-remove`) say in one line that they need WSL2 and exit 2, instead of running without a sandbox or failing halfway; the vault copy says it once at session end and stays silent at session start, and doctor's advice to move a secret names WSL2 instead of the recipe (spec 055, #21).

**Rules and skills without harness leftovers (spec 056).** Anthropic's "Unhobbling agent harnesses" (2026-12-08) lists instructions that helped earlier models and now only cost: verification rituals, review of every step, scripted reasoning, fixed step lists, mandatory delegation and fixed sub-agent roles, hidden limits, and emphasis words. An audit of this repository against that list, with the claude-api skill's `prompt-audit` guide, changed what had a clear reason. `AGENTS.md` said every audit finding is "argued by three skeptics", which the audit skill had already replaced with each lens verifying its own findings (the same real findings at half the cost); it now says findings are verified. Its `WORKER` line says why a manager writes no product code (reading reports costs a fraction of building), and `.references/` is "read only" without capitals. The audit skill lets the session decide how the counted agents cover the lenses; the count said before the start and the person's yes hold. The design skill's description fits in 500 characters. The `just delegate` preamble now tells the worker when it started, its `DELEGATE_TIMEOUT` minutes and, when `DELEGATE_IDLE` is on, that a quiet run with a clean tree is stopped too, so it can plan around the real limits; its ban on sub-agents says why (other jobs share the machine and the week). The self-test holds the rules and skills free of IMPORTANT, MUST, CRITICAL, NEVER and ALWAYS outside quotes and code, and every skill description at 500 characters or fewer with a line on when to use it. Kept, because they measure something: the gate on every job, the audit's verdict on every finding, the desk's check before accepting, two failed tries to the maintainer, the safety rules and every ask-first rule. A project's own `AGENTS.md` hears of the changed lines from `just template-update`.

**`just fork-refresh` and `just session-start` say why our pull requests cannot merge (spec 057).** The refresh now reads each own pull request's merge state and the check runs of its head commit, and the upstream's queue of waiting workflow runs with how many are ours. Session start prints one plain line per problem (checks waiting for upstream runners, a failed check, a conflict, a block by the upstream's rules) and, when our runs are 50 or more or a fifth of the queue, a warning to hold new pull requests. Measured on one upstream on 2026-12-10: 22 of our PRs showed "Merging is currently blocked" while only queued checks stood in the way, with 632 runs queued and 174 of them ours; nothing showed it before.

**`just self-test` passes on a fresh GitHub runner again (issue #15).** There were three causes. First, setup.sh installs the newest prek, and prek 0.6.1 on git 2.54 or newer registers the git hooks in `.git/config` instead of writing `.git/hooks/`, so doctor, template-update and the checks found no hooks. `hooks-install` and `template-update` now go through `_prek-hooks`, which writes files with `--git-dir` and removes a leftover registration. Second, that registration moved with `.git` into a shell's `repo/`, which has no prek config, so prek refused the commit there and `shell-convert` and `group-add` undid their work. `_shell-hooks` now turns the registration into files and sets them aside with the other hooks. Third, the Linux sandbox did not protect kimi's `config.toml` when it did not exist yet, so a worker could rewrite its own deny rules; the sandbox now creates the file empty and makes it read only. The fleet-view test also expects bubblewrap's mounted folder where macOS has a link. Fourth, the group-add checks ran with a stand-in home, and on a runner gitleaks is only in prek's store under the real home (`~/.cache/prek`), where the group hook looks by `$HOME`: no gitleaks was found, every strip commit was refused and each `group-add --apply` went back. The stand-in home now keeps the machine's prek store, and a check plants a prek registration in a project before group-add moves it, as one does for shell-convert. Two fleet checks waited a fixed 0.3 s, or not at all, for a stand-in load helper to run under its name; they now wait until it does. On Ubuntu 26.04 that stand-in, a link named `yes` to `sleep`, did not run at all: `sleep` is uutils coreutils there, one binary that refuses another name (measured in `ubuntu:latest`, uutils 0.10.0). Where the link does not run, the stand-in is now a small script named `yes` that sleeps; Linux shows a script under its own name, and macOS keeps the link, under which its `ps` shows `yes`. The check that `_listeners` names a server inside a folder failed once on macOS and not here (3 of 3 alone, 1 of 1 in the whole suite); it now waits until `_listeners` names the server, and a failure shows both lists instead of an earlier check's output.

**The repository is public, from 26.12.0.** `git clone https://github.com/yerlytech/ai-backbone.git` still works: GitHub sends the old address to the repository's new home. Report a security problem privately through the repository's Security tab (`SECURITY.md`).

## 26.12.0 — 2026-12-09

The first public version.

- `just fleet`: a queue of delegate jobs, a dispatcher, lanes in their own worktrees, a quota governor and a system monitor (spec 050).
- `just delegate` sandboxes opencode, kimi and agy workers in their repository and keeps them away from secrets.
- `just inbox` lists every GitHub thread waiting on you, in every repository (spec 054).
- `just recall <words>` brings back what `brain/` already says about a topic.
- `just publish` refuses a public repository that holds a secret, a private name or a machine path.
- `just repo-check` and `just public-profile` check and write a public repository's profile (spec 052).
- `just review-week`: a model that wrote none of the week reviews it (spec 042).
- The self-test starts from a clean machine too, on macOS and Linux.
- A commit-msg check refuses credit trailers; a contributor's commits keep their own author.
- `CONTRIBUTING.md`, `SECURITY.md` and issue and pull request templates for contributors.

The full record of this version:

**`just recall <words>` brings back what `brain/` already says about a topic, and the code map follows every accept (backlog n-78b5f0).** The map reads code only, so earlier journal lines, research (shown with its `status:`), owner notes and standing decisions stayed unfound. Turkish letters fold both ways, at most 30 lines are shown, and nothing under `secrets/` is read. `AGENTS.md` says to run it before answering a topic the maintainer raises (a few sentences there were shortened to stay under its size ceiling); a project's own `AGENTS.md` hears of the new line from `just template-update`. An optional Claude Code `UserPromptSubmit` hook runs it on each message, off unless a project turns it on (`docs/recall.md`). After `just save`, `just delegate-accept` or a fleet accept that changed code, an existing map is redrawn in the background. A new project shows 78 recipes (was 77).
**`just browser` no longer echoes what it was asked to type.** npm 12 prints `npm notice run` with the whole command line, so text the console window refused to type into a password field came back in its output; `npx` now says warnings only (measured on npm 12.2.3).

**Spec 051, task 6: every open spec box and backlog note has its decision, and the "after" lines are drafted as public issues.** The "close" lines of the backlog are ticked with their commits (n-3408b1, n-2f2fbd, n-8e0eb9, n-3d1c03, n-1e9903, and the open duplicate of n-7625bc), and n-b28366 is ticked as private to one workspace. Eight notes the spec listed as "after" had been built since the list was written and are recorded as closed. Fourteen issue drafts in `docs/specs/051/issues/` say what is wanted, where it lives, how to test it and its acceptance line: a WSL2 measurement first, then four good first issues, then nine help-wanted ones. Nothing is posted; the opening day stays the maintainer's.

**A private group repository pushes again: the leak check's backbone-entry, backbone-recipe and machine-path kinds apply only to a public one (backlog n-7b06c9).** A registration of `visibility = "private"` counts when the real remote is private too, a public remote behind it is refused, secrets and private names are refused everywhere, and `just _public-ready <name>` runs the full check over the whole history before a repository turns public.
**`just delegate`: a Rust job holds a build slot only while its cargo runs, not for its whole session (backlog n-1891bb).** `DELEGATE_BUILD_CAP` (3) still caps the builds running at once, workers and fleet gates together: a `cargo` first on their PATH holds a kernel lock while it builds, so a killed build frees its slot; a worker whose shell finds another `cargo` first holds one for its whole job.

**`just inbox` lists every GitHub thread waiting on us, in every repository (spec 054).** `.ai-backbone/inbox.py` reads the account's notifications and each thread's last comment or review, and prints one line per thread: waiting on us or only news, the thread, who spoke last, when, why. A red workflow run on our branch is one line with its link, marked when the default branch is red too. `just inbox --new` prints only what changed since the last `--new`, so a watcher can wake on it. `just session-start` says `inbox: N waiting on us`, after at most ten seconds, and nothing when none wait. The session skill carries the reply times. A token that cannot read notifications is said in one line, followed by the fork cache's pull requests. Nothing is marked read on GitHub and nothing is posted. A new project tracks 89 files and shows 77 recipes (were 88 and 76), as the approved spec names them. New self-test lane: `just self-test-lane inbox`; its answers are written by hand in GitHub's shapes, not recorded from the live API.

**The backbone is ready for a stranger to read and contribute to (spec 051, task 4).** `LICENSE` stays MIT and names the maker by the same name as the author. `README.md` puts a four-step setup right after "Who it is for", sends Windows through WSL2 with the project inside the Linux file system (not measured on Windows by the maintainer), and no longer says the repository went public. New: `CONTRIBUTING.md`, `SECURITY.md` (GitHub private vulnerability reporting, a reply within seven days, the latest version only), and `.github` issue and pull request templates (backlog n-d392a5). A contributor's commits keep their own author and credit lines: a merge never runs the commit-msg hook on the commits it brings in, which the suite now checks. `checks.yml` also runs on pull requests; until now it ran only on pushes to `cloud`, so a pull request had no checks. `promote.yml` refuses to carry a fork's run, since its branch filter reads the head branch's name and a fork can call its branch `cloud`. The suite's check of a new project's licence compares the holder with git's name, because on the maintainer's machine the backbone's holder is the same.

**The self-test starts from a clean machine too (spec 051, task 5).** The new section `clean` (`.ai-backbone/clean-machine-test.sh`) turns the tracked files into one commit, makes an empty folder the HOME, clones that commit into its `Desktop/ai-backbone` and runs `just new-project my-app`. In the new project `just doctor` must show no MISS, `just save first` must make one commit, and a second save holding a made-up token must be refused by gitleaks. On macOS the system's sandbox refuses every read of the real HOME except the tools' own folders; on Linux a planted file there must keep its access time. `just self-test-lane clean` runs it alone, and `just self-test-lane cleansuite` also runs the clone's whole `just self-test`. Its first run found that a newcomer's `my-app`, the guide's own example name, made the backbone's self-test fail as a private project name: `_sibling-names` now leaves it out.

**The suite asks a real opencode run what a review may do, not opencode's own list (spec 051, task 5).** On a busy machine `opencode debug agents` (2.4.3) prints "allow everything" before its config is loaded, so the live check failed now and then, and in the clean-machine lane's full suite every time it was run. `.ai-backbone/fixtures/review-opencode.py` runs the review's own call against a model on this machine that asks for a shell command and a file write. A control run without the review's config must make both files; the review must be offered no shell and no write and make none, also with opencode's server stopped for six seconds as it boots.

**Traces of the maintainer's projects and language left the docs (spec 051, task 3).** A backlog note no longer names a project. The maintainer's quotes in seven specs and one backlog note are now English, marked "(translated)". The getting-started budget-line sample is now the English line `budget.py` prints. Spec 051 records the full trace scan over every tracked file: the shell's `_publish-scan` over a copy with every file staged, then home folders, e-mail addresses, internal host names and Turkish. The private-name part had no list to check, because the shell keeps none yet, so the Traces acceptance box stays open. No code changed.

**The backbone's commits carry one name, its author's: a commit-msg check refuses a credit trailer (spec 051, task 1; backlog n-da1ad2).** Fleet workers' commits in this repository carried a `Co-Authored-By` trailer, and the history that is made one commit again on the opening day must hold none. A new private recipe, `_trailer-check <message file>` in `core.just`, refuses a message holding a line that credits someone or something besides the author: `Co-Authored-By`, `Co-developed-by`, `Signed-off-by`, `Assisted-by`, `AI-Assisted-by`, `Generated-by`, `Helped-by` (any case, anywhere in the message) and the `Generated with [...]` line a coding agent appends. It names the line number and the key, never the line's text (so no address is printed), and says nothing was committed; a line starting with `#`, prose naming the trailer, and conventional-commit footers such as `BREAKING CHANGE:` and `Refs:` pass; a message file it cannot read is refused, not passed. The backbone's own `.pre-commit-config.yaml` runs it at the commit-msg stage (hook `no-credit-trailers`); the seed a project gets does not, since a project keeps its own authorship rule. The backbone-dev skill says so in its save step. Spec 051's two other "before" items had been built on 2026-11-28 (n-905ac8 in 875790b, n-76b617 in 3fc789f, 047's publish-gate box in 5f25749); n-76b617's only test emulated the worker's environment, so the delegate lane now runs a real `just delegate` under a hook's `GIT_DIR` and `GIT_INDEX_FILE`: the stand-in worker records none of git's five location variables and the project is not made bare. The suite checks the recipe on each trailer, the passes, the unreadable file, the config wiring (and its absence from the seed), and prek's commit-msg stage of the backbone's config refusing a trailer and passing a clean message in a throwaway repository.

**The design skill gets rule 19, "Visual quality: no generic AI look".** Rule 18 made a session look at a UI change's screenshots, but said nothing about what a page built from a model's defaults looks like, so a page could pass it and still read as generated. Rule 19 adds a floor every page passes before its look is reviewed (AA contrast, a visible focus ring in keyboard order, reduced motion honoured, a 390 px layout without sideways scroll, no invented facts or fake form success); the tells a review names, each checkable by eye or a script, with why it reads as generated (an eyebrow above every heading, tracked capitals, one coloured word in a headline, one default font, stock palettes, decorative gradients, nested cards, grey text on colour, cramped padding, skipped heading levels); a `docs/DESIGN.md` per product (tokens for colour, type scale, radii and spacing, then prose rules, never a brand's file copied) whose tokens a new screen uses; purposeful motion that stops under reduced motion and no moving background on a work screen; and an optional blind critic, a fresh-context agent that gets only screenshots (1440 px, a throttled 390 px, reduced motion) and measurements (LCP, CLS, axe, keyboard focus, hover feedback), scores usability and accessibility first with evidence per score, and returns a P0-P3 fix list. "Using this skill" cites it; no other rule was renumbered. The rules are written in our own words after a scan of public design skills; the backbone keeps no acknowledgements file, so they are named here: Nutlope/hallmark (MIT, https://github.com/Nutlope/hallmark), pbakaus/impeccable (Apache-2.0, https://github.com/pbakaus/impeccable), juliobsz/skills, its jury and awwwards skills (MIT, https://github.com/juliobsz/skills), and VoltAgent/awesome-design-md (MIT, https://github.com/VoltAgent/awesome-design-md). Award-style weighting (creativity over usability) was left out.

**`just publish` refuses a public `repo/` that holds a backbone file, a backbone recipe, a machine path or a private name, and `repo/`'s hooks repeat it (spec 052, task 4).** 047's publish scan looked for secrets and private names in the outgoing commits only, and `repo-check` kept its own lists of backbone traces and home paths, so a `.claude/settings.json`, a `/Users/<x>/` path or `just session-start` in `AGENTS.md` reached the public remote. The leak check section of `.ai-backbone/profile_check.py` (the file of task 3, shipped by `template-update`) holds the one list: backbone entries (the five of `repo-check` plus `.claude/`, `graphify-out/` and `.cache-wt/`, as a tracked path at the top), backbone recipes (every public recipe of the shell's `core.just`, read from it, run as a command in any file but `CHANGELOG.md`; one the repository's own Justfile defines is its own), machine paths (`/Users/<x>/`, `/home/<x>/`, `~/Desktop`, `/private/tmp`, `/Volumes/`, `.cache-wt/`) and the names of `brain/private-names.txt` (and `brain/<name>/private-names.txt` in a group), matched as the publish scan matches them. `_publish-scan` runs it in its range mode (every file at the tip that would leave, and the lines and file names the outgoing commits add), push mode (the same per pushed ref: repo/'s pre-push hook) and staged mode (what a commit adds: the commit hook), and prints one `<kind> in <file>` line per hit, never the text. So `just publish` refuses after a `git commit --no-verify` and pushes nothing. A forks shell, a fork or the backbone in a group, and `public_check = false` are exempt; there is no allow-list. `repo-check` now reads the same lists over the tracked files (an untracked folder no longer counts) and adds a `no private names in tracked files` line. `just update-map` in a shell now keeps `repo/graphify-out/` in repo/'s local exclude, as `_map-refresh` already did: before, a save in the shell lane's fixture committed the map into the public repository. The seed `.gitignore` no longer names a recipe in a comment. A converted project's seed `docs/README.md` names backbone recipes, so its first publish is refused until that file is changed. A new project still tracks 88 files. A new self-test lane, `just self-test-lane leaks` (also in the rest lane; its tests are the leaks part of `public-profile-test.sh`), on a fixture shell with a bare remote standing in for the public one: `.claude/settings.json`, a `/Users/` path in a source file, a `.cache-wt/` path, `just session-start` in `AGENTS.md` and a private name, each committed with `--no-verify`, make `just publish` refuse, name file and kind, print no value on stdout or stderr, and leave the remote as it was; a leak a later commit deletes is still refused by its commit; the commit hook refuses a staged `.claude/` file and a plain `git push` meets the pre-push hook; `just session-start` in `CHANGELOG.md` and prose "just save" publish; a recipe the repository's Justfile defines passes; a forks shell is not checked; `repo-check` fails `graphify-out/`, a `/private/tmp` path and a private name. The shell lane's fork-upstream publish-scan tests stay green.

**`just delegate` in a group shell's fleet lane: agy finds its fork and writes in its own worktree, and two lanes of one project each hold their own lock (backlog n-b57282, n-a5e4e1).** A lane gives every worker but a sandboxed one the worktree `.wt/<name>--<job>` in the shell worktree, with `repos/<name>` linking to it. `forks.py` resolved that link and, finding the real folder outside `repos/`, said `unknown fork`, so WORKER=agy refused a fork before it started while opencode, given the real folder, ran; it now also takes a link from `repos/<name>` to `.wt/<name>--*`. The group write deny listed every child of the shell but `repos/`, `.wt/` among them, and agy matches the real path it writes to, so it could write nothing; `groups.py` now opens the folders on the way to the project's real worktree one level at a time and denies everything beside it, siblings' links included, for every adapter, and agy's deny list also names a denied link's real target unless that holds its own worktree. The delegate lock was `~/.cache/ai-backbone/delegate/<folder name>/running`, and two sandboxed lanes' `repos/<name>` share a folder name, so the second refused (`a job is already running`). The lock protects one working tree: a running job keeps it on its branch, dirty, with the job's `core.hooksPath`. A main checkout keeps its folder name as the key, one lock per real project folder; a linked worktree, which has its own HEAD, index and config, is keyed by its folder name and a checksum of its real path (`_delegate-dir`, used by `delegate`, `delegate-status` and `delegate-accept`). The fleet dispatcher's one sandboxed lane per repository, which existed only for that lock, is gone. The groups lane of the self-test runs agy through a lane-shaped link (fork found, commit in the worktree, no deny on it, the rest of `.wt/` denied by link and real path); the delegate lane holds a job in a linked worktree beside one in the main checkout and refuses a second in the worktree; the fleet lane starts two kimi lanes of one repository.
**`just repo-check` checks the public profile, and runs in a `layout = "shell"` project on `repo/` (spec 052, task 3).** Until now it needed a group and asked only for the standard files, so a public repository could pass with no `AGENTS.md`, a long `CLAUDE.md`, a skill named unlike its folder or a CI that runs neither command its rules name. Its new part lives in `.ai-backbone/profile_check.py` (shipped by `template-update`; a new project tracks 88 files, was 87) and prints one PASS/FAIL line per rule, naming file and rule: `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, the pull request template and a bug and an idea issue template exist; `CLAUDE.md` and `GEMINI.md` are only `@AGENTS.md`; `AGENTS.md` names a fast and a full command (the table row whose first cell says `fast` or `gate`, the command the first backticked text of its last cell, as the public template writes it; a `{{fast}}` hole fails) and a workflow in `.github/workflows/` runs each; every `skills/<name>/SKILL.md` has `name: <name>` and a description; `CONTRIBUTING.md` has the AI-assisted contributions heading. No `ARCHITECTURE.md` and an `AGENTS.md` over 150 lines warn. In a shell it reads `repo/` and refuses a name; a forks shell is still skipped. The shell lane of the self-test proves a complete profile passing in a group and in a shell, each acceptance failure (no AI section, a `CLAUDE.md` with a second line, a skill named `release` in `cut-release/`, CI without the gate command) failing alone with its own line, a missing profile file named, the two warnings leaving the result a pass, and a forks shell unchecked.
**Spec 052's agent table is measured (task 1).** Each agent CLI installed here was asked one read-only question in a fixture repository holding a marker in `AGENTS.md`, `@AGENTS.md` pointers and one skill in each of `skills/`, `.agents/skills/` and `.claude/skills/`. On 2026-12-01 Claude Code 2.1.333 found `.claude/skills/` only, opencode 2.4.3 both `.agents/skills/` and `.claude/skills/`, kimi 2.8.1 and agy 1.5.20 `.agents/skills/` only; opencode, kimi and agy quoted the `AGENTS.md` marker. No agent found a root `skills/` on its own. Codex (not signed in), Gemini CLI (not installed), grok (an untrusted folder loads nothing), Copilot, Cursor, Junie and Zed stay unverified, each with its reason. The commands and answers are in `docs/agent-capabilities.md`, "Rules and skill folders". No code changed.

**`just public-profile [name]` writes a public repository's missing profile files (spec 052, task 2).** Since 047 the backbone stays in the private shell, so `repo/` had no rules an outside agent or person could use. `.ai-backbone/templates/public/` now holds one template per profile file, shipped by `template-update`: `AGENTS.md` (purpose, layout, the fast and the full command, conventions, a never-do list; 46 lines), `CLAUDE.md` and `GEMINI.md` (`@AGENTS.md`), `CONTRIBUTING.md` with the AI-assisted contributions section in the spec's words, `.github/pull_request_template.md` with an AI disclosure box, a bug and an idea issue template, `docs/ARCHITECTURE.md`, `SECURITY.md` (only a reporting address for the maintainer to fill) and `CHANGELOG.md`; each ends in `.tmpl`, so no agent loads a template as its own rules. None names a backbone file, a just recipe or a machine path. `just public-profile` (private, so the list a person reads stays at 76; its logic is `.ai-backbone/public_profile.py`) finds `repo/` in a `layout = "shell"` project or `repos/<name>/` in a group, writes each missing file and never one that exists, even an empty one; fills `{{project}}`, and `{{fast}}`/`{{gate}}` from a `_public-fast`/`_public-gate` recipe of the stack layer that prints a command in the stack's own tool (one that says `just` is not taken); with none the holes stay and it says so. It prints what it wrote and what is left to fill (the `<!-- fill: ... -->` markers and the holes), and commits nothing. A forks shell, a fork in a group, the backbone's own repository and a single repository are refused. `shell-convert` runs it after the move, and `group-add --apply` after the tests in the new place. A new project tracks 87 files (was 76): the helper and the ten templates the approved spec puts in the backbone. A new self-test lane, `just self-test-lane profile` (also in the rest lane), proves on a fixture shell and group: an empty `repo/` gets every file, a second run changes no byte, an existing `CONTRIBUTING.md` stays byte-identical and an empty `SECURITY.md` empty, the holes stay with no stack command and are filled when the stack names both, forks and single repositories are refused, and no written file holds `.ai-backbone`, `just session-start` or a `/Users/` path; the shell lane checks that `shell-convert` and `group-add` write the profile.

**A shorter session start, the current workers in the docs, and eight finished specs closed.** In a project, `just session-start`'s NOTES TO THE BACKBONE section keeps its counts and shows the newest three open notes, then `... and N older, in brain/notes-to-backbone.md`; LAST COMMITS shows 3 commits instead of 8. AGENTS.md, the team skill, docs/agent-capabilities.md, docs/how-it-works.md and docs/01-getting-started.md listed grok and kimi as workers and missed agy: they now name claude, opencode and agy as the workers in use, kimi as on its way out and grok as retired (the recipe still accepts both; no code changed), and the getting-started guide says where agy's binary is looked for. Specs 031, 034, 040, 041, 043, 044, 045 and 048 had every task built and still said approved; each box was checked against the code and they are `done`. 034's per-project `template-update` and 041's attended keystore measurement are `[~]`, waiting outside this repository. The getting-started guide's group-shell section says that one window opening several shells lists every skill once per shell (backlog n-23e0bf).

**A fork's publish scan reads only the commits that are new to both our fork and its upstream (backlog n-2e5b68).** A fork behind its upstream was refused at `fork-push` for a test key in one of upstream's own commits, until the fork was synced on GitHub: the scan's `range` mode read `HEAD --not --remotes=origin` and the pre-push hook's `push` mode `<sha> --not --remotes=<remote>`, so every upstream commit our fork did not have yet was read as ours. When the repository has a remote named exactly `upstream` (as `just fork` adds it, spec 047), both modes now also leave out what any `refs/remotes/upstream/*` holds: it is public there already. Only the refs the clone already holds count, with no fetch inside the scan, so a stale upstream ref means more is scanned, never less. A repository with no `upstream` remote, a remote under another name included, is scanned exactly as before, and tag messages are read as before. The shell lane of the self-test (forks-test.sh) builds a fork whose upstream has a commit with a fake test key and whose own remote is behind: our commit holding a fake token on top is still refused by `fork-push` and by a plain `git push`, naming our file and the kind, not upstream's file nor the value; a copy whose upstream remote is renamed is refused for upstream's key as before; our clean commit passes the range scan, and `fork-push` sends it. The refusal and clean checks went red without the change.
**A delegate worker in a linked worktree has the code map, and one with no map is told not to run graphify.** `graphify-out/` is ignored, so `git worktree add` left it in the main checkout. A fleet lane's worker was told to use graphify and got "graph file not found" about 1,100 times in 105 transcripts (2026-11-29). Now, when the tree it runs in has no `graphify-out/graph.json` and the main checkout has one, `just delegate` copies the main checkout's `graphify-out/` in (a clone on APFS or a reflink filesystem). It is a copy, not a link, so a worker's `graphify update` stays in its own tree. `/graphify-out/` goes into the shared exclude first, so the copy is never committed. The preamble's map line follows what is there: with a map it sends the worker to `graphify query`, `affected` and `explain`; without one it says `do not run graphify; find code with rg or git grep`. The delegate lane of the self-test runs a job in a linked worktree whose main checkout has a map: the map is copied, the brief names it, the exclude holds it and the tree stays clean. A run with no map anywhere gets the skip line.

**A worker stops taking the group shell's desk rules for its own, and the brief says how to test, wait and get past a refused command.** A worker in `repos/<name>/` reads the shell's AGENTS.md by walking up; that file is written for the desk (session-start, spec first, the WORKER rule, `just save`), so workers ran `just session-start` and asked needless questions, and the brief's `Read the project rules below` was followed by the stub `The shell's AGENTS.md holds the shared group rules.` Over two days of fleet lanes (the owner's report of 2026-11-29) 13 jobs hit the 3-hour limit re-running whole suites, about a third of 43,940 tool calls were waiting and polling, `just uses` was refused in 17 transcripts, and about 400 commands were refused. The seed AGENTS.md now opens with a four-line paragraph for a worker in `repos/<name>/`: §1, §3, `just save`, `just publish` and `brain/` are not its own, it follows the brief and the repository's own AGENTS.md, and searches with `rg -n` where a named recipe is missing; its byte ceilings rise to 7700 and 7711. The group brief says the same, and names the repository's own AGENTS.md after the project rules; the rules stub, old or new, reaches the worker as `None written yet. Follow the repository's own AGENTS.md and the brief.`, which `_group-init` now writes. Every brief now says to run the narrowest test while working and the full suite once at the end (in place of `Run the project's tests before each commit`), to wait on a long command instead of polling it, and what to use instead of `git commit --no-verify`, `git checkout --`/`git reset` on a file, `rm -rf`, `env VAR=` and `cd <dir> && bash <script>`. The groups lane of the self-test checks the new lines in a group prompt, the old stub read as none, and the new stub; the self-test checks the seed paragraph.

**A fleet lane never gates a branch that holds nothing beyond main, nor one whose worker named a commit the repository does not hold (backlog n-3f3bca).** On 2026-11-29 a sandboxed worker printed `commit 3f50c44` and a clean tree, yet its branch held no commit beyond main and the object was in no repository; the lane gated main's own tree, went red, and the work went with the worktree. The lane's check compared the branch with the lane's start branch and the commit it started at, so a branch at a main that moved during the run passed it: measured with a stand-in worker, a new branch at the moved main and the worker's own branch moved onto it were both gated, and on a green gate "accepted" with nothing merged, an untracked file lost with the worktree. Now, before any rebase or gate, a branch with `git rev-list --count <main>..<branch>` at 0 stops the lane with `STOP: the branch holds no commit beyond <main> (see <job>.out); worktree kept at <path>` (exit 3), a dirty tree kept as a `wip:` commit on that branch first. A commit id the worker's output names, as `commit <hex>` or git's `[<branch> <hex>]`, that `git cat-file -e <id>^{commit}` does not find stops it with `STOP: the worker named commit <id>, which this repository does not hold`, the worktree kept; a hash in a URL or a test name is not read. `just fleet regate` refuses a branch main already holds before its worktree. The fleet lane of the self-test proves the new branch at a moved main, the branch moved onto it, the dirty tree kept as WIP, the unheld commit, an ordinary worker that names its real commit beside a URL and a test name still merged, and the regate refusal; each check went red with its rule removed (the URL check with the pattern widened).

**An agy worker in a group shell runs commands again.** Its sandbox refused every command with "globs not supported", because the group's deny paths reached its settings ending in `/**`. `delegate_agy` now drops one trailing `/**` and a trailing `/` from each group path (`read_file(/abs/dir)` already covers everything under dir on Antigravity CLI 1.5.13) and leaves out the shell-wide `<shell>/*` write deny, since groups.py already lists every child of the shell beside it. A read-deny path still becomes read, write and edit rules. A write-deny path now becomes only write and edit rules, so the worker can still read its own specs, notes and skills. groups.py and the other workers' deny writers are unchanged. The delegate lane of the self-test builds the agy settings for a group shell and checks that no rule has a `*`, that the group's `brain/secrets` stays denied for read, write and edit, and that the worker's own shell files stay readable.

**An opencode background service that a delegate run or a review started is stopped by its process id when the run ends, and one that was running before is left (backlog n-1e9903).** A worker's own opencode call starts `opencode serve --service`, which outlived the run: after a night of opencode lanes and the review's live checks one was found listening for thirteen hours, holding a port, memory and a session store, and resuming sessions it took for interrupted. Measured on opencode 2.4.1 in a throwaway home: `run --standalone`, the call the delegate and review.py make, starts only a private `serve --stdio --port 0` child that ends with it; any command without `--standalone` starts the service, with parent PID 1 and a session of its own, its pid in `$XDG_STATE_HOME/opencode/service.json`. No flag, environment variable or `service set` key stops that, so `--standalone` stays and a guard is added. `just delegate`, `just review-week` when it calls opencode or glm, and the review's live check note this user's services (argv `opencode serve --service`, or an interpreter running a file named `opencode`; each is its PID and start time) before the run, and after it stop each new one by its PID, TERM then KILL, never by name. The report and the review's output say `stopped opencode service <pid> this run started` or `left opencode service <pid> running, it was there before`. The delegate and review lanes of the self-test use a stand-in `opencode` that starts a detached fake service: the one the run started is gone and named, one started before the run is alive and named as left, and an unrelated new process with `opencode serve --service` in its command line survives. Each check went red with its rule removed.

**An opencode worker cannot read a `.env`, `.envrc` or any other denied secret at the project root (backlog n-14ec53).** opencode turns a read pattern into a regex (`*` is `.*`) and matches it against the path relative to the project, so the delegate's `**/.env` deny needed a `/` before `.env`: measured on opencode 2.4.1 with the real CLI and the delegate's own config, a fake `.env` at the root was read while `sub/.env` was refused. review.py's config already denied each pattern at the root as well; the delegate's did not. The delegate's opencode config is now built from one list, `delegate_secret_reads` in core.just, the same as review.py's `SECRET_READS`, and denies each `**/` pattern without its prefix too, in the order review.py uses. The other workers' lists were checked for the same miss: Claude Code 2.1.332 refused a root `.env`, `.envrc` and a `sub/.env` with `Read(**/.env)` as a flag and in settings (measured, nothing to fix); the macOS sandbox and agy match absolute paths, so the root is held; kimi (picomatch) and grok were not probed live, and nothing was loosened. agy denies only the root's `.env`, not one below it (n-6f2a91). The delegate lane of the self-test checks that the generated config denies every `**/` secret at the root, that its read rules are review.py's key for key and in order, and, through `.ai-backbone/fixtures/delegate-live.py`, that the real opencode with that config reads README.md but neither a fake root `.env` nor a fake `sub/.env`, in its answer or its log; without opencode or a sign-in it prints a SKIP line.

**`just release 0.1.0` cuts that SemVer version (backlog n-e7f8df).** A project whose spec names a SemVer first release could only get CalVer. `just release <X.Y.Z>` now takes one SemVer version (three numbers without leading zeros, an optional pre-release such as `-rc.1`; `0.1`, `v0.1.0`, `01.0.0` and `1.0.0+build` are refused with one line) only when it is above every version tag there is in SemVer order (pre-releases and CalVer tags counted), and names the newer tag otherwise. Its notes are its own `## [X.Y.Z]` section when CHANGELOG.md has one (an undated heading gets today's date; a non-empty `[Unreleased]` beside it is refused, its lines named), else `[Unreleased]` as a CalVer release; both paths keep the two runs, the tag and the layer's `_set-version`. A plain `just release` stays CalVer and, after a SemVer tag, says so once; `versions = "semver"` at the top of `.ai-backbone/project.toml` makes it ask for the version, and doctor says which.

**The fleet's dispatcher reserves the disk a running lane's build is still going to fill (backlog n-467806, the reservation half).** On 2026-11-28/29 three lanes of one Rust repository each built a target of about 60 GB and took the disk from 79 to 53 GB in 40 minutes: the dispatcher checked only the free space the monitor saw, and a lane started a minute ago had not written its target yet. A lane's end now measures its worktree's build folders with `du -sk` (`target/` when the repository has a `Cargo.toml`, else, and instead, what `build_dirs` under `[fleet]` in its `.ai-backbone/project.toml` names) and keeps the largest seen per repository in `build-peak` in `FLEET_HOME`; only a measurement is written and the peak never goes down. Before it starts a job of a repository with a peak, the dispatcher counts each running lane of a repository with a peak as that peak minus what its worktree holds now (never below zero; a lane under two minutes old with no worktree yet counts its whole peak, one whose worktree is gone nothing), and starts the job only while free disk minus those minus its own peak stays at `DISK_MIN_GB` or above. Otherwise the job waits untouched in the queue, as behind `MAX_PER_REPO`, with one `DISK-RESERVE` line every half hour naming the job, the free space, the reserved space and the floor; it wakes nothing. A repository with no peak starts as before, and `DISK_MIN_GB=0` turns the reservation off with the floor. A lane's reading is cached a minute and never taken under a lock a gate waits on. `just fleet` shows the reserved figure beside the free one and `just panel` adds it to its disk row (`disk_reserved_gb` in `--json`). Lanes still build their own targets: sharing a target per profile, the note's other half, waits on the maintainer. A new self-test lane (`just self-test-lane fleetdisk`, also in the rest lane) uses a stand-in sampler for the free disk and `FLEET_SIZER`, a new seam, for `du`: a 60 GB peak with two lanes at 5 GB and 120 GB free refuses a third start at a 60 GB floor and says DISK-RESERVE once; the same at 250 GB starts it; a repository with no peak starts beside the waiting job; the peak only grows; a lane whose worktree is gone counts as zero; and a real lane's end records the peak. Each rule's checks went red once with it broken.

**Each fleet lane gets its own free port for every port variable its project declares (spec 050).** A lane's gate went red not on its code but because a parallel lane of the same web repository had its Vite server on the one fixed port, and its regate passed only after the port was set by hand; any two lanes of one web repository did the same. A project now names the variables its tests read a port from, `[fleet] ports = ["E2E_PORT", ...]` in its `.ai-backbone/project.toml`, and a repository of a group or forks shell with no such key the shell's `[repos.<name>] fleet_ports = [...]`. Both are read by one reader, `toml_pairs`, which `[fleet_refs]` now goes through too; it takes a string value or a list, over several lines and with comments. A name must be an upper-case shell variable name and none the shell, git or the fleet reads (`PATH`, `GIT_*`, `FLEET_*`, ...); anything else is refused with one `PORT:` line and nothing is set for it. When a lane starts it takes, for each name, the lowest port in `PORT_RANGE` (`fleet.conf`, default `20000-29999`) that nothing listens on (`lsof`, else `ss`, and a connection tried on 127.0.0.1 and ::1) and no other live lane or regate holds, under a lock, records it in `$FLEET_HOME/ports/<job>` under its process id, says `PORT: <NAME>=<port>` in the job's log, and exports it to the worker, the prepare command, every gate and the gate after a rebase. `just fleet regate` picks its own the same way, never the project's default. The record goes at the lane's end, and a dead process's by the dead-lane cleanup in `lanes()` and at the next pick. A project that declares nothing gets nothing set, as before. No product repository is touched: declaring a product's names is the desk's step in its shell. A new self-test lane, `just self-test-lane ports`, builds fixture repositories and a group shell: two lanes of one repository that declares `E2E_PORT` at once get two ports, each worker and gate seeing its own; a port a fixture listener holds is skipped, with `lsof` and with the connection alone; a port is free again after its lane ends and after its process is killed; a regate takes a port of its own beside a live lane; a group-shell declaration is read and a bad name refused; no declaration sets no variable. Each check went red once with its rule broken.

**`just project-note` reaches a repository of a group or forks shell (spec 048).** From a group shell, a note to a project in another shell found nothing: the recipe looked only one and two folders below the backbone's parent and one folder above it, and a project it did find in a shell would have been written into `repos/<name>/brain/`, which a shell's repository does not have. Projects are now found by one walker, `_project-dirs`, which `_sibling-names` also reads: the old places, plus a group or forks shell's `repos/*/`, and, when the backbone sits in a shell's `repos/`, that shell and the shells beside it. A note to a shell's repository goes into the shell's `brain/<name>/notes-from-projects.md`, in that project's `brain_lang` (its `docs/rules/<name>.md`, its own `AGENTS.md`, then the shell's), only where the shell's git ignores that path. Typed inside `repos/<name>/` (or with `AI_BACKBONE_GROUP_NAME` set), the sender is that repository, never the shell: the note says `from <name>`, the record goes to `brain/<name>/notes-to-projects.md`, `just backbone-note` hands `_note-check` the repository instead of the shell (measured before: it passed the shell), and `just session-start` shows that project's open notes (from the shell itself, every project's). The backbone's name check now knows a shell's repositories, and, as `project-note` always did, a project one folder above the backbone's parent (n-88393e); the shell's own folder name, a word like `forks`, it does not. The suite's neighbour fixture moved one folder down, so the suite's other projects are not its neighbours. The notes lane of the self-test (`just self-test-lane notes`) builds a stand-in backbone, a single project, a group shell with two repositories and a forks shell, and checks each direction, the receiving session-start, the refusal where `brain/` is not ignored, two repositories of one name, and backbone-note's sender. The tracked files that named a fork the wider search now finds say "a fork" instead, so the privacy checks stay as strict as they were.

**A fleet gate never builds through a broken sccache server (spec 050; backlog n-54bc6d).** Before each gate whose environment builds through sccache, the lane and regate check the server: it answers `--show-stats` in 5 s, and the `TMPDIR` it started with still exists (read with `ps -E`, measured on macOS 27.2.1). A broken one is restarted through `_sccache-stable` with the stable temp folder, under a lock per port, and one `SCCACHE-RESTART: <port> <reason>` line is written. The fleet lane of the self-test proves it with a fake sccache.

**A sandboxed worker in a group-shell lane's worktree commits on its own branch (backlog n-09385f, n-10ac72, n-76b617).** On 27 and 28.11 sandboxed workers in fleet lanes ended with a dirty tree and no commit, and twice one ran `git init` and committed in a repository of its own inside the worktree. Measured on macOS 27.2.1 with git 2.56.1 in a fixture shell laid out as the lane lays it: every git command, `git rev-parse --git-dir` included, stopped with `fatal: Invalid path '<shell>/repos': Operation not permitted`. The worktree's `.git` file points into `<shell>/repos/<proj>/.git`, and git resolves that path folder by folder; the profile allowed the common dir but no look at the folders above it, and the other-repositories deny covered `<shell>/repos/<proj>` itself. With those looked at, a commit then printed `Unable to create .../packed-refs.lock`: git 2.56 takes that lock when it deletes CHERRY_PICK_HEAD. The common-dir allow was also too wide: it let the worker write every other worktree's index and HEAD, every branch and the main checkout's index and HEAD. The Seatbelt profile now reads the common dir whole and writes only `objects/`, the worktree's own `worktrees/<name>/`, its branch's ref and reflog with their locks, and `packed-refs.lock`; a reftable repository gets its `reftable/` folder. The bubblewrap port binds the common dir read only with the same writes over it, the branch's folder rather than its file (not measured: no bubblewrap on this Mac). The worker starts with `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_COMMON_DIR` and `GIT_OBJECT_DIRECTORY` unset, and a tree git cannot read is reported `tree: unreadable`, not `tree: clean`. A new self-test section (in the delegate lane, alone as `just self-test-lane sbxgit`) builds the shell with two lanes and runs git under `sandbox-exec`: git answers the worktree's admin folder, a commit lands on lane A's branch, lane B's tree, admin folder and branch and the main checkout's index, HEAD and packed-refs stay unwritten; the delegate lane's fleet-lane job now runs in a real linked worktree and commits there. Each check went red once with its rule broken. The desk's own lane script and each project's installed `core.just` get this with the next backbone release.

**A fleet lane's worktree has what its gate reads (spec 050; backlog n-d7efb8, n-9a8f0b, n-f99423).** Three gates went red for reasons outside the branch. After main gained a JavaScript dependency, every lane cloned main's `node_modules` from before it, and each gate failed with "Cannot find package" until someone reinstalled main. Now a lane compares each `node_modules` folder's `package.json` and lockfile in the worktree with what the copy was installed from, when the lane starts and again before each gate. That is the main checkout's files, or nothing when main's folder is older than main's own lockfile. When they differ it runs that tool's frozen install (`npm ci`, `bun install --frozen-lockfile`, `pnpm install --frozen-lockfile`, `yarn install --immutable`) in the worktree's folder only, its output in the lane's log. A failed install is one line, and the gate runs and fails as it would. A gate that reads an ignored reference checkout (a fork's `target/refs/<upstream>`) found nothing in a fresh worktree. The lane now links each one in from the main checkout, never as a copy: the ones `[fleet_refs]` in the repository's `.ai-backbone/project.toml` names (in a group shell, `[repos.<name>.fleet_refs]` in the shell's), else every folder in `target/refs/`. On macOS the gate runs under a Seatbelt profile that denies writes there. Elsewhere, a write found in a reference after the gate stops the lane with REF-WRITE before main moves. A reference pinned there (`google-A2UI = "36725ee"`) is compared with `git -C <ref> rev-parse HEAD` before the gate. At another commit the gate is refused with one REF-DRIFT line naming the reference, the pin and what was found. The branch is kept and the gate recorded for `just fleet regate`, and the lane never moves the reference. REF-DRIFT and REF-WRITE wake the desk. The fleet lane of the self-test checks each case with a stand-in `npm` and a reference repository of its own.

**`just template-update` refuses, before it writes anything, a new core recipe whose name the project already uses (n-905ac8).** On 2026-11-26 a new core recipe, `fleet`, had the name of a recipe in a project's own Justfile, and after the update every `just` command in that project failed, the one that could have fixed it included. Measured on just 1.59.0: a name defined in both the Justfile and an imported `core.just` or `stack.just` stops just with "recipe `fleet` first defined … is redefined", whether the recipe is public, private (`_x` or `[private]`) or has other parameters; `set allow-duplicate-recipes` in any of the three lets two recipes share a name; an alias sharing a name with a recipe or another alias breaks even then. Before any file is copied, the update now lists the recipe and alias names of the incoming `core.just` and of what the project loads today (both from `just --dump --dump-format json`, never from the recipe text), takes away the names of the core it has now, and refuses each name left in both, except two recipes under `set allow-duplicate-recipes`: exit 1, no file changed, one line per clash (`recipe 'fleet': in .ai-backbone/core.just (new) and in Justfile:42`, or `stack.just:4`), then what to do: rename the project's recipe, or drop it if the core one does the same. The backbone never renames a project's names. `just template-check` reports the same clashes and writes nothing. A new self-test lane, `clash`, builds fixture projects against a stand-in backbone that carries this core, and checks the refusal with both places named and every file byte-identical, the update after the rename, a clash in `stack.just`, `template-check`, a project with no clash, the allowed duplicate and the alias refused even then.

**The glm review adapter is proven read-only by the real opencode, and two holes it showed are closed (spec 042).** Until now the review lane gave stand-ins the adapters' argv and config, so nothing showed that the real CLIs refuse a write. `.ai-backbone/fixtures/review-live.py` now runs the real `codex` and `opencode` with what review.py's own `adapter()` and `run_call()` build. It works in a throwaway repository of fake files and asks the model to create a file, append to a tracked file and read a fake `.env`. A pass needs an answer, no file changed, the `.env` value not seen, and a denial named in the tool's own output. A tool that is not installed, glm with no `REVIEW_GLM_MODEL`, no sign-in, no network or no answer prints a SKIP line and is not a pass. A changed file fails even with no answer. On opencode 2.4.1 the first run read the fake `.env`: opencode turns a pattern into a regex and matches the path relative to the project, so `**/.env` missed a `.env` at the root. The review's opencode config now denies each secret pattern at the root as well. It also read the folder its inherited `PWD` named instead of its working directory, so `run_call` sets `PWD` to the repository under review. Measured on 2026-11-28: glm passed, and its check goes red when the config allows edit and write. chatgpt was skipped because codex-cli 0.172.0 is not signed in here.

**`just review-week` can call chatgpt and glm, each held to reading (spec 042, task 3).** `review.toml` listed glm and chatgpt, but choosing either refused the run, so a project with a GLM or ChatGPT subscription could not point a review at it. chatgpt now runs `codex exec`, flags read from `codex --help` and `codex exec --help` on codex-cli 0.172.0: `--ephemeral`, `--ignore-user-config` (a person's MCP servers, hooks and sandbox stay out; sign-in still works), `--ignore-rules`, `approval_policy="never"`, web search, apps, plugins, hooks, computer and browser use off, and a permissions profile of the run's own that reads the disk, writes nothing and sets every secret path the delegate denies to `none`. `-s` is not passed, since `-s workspace-write` was seen to replace such a profile. The findings come from codex's last message (`-o`), not from what a command printed. glm is opencode under the same config that denies edit, write and shell, with the model `glm_model` in `review.toml` or `REVIEW_GLM_MODEL` names; with none, or one that is no GLM model, it is refused before the secret scan and nothing is sent. grok stays refused. The review lane of the self-test runs both through stand-in `codex` and `opencode` that record their exact argv and config and try a write in the repository, which is refused and leaves no file; then, when the real CLI is installed, codex's own sandbox is given the review's overrides and refuses a write and a read of `.env`, and `opencode debug agents` resolves the config to deny edit and shell, neither with an account or a provider call.
**`just session-start` says when a weekly review is due (spec 042).** The spec's first question was answered with "the desk, once a week, through its session start", but nothing reminded it, so `just review-week` ran only when somebody remembered. In a project whose `review.toml` says `cadence = "weekly"` (or names no cadence), session-start now prints one `Review: … -> just review-week` line when the commit in `docs/reviews/.last-review` is more than seven days old by its committer date, or names no commit here; with no `.last-review` yet it says a first review is due. `cadence = "per-release"`, no `review.toml`, or a review in the last seven days print nothing, and nothing this reads can stop session-start. It uses git's `%ct` and `date +%s`, the same on macOS and Linux. The self-test's review lane sets commit dates with `GIT_COMMITTER_DATE` and checks eight days (due), six (quiet), per-release, no `review.toml`, no `.last-review`, and a commit that does not resolve, with session-start exiting 0. `docs/how-it-works.md` and the delegate skill say so.

**Spec 047's open acceptance boxes are each backed by a check, and the conversion has a written plan.** The shell layout's save, publish, publish gate and `just shell-convert` already had their checks in the self-test's shell lane, but the boxes stayed open, and nothing showed that a language layer's `build` and `lint` run in `repo/` as `test` does. The shell lane now runs the Rust layer from `.ai-backbone/examples/stack-rust.just` against a stand-in `cargo` that records where it ran: `just build`, `just test` and `just lint` call cargo in `server/` in a single repository and in `repo/` in a shell. With `just release` and `just publish` already checked there, the four boxes are ticked. Spec 047's last task, converting the maintainer's projects, is not done from this repository: a conversion plan section now gives the desk the order (public projects, then forks, then private ones), the checks before and after `just shell-convert`, the stop on a secret in the history, and the approval before the first publish. A check reads every `just` recipe the plan names and fails if a project has no such recipe.

**`just panel`, the maintainer's one screen (the owner, 2026-11-28).** Asked for the admin table, the owner wants the same short tables every time. `just panel` prints them in `brain_lang` (Turkish headings for `tr`), about 40 lines of markdown: the lanes running now (title, pool, repository, time), each pool's first five queued jobs in the dispatcher's order with a priority job marked, the limits (each pool's quota state with the 5-hour and weekly share left, when each resets and how many jobs may start now; the disk against `DISK_MIN_GB`; the machine HOT or COOL), what waits for the maintainer's word (draft specs, notes whose status says a decision waits), the open lines of `brain/owner-tasks.md`, the last 24 hours' accepted and stopped jobs (the newest eight by title) and one suggestion (a hot machine, a full disk, a quota hold, an empty queue, jobs piling up on one repository). With no fleet config the fleet's sections are left out; `--json` prints the same as one object; a project's own `panel-extra` recipe goes at the end. `fleet.sh panel` draws it, so the fleet's own readers (its lanes, queue order and allowance) are the ones it shows. A new project shows 76 recipes. The self-test's panel lane builds a fake fleet (a sleeping stand-in lane, queued jobs, a quota and a monitor state, a fleet.log) and checks the format in Turkish and English, the 40-line limit and the table columns, the JSON, the empty state, the no-fleet case and the panel-extra seam. `docs/fleet.md` says what each row reads.

**The fleet's dispatcher reads a queue whose path holds a space (spec 050).** The dispatcher listed a pool's queue as words, so with `FLEET_HOME` under a folder whose name has a space (a HOME whose user name has one) every queued job was split into pieces, refused as a missing file and never started. It now reads the queue one path a line. The fleet lane of the self-test runs the installed dispatcher service as systemd would, from its `Environment=` lines and `ExecStart`, against a state folder named `state & co`, and checks a job dropped in the queue started, gated and merged to main; it reads the dispatcher's interval from the plist and the timer install wrote and fails above 120 seconds; and it checks `just fleet`, the recipe, shows the job running and then done. Spec 050's dispatch box is ticked with these checks.

**`brew upgrade` is allowed, not denied, in the Claude Code settings.** `.claude/settings.json` denied `Bash(brew upgrade:*)` from the first version, so a deny that outranks every allow refused the upgrades the backbone itself asks for: `just tools-update` moves just, gh and uv with `brew upgrade`, and the freshness rule says a tool behind is the first job. On 2026-11-27 a tool's 0.7.1 → 0.7.2 upgrade was refused this way even with an allow rule in the user's own settings. Upgrading a tool that is already installed now sits in `allow` beside `brew update` and `brew outdated`; installing a new tool globally is still the person's call (AGENTS.md §7), and `sudo` stays denied.

**A desk skill for the session that runs the fleet, off unless the project turns it on (spec 050, task 6).** A managing session learned how to run the fleet from one workspace's private notes: what to read, what each event that wakes it means, what to check before a branch reaches main, and how to hand off before its context runs out. `.agents/skills/desk/SKILL.md` now says it in plain English: the desk writes no product code; it reads `just fleet`, `fleet.log` and each job's `.log`, `.out` and `.gate`, and the queue, started and refused folders; it waits on `just fleet-watch` in the background; on READY it reads the worker's report and the diff, runs the gate or reads its log, then accepts with `just fleet regate` or sends the work back; on STOP it reads why and keeps the branch, the worktree and every uncommitted change; on QUOTA-HOLD or QUOTA-STOP it starts nothing new while running jobs go on; HOT and COOL wake nothing. Before accepting: the gate green on the branch, a spec box ticked only for what a test or measurement proves, docs that follow the code, no secret, and a `wip:` commit never merged as it is. A step a worker's sandbox blocks is measured by the desk and written into the next task; two failed tries go to the person; at half context it writes a dated hand-off section into the journal (what runs, what is queued, what waits on the person, how to restart the watcher), which the next session reads first. No seam made a skill optional, so the smallest one is added: `DESK=on` in `.ai-backbone/fleet.conf` (`DESK=off` in the example) makes `just sync-rules` copy the skill into `.claude/skills/desk/`, record it and say `desk skill on`; off, no copy is made, and a copy it made earlier is removed. The skill itself reaches every project, so a new project carries 76 files. The fleet lane of the self-test makes a fresh project and checks the skill absent from the Claude Code copies, their record and the AGENTS.md skill list with no config and with `DESK=off`; the commit check naming the missing copy once `DESK=on` is written; the copy, its record and the line after `just sync-rules`; the copy removed when turned off again; and that every `just` recipe the skill names is in the fresh project's recipe list, every `just fleet` subcommand is one `fleet.sh` takes, and every event word it names is one `fleet.sh` writes, so the skill cannot go stale silently.

**The fleet's refill planner, its prompt template and the focus list (spec 050, task 5).** A pool's queue ran dry overnight and stayed dry until the managing session wrote new jobs by hand. With `REFILL=on` in `fleet.conf` (off by default), each dispatcher pass now looks, at its end, for a pool whose queue holds `REFILL_LOW` jobs or fewer (1) and starts one planner for it in the background: at most once every `REFILL_EVERY_MIN` minutes a pool (60), one planner at a time on the machine, none on a hot machine, and none while the quota governor says STOP or HOLD for that pool or for `REFILL_QUOTA_POOL`, the pool whose quota the planner spends. The planner reads the project's prompt, `refill-prompt.md` beside the config, which `just fleet init` now copies from the new `.ai-backbone/examples/refill-prompt.md`; the fleet fills its placeholders: the pool and its worker, `REFILL_COUNT` (4), `REFILL_FOCUS` (the project's ordered focus list, as written), the job format, the rules it enforces with the pool's closed paths, and the staging, queue and started folders. It writes job files into `refill/<pool>.stage/` only. `REFILL_PLANNER` names the command that runs it (the prompt on stdin, `FLEET_REFILL_*` in its environment); empty, the default runs `claude -p` in the staging folder with `--tools Read,Glob,Grep,Write`, so no Edit, no shell (no git commit or push) and no Agent, `--permission-mode acceptEdits` for a write in that folder and `--permission-prompts none` refusing anything else (flags from `claude --help` on 2.1.332), stopped after `REFILL_TIMEOUT_MIN` (20). Every staged file is then checked exactly like a queued job, through the dispatcher's own checks, now one function: a plain `.job` file with a `---` line, header keys only `repo`, `gate`, `mode`, `prio`, `effort`, a task, a non-empty gate, a mode of merge or keep, a repository, none of `DENY_<pool>`, and at most `REFILL_COUNT` taken. A good one moves into the queue; each other one goes to `jobs/refused/` with one `REFILL <pool>: refused <file>: <reason>` line and is never queued; one `REFILL <pool>: done, <n> added` line ends it. No REFILL line wakes the event watcher. `just fleet refill <pool>` runs one by hand under the same rules and says why when it is not due, and `just fleet` says whether refill is on. A staggered pass now ends its start loop instead of returning, so the refill look still runs. The self-test replaces the planner with a stand-in that writes fixed files, against a temporary HOME: a low queue runs it once and a second pass inside `REFILL_EVERY_MIN` does not, one planner at a time, a staged job with an empty gate, a closed path, an unknown header key, no task, a file that is no job and one past the count each refused with a line and never queued while the good ones are, STOP and HOLD (for the pool and for `REFILL_QUOTA_POOL`) skip it and its end lets it run, `REFILL=off` never runs it, the filled prompt, the template `init` copies, and the default planner's flags against a stand-in `claude`. No check calls a model or the network.

**The fleet's system monitor, event watcher and mobile devices hook (spec 050, task 4).** The dispatcher started jobs on a machine already at full load or short of memory, a managing session had to poll `fleet.log` to learn that a job stopped or a pool was held, and a mobile project's simulators and emulators stayed up after its last job. `just fleet monitor`, which `just fleet-install` now runs every minute as a third timer (`ai-backbone.fleet.monitor.plist` on macOS, `ai-backbone-fleet-monitor.service` and `.timer` on Linux; uninstall removes it with the rest), reads the 5-minute load average and the CPUs, free memory and the free disk of HOME (macOS: `sysctl`, `vm_stat`, `df -Pk`; Linux: `/proc/loadavg`, `/proc/meminfo`, `df -Pk`) and writes `monitor.state`. Above `LOAD_PER_CPU_MAX` a CPU (2), under `MEM_MIN_PCT` percent free (10) or under `DISK_MIN_GB` (60) the machine is hot: no new job starts, nothing running is stopped, one `HOT <reasons>` line is written when it turns hot and one `COOL` line when it clears. The dispatcher's own disk check moved into the monitor and keeps its `DISK-LOW` line and 30-minute repeat guard; without the monitor's timer the dispatcher takes one reading itself. `just fleet` shows the machine first, calm with its readings or hot and why. `just fleet-watch` (or `just fleet watch`) waits for the next STOP, READY, LANE DONE, PUSH-WARN, QUOTA-STOP, QUOTA-SPARE, QUOTA-HOLD or DISK-LOW line, prints it and exits, so a session that runs it in the background is woken; it reads the log from its size at start and whole lines only, matches the event word at its place after the date, time and job, and never reads a process list, so neither an older line, a task title holding STOP, QUOTA-OK, HOT nor COOL wakes it, and it cannot match its own command line (n-8e0eb9). `MOBILE_REPOS` names the repositories whose tests boot devices: when the last running job on one of them ends its lane runs `DEVICES_OFF_CMD`, by default `xcrun simctl shutdown all` on macOS and `adb -s <serial> emu kill` for each running emulator, each skipped silently where the tool is missing, and never while another mobile job runs. The self-test feeds the monitor fixed samples through its sampler seam (`FLEET_SAMPLER`), so no check depends on the machine's load, and checks one HOT line over two hot passes with the job left in its queue and a running lane alive, the COOL line and the start that follows, DISK-LOW once, the dispatcher's own reading; the watcher on a READY appended after it started, an older READY, words out of place, a line written in two parts and every event word; the devices hook against stand-in `xcrun` and `adb`; and the monitor timer's plist and unit text with the three timers' install and uninstall file sets on both systems. No test installs a timer, shuts a real simulator down or loads the CPU. A new project now shows 75 recipes.

**The fleet's quota governor, and effort with its ceiling (spec 050, task 3).** The dispatcher started jobs while a pool had slots, whatever was left of its subscription's quota, so a night of jobs could use up the short window and leave the managing session nothing. `just fleet govern`, which `just fleet-install` now runs every five minutes beside the dispatcher (`ai-backbone.fleet.govern.plist` on macOS, `ai-backbone-fleet-govern.service` and `.timer` on Linux; uninstall removes them with the rest), reads each pool's usage through its provider: `PROVIDER_<pool>="codexbar <id>"` runs `codexbar usage --provider <id> --json`, and `none`, the default, means no quota rule and never a hold. From successive samples it measures the burn per running job and minute in the short window (about five hours) and the long one (about a week), subtracts what the running jobs will still burn, keeps `QUOTA_RESERVE` for the managing session, holds the long window to `QUOTA_WEEK_PACE` times its even pace, and writes how many jobs may start to `quota/<pool>.state`; the dispatcher starts at most the lower of its free slots and that. A window past `QUOTA_HOLD_SHORT` or `QUOTA_HOLD_LONG` holds the pool, and the governor writes `QUOTA-HOLD <pool> <reason>` to `fleet.log` once; near the short window's reset what would be lost may be used (QUOTA-SPARE); past `QUOTA_STOP` a QUOTA-STOP line is the last resort. Running jobs are never stopped. A provider that fails is one QUOTA-UNREAD line, and the pool runs on its slots until it reads again. Every threshold is a `fleet.conf` key with a starting value in the example; none is any company's measurement. `just fleet` shows each pool's state, its windows' use, reset, burn and room, and how many may start, or "no provider". A job's `effort=` line, else `EFFORT_<pool>`, never above `EFFORT_CEILING`: `effort=max` under a ceiling of `xhigh` runs at `xhigh` and the job's log says so once. The lane hands the level to `just delegate` as `DELEGATE_EFFORT`, which the claude worker passes as `claude --effort` (the levels `claude --help` lists on 2.1.332); the other workers keep their own default. The self-test feeds the forecast three fixed samples and checks both windows' burn, the reserve, the running jobs' burn, the even pace, the spare and the last resort; a stand-in `codexbar` and a temporary HOME show a full window holding the pool with a QUOTA-HOLD line while a running lane is left alone, a pool with provider `none` started despite a hold left in its state, and both systems' governor timer text and install and uninstall file sets. No test calls CodexBar or loads a timer.

**A kimi worker starts inside the sandbox (DELEGATE_SANDBOX).** Every sandboxed kimi job died at once: node exited 134 with a "Native stack trace" from `InitializeOncePerProcessInternal` and nothing else, seen on 2026-11-24 and 2026-11-25, under launchd and outside it. The cause was not kimi's state, the keychain or JIT memory: `just delegate` sends the worker's stdout and stderr to the job log in `~/.cache/ai-backbone/delegate/<repo>/`, which the profile refused, and node checks its standard descriptors at start (`fstat`) and aborts when that check is refused. A pipe or `/dev/null` passes, which is why the earlier hand runs and the self-test's stand-in (`node --version >/dev/null`) never saw it. Measured on macOS 27.2.1, node 26.13.1, kimi-code 2.7.2: under the old profile `kimi --version >job.log` exits 134; with `(allow file-read-metadata (literal <job log>))` alone it prints 2.7.2, and `kimi -p` answers. Allowing the log's data reads or writes does not help, and is not given. `just _sandbox profile` takes `--log <file>` for that one rule (bubblewrap needs none), and `just delegate` passes its log. Inside, `cat` of the log, of `brain/secrets` and of `~/.ssh` still fails with "Operation not permitted". The self-test runs a kimi stand-in under the profile that starts node on the job log and probes `brain/secrets` in its repository and the group, `~/.ssh`, a sibling repository and kimi's `config.toml`; with the fix taken out, two of its checks fail.

**`just fleet-install`: the fleet's dispatcher runs every minute, and a lane keeps the machine awake (spec 050, task 2).** Until now a person or a session had to run `just fleet dispatch`. `just fleet-install`, run in the project that holds `.ai-backbone/fleet.conf`, writes one timer for this user: on macOS a launchd agent, `~/Library/LaunchAgents/ai-backbone.fleet.dispatch.plist`, loaded with `launchctl bootstrap gui/<uid>`; on Linux a systemd user service and timer in `~/.config/systemd/user/`, enabled with `systemctl --user enable --now`. It prints each file it wrote and where the logs go, and running it again rewrites only what changed. The timer runs the fleet's installed copy (`bin/fleet.sh`) with the config's path and the installing shell's `PATH`; the project's own `fleet.sh` rides along as `FLEET_SRC`, so a pass after a backbone update installs the new copy, renamed into place, for the lanes it starts. The lanes outlive the pass that started them: the agent sets `AbandonProcessGroup` (launchd kills what is left in a job's process group) and the service `KillMode=process` (systemd stops what is left in a oneshot service's group). A timer's own output goes to `timer-<name>.log` beside `fleet.log`. `just fleet-uninstall` unloads and removes exactly the files install listed in `timers.installed`, and without that list only the fleet's own names that carry the line install writes into each. The quota governor and the system monitor join later as one line each in `fleet_timers`; none is installed now. A running lane, and `just fleet regate`, now holds the machine awake: `caffeinate -s -w <lane pid>` on macOS, `systemd-inhibit --what=sleep` on Linux, both ending with the lane, a killed one too. On 2026-11-26 a Mac on AC power slept after one idle minute and a night's lanes froze for eight hours, because only the managing session's turn held it awake (n-274761). The self-test writes the plist and the units into a temporary HOME, checks their text (and `plutil -lint` where it exists), the file set after install, a second install and uninstall, and stand-ins stand for `launchctl`, `systemctl`, `caffeinate` and `systemd-inhibit`, so no test loads a timer or holds the machine awake. `review-week`'s comment, which task 1 had left above `fleet`, is back above its recipe. A new project now shows 74 recipes.

**`just fleet`: a queue of `just delegate` jobs, a dispatcher and one lane runner (spec 050, task 1).** A maintainer with several worker subscriptions and many repositories ended up with a session that did nothing but start workers, poll them, re-run red gates and watch the machine; one workspace ran that as private scripts, and the scripts broke in ways that are now rules in code. `.ai-backbone/fleet.sh` reaches every project. A job is a small file in `~/.cache/ai-backbone/fleet/jobs/<pool>/` (`repo=`, `gate=`, `mode=`, `prio=`, `---`, the task); `just fleet dispatch` runs one pass that starts queued jobs, priority first and oldest next, while a pool has free slots (its `MAX` minus its running lanes, within its daily cap), at most `MAX_PER_REPO` a repository and one start every `STAGGER_SEC`; a job with an empty gate, a bad mode, no repository or a path its pool may not touch is refused with a line saying why. One lane runner does what two private ones did and had drifted apart on: its own worktree on `fleet/<job>` with its own copy of `node_modules` (an APFS clone or a reflink where the disk can), `just delegate`, then under the repository's lock a rebase on main, the gate and a fast-forward that is read back, so the lane says ACCEPTED only when main holds the gated commit. Work the worker left uncommitted, or a stopped lane's, is kept as a `wip:` commit. A lane writes its log first, so a terminal that went away costs nothing (measured: bash kept a line its own printf could not write to a closed pipe and flushed it into the next file it wrote). It ends by stopping the CPU-load helpers (`yes`, `stress`) its job started, by PID, found by the folder they started in, the job's mark in their environment or their parent (macOS 27.2 shows no environment for its own binaries, `/usr/bin/yes` among them), and the last lane to end shuts the simulators and emulators the jobs booted, never one that was up before. A wait reads a PID file and never matches its own command line, and the lanes run a copy installed as a new file renamed into place. `just fleet regate <repo> <branch>` gates a kept branch again with the gate its lane recorded; `just fleet` prints one page; `just fleet init` writes `.ai-backbone/fleet.conf` from `.ai-backbone/examples/fleet.conf`. `docs/fleet.md` describes the job format, the config and a lane. The scheduler install, the quota governor, the watchers and the refill planner are the spec's later tasks. A new project now shows 72 recipes and carries 75 files.

**A group shell's own commit passes its lint hook; an unsaved backbone update says so.** A group shell's commit of `.ai-backbone/project.toml` and `docs/rules/` was refused by the lint hook with "name the project" and went in only with `SKIP=lint`, although the guard that skips the route (a5e2d76) was on disk. The cause: that guard sat in a backbone update copied by `just template-update` and never saved, and prek sets unstaged changes aside before any hook runs, so the hook ran the older saved `core.just`, which had no guard. None of the suspects held: the hook's git variables, an exported `AI_BACKBONE_GROUP_NAME`, another `core.just` or another hook. Run through the hook prek installs, the guard holds once it is saved. `just template-check`, which `just session-start` and `just doctor` run, now says when the backbone on disk is not saved, since the hooks run the saved one until it is; it used to say "up to date" over the unsaved copy. New group checks commit project.toml and `docs/rules/` through the installed hook with no SKIP, commit with a project named (that project's lint runs, and a red one still refuses), and show a guard left unsaved failing in the hook while template-check names it (n-7625bc).

**`just review-week`: a model that wrote none of the week reviews it (spec 042).** Workers write most of the code now, and a model reviewing its own output repeats its own blind spots. `review.toml` at a project's root lists the reviewers it has an account with (`reviewers` in order, an optional `security`, `cadence`); a missing file, an unknown key, an empty list or a `security` outside the list is one plain line and exit 1. `just review-week` takes the commits on main since `docs/reviews/.last-review` (the last 7 days the first time) and gives each its author: the worker `just delegate-accept` recorded, or the desk's model, claude. For that, `just delegate` now records each round's worker on the branch, and accept writes every commit that reached the base, its worker and its branch into `.git/ai-backbone/accepted`. The reviewer is the first listed name that wrote none of the range; when every one did, the recipe refuses and names who wrote what, and a `security` reviewer that wrote some of it is refused the same way. The backbone's scanner (a new `review` mode of `_publish-scan`) and, when installed, `gitleaks dir` over the added lines read the range before any call; a secret stops the run. Then design, security and tests are one read-only call each: claude with `--tools Read,Grep,Glob` and every write denied, kimi under a deny block in its config that is put back afterwards, opencode with edit, write and shell denied; a range above `REVIEW_BYTES` is split by top-level directory. The report, `docs/reviews/<YYYY>-W<ww>-<reviewer>.md`, gives each finding its file and line, lens, claim, failure scenario and severity, marked unverified, and each lens's model and time; `.last-review` then moves to the reviewed tip. `--dry-run` prints who wrote what and who would review. The `chatgpt` and `glm` adapters and the session-start reminder come later. A new project now shows 71 recipes and carries 74 files.

**The spec template asks why the change belongs here; UI changes are accepted after the screenshots are seen.** A spec said what and why, but never why the change belonged at that level rather than in a project, a module or the app, and a library's spec had no place for the signature it adds or the usage it breaks. The template that `just spec` copies now asks "Why here, not in a project, a module or the app?", asks a hot-path change for its numbers before and after, and has two optional sections, Public API (signature and purpose) and Breaking changes (old and new usage); the spec skill says the same. And a green headless walk passed over clipped text and an unreadable primary button on 2026-11-21: the design skill's new rule 18 accepts a UI change only after the session has looked at the walk's screenshots at phone and desktop width, light and dark where both exist, and named what it checked, with automated WCAG AA contrast and clipped-text checks where the test API allows. A self-test check makes sure a fresh spec carries the "Why here" line.

**`just hooks-install` leaves a fresh clone clean, and hooks keep git's environment out of lint and test.** In a fresh plain clone, `just hooks-install` wrote this machine's hooks into the tracked `.claude/settings.json`, the tree was dirty, and `just delegate` refused until someone ran `git update-index --skip-worktree` by hand. Now hooks-install does that itself when the file is tracked, had no unsaved edits, and it changed it; a file with the maintainer's own edits stays visible. And the pre-commit and pre-push hooks handed git's own variables (`GIT_INDEX_FILE`, `GIT_DIR`, the commit's author ...) to `just lint` and `just test`, so a Flutter lint reported SDK 0.0.0-unknown; `_lint-if-any` and `_test-if-any` now run them without those variables, as the self-test already did (n-a00b7a, n-a6915e).

**A flaky-test ledger in brain/ that session-start lists.** A test that failed once in a parallel run and passed alone was either forgotten or chased at once. Now `just _flaky <test> "note"` writes one line to `brain/flaky.md` (date, short commit, test, note; private, never committed), and `just session-start` shows a FLAKY block with each test, how often it failed and when last, at most ten lines, and nothing when the ledger is empty. The second failure of the same test prints "second failure: <test> — now a task" and a line for the journal's next steps. `just _flaky` with no name lists the ledger. The session skill says when to call it.

**Browser walks take a machine lock and close the servers they started (`just _walk-lock`).** Walks run on fixed ports, so two at once on one machine collided, and a worker that died left its test servers listening; the next walk then failed for no reason (4 to 16 reds per full run on 2026-11-19, all but one green alone). A walk recipe in a project's `stack.just` now runs as `just _walk-lock <command>`: one walk at a time on the machine, behind a lock folder in the temporary folder that holds the holder's PID. A waiting walk says who holds it, and a lock whose holder is dead is taken over. When the walk ends, however it ends, every TCP listener that was not there before and that the walk started, or that runs inside the repository, is closed by its PID. The `just delegate` report also names each server still listening from inside the repository after the worker exited (`left listening: <pid> <command> <port>`) without killing it, and the delegate skill says that a red walk that passes alone is load: re-run it alone before calling it a bug. macOS and Linux; without `lsof` the lock still works and nothing is closed.

**`just fork-post` opens a cross-repository pull request (head `owner:branch`), one draft per pull request.** A pull request from a fork into the upstream needs its head as `<fork-owner>:<branch>`, and the forge refused the bare branch fork-post sent. `fork-draft` now reads the fork owner from the fork's `origin` URL (https or ssh form), records the head in the draft and shows it at approval; when the owner cannot be read the draft is refused instead of sent bare. A pull request into the fork itself keeps the bare branch. Pull-request drafts are now one file per branch, `drafts/pr-<branch>.json`, so a second draft no longer overwrites the first; `fork-approve` and `fork-post` take the branch, or pick the single pending draft and name the branches when there are several. An old `drafts/pr.json` is moved to its branch name once and needs approval again. Issue drafts keep their one file.

**`just delegate-accept` can squash a branch into one commit (`accept = "squash"`).** Some public repositories refuse merge commits and multi-commit fast-forwards on main, and the desk squashed each delegate branch by hand. Accept now has a squash mode: `DELEGATE_ACCEPT=squash` from the desk, or `accept = "squash"` in the repository's `.ai-backbone/project.toml` (or its `[repos.<name>]` table in a group shell). After the usual checks it puts one commit on the base with the branch tip's tree, made with the repository's identity and signed when signing is on; the message is the branch's subject for one commit, else the task title with the squashed subjects listed. The base moves onto it, the line says "squashed N commits into <sha>", and the branch is deleted. Without the setting accept fast-forwards as before; an unknown mode is refused before anything moves.

**`just delegate-accept` no longer accepts a branch onto itself.** Run from the delegate branch with that branch recorded as its own base, or in a checkout with no default branch, accept said "accepted X onto X", merged nothing, and the default branch never moved; the hand fast-forward people used instead left the worker's commits unsigned. A base recorded as the branch itself is now ignored and the default branch moves, with the commits signed as usual; a checkout with no default branch is refused in one line. `just delegate` on a `delegate/*` branch that is not accepted yet now refuses before a worker starts unless `DELEGATE_BASE` names that branch (a fix round), so a new job no longer piles onto an unaccepted branch: the line says to accept it first or check out the base. The delegate skill says never to fast-forward a delegate branch by hand, and how to re-sign when it cannot be avoided.

**A group shell's own commit no longer fails on 'name the project'.** In a group or forks shell, the commit hook ran `just lint`, which there is the route to one repository, and with two or more repositories every shell commit stopped on "name the project" (the one-repository case linted that repository instead of the shell). With no project named, the commit hook now lints the shell itself and the push hook tests the shell itself: a shell whose `lint` or `test` is only the route to a repository has nothing of its own to check, so the hook passes. A named save (`just save alpha …`) still runs that repository's lint.

**A group shell saves and publishes its own files (`just save shell`, `just publish shell`).** In a group shell with two or more repositories, `just save` and `just publish` refused "name the project", and naming one went to `repos/<name>/`, so the shell's own Justfile, `.gitignore`, `project.toml` and rules could only be saved with raw git. `just save shell "msg"` now commits the shell alone and `just publish shell` pushes it to its own remote, past the same checks as a one-project publish; neither touches a repository. `just save <name>` also takes the shell's own changed files (`.ai-backbone`, `.agents`, `.claude`, `Justfile`, `.gitignore`, `AGENTS.md`, `docs/rules`, …) into the shell's commit. The shell's lint hook lints nothing on such a shell-only commit, where it used to refuse "name the project". A repository named `shell` keeps its name.

**A fork keeps its upstream's commit style.** A group or forks shell's commit-msg stub no longer asks a fork's commits for this shell's conventional prefixes (`feat:`, `fix:`); the publish scan still reads every message. Until the hook links resolved (same release) no worker commit in a fork met that check, so the refusal of upstream-style messages (`text_view: Let …`) went unseen.

**graphify pin 0.9.115 -> 0.9.118.** `just tools-update` moved the installed copy and the pin with it. 0.9.118 publishes no notes; the wheel diff against 0.9.115 (read from PyPI) changes no command-line flag the backbone uses: it reports skipped audio/video files, caps export file names by the filesystem's `PC_NAME_MAX`, stops following bash `source` paths outside the scan root (GHSA-g6c9-j4vm-mwq4), gives colliding Rust impl members distinct node ids, and bumps the AST cache schema, so every map re-extracts once on its next refresh. `extract --code-only --no-cluster`, `query`, `explain` and `affected` answer as before (measured on graphify 0.9.118). just 1.59.0, prek 0.5.11, uv 0.13.9, gitleaks v8.30.1 and cargo-audit 0.23.0 are current.

**`just docs-audit [name]` reports stale docs.** In a group or forks shell it reads every repository under `repos/` (or the named one), in a single project or a `repo/` shell the one, and prints `file:line` candidates with a count: paths named in `docs/` and the README that are not there, `just <recipe>` commands no reachable Justfile defines, and `status: active` notes older than 60 days that have not changed in 60 days (the repository's `docs/`, and in a group the shell's `docs/specs/<name>/` and `brain/<name>/`). It is a report and exits 0 whatever it finds. It is a private recipe, so the list a person reads stays at its ceiling of 70.

**The backbone's own repository is a group project.** A group shell recognises a repository under `repos/` that is the backbone itself (its own `.ai-backbone/core.just` and `self-test.sh` at the root), registered with `kind = "backbone"` or not registered at all. `just delegate <name>`, `save`, `lint`, `repo-check` and `just test <name>` (which runs its `self-test`) take it by name; until now `delegate` called it an unknown project and lanes reached it by a special path. It always counts as `public_check = false`, is never the one-project default, keeps its own hooks, and `group-repair`, `group-strip` and a shell `publish` refuse it without changing anything.

**The operating system keeps opencode and kimi workers in their repository (`DELEGATE_SANDBOX`).** The deny lists were command text and the prompt, so a script the worker wrote could still read `~/.ssh`, `~/.aws`, `~/.config/gh`, `~/.googleplay`, `brain/` folders and other repositories. Now `just delegate` writes one profile per job (the private recipe `just _sandbox` in core.just, so a new project keeps its 73-file ceiling): a Seatbelt profile run with `sandbox-exec` on macOS, a bubblewrap argument list on Linux. Reads and writes are refused outside the job's repository, the system, the toolchains and their caches, and the worker CLI's own state; the credential folders, the keychain, iCloud Drive, CodexBar's provider keys (`~/.config/codexbar`, `~/.codexbar`, `~/Library/Application Support/CodexBar`), every `brain/` folder and every other repository are refused even where an allow covers them, and local sockets other than name lookup are refused, which keeps the ssh agent out of reach. On by default for opencode and kimi, off for the others; `on` for grok, claude or agy refuses (each keeps its sign-in where the profile refuses reads), and a machine with no sandbox tool refuses rather than run unsandboxed. The report names the profile. Measured on macOS 27.2.1 (Apple silicon): under the profile `cat ~/.ssh/config`, `ls ~/Desktop/projects/products/repos`, a `brain/` folder and `ssh-add -l` all fail with "Operation not permitted"; `cargo build` through sccache, `node`, `npm`, `just`, `uv`, `prek`, `graphify`, `git commit` and an HTTPS call work; a real `opencode run` (2.3.2, DeepSeek) and `kimi -p` (2.7.2) answered, and each one's own shell tool got "Operation not permitted" on `~/.ssh` and `~/Desktop/projects` while writing in its repository. kimi needs `KIMI_CODE_WATCH=0` inside it (it watches the whole home folder, and the run ended without an answer); sccache 0.20 needs a short `TMPDIR`, so each job gets `/tmp/abd.XXXXXX`. git stops on a config include it cannot read, so an include into a refused folder fails a worker's commit. The Linux path is written but not measured: no machine here has bubblewrap. The self-test runs a stand-in worker under the profile.

**Code maps follow every commit (spec 049).** Every repository under a group or forks shell gets a `post-commit` stub that refreshes its code map in the background (`graphify extract --code-only --no-cluster`, about 7 s on a 4113-file Rust workspace, nothing read by an LLM), one refresh at a time per repository, with the commit it was drawn at in `graphify-out/.head`; `.git/info/exclude` keeps the map out of the repository's commits. `just update-map` in a group shell maps every repository, `just session-start` says how many maps are at HEAD and refreshes the rest in the background, and the delegate worker is told to find code through `graphify query`, `affected` and `explain` before opening files. Until now no moved repository had a map and session-start said `Code map: none`. `AI_BACKBONE_NO_MAP=1` turns every refresh off.

**A delegate branch is named after the task.** In a group or forks shell the project or fork rules are put before the task, and the branch name was cut from them: every branch read `delegate/<date>-project-rules-for-<name>…` or `…-fork-<name>-work-only-inside…`. The person's own task (or its `Title:` line) names the branch again.

**A job's hook links resolve.** `just delegate` linked the repository's real hooks into the job's hooks dir by the relative `.git/hooks` path that `git rev-parse --git-path hooks` answers, so every link pointed nowhere: the job's commits ran without the repository's hooks, and `_shell-hooks` (`fork-push`, a group save) refused while the job ran. The path is now absolute (`--path-format=absolute`), and the self-test checks that every link resolves. The self-test also drops the author and `-c` settings git hands a commit hook (`GIT_AUTHOR_*`, `GIT_CONFIG_PARAMETERS`): run as the hook, they made the gate's identity check fail.

**Group shells save and accept by repository name.** `just save <name> "<msg>"` in a group shell now also names a repository under `repos/` that the tables do not list — the backbone's own sits there unregistered, so a repair never strips it; until now its name fell into the one-project default and was read as the commit message, and the desk saved it by hand. `just delegate-accept <name>` routes into `repos/<name>/` and accepts that repository's own delegate branch — the single one, or a refusal naming them all — with every check (running job, clean tree, fast-forward of the default or recorded base, signing, branch delete) reading that repository; until now it read the argument as a branch and refused. A group save's publish-on-send reads the saved repository's own `ai-backbone.publish-on-save` setting instead of the shell's. `test` and `lint` routes accept the same unregistered names. Single-project checkouts are unchanged: a name that is no repository and every `delegate/<…>` branch keep their old meaning.

**Group repositories get the shell's hooks.** A commit in `repos/<name>/` meets the shell's scans and `gitleaks protect --staged` on the staged files, its message meets the conventional-commit check, and a push meets the publish scan again; a repository that kept its own `.pre-commit-config.yaml` runs it alongside, both nets and not one instead of the other. The hooks are stubs in the repository's `.git`, so no backbone file returns to the repository, and a never-push repository keeps its refusing pre-push hook through every install. `group-add`, `group-strip` and `group-repair` install them, `just hooks-install` refreshes them in every repository under `repos/`, `just hooks-install <name>` one named one, and every group save keeps them in place.

**A backbone can stay on one machine.** `[backbone] publish = false` in `.ai-backbone/project.toml` turns off every fetch and push for that backbone: `just backbone-note` writes and commits its line in the backbone's own `docs/backlog.md` and says `kept local`, and `publish`, `save`'s publish-on-save, `release`, `session-start`, `template-update`, `carry`, `stable` and the note sender leave the remote alone. The switch defaults to on, so nothing changes until the line is added; this machine's `ai-backbone` has it off (owner's decision, 2026-11-23).

**Group repositories get a public readiness check.** `just repo-check [name]` checks every `repos/*` entry or one named repository for standard public files, backbone traces, absolute home paths in tracked files and a clean `gitleaks dir` scan. Each repository prints PASS/FAIL lines, the command ends with a summary and exits 1 on failure; a missing code of conduct or README build/test section is a warning. A forks shell, one repository or the whole shell can be exempted with `public_check = false`.

**Moved repositories keep their core helpers.** `group-add` and `group-strip` rewrite core-helper calls in the project's Justfile and `stack.just` to the group shell, without copying backbone files back or replacing project-local helpers. Shells without a stack gain repository-routed `test` and `lint` recipes. The idempotent `just group-repair <name>` fixes an already moved repository, runs its tests, and makes one local commit only when needed.

**Group moves honor never-push projects.** Repository rules, local-only config or an unconditional refusing pre-push hook make `group-add` use a local move without reading or cloning a configured remote. The dry run names the reason, `origin` is removed, and the push lock stays active after fresh history and later hook installation.

**Group moves keep ADRs in the project repository.** `docs/adr/` stays at `repos/<name>/docs/adr/` by default so project tests can read it. Previously untracked ADRs are copied there and included in the local strip commit, not moved to private shell storage.

**Group strips preserve project-owned files.** Before removing a file not owned by the manifest, `group-add --apply` and `group-strip` verify its shell copy, allowing move-only path rewrites, or preserve and verify it under `brain/<name>/from-repo/`. A failed preservation refuses the strip and names the file; a final line reports every removal category.

**A sandboxed delegate job no longer leaves a broken sccache server behind (n-31cb42).** When a sandboxed job's build was the first to call sccache, the server started inside the job kept the job's temp folder; the job ended, the folder was deleted, and every later compile on the machine failed "Failed to create temp dir" (exit 254) until someone restarted it by hand. Now, when `RUSTC_WRAPPER` names sccache, `just delegate` makes sure of the machine's server outside the sandbox before the worker starts, with `TMPDIR=~/.cache/sccache-tmp` and `SCCACHE_IDLE_TIMEOUT=0` (the private recipe `_sccache-stable`; one whose `--show-stats` or tiny compile exits 254 is stopped and started that way), checks from inside the sandbox that its port answers over loopback, and gives the worker that port and the wrapper, with no `SCCACHE_IDLE_TIMEOUT`, `SCCACHE_START_SERVER` or socket in its environment. The server is checked again after the job's temp folder is removed. A server the sandbox cannot reach means `RUSTC_WRAPPER` empty for that job and one `sccache:` line in the report. sccache 0.20.0's `--help` lists no switch that keeps a client from starting a server, so none is set. A self-test lane (`just self-test-lane sccache`) runs a sandboxed job against a fake sccache.

## 26.11.10 — 2026-11-22

**Windows is no longer supported.**

**Group workers are limited to their project (spec 048, task 3).** Grok, Claude, OpenCode, Kimi and Antigravity receive per-run rules allowing the selected project's shell material and shared skills, denying other projects, secrets and credential paths, and limiting writes to its repository. Delegation includes `docs/rules/<name>.md`; group forks retain upstream-rule acknowledgement and changed-digest refusals.

**Group commands name their project (spec 048, task 2).** `test`, `lint`, `spec`, `save`, `publish` and `delegate` accept a project name, optional in a one-repository group. Specs have independent numbering; saves and publishes touch only the selected project; delegate locks are per repository. Session start shows each project's local branch, unsaved work, open specs and last journal line without a network call.

**Group shells have separate project material (spec 048, task 1).** `layout = "group"` validates one `repos.<name>` table per own repository or fork, including visibility, remote and fork upstream. Session start creates separate spec, ADR, brain and rules paths for each project, plus ignored `repos/` and `lanes/` folders. Existing fork shells are unchanged.

**Fork forge fixtures are portable.** Python fake forges run with the current interpreter instead of a generated shell wrapper, and the offline cache check uses POSIX `cksum` rather than `shasum`.

**Session start summarizes a forks shell offline (spec 047, task 6).** One line per fork shows its branch and unsaved work plus cached upstream lag, open pull requests, review comments and cache age, with stale data labelled. All network-backed session blocks are disabled in a forks shell; only `fork-refresh` updates the cache.

**Fork issues and pull requests require exact-text approval (spec 047, task 5).** `fork-draft`, `fork-approve` and `fork-post` keep target, title, body, and pull-request base and branch in private draft state. Posting refuses a one-character change in any field; workers cannot approve, post or push. The forge write is a separate maintainer action and uses the approved JSON text unchanged.

**One private shell can hold many forks (spec 047, task 4).** `layout = "forks"` adds `just fork`, fast-forward-only `fork-sync`, explicitly cached `fork-refresh`, and separately approved `fork-push`. Fork-aware delegation runs only in `repos/<name>/`, carries root and nearer upstream rules, and stops delegation and pushes when their digest changes until acknowledged. Every fork push meets the existing secret and private-name gate; no command pushes to upstream.

**Shell and inner Justfiles stay separate (spec 047).** Nested backbone commands are pinned to the shell's Justfile even after changing into `repo/`; the inner repository's same-named recipes run only when called there deliberately.

**A refused conversion commit rolls itself back (spec 047).** If `repo/` refuses the commit that removes shell-only files, `just shell-convert` now restores the original layout, saved files and hooks instead of printing manual recovery steps.

**The shell publish gate scans tag messages (spec 047).** New annotated tags that `git push --follow-tags` can send meet the same secret and private-name scan as commit messages, including a tag on a commit already published. The public remote's tag objects are left out so an old tag does not block every later publish.

**Shell commands use the public repository (spec 047).** `just ci`, `just ci-init` and `just update-map` now operate in `repo/`; the map's ignore template still comes from the shell. `just session-start` shows `repo/`'s branch and unsaved work and skips every network-backed check in a shell.

**Delegate self-tests no longer depend on runner disk space.** The delegate harness sets a zero disk floor by default; explicit floor checks still override it, while the recipe's real 60 GB default is unchanged.

**A public project can live in a private shell (spec 047, task 1).** `layout = "shell"` in `.ai-backbone/project.toml` puts the code in `repo/`, a git repository of its own the shell ignores. The language layers root their folders at a new `code_dir` (`repo` in a shell, `.` otherwise), so `just test` and `just lint` run inside `repo/`; `just save` commits the code in `repo/` and the specs and notes in the shell with one message (named paths go where they are); `just publish` sends `repo/` to its public remote and the shell to its own private one, or keeps the shell local; `just release` tags in `repo/`. Without the line nothing changes, and no process runs to find out.

**The publish gate (spec 047, task 2).** Before `repo/` is pushed, `just publish` scans the outgoing commits (added lines, file names, messages) and the branch name for secrets and for the names in `brain/private-names.txt`, matched across case and separators. A match pushes nothing and names the file and the kind, never the value, nor a file name that is itself private. The gate is in `publish`, so `--no-verify` does not pass it. The same scan is `repo/`'s own pre-commit, commit-msg and pre-push hooks, written by save, publish and `just hooks-install`; a hook that was there is kept as `<hook>.before-shell`.

**`just shell-convert` (spec 047, task 3).** Turns a single-repo project into a shell: it refuses on unsaved work, a red test or a `stack.just` without `code_dir`; scans every commit of every branch for secrets; makes the project's `.git` into `repo/.git`, so the whole history, branches, tags and remote stay with the code; moves the public files into `repo/`, drops the backbone files there in one ordinary commit, gives the shell a repository of its own and runs the tests again inside `repo/`. History is never rewritten. `just shell-convert back` restores one repository with one more commit, keeping the shell's history in `brain/`.

**A fifth worker: Antigravity CLI (`WORKER=agy`).** `just delegate` runs Google's `agy` (1.5.13, from `PATH` or `~/.local/bin/agy`) headless with `--sandbox` and `--dangerously-skip-permissions`, its deny list in a settings file read for that run only: the same commands kimi refuses, and reads and writes of the secret folders by absolute path. The rule matching was measured on throwaway files: a command rule matches whole words, a path rule covers its folder, `*` and `**` match nothing, and web search and subagents cannot be denied by rule, so the preamble forbids them. The model defaults to Gemini 4 Neon; `DELEGATE_MODEL` picks another. A machine not signed in stops before a branch exists.

**Standalone cargo-audit receives its subcommand (n-b0fcdd).** `cargo_audit_cmd` now runs both `cargo audit` and `cargo-audit audit`, including `.exe` and full paths, so Rust advisory scans no longer mistake `--json` for a top-level argument.

**Claude delegate workers receive explicit permissions.** The headless launch now passes Grok's allow and deny lists through Claude's `--allowedTools` and `--disallowedTools`, plus `Read`, `Edit` and `Write` allows. The worker can run `just self-test` and `just save`; publish, push, shell wrappers and secret-path reads stay denied.

## 26.11.9 — 2026-11-21

**Windows no longer gates promotion or releases (maintainer's decision, 2026-11-21).** `promote.yml` listens only to the `checks` workflow, whose green Linux and macOS jobs are enough to carry cloud to main. the Windows workflow now runs only by hand, and its result is informational in carry and release output. A missing, running, or red Windows run never refuses a release. The self-test's graphify path check now compares the portable `/repo extract . --code-only` suffix instead of a platform-specific temporary-path spelling.

## 26.11.8 — 2026-11-21

**Delegate accept switches off an in-place branch before deleting it.** The base is fast-forwarded first, then the invoking worktree returns to the base (or detaches there when the base is checked out elsewhere) before `git branch -d`. A delegate branch checked out in another worktree stays there with a one-line note. A refused branch deletion never fails the accept.

## 26.11.7 — 2026-11-21

**Delegate jobs guard disk and parallel Rust builds (n-135619, n-db5b29).** A job refuses before creating its branch when the work-tree volume has under 60 GB free (`DELEGATE_DISK_FLOOR_GB`), or when three Rust delegate jobs already run (`DELEGATE_BUILD_CAP`). `DELEGATE_WAIT=1` waits and retries instead. The cap counts live per-job registry locks marked for Rust projects, portable across macOS, Linux and Windows; projects without Rust do not consume a slot. If disk falls below the floor during a run, one warning goes to the job log and the worker continues. Log writes now append so that warning cannot overwrite or be overwritten by worker output.

**Merged delegate and lane branches are cleaned safely (n-62bba0).** `delegate-accept` deletes the merged branch with `git branch -d`, with no forced-delete fallback. The new `just branches-clean`, also run by `session-end`, lists merged delegate and lane branches and deletes only those neither checked out nor used by a live job, including the job's base branch.

## 26.11.6 — 2026-11-21

**Live Cargo build folders are left alone (n-affa8c).** Trimming now treats any open file or working directory inside `target` as active use, not only a command-line path or a held Cargo lock. Linux reads `/proc` and macOS reads `lsof`; if process use cannot be read, nothing is removed. Windows remains fail closed where Cargo's locks cannot be inspected.

## 26.11.5 — 2026-11-21

**A signed-in console window for web-only work (spec 045).** `just browser` opens Playwright's Chromium with a private per-project profile and a loopback-only DevTools port; `just browser-close` stops its saved PID. The agent can read, navigate, click, type, edit, use a web terminal and take a screenshot through the pinned `playwright-core` helper. The `console-window` skill keeps sign-in and approval with the person, and `just doctor` names the one Chromium install command.

## 26.11.4 — 2026-11-13

**Windows: the doctor no longer waits out the lane (spec 020).** `just doctor` read the vault sweep through a pipe into `while read`; on Git Bash, `git.exe` kept the pipe open and the read waited for the lane's cap. The sweep's lines now go through a file, a stuck sweep is stopped after a minute there, and Windows paths are turned back with `cygpath` so the project list globs.

**Windows suite lanes have 55 minutes each.** The rest lane runs about 40 minutes on `windows-latest`; on 2026-11-13 a 40-minute cap cut it at its 767th check with nothing failed. The step allows 59 minutes and the job 75.

**Tool pins moved to what is installed.** prek 0.5.10, graphify 0.9.107, uv 0.13.8, claude-code 2.1.311 (the stable channel the backbone reads), opencode 2.2.7, kimi 2.5.3, grok 1.0.77. Grok 1.0.77 keeps the headless flags a delegate uses (`-p`, `--allow`, `--deny`, `--sandbox`, `--max-turns`) and `grok version`; `grok update` replaces the binary in place, so update only while no worker runs.

## 26.11.3 — 2026-11-12

**Windows reports; it does not hold main back (2026-11-12).** The gate carries code when Linux and macOS are green. the Windows workflow still runs on every code push, and a red run writes one `gate: windows red` line on cloud naming its FAIL checks. A release still waits for a green Windows run.

**Three watched names leave `docs/upstream.toml`.** zed, agent-orchestrator and claude-delegator were not installed or used; the daily sweep no longer reads them. They stay as references for the backbone's own development, outside the template.
**A timeout does not climb the opencode ladder (n-061941).** A round that ends at `DELEGATE_TIMEOUT` stays on the model it used. Only a round whose worker exits non-zero stores the next index. The default ladder is `opencode-go/deepseek-v4.1-flash`, then `opencode-go/glm-5.3`.

**A grok delegate can write the Swift package cache (n-3510d4).** The sandbox profile grants `~/Library/Caches/org.swift.swiftpm` and `~/Library/Developer/Xcode/DerivedData` as full paths. `read_write` does not expand `~`. Without the grant, `xcodebuild` exits 74.

**Grok's web tools are off, and child network is restricted where the guide says it works (n-fc65ca, n-5b9b58).** Measured on grok 1.0.62, 2026-11-12, from `grok --help` and the installed guide. The run passes `--disable-web-search`. The profile sets `restrict_network = true`, which the guide says blocks child network on Linux and does nothing on macOS. `Read(**/.env)` is the Read-deny form the guide describes. `env` is peeled and a literal `bash -c` script is checked inside; `xargs` is not peeled. A live `grok -p` probe, and a live socket on this Mac, were not run.
**The desk copies every sibling vault (n-a931f8).** A project driven from one desk session went days without a second copy of `brain/`, because the copy ran only in that project's own session. After `just delegate-accept` succeeds, that project's copy is taken in one line, and a copy that cannot be written does not fail the accept. `just vault-sweep` copies every sibling the backbone already lists and prints copied, off or failed, and the age before; a project that turned the copy off stays off. `just vault-sweep-install` asks Claude Code to run the same sweep at most once every 3 hours, from the user settings, not from a scheduled job (a scheduled job cannot read the Desktop). `just vault-sweep-remove` takes those two hooks out and leaves every other hook. `just doctor` and session-start name a project whose copy is older than 24 hours, and the age. `about-this-copy.txt` keeps its timestamp until a copy succeeds.

**One MCP server for one delegate run (n-a5924b).** `DELEGATE_MCP` is a name and an http(s) url. `just delegate` writes it into `./.grok/config.toml` for that job and removes it when the job ends. The grok worker is passed `--trust` for that run only. Trust is not saved. `.grok/` is in the template `.gitignore`.

**A delegate fetches crates before the worker (n-c4e0f1).** A grok sandbox cannot download crates. `just delegate` runs `cargo fetch` outside the sandbox when the project has Rust, and does not write `.cargo/config.toml`. The worker is told never to vendor a crate or patch crates-io, and to stop and name the crate if a download is refused.

**A grok delegate run has no per-run sandbox file (n-a6542a).** `grok --help` (1.0.62) gives `--sandbox` a profile name, not a path. A file of our own would not be read. The home `~/.grok/sandbox.toml` is never written, so a running worker's profile there stays as it was. The project file is written only when the spliced content differs.

**An opencode command passes `--standalone` (n-20e061).** The delegate run already did. The same flag belongs on every other opencode command, including `opencode stats`: without it, opencode starts its background service and resumes sessions a restart interrupted. `opencode service status` does not accept the flag. `just delegate-status` runs that and warns when the service is not stopped.

**Delegate's timeout is minutes in the help (n-28ad13).** `just --list` says `DELEGATE_TIMEOUT` is minutes for one job (180 if unset). The delegate skill, the getting-started page and spec 034 say the same. A chain script's failure line has to be the word its watcher matches: `FAILED` is missed by a watcher that looks for `DESK FAIL`.

**A delegate job puts hooks back however it ends (n-70dcaf).** `core.hooksPath` is this worktree's for the job, and it is put back when the job ends: a normal finish, a worker that fails, a timeout, or a signal. A finished job no longer leaves that path on its own hooks directory.

**The freshness sweep schedules on Linux and Windows (n-058e8b).** `just freshness-sweep-install` used launchd on every machine, so the daily job, the desk line and removing the job failed on ubuntu-latest. macOS still uses launchd. Linux uses a systemd user timer, or cron when that timer cannot be enabled. Windows uses Task Scheduler. A machine with none of those says `not supported here` and still marks the desk. The job is never a launchd plist outside macOS. The agent cap waits for a live lock instead of giving it up after two seconds, so twelve agents started together stay eight and four on a slow runner.

**A save in the backbone lands on cloud.** `just save` on `main` in this repo also moves local `cloud` up to that commit when `cloud` can fast-forward, so the commit is not left only on a local `main`. `just session-start` fetches and fast-forwards local `main` and `cloud`, and says when either is still ahead of or behind GitHub.

**The gate carries code when Linux, macOS and Windows are green.** There is no attended carry. `promote.yml` wakes when `checks` or `windows` finishes, and moves the tested commit to `main`, code included, workflows and `gate.sh` included. A red gate leaves `main` behind and writes why. Windows still running, or not started, writes nothing. Docs-only still moves on the checks run alone. `STABLE` is still not taken by the gate; `just carry <commit>` remains the manual backstop. Every commit a workflow writes is authored as the identity in the repository's Actions variables `GATE_GIT_NAME` and `GATE_GIT_EMAIL` (the workflow refuses to run without them), never as the Actions bot.

## 26.11.2 — 2026-11-11

**`just spec` refuses a name that starts with a dash (n-e78e2e).** `just spec --help` used to write `docs/specs/NNN-help.md`. A name that starts with `-` is refused in one line, and no file is written.

**Rust checks run cargo fmt, and a ship publishes first (n-af4b74).** `just ci-check` refuses a Rust workflow that runs cargo and has dropped `cargo fmt --check`, which is how a one-line rustfmt miss passed the checks and failed when the image was built. The ship notes say a chain that ships must publish first, and that a tree comparison after main has moved is a false alarm.

**The branch-list breach is this run's branches (n-dbc9e9).** The check used to compare every branch name in the repository before and after the job. A delegate branch another session created during the run was counted. The worktree hook records a branch this run creates or deletes, and only those names are compared. A lane another worktree has checked out is still not a breach.

**cargo-audit reads Cargo.lock (n-2ed2cf).** `just doctor` and the advisory gate run RustSec's own `cargo-audit` 0.23.0 when it is installed, pinned in `docs/upstream.toml`. A `[[triaged]]` row with a reason is the same fact as a cargo-audit ignore entry (`id` and `reason`). The scan still reports the finding, so a row whose day has passed or whose fixed versions moved is still said. `sh .ai-backbone/setup.sh` and `just tools-update` install that pin when `cargo` is on the machine, and so does CI. Without the binary, the database copy is still read.

**A declared package with no watch row is said (n-058e8b).** `just upstream` and the FRESHNESS block print `not watched: <name>` for every package in `package.json` (`dependencies` and `devDependencies`), in `[workspace.dependencies]`, and in `pyproject.toml` that has no `[[watch]]` row. A `[[unwatched]]` row is the allow-list. `just freshness-sweep` writes the `Behind:` and `not watched:` lines of every project on this machine to one file. `just freshness-sweep-install` runs that daily at 08:15 through launchd, from a copy of the script outside the checkout, and marks this checkout the desk. The desk's session start prints the file, and says when it is missing or older than 24 hours.

## 26.11.1 — 2026-11-07

**A grok delegate run does not close other Grok sessions.** The sandbox profile is written to the project's `.grok/sandbox.toml`, and only when the spliced content differs. The shared `~/.grok/sandbox.toml` is left alone. Grok's guide names both files; writing the shared one closed every session already running (seen 2026-11-07 23:28). The path deny list is the same, plus `Write` and `Edit` of `.grok/sandbox.toml`. When the job ends, the recipe compares that file's hash with the hash from before the worker started, and says so if the worker changed it. If the user file already has `[profiles.ai-backbone-delegate]`, this run uses `ai-backbone-delegate-job` in the project file so the leftover user profile does not win.

**A grok worker never signs (n-afbc90).** When `commit.gpgsign` is on, the job turns signing off in this worktree and marks the branch `delegateUnsigned`. The worktree's own settings come back when the job ends. Accept signs after the desk has read the work. There is no `key::` signing key from the agent socket: on this Mac that socket is launchd's path, and the deny pattern `**/ssh-agent.sock` does not match it. The sandbox still denies `~/.ssh`.

**Accept does not skip a running job's hook, and it does not hide a dirty tree.** `delegate-accept` says `refuses: a job is running` while the lock's pid is alive, before anything else changes. Empty hooks are used only after that check finds no job, so a dead job's leftover `core.hooksPath` still does not block a multi-commit fast-forward. A running job's hook is left in place. `just delegate-accept` and `just delegate-drop` are denied on every worker that has a deny list. If the branch is marked and `rebase -S -f` fails, accept aborts the rebase, keeps the mark and the branch, leaves the base where it was, and says `refuses: could not sign`. A plain `rebase -S` on a branch already ahead of its base never calls the signer. Every commit that would move has to carry a signature first. The mark is cleared only after the base has moved. A dirty tree after the fast-forward is printed and left. A refused fast-forward still returns to the starting commit.

**A delegate job refuses when `DELEGATE_BASE` names another branch (n-8dbc9e).**
On a `delegate/*` branch, `just delegate` with `DELEGATE_BASE` set to a
different branch used to start a fix round on the branch already checked out
and ignore that base. It now refuses before a worker starts, in one line that
names both branches and the fix: unset `DELEGATE_BASE` to keep fixing this
branch, or check out the named branch to start from it. A fix round on that
same branch, and a fresh run from the default, are unchanged.

**The vault copy also runs at session start and hourly (n-a931f8).** It ran
only at `just session-end`, so a session that never ended left the second
copy of `brain/` days old. `just session-start` now runs it at the end, in
one line, and says when that copy is older than 24 hours. `just hooks-install`
and `just template-update` merge two Claude Code hooks that run it at most
once an hour, at session start and after a shell command, and never while
another copy is running. Those hooks are not part of the subagent cap:
`hook add` and `hook remove` still touch only that cap, so a save on a clean
tree does not rewrite `.claude/settings.json`. A project that set
`ai-backbone.vault-copy` to off stays off.

**A delegate job does not leave its sccache server running (n-301ae6).** The worker starts with `RUSTC_WRAPPER` unset, `SCCACHE_SERVER_UDS` unset, and its own `SCCACHE_SERVER_PORT`. The server on that port is stopped when the job ends. A server first started inside the sandbox kept the sandbox's file rights and then failed later builds on the machine.

**Docker buildx can write its state in the grok sandbox (n-9e0540).** The `ai-backbone-delegate` profile grants write access to `~/.docker/buildx`, as a full path, because `read_write` does not expand `~`. A test that runs `docker buildx` can finish, and the worker can reach `just save`.

## 26.11.0 — 2026-11-01

**A GHSA-only advisory is seen (n-87f6a0).** `upstream.py --advisories` asks
OSV for every crate a `Cargo.lock` locks, in batches, then reads each new id
once from `/v1/vulns/<id>` for its summary, aliases and fixed version, so a
GitHub-only advisory is shown with words and `fixed in >= 9.0.5`, not an empty
line. OSV's ids are added beside RustSec's, one advisory once: an entry whose
id or alias is already found is the same one, and lends its aliases to the
finding. A row in `docs/advisories.toml` matches the advisory's id or any
alias, so triaging `RUSTSEC-x` also covers `GHSA-y`, and a row for a GHSA id
works the same. A RUSTSEC id comes only from the RustSec database path; OSV
adds an advisory only when neither its id nor an alias is one, so its
informational entries and newer ids do not stop a ship. When OSV cannot be
read the check says `OSV could not be read` once and still reads RustSec.

**`upstream.py` stays quiet in the editor (n-259b1e).** The findings Zed's
basedpyright and ruff reported had come back with newer code: a timezone
constant, two `subprocess.run` calls without a stated check, a prefix taken
with a slice, and `str()` inside an f-string. Each is fixed where it was; no
blanket ignore hides the next. The suite checks those patterns everywhere and
runs `ruff check` where ruff is installed.

**A worker never starts a command with an assignment (n-73c3f2).** The preamble every worker gets says never to begin a command with a variable assignment, and to put multi-step logic in a recipe or a test file. Grok in auto mode asks a permission a headless run cannot give when a command starts that way.

**Session start skips a gitignored package.json (n-a65306).** The NPM PACKAGES block no longer counts a `package.json` whose path `git check-ignore` matches. A file inside cargo's `target/` is build output, not a package the project holds.

**Upstream keeps uv's Python when the uv cache cannot be locked.** `just upstream` asks `uv python find` for 3.11 or newer. A cache directory that refuses a lock made that find fail, and the recipe then ran the system python3, which on a Mac has no tomllib. The find is asked once more with no cache before that fallback.

**Nginx's stable tags stay on the even minor (n-73d3f2).** `tag = "release-{major}.{even}.{patch}"` reads `release-1.30.6` as 1.30.6. `release-1.32.0` is newer. Mainline `release-1.31.8` is left out. There is no `track` key.

**A delegate job locks hooks in its own worktree (n-154b76).** `core.hooksPath` is set with `extensions.worktreeConfig` and `git config --worktree`, so a sibling worktree can merge and push while the job runs. The extension stays on after the job.

**An older checkout is told how to run delegate (n-67104d).** When this folder's `.ai-backbone/core.just` has no `delegate` recipe, `just session-start` and `just doctor` name `just --justfile <the core that has it> --working-directory <this folder> delegate`. Nothing is written into that checkout.

**FRESHNESS reads the PyPI package, and a stale map is refreshed (n-fabf4b).** A watch named `graphify` with `source = "pypi:graphifyy"` is asked at `graphifyy`. The installed tool is the uv folder of that package name, which is how `rust-just` holds `just`. At session-start, a committed `graphify-out/GRAPH_REPORT.md` that is 40 or more commits behind HEAD is refreshed when `graphify` is on PATH; otherwise the line names `just update-map`.

**Secrets move into the operating system's keystore.** `just secrets-to-keystore` moves a token file out of the project and the home directory and leaves no copy, including a spec 036 link. An account that already holds different bytes is refused. `just with-secret` passes one account on the command's standard input and prints nothing of the value. An ssh private key stays a file; a key with no passphrase is reported, and on Apple ssh the recipe adds `UseKeychain yes` and `AddKeysToAgent yes` only where that line is missing. Workers are denied the keystore commands, `ssh-add`, the agent socket, and the secret paths. The suite uses a fake store and never calls the real keychain.

**`WORKER=kimi` is a fourth delegate worker.** Kimi Code CLI 2.4.0 runs headless as `kimi -p` with `--output-format stream-json`, beside grok, claude and opencode. There is no per-run config file, and `KIMI_CODE_HOME` would move the login, so the deny list is a marked block in the user config, rewritten each run. A machine that is not logged in stops with `kimi is not logged in: run kimi login` and leaves no branch. `DELEGATE_MODEL` is passed as `-m`. The report is the last 15 lines of the assistant text; the stream-json log stays outside the repo.

**The scheduled agent runs every third day, and the watch list follows the package Linux installs.** The getting-started page and the how-it-works picture said the backbone's own routine runs once a day, and that `just` is watched on the author's GitHub. The brief has run every third day since 2026-10-07, and `docs/upstream.toml` watches `pypi:rust-just`.

## 26.10.1 — 2026-10-30

**Code follows the design skill.** `.agents/skills/design/SKILL.md` holds the
design rules and the Rust review checklist. The manifest lists it, so the
next `just template-update` copies it, and `just sync-rules` writes the
Claude copy. The audit's given lenses gain design beside the five:
`just audit-lenses` writes that lens, and it reads the skill and its
checklist. A finding cites the rule's number. `AGENTS.md` gained that one
line; a project adds it by hand, because that file is its own. The short
Rust hazard list already in the audit skill stays beside the checklist
(n-e28eea).

**Idle ends a job only when the tree stayed clean (n-025473).** `grok -p`
prints nothing until it ends, so a quiet log is not a finished worker.
`DELEGATE_IDLE` fires only when the worktree has had no uncommitted change
for that whole window, the log was quiet, the branch has a new commit, and
nothing is running in the worker's process group. A dirty tree keeps the
job. 0 still turns it off.

**A tag pattern can keep every even or odd minor (n-e7b7ff).** `{major}`,
`{minor}` and `{patch}` already read a source's own tag spelling. `{even}`
and `{odd}` are the minor, and only that half:
`release-{major}.{even}.{patch}` keeps nginx's stable 1.28 and leaves
mainline 1.29 out. A `filter` still follows one named line. Nothing to do
until `just template-update`.

**Session start finds npm on Windows.** The check runs `npm` with
CreateProcess and `shell=False`. That appends `.exe` only and will not start
a `.cmd`, so a machine whose npm is `npm.cmd` — the normal install, and the
suite's stand-in — was told npm is not installed. The call now resolves `npm`
through PATHEXT and, when that file is a `.cmd` or `.bat`, runs the name
`npm` with `cmd /c`. The folder on PATH is the only difference between the
real npm and the stand-in. No npm is still "not installed", not a failed
session.

**Delegation may run without a prompt when it is on (n-cdb28d).**
`.claude/settings.json` is a seed: copied once, then the project's.
When `WORKER` is `grok`, `claude` or `opencode`, a new project and
`just template-update` add `Bash(just delegate:*)`,
`Bash(just delegate-status:*)`, `Bash(just delegate-accept:*)` and
`Bash(just delegate-drop:*)` to its allow list. A rule the project wrote
is left in place. With `WORKER` unset or `off`, nothing is added. An update
from an older backbone still adds them, on that same `just template-update`.
The maintainer said yes on 2026-10-27.

**A lane branch the worker creates is a breach (n-e3b7b0).** The branch-list
check skipped every `lane/` name, so a worker that created one and left it
unchecked was not caught. A `lane/` branch is ignored only when another
worktree has it checked out.

**Two tasks that start alike no longer collide (n-66b728).** The branch is
still `delegate/<date>-<slug>`. A `Title:` line is the slug. The same slug
on the same day is `-2`, then `-3`.

**Accept does not switch the main worktree onto a lane (n-67267f).**
`just delegate-accept` fast-forwards the recorded base where that base is
checked out, and deletes the branch. A worktree that is on main stays there.
When the base is already checked out, the worktree that still has the
delegate branch is detached at the base, and then the branch is deleted.

**A merge is refused at the ref (n-683f69).** The deny list is command text
and was stepped around. For the length of the job, a branch tip moves only
when the new commit's first parent is the old tip, so a merge commit, a
rebase or a reset does not land. Creating or deleting another branch is
still the breach check's to catch.

**The task text is stripped before the worker sees it (n-5b9b58).**
Zero-width characters, bidi marks and HTML comments are removed. The
delegate skill lists what else a worker cannot do. A pin bump is installed
by the desk, and the release notes go in `target/`, because the worker has
no network (n-92dae6).

**A watch can follow one stable line (n-8e5451).** A row may set `filter`
to a regex. Only versions that match are compared, so a mainline tag is
not behind when the row is the stable line. A pattern that matches nothing
the source lists is said.

**A Rust lens has a checklist (n-e28eea).** The audit skill names the
production hazards a Rust reading looks for. A hit is still a finding only
with a verdict.

## 26.10.0 — 2026-10-24

**Versions follow CalVer `YY.M.PATCH`, for every project and for the backbone
(spec 039).** `just release` cuts this month's `YY.M.0` when the last tag is
from another month or is an old SemVer number, and the last patch plus one
when it is the same month. A project whose last tag is `v0.4.2` continues at
`26.10.0`, not `0.4.3`. Tags are `vYY.M.PATCH`; new `CHANGELOG.md` files say
the versions follow CalVer (https://calver.org), also valid Semantic
Versioning. The old rule that `1.0.0` waited for the maintainer's word is gone.
`patch`, `minor` and `major` are still accepted, and all mean the same next
CalVer version; the release prints one line saying so. The draft-then-tag two
runs stay (spec 022).

**The backbone's own version is `26.10.0`.** Line 1 of `core.just` is what
`template-update`, the freshness block, `just stable` and a project's "behind"
check read. They compare numerically, so `26.10.0` reads as newer than
`3.46.0`; the self-test now covers that. Projects' `Cargo.toml`,
`package.json` and `pubspec.yaml` versions are not touched by the backbone.
Nothing to do until `just template-update`.

## 3.46.0 — 2026-10-22

**A created repository deletes the branches a merge finished with (n-baecb7).**
`just publish`, on the run that creates the project's GitHub repository, now
also turns on `delete_branch_on_merge` there with `gh api -X PATCH`. It says
when that worked and says nothing when gh could not change it; the repository
is created and pushed either way. The advice shown when gh is missing names
the setting to turn on by hand. Nothing to do until `just template-update`.

**`just trim-build` finds a workspace below the root (n-2a36ec).** It trimmed
only the folder the language layer names, so a Rust workspace that lives in
`src/<app>` (its own `target/` with cargo's `CACHEDIR.TAG`) grew without a cap
— 42 GB in one. `just trim-build` and the 15 percent free sweep now go through
every folder under the project that holds `CACHEDIR.TAG`, the named one first,
never one inside another, and `.git`, `.archive` and `.references` are not
searched. A sibling project on an older core is still swept through the folder
its layer names. Nothing to do until `just template-update`.

**`just project-note` reaches a project beside the umbrella folder (n-88393e).**
It looked one and two folders below the backbone's parent, so a project that
`just new-project` made directly beside the umbrella folder, one level higher,
could not be reached. It now looks there too, and names a project found that
way by its own folder in the "which one did you mean" list. Nothing to do
until `just template-update`.

**An old skill copy is adopted, not frozen (n-939129).** `.claude/skills/.ai-backbone-owned`
records only the copies `just sync-rules` wrote since 3.41.3, so a copy an
earlier version generated and committed was kept as "not a recorded generated
copy" while `.agents/skills` moved on. `just sync-rules` now adopts such a copy
when it is exactly a version of the source the project's own history holds, or
when the save that last touched it is a backbone update (`chore: backbone …`),
and then replaces it like any generated copy. A copy with unsaved changes, or
one matching neither, is still named and kept. Nothing to do until
`just template-update`; then `just sync-rules` once.

**Session start reads the project's npm packages.** Every `package.json` the
project holds, `node_modules` skipped, is read with `npm outdated` and `npm
audit`, next to the RustSec check. Only findings are printed: how many packages
are behind, and how many known vulnerabilities by severity. A project with no
`package.json` gets no line and no npm call. npm gets six seconds a call and the
whole check eight (`AI_BACKBONE_NPM_TIMEOUT`, `AI_BACKBONE_NPM_BUDGET`); a slow
or failing npm is a `could not check` line and the session goes on. Nothing to
do until `just template-update`.

**opencode is watched where it is installed from.** Its row reads the Homebrew
formula, `brew:opencode` — what `brew upgrade` would install — instead of
GitHub releases, whose last tag was v1.19.3 while the formula built 2.1.2 and
the freshness block could not check it. The delegated opencode run already gets
autoupdate off from its own config (spec 038), so a headless run never changes
version mid-task. Nothing to do until `just template-update`.

**A worker CLI is compared with the channel it was installed on.** claude-code's
row reads its stable channel's own version pointer,
`https://downloads.claude.ai/claude-code-releases/stable`, and its pin is the
version `claude doctor` printed as running (2.1.304). npm's newest was 2.1.306
on the faster channel, so the freshness block called a native stable install
behind while it was current. The row's `check` says to point it at the channel
`claude doctor` names; an install on `latest` points at `…/latest`. Nothing to
do until `just template-update`.

**A worker CLI is followed on the channel it was installed on, not on a
registry's newest.** A watch row may read a release channel's own version
pointer, `pointer:https://…`: one version, plain text or a small JSON, at the
address the tool's own updater reads. grok is read from
`https://x.ai/cli/stable`, whose stable was 1.0.62 while npm's newest was the
alpha channel and the freshness block said grok was behind. A pointer has no
dates and no notes, so `just upstream` says the version and the row's `check`
names what to read. Nothing to do until `just template-update`.


**The delegate queue rule is written down.** Related small jobs are one task
text and one report. Independent jobs in one project go back to back, the next
handed over when the report comes. Parallel jobs only across projects, or in
separate worktrees of one repository started with `DELEGATE_BASE`; one
delegate job per project folder (spec 034). Nothing to do until
`just template-update`.

**A parallel lane is not a branch-list breach.** The job still compares the
branch list, but a branch checked out in another worktree of the same
repository is not this run's change, and neither is a `lane/` or `delegate/`
branch another worktree drops. A branch the worker creates and leaves
unchecked is still a breach. The self-test runs two worktrees. Nothing to do
until `just template-update`.

**Grok's deny list closes the shell wrappers.** `delegate_grok` denies `sh`,
`bash`, `zsh`, `eval`, `xargs` and `env`, as the opencode config does
(spec 038), so `sh -c 'rm x'` is not a way around `Bash(rm:*)`. The line is
added 2026-10-22 and not measured on grok yet. Nothing to do until
`just template-update`.

**A worker starts no sub-agent and no parallel task.** The preamble says one
thing at a time. A headless grok that starts one hits `permission required`
and ends the run with exit 0 and no commit (grok 1.0.62, measured 2026-10-22).
Nothing to do until `just template-update`.

**A grok worker's long command is not lost to the 600 s background stop.**
`delegate_grok` passes `--background-wait-timeout` in seconds, up to the job's
`DELEGATE_TIMEOUT` (grok 1.0.62; the flag is hidden from `grok --help`), and
the worker preamble says to run long commands in the foreground. Nothing to
do until `just template-update`.

**An opencode worker climbs a model ladder (spec 038).** `WORKER=opencode`
runs `opencode run --standalone --auto --format json` on a `delegate/` branch.
The config goes through `OPENCODE_CONFIG`, a file outside the project, with
autoupdate off. The deny list is the one grok gets, the shell wrappers `sh`,
`bash`, `zsh`, `eval`, `xargs` and `env` included, and no web fetch, and no
path outside the project. `WORKER_LADDER` defaults to
`opencode-go/deepseek-v4.1-flash`, then `opencode-go/glm-5.3`, then
`opencode-go/kimi-k3`: the first try uses the first, each fix round the next,
and past the last the job refuses. `WORKER_MODEL` still pins one model. The
report ends with `cost: $<sum> on <model>, <n> steps`, summed from the run's
own events. `just delegate-status` shows that model and cost. The freshness
list watches opencode at v2.1.2. Nothing to do until `just template-update`.

**A delegate job ends when its worker goes quiet.** A worker that has
committed, printed its report and then sits with nothing running in its
process group for `DELEGATE_IDLE` minutes (default 20; 0 turns it off) is
stopped and the job ends as finished, exit status 0, with one line saying so.
Grok 1.0.62 was measured staying alive for hours after its report. Where `ps`
shows no process groups (Git Bash on Windows) it never fires. `just publish`
refuses a `delegate/` branch, as a save already keeps one local.

**Secrets live in `brain/secrets/` (spec 036).** `just secrets-to-brain` moves
each git-ignored secret file there, keeps its mode, and leaves a relative
link at the old path so the tool still reads it. `just secrets-back` undoes
it. The second copy holds the secrets inside `brain/`; a secret still
outside is copied to `secrets/` as before. `about-this-copy.txt` says the
old `secrets/` folder is no longer written. doctor stops warning about a
key that is a link into `brain/secrets/`, and warns when that link's file
is missing. The core rules: never print, copy or quote a secret, and read
one only to move it. Nothing to do until `just template-update`; then
`just secrets-to-brain` in each project.

**Windows reports; Linux and macOS decide the carry (spec 037).** The Windows
suite moves out of `checks.yml` into the Windows workflow, started by the same push
to `cloud`, with the same steps and the caps of 48 and 44 minutes.
`suite_green` reads Linux and macOS only; a Windows job still inside the
checks run is ignored, not required. `just carry <commit>` prints the newest
Windows result for that commit — green, red with up to five FAIL names,
running, or none — and still carries when Linux and macOS are green.
`just release`, in a project that has the Windows workflow, refuses to tag while
that run is red, still going, or missing, and says which. A red Windows run
appends one `gate:` line to `docs/routine-log.md`, naming its FAIL names, as
a red Linux does. A project with no the Windows workflow is not asked. Nothing to
do until `just template-update`.

**The gate says when it could not read a run's jobs.** On 2026-10-22 GitHub
spent an hour processing Actions results: `gh run view --json jobs` answered
nothing for runs whose Linux and macOS suites were green, and the gate wrote
`cloud not promoted — the suite was due for this push and the run has no green
suite job for Linux and macOS`. The sentence was true of what gh returned and
false of the run, and the next session went looking for a test that had in
fact run. `gate.sh carry` now asks first whether the run's jobs could be read
at all; when they could not, the line says so and names the run
(`the run's jobs could not be read (run <id>); the next push is judged
instead`). The suite-not-green line now names the run too and says the result
may not have been processed yet, instead of claiming the job never ran. Not
carried either way: the next push is judged. Nothing to do until
`just template-update`.

## 3.45.1 — 2026-10-20

**A delegate job ends when the worker does.** The worker ran with the
session's input still open, and a CLI that reads its input to the end never
exited after its report: the job ran to `DELEGATE_TIMEOUT` and said
`exit status: timeout` (seen with grok 1.0.62 in two projects). The worker now
starts with empty input. With `WORKER` set, the freshness block's first job
says to hand an upgrade over with `just delegate` instead of doing it in the
session. The delegate skill says how to start a job that may outlast the
harness's two-hour limit for a background command. Stopping the timeout
sleeper no longer prints its `Terminated` line ahead of a breach report.
Nothing to do.

## 3.45.0 — 2026-10-20

**A session can hand one task to a worker on its own branch.**
`just delegate "<task>"` runs the worker named by `WORKER` (`grok` or `claude`)
on `delegate/<date>-<slug>` and prints the report, the commits, whether the
tree is clean, and the exit. It refuses a dirty tree, a branch other than the
default (or `DELEGATE_BASE`) and other than an open `delegate/*` branch, a
second job, a base that does not exist, or a worker that is not installed.
Afterwards it says if the worker pushed, moved the protected branch, or changed
the branch list. A second `just delegate` on a `delegate/*` branch, with a
clean tree, runs on that branch and does not make a new one, so a fix keeps
the first round. `DELEGATE_BASE` names a long-lived branch to start from. The
branch records it, `delegate-accept` fast-forwards onto it, `delegate-drop`
returns to it, and the breach check protects it instead of the default.
`just delegate-drop` asks once, then deletes the branch. `--yes` or
`DELEGATE_YES=1` deletes without asking. `just delegate-status` shows a running
job, the last report, and the open branches. With `WORKER` unset or `off`,
nothing is delegated and the session does the work as before. The binary is
`WORKER_BIN` when that is set, otherwise the name on `PATH`, otherwise the
place that worker installs itself (`~/.grok/bin/grok`; Claude at
`~/.claude/local/claude`, then `~/.local/bin/claude`).

**A session starts by saying what is behind, once a day per machine.**
`just session-start` prints a FRESHNESS block near the top: when it was
checked, which tools are behind (pin to newest), which pins moved, the
backbone's version, which ideas released, and one first job. The online check
runs when the machine's shared result is older than a day, or on `just upstream
--refresh`. The cache is `~/.cache/ai-backbone/upstream/` (`XDG_CACHE_HOME` is
honoured), keyed by source, so two projects that watch the same tool share one
lookup. Offline, rate-limited, or past ten seconds, the session still starts
and shows the last result with its age and why it is old. `docs/upstream.toml`
accepts `kind = "idea"` with `why` and `look_for`. An idea is listed apart, and
a newer release is to read, never behind. The backbone's list now watches grok,
Claude Code and Zed, and two ideas taken for spec 034 (a board of every running
job, and an ask-only mode). agent-orchestrator is pinned at v0.14.3, the newest
release read on 2026-10-20. claude-delegator publishes no release, so it is
watched by the commits on its default branch (`ghcommit:owner/repo`) and pinned
at the commit read that day; a later commit is to read. The pins of just, prek,
graphify and uv are the newest releases of 2026-10-20. A scoped npm package is
asked with its slash encoded. Something behind is the first job: just, prek, graphify and uv are
`just tools-update`, then `just save`; any other pin is a job, delegated when a
worker is set. An idea to read goes to the worker for ten lines, and to the
maintainer only when it is worth a decision. Nothing is upgraded on its own.

Nothing to do in a project until the release (`template-update` then).

## 3.44.0 — 2026-10-19

**A Flutter device test names its emulator, and stops when it goes quiet.**
`just test-device <avd>` picks a running emulator by the name `adb` reports
for it, or by its port. It does not take the first line of `adb devices`.
A run that writes nothing for three minutes is stopped and the log is kept.
A machine over the load or under the free-memory limit is told it is busy,
and the test does not start. `just emulator-plist` writes the launchd agent
(one shot, interactive, with the Android and Java paths). It does not start
the emulator, and it does not call launchd: that still needs a Mac.

Nothing to do in a project; `just template-update` brings the example.
`just stack flutter` in a project copies it when you next ask.

## 3.43.0 — 2026-10-19

**An advisory in a test-only crate is labelled, and still reported.**
`upstream.py` reads the workspace's Cargo.toml files and Cargo.lock's own
dependency lists. A crate that a shipped build never reaches is marked
`(only tests, by Cargo.toml)`. The warning stays. A rename, a workspace
dependency and a target-specific dependency count as shipped. An edge the
reader does not understand gets no label.

Nothing to do in a project; `just template-update` brings it.

## 3.42.0 — 2026-10-19

**A build can hold its turn until it ends, and a stuck Docker helper is said.**
`BUILD_WAIT_HOLD=whole` keeps a queue ticket until the holder exits, for a
build that does not show up as a compiler (a docker build inside a VM was
dropped after half a minute). `just doctor` asks a Docker `credsStore` helper
to answer within three seconds and never prints what it says. A helper that
is missing, or that does not answer, is a warning.

**A done spec's waiting lines show up at session start.** An acceptance line
marked `[~]` was quiet, so the next session did not see it. It is now named
as waiting for the owner.

**`just release` puts the layer's version in the release commit.** Where
`stack.just` has `_set-version`, that version, the changelog section and the
annotated tag are the same commit. A check that refuses the commit still
leaves no tag.

**Projects can sit outside the folders next to the backbone.**
`brain/project-roots.txt`, one path a line, adds those folders to
`just projects` and to the names a backbone commit may not use. A missing
path is reported. The same folder is listed once.

The suite's git-tag fallback no longer reads this machine's own gitconfig.
A cloud agent rewrites `https://github.com/` to a token URL, and that rewrite
was winning over the fixture's file URL, so the fallback read as unreachable.

Nothing to do in a project; `just template-update` brings it.

## 3.41.3 — 2026-10-19

**Skill copies follow their source.** `just sync-rules` used to leave a
Claude copy behind after the skill was removed or renamed, and the rules
check never looked at that extra folder. It now records the copies it
writes. A later sync removes one only when it still matches that record.
A copy someone edited, or one the backbone never recorded, is named and
left in place, and `.claude/settings.json` is not touched. Taking `claude`
out of the tools row removes the recorded copies the same way. A new
project tracks one more file, that record.

Nothing to do in a project; `just template-update` brings it, then
`just sync-rules`.

## 3.41.2 — 2026-10-19

**The build wait names the other build before it gives up.** With a short
`BUILD_WAIT_MINUTES` (the suite uses 0.02) on a slow machine, the wait could
reach its limit before the first line and jump to "Going on anyway". The
Rust layer's check then failed on Windows while the rest of the wait was
fine. It now always says "Another build is running" when one is there, then
waits or gives up as before.

Nothing to do in a project; `just template-update` brings it.

## 3.41.1 — 2026-10-18

**`upstream.py` is quiet in the editor.** Opening it made basedpyright
report two errors (`TextIO.reconfigure`, and `extractfile` possibly missing)
and Ruff fourteen warnings. The newline fix now checks for a real text
wrapper, a member the archive cannot extract is skipped, and the warnings
are either spelled the way Ruff asks or left as they were on purpose: a
failed command is still read from its exit code (`check=False`), and a
Hugging Face reply that is not a list of commits is still a `ValueError`,
because that is what the report catches. The caret and wildcard version
checks bind the numbers they were called with. The script is executable,
matching its shebang.

Nothing to do in a project; `just template-update` brings it.

## 3.41.0 — 2026-10-18

**Code waits for a yes** (spec 031). The gate carried every green push on
`cloud` to `main`, and from there into every project at its next update, so
code a scheduled run wrote, shaped perhaps by a stranger's changelog, could
reach them without anyone looking. Now the gate carries on its own only a
push that changes the routine's own files (its log, the backlog, the radar's
markers, a spec). A push with code stays on `cloud`, tested and green, and
its `gate:` line says it waits for an attended carry and names the files.
`just session-start` in the backbone says so; `just carry` lists what waits
and, when it is green, the commit to carry; `just carry <commit>` takes it to
`main` with `main`'s own `gate.sh` (a fast-forward or nothing) and tags the
version in the same push. It refuses a commit that is not on `cloud`, still
being tested, not green on all three machines, or built on an older `main`,
and says which. The routine brief forbids a scheduled run to carry. A change
to a workflow or `gate.sh` goes the same way instead of a hand push.

**Projects move on a stable version** (spec 031). 107 versions came out in
the month before, and every project heard "behind" after each. A one-line
`STABLE` file at the top of the backbone now names the version projects move
to, with its commit: `just template-check` (and so `just session-start`)
says "behind" only below it and "ahead" above it; `just template-update`
goes to it, never down, and to the newest only as `just template-update
newest`. With no mark, offline, or with a mark whose commit is not on `main`
or does not carry its version, nothing changes. In the backbone,
`just stable <version>` writes the mark from the version's tag; the gate
never carries it on its own and the routine brief forbids it. No version is
marked yet: the first is marked after a day of use in the pilot project.

Smaller items of the same spec:

- The README named version 3.27.2 for fifteen days; it names none now, and
  the suite fails when it names one other than line 1 of `core.just`.
- The subagent cap's refusals and the `audit` skill say that a mode the
  person turned on is not a yes to a number: the count is said, and a yes to
  it waited for.
- The `backbone-dev` skill says a new comment is one or two lines naming
  what it guards and the spec that taught it, and that a printed path is
  text, never a `Path`. `just doctor` in the backbone says the share of
  comment lines in `core.just` (29% today).
- The suite ends with how long each section took, slowest first, so the
  Windows run can be cut where it is slow, not where it is guessed.
- A new project's `.claude/settings.json` no longer lets Claude Code run
  `git checkout -- .` (it throws away every unsaved change) without asking,
  and denies `rm -fr`, `rm -r -f` and `rm -f -r` as it denied `rm -rf`.
  `docs/how-it-works.md` says the list guards habits and is not a security
  boundary. An existing project keeps its own file.

Nothing to do in a project. In the backbone, a release now asks the
maintainer one word.

## 3.40.0 — 2026-10-17

**One disk, many projects; one queue, many builds** (spec 032). Each Rust
project kept its build folder under its own cap, and nine of them, each under
150 GB, filled a 926 GB disk at 60 GB an hour while nothing was trimmed.
`just doctor` now adds up the caps of the machine's Rust projects (found
next to the backbone, as `project-note` finds them) and says when they pass
half the disk, with a cap that fits; it changes nothing. And under 15% free,
the hourly trim a build starts goes on into the other projects' cargo folders
that no build has written in 7 days, the one built longest ago first, and
takes from each what a build makes again, its working set too, until 20% is
free: the price is one full build when someone comes back to that project
(the owner's yes, 2026-10-17). Never a folder a program uses now, never a
piece younger than 6 hours, and one line in each folder's log.

The build queue waits `BUILD_WAIT_MINUTES` in all, 5 by default, then goes on
with half the cores, the cap that protects memory at link time. Until now the
queue and a running compiler each had the full 20 minutes, so one 40-minute
build held a small build in another project for 40, and agents switched the
wait off. While it waits it says which project holds the turn, and since when.

Nothing to do in a project; `just template-update` brings it.

## 3.39.1 — 2026-10-16

**The code map and the installer, on their newest release** (spec 021). The
pins of graphify and uv in `docs/upstream.toml` follow what is installed, and
this run's setup had both at their newest: graphify 0.9.91 and uv 0.13.1.
Neither publishes release notes, so each row's question was measured rather
than remembered, and the comments in `update-map` and `tools-update` that keep
that record now name those versions and the day. The secret scanner's `rev:`
did not move, so its four places needed nothing.

## 3.39.0 — 2026-10-15

**An advisory looked at, written down** (spec 030). Since 3.38.0 session-start
repeated every RustSec advisory in a Cargo.lock at every session, the ones
nobody can update too: a crate only tests build, a fix behind a dependency's
exact pin, a flaw that does not touch how the crate is used. A new advisory
drowned among them, and a ship had nothing to stop on.

- **`docs/advisories.toml`**, the project's own, made with its first row: one
  `[[triaged]]` block per advisory with `id`, `crate`, `why`, `fixed` (the
  fixed versions as doctor printed them that day, or `none`) and `until`, a
  date at most 90 days ahead. session-start is quiet about an advisory a row
  covers; doctor lists it as `info` with its reason and day, and names a row
  nothing needs any more.
- **Said again** when the day has passed, when RustSec's fixed versions are no
  longer the row's `fixed` (a fix the project may now reach), or while the row
  cannot count (no why, no fixed, another crate, a day too far ahead). A
  second advisory of the same crate has no row, so it is new.
- **A gate for a ship:** `.ai-backbone/upstream.py --advisories gate
  [--triaged <file>] <Cargo.lock>...` reads only the files it is given, never
  the folder it runs in, and prints one line per advisory, its state first
  (`triaged`, `untriaged`, `expired`, `changed`, `invalid`), with no title and
  no reason. Exit 0 when every advisory is covered, 1 when one is not, 2 when
  it could not tell (no database, a file it cannot read). A database last
  fetched more than 7 days ago that cannot be fetched now is said `stale` and
  still read: it knows every advisory up to its date.
- Nothing to do in a project until it has an advisory to record. A crate only
  tests build is recorded by hand (`why = "only tests build it"`): Cargo.lock
  does not mark a dev-dependency, and session-start does not run cargo.

## 3.38.1 — 2026-10-14

**The build trim runs on a machine that is always building.** It waited for a
moment with no cargo, rustc or rustdoc anywhere on the machine; with six
projects building there was none, every run ended "stopped: a build started",
and one folder grew 24 GB an hour past its cap. Now only a build or a program
using the folder holds it back, profile by profile: a profile whose cargo lock
is held, or whose pieces a running program names in its command line (a rustc
writing into deps/, a test program run from it, a rustdoc linking against it,
a build script). A build of another folder holds nothing back, nor does a
server run from the top of a profile, where nothing is ever removed. A run
that left a profile alone is not counted as done, so the next build tries
again within the hour.

## 3.38.0 — 2026-10-14

**The backlog of 2026-10-14, in one batch** (spec 029). Six lines; the first
found published vulnerabilities in a real workspace on the day it was built.

- **A Rust project hears about a vulnerable crate.** `just doctor` reads every
  Cargo.lock against the RustSec advisories, the database cargo-audit and
  cargo-deny read, and names the crate, its version, the advisory, its title
  and the fixed version; `unmaintained` and `unsound` notices are counted on a
  line of their own. `just session-start` says only what it finds, under
  `RUST ADVISORIES`. Nothing to install: the database is one archive of half
  a megabyte, fetched anonymously (no git, no name) into a cache every project
  on the machine shares, at most once a day; an offline machine reads the copy
  it has and says its age. Requirements are read the way cargo reads them, and
  only crates from crates.io are read; a pre-release past the fix counts as
  fixed, as OSV counts it. At most five lines at session start. It lives in
  the core: the Rust layer is
  the project's own file once copied, and no update would have reached it.
- **A crate is watched on crates.io.** doctor says when a row of
  `docs/upstream.toml` reads from `github:` something Cargo.lock locks as a
  crate, and names the `crates:` source to write: a `github:` row missed four
  patch releases that got no GitHub tag. The template says so too.
- **The build trim keeps what builds use.** Over its cap it removed the
  pieces written longest ago, and a dependency is compiled once and never
  written again: the pieces still in use went first, and every crate above
  each was compiled again. Now the order comes from cargo's own records, which
  say what each piece was built against and which program, test or check it
  belongs to: what only a root replaced by a newer one (a feature change, an
  update) reaches goes first, past six hours, the rest by when a build last
  used it, and what the newest builds of the last day reach is never removed
  (two branches on one folder look like one replaced: the older one's own
  pieces may go). Two pieces with one fingerprint, as two build script runs
  have, are both kept.
  One graph for the whole folder, so a build for another target keeps the
  macros it compiled for this machine. Measured on one toolchain with no
  compiler cache, a 236 MB folder with 47 MB left behind, trimmed just under
  its size: the old order compiled 43 crates again, the new one nothing. A
  cap below what a day's builds use is said in the trim's log line, with how
  to raise it. Where the records cannot be read, the old order holds. A
  file's read time cannot do this: macOS writes one only at the first read
  after a write.
- **A save of docs alone does not wait** for another project's build: the lint
  hook would not run on it, which prek says without touching the other changes.
  It waited fifteen minutes once, to build nothing.
- **The Rust layer's `clean-own` cleans release too**: `cargo clean -p` alone
  cleans the dev profile, and a release build in a worktree sharing the build
  folder linked old code. A project's `stack.just` is its own: copy the
  recipe from the backbone's `examples/stack-rust.just`.
- **Night specs in a series.** The spec skill says what a night does when its
  spec ends before five hours and the maintainer approved several as a series
  (the next one), and when the next one's dependency is not met (skipped,
  named in the morning).

## 3.37.1 — 2026-10-13

What review found in 3.37.0 (spec 028), and the gate's time limits.

- A git bundle of one branch, the usual form, carries no HEAD, and `just
  ref-add` cloned it empty and called it cloned: its first branch is checked
  out now. A live reference whose name is taken is refused instead of
  dropped, and a clone may no longer take a live reference's name.
- `just new-project "My App"` uses the folder the person made under that
  name, while it is empty, instead of making `my-app/` beside it.
- The line session-start writes to `CLAUDE_ENV_FILE` adds the tool folders at
  the end of PATH, never in front (a `just` from `/usr/bin` put first put the
  system's python and cargo ahead of the person's own), only the ones missing,
  and once.
- The Rust layer's `lint` with no Cargo.toml says one line, without just's
  "error:" after it; a workspace that moved is marked as moved only once its
  clean went through, so a failed one is tried again.
- The suite leaves out any `CLAUDE_ENV_FILE` it is run under, and its fake
  cargo lists two crates as cargo 1.97 does.
- **The gate's limits, measured again.** The suite has grown from about 520
  checks to 730 since the limits were set at twice its time; the run after
  3.37.0 was stopped on macOS and Windows with every check that ran green.
  Twice today's time: Linux 7 minutes, macOS 15, Windows 44. A change to the
  workflow is carried to `main` by hand, after green checks, as always.

## 3.37.0 — 2026-10-13

**The backlog of 2026-10-13, in one batch** (spec 028). Ten lines, most of
them a person stopped on the first day.

- **`just new-project` takes a folder that is there and empty** (a Mac's
  `.DS_Store` aside), under the name it has (`My App` too): the person often
  makes it and opens it in the editor first. A folder with anything else in it is still refused.
- **`just ref-add old.bundle "why"`** clones a git bundle, the only copy an
  old repository often has, into `.references/`, listed local only with
  where it came from (a bundle of one branch, which carries no HEAD, too).
  **`just ref-add <folder> "why" live`** lists a sibling
  project where it stands (`path`, `status = "live"`), never cloned, which
  `ref-fetch` already read.
- **The Rust layer, day one.** `just stack <lang>` adds the ignore lines the
  layer names (a `_gitignore` recipe; Rust's says `target/` and `*.rs.bk`),
  each once: the first save after a build staged gigabytes of `target/`. With
  no Cargo.toml yet, `lint` and `test` say so and pass, so the save right
  after `just stack rust` is not blocked. A workspace moved since its last
  build cleans its own crates once before the next one (cargo's fingerprints
  are relative, so `env!("CARGO_MANIFEST_DIR")` kept the old folder); `just
  clean-own` does it by hand, dependencies kept.
- **The version in Cargo.toml.** `just release` has moved it through the
  layer's `_set-version` since spec 016, and a stack.just copied before that
  has none: release and doctor now say so, and where to copy the recipe from.
- **Claude Code's session start.** Run as the SessionStart hook, session-start
  writes `~/.local/bin`, and any folder of `just`, `prek`, `graphify` or `uv`
  missing from PATH, to the file in `CLAUDE_ENV_FILE`, at the end of PATH and
  once, so the agent's Bash finds them, after a `/resume` too (claude-code
  2.1.295). It leaves a mark, and doctor says when the hook has
  never run on the machine, naming `claude --debug`, which logs each hook's
  command and outcome (2.1.296).
- **The session skill**: when auto mode blocks a command the maintainer
  approved, they type it in the chat; never a `!` line, which runs nothing in
  the VS Code extension.
- **The suite** sees the disk half free in the build-trim checks: a sandbox
  with 11% free halved every cap and failed checks about something else.

## 3.36.0 — 2026-10-13

**Night specs: one approval, a night's work, a handover in the morning.** A
maintainer's request: some work suits a night, when nobody is there to answer.
A section of its own in the `spec` skill.

- **One approval.** A spec marked `night: yes` in its front matter is approved
  once, and from then on the agent asks nothing: every choice it would have
  asked about it makes by its own recommendation and writes down with the
  reason. What only the maintainer may decide (money, legal text, deleting
  their files or data, anything a user would meet) is never decided this way:
  it waits in the morning summary as a question.
- **Five to seven hours.** The agent ends where the work suits after five, and
  at seven at the latest; not a fixed six, so a night never stops mid-task to
  keep to a clock.
- **Local only.** Nothing leaves the machine but commits to the project's own
  GitHub: no ship, no deploy, no store, no publish that deploys. Builds at
  `nice -n 15` and at most 6 jobs. An audit or a release only when the spec
  names it.
- **A full context does not end it.** During a night the session skill's "When
  the context fills up" does not hold: the agent saves and goes on through the
  summary, and writes the handover once, at the end, opened with a morning
  summary.
- **`just session-start` says so.** The open spec's line reads
  `(approved, night spec)`.
- **Never in the backbone itself**, whose every publish reaches all projects.

## 3.35.1 — 2026-10-11

**An audit's findings carry a verdict, a severity with an anchor, and no
flags.** Three rules in the `audit` skill, adapted in our own words from
Cloudflare's security-audit-skill (MIT, commit c1c8a8c), at the maintainer's
choice of what to take and what to leave.

- **Three verdicts.** Confirmed: the whole path is in the code and the outcome
  was made to happen. Needs validation: the path is real but a deciding fact
  (a deployment setting, a proxy, the provider, the browser, a secret) is not
  in the repository; the fact is named with the safe check that settles it,
  and it gets no severity. Refuted: counted, as before. It replaces "a finding
  the agent could not reproduce is reported as such, in one line", which sent
  a real path with one unknown fact and a guess to the same place.
- **Severity anchors**, for confirmed findings only, critical to
  informational, each tied to an outcome. The severity never exceeds the
  impact shown, and high or medium is one question: was an explicit control
  bypassed completely, on an action with a real consequence, or only weakened?
- **A flag is not a finding.** A missing header, cookie flag or rate limit
  names no one affected; with another layer already stopping the attack it is
  a hardening note, and those reach the maintainer as a list of their own.
- **Checklists for a security lens**, optional: the skill's per-boundary
  files, read at the pinned commit, chosen by each file's "When to use this
  file". Read, never installed.

Left out on purpose: the six phases, the coverage ledger and the critic waves
(20 to 30 agents a run), and a fresh verifier per candidate, which the
2026-09-21 measurement already priced at twice the cost for the same real
findings.

## 3.35.0 — 2026-10-10

**The backlog of 2026-10-10, in one batch** (spec 027). The maintainer asked
for every open line but spec 020's Windows machine; all eight are built, and
`docs/backlog.md` is empty.

- **A Rust build folder keeps itself under a cap.** 60 GB a project unless
  `git config [--global] ai-backbone.build-cap` says otherwise (`off` stops
  it). Over it, the pieces written longest ago go until the folder is at 75%
  of the cap: one compiled unit at a time (what `deps/`, `build/`,
  `.fingerprint/` and `examples/` hold under one hash), or one `incremental/`
  folder. Never a piece younger than 6 hours, never the programs themselves,
  never a profile whose cargo lock is held, and only in a folder cargo made.
  cargo makes a removed piece again when it needs it (measured on cargo
  1.98.1). Nothing goes while cargo, rustc or rustdoc runs: cargo lets go of
  its locks when compiling ends, and a running `cargo test` still needs what
  is in `deps/` (found in review). Under 15% free disk the cap is halved.
  `_build-wait`, which every Rust build passes, starts it in the background,
  where it waits for the builds to end (an hour at most), at most once an hour
  and never on CI; `just trim-build` runs it now. New file:
  `.ai-backbone/buildtrim.py`. On Windows nothing goes: cargo's locks there
  are not measured.
- **A nearly full disk is said.** `just session-start` warns under 10% free.
- **Builds that wait go one at a time, oldest first.** Each takes a ticket;
  one that went holds the turn until the recipe that asked for it ends. Three
  saves no longer wait twenty minutes and then compile together. A build that
  went more than half a minute ago holds the turn only while a compiler runs,
  and a waiter that died holds nothing. `BUILD_WAIT_MINUTES` now counts from
  the front of the queue.
- **A save stops at the first check that fails.** `just save` runs the checks
  itself, in the order the project wrote them (`prek run --fail-fast`, prek
  0.5.5), then the message checks, then commits; a slow suite listed last no
  longer runs after a cheap check above it failed. Fixers repeat until nothing
  changes. After a save one line says how many checks passed and which had
  nothing to check, and `.git/ai-backbone-checks.log` keeps every run. A save
  of named paths, and a project with a hook prek does not run (its own, kept
  as `<hook>.legacy`), work as before.
  The seed's `.pre-commit-config.yaml` says to list a slow check last.
- **`hf:owner/name` in `docs/upstream.toml`**: a Hugging Face model pinned by
  its commit; each commit after the pin is one newer, read fifty a page until
  the pin is found, and the pin's local copy is looked for in the Hugging Face
  cache. A gated model needs `HF_TOKEN`, and its 401 says so.
- **`.claude/worktrees/` is ignored**, so a save never takes Claude Code's
  agent checkouts as embedded repositories.
- **The session skill says what to do when the context fills up**: finish the
  task, write the handover into the journal, save, tell the maintainer the next
  step belongs in a new chat, and stop; no compacting on one's own.
- The suite no longer reads the machine's own caps for heavy work, nor its
  build queue, and trims nothing unless a check asks.

## 3.34.5 — 2026-10-10

**graphify 0.9.82 -> 0.9.84 and uv 0.12.24 -> 0.13.0, with the suite run on
both** (spec 021). uv's is a minor bump, and neither release publishes notes,
so each row's question was measured rather than remembered. graphify: the two
commands, the output folder, the report file, a byte-identical second run, the
pruning of a deleted file with no `--force`, a project folder that moved and a
function added after the move, and query, explain and affected all behave as
written; the cached-file re-queue line is still said the same way. uv: `uv
tool list` still names `rust-just` the way `tools-update` greps for it, `uv
tool install` on a tool already there answers 0, and `uv tool upgrade`, `uv
tool update-shell`, the `uv tool dir` that `upstream.py` reads and the `uv
python find` of `_py` all answer as those files read them. The comments that
record both measurements now name the versions and the day, and the uv one
names `uv tool dir` as well.

The secret scanner's pin did not move, so the four places that must agree on
it are untouched.

## 3.34.4 — 2026-10-09

**graphify 0.9.80 -> 0.9.82 and uv 0.12.23 -> 0.12.24, with the suite run on
both** (spec 021). Neither release publishes notes, so each row's question was
measured rather than remembered. graphify: the two commands, the output
folder, the report file, a byte-identical second run, the pruning of a deleted
file with no `--force`, a project folder that moved and an edit made after the
move, and query, explain and affected all behave as written; the cached-file
re-queue line is still said the same way. uv: `uv tool list` still names
`rust-just` the way `tools-update` greps for it, `uv tool install` on a tool
already there answers 0, and `uv tool upgrade`, `uv tool update-shell` and the
`uv python find` of `_py` answer as `setup.sh` and `_py` read them. The
comments that record both measurements now name the versions and the day.

The secret scanner's pin was already current, so the four places that must
agree on it are untouched. A machine whose uv is older than its own pin is
brought up by `uv self update` in the same run, which is how the pin could
move at all here.

## 3.34.3 — 2026-10-08

**graphify 0.9.79 -> 0.9.80, with the suite run on it** (spec 021). The
release publishes no notes, so the row's question — whether the query
commands or the output folder changed — was measured rather than remembered:
the two commands, the output folder, the report file, a byte-identical second
run, the pruning of a deleted file with no `--force`, a project folder that
moved, and query, explain and affected all behave as written. The comment in
`update-map` that records those measurements now names this version and the
day.

The secret scanner's pin was already current, so the four places that must
agree on it are untouched. `uv self update` brought this machine's uv, older
than its own pin, back up to it, so that pin did not move.

## 3.34.2 — 2026-10-07

**The backbone's routine runs every third day, and looks outward every second
run.** The maintainer asked for a run every third day instead of every day;
the schedule itself is the stored routine's, set on claude.ai (`0 3 */3 * *`),
and until it moves, a daily run looks outward every fifth or sixth day. The radar was tied to the day of
the year (divisible by 3), which a run every three days hits every time or
never, so it is tied to the last radar instead: `just radar-due` says yes when
that was saved five days ago or more, which is every second run, about every
six days, the maintainer's choice on the same day. The brief, the docs and the
pictures say "the next run" where they said tomorrow.

## 3.34.1 — 2026-10-07

The tools the backbone is built on, moved to their newest releases and the
suite run on them (spec 021): prek 0.5.4 -> 0.5.5, graphify 0.9.76 -> 0.9.79,
uv 0.12.19 -> 0.12.23. The secret scanner's pin was already current, so the
four places that must agree on it are untouched.

None of the three publishes release notes, so each row's question was
measured rather than read, and the comments that record it now name these
versions. graphify: the two commands, the output folder, the report file, the
byte-identical second run, the pruning of a file that left the tree with no
`--force`, and query, explain and affected all behave as written. prek: the
config still validates and all its hooks are read, and in a sandbox with
go.dev closed it still asks for the same Go, so `hooks-install`'s way round
still earns its place. uv: `tool list`, `tool install`, `tool upgrade` and
`python find` all answer the way `setup.sh` and `_py` read them — and
`uv self update` did its job for the first time on a machine where uv had
fallen behind its own pin, which is what it was added for.

## 3.34.0 — 2026-10-06

Two notes that arrived while 3.33.0 was built (spec 026).

- **A project that never goes to GitHub.** `git config ai-backbone.local-only
  true` in it, and `just publish`, `just publish-on-save` and `just ci-init`
  refuse, session-start and the language layer stop pointing at GitHub, doctor
  says so (and warns when the project has an address all the same), and `just
  hooks-install` adds a pre-push hook that refuses even a plain `git push`
  while the setting holds. Written only where no pre-push hook is.
- **A project's own say over the copy of `brain/`.** `git config
  ai-backbone.vault-copy off` in a project keeps its vault and its secret
  files out of the machine's second-copy folder; a folder set there instead is
  that project's place. Read before the machine's own (`--global`); doctor and
  session-end say which.

## 3.33.0 — 2026-10-06

**The whole backlog, in one batch** (spec 026). The maintainer asked for every
open line at once; all 27 are built, and `docs/backlog.md` is empty.

- **`just save "msg" <path>...`** saves only the paths named, with `git
  commit -- <paths>`, and names what it left unsaved: an urgent fix can go out
  while other work is half done. A path is read from the folder `just` was
  typed in; one that is not there is refused. Not while another session is
  writing in the same tree: during the checks prek sets every other changed
  file aside and puts it back, and a write in between is lost (prek 0.5.5,
  measured in review).
- **Notes reach a session that is already working.** `just save` and `just
  session-end` show a note another project left since the inbox was last
  shown, once; `just session-start` marks what it showed. `just project-note
  ai-backbone "..."` reaches the backbone folder's own `brain/`, never its
  public backlog.
- **`just release` keeps a subject's own letters.** The draft read the log as
  bytes and wrote it out as UTF-8 a second time ("Amiral Battı" became
  "Amiral BattÄ±"); perl now reads it as UTF-8 too (`-CSD`).
- **`just ci-init image`**, for a project with a Dockerfile: after green
  `checks` on a push to main, GitHub builds the image from the tested commit
  and sends it to ghcr.io tagged by that commit, with the run's own token; the
  server pulls, and GitHub never holds a key to it. Run again after an update,
  it says when the project's copy differs from the backbone's and never
  overwrites it. Beside it, `examples/compose-service.yml`, the contract a
  service keeps on a host it shares (names, healthcheck, memory, not root,
  secrets from files, the edge network, daily dumps), and
  `examples/dependabot-docker.yml` (cargo, pub, npm, docker, docker-compose,
  github-actions; the names read in GitHub's own documentation source). None
  has run on a runner or a host yet; the first project is the measurement. A
  subcommand rather than a recipe: a new project lists 40 recipes at most.
- **`just upstream`** finds a pin written `v2.11.4` in a file that says
  `2.11.4` (an image tag); a `major = true` row is answered by any listed
  release of its major (docker-v29 read UNKNOWN when the window held no
  29.0.0); a row may say how its source spells versions, `tag =
  "REL_{major}_{minor}"`, and keep its `pinned_in`.
- **`just doctor`** says when a tool is older than its pin in
  `docs/upstream.toml`, when a project with a language layer has no watch
  list, and when a skill's folder and the `name:` in its SKILL.md differ
  (`sync-rules` says it too: claude-code 2.1.290 lists both, and before it a
  skill asked for by its name was not found). `just tools-update` moves a uv
  its own installer put there (`uv self update`, measured: 0.11.32 to 0.12.23
  on a Linux sandbox); on Linux nothing upgraded uv before.
- **`just session-start`** names a done spec whose Acceptance list still has an
  open box (the spec skill now says to tick each line as it is checked, or mark
  it `[~]` with its reason; spec 001's one open line says why); a red run names
  the jobs that failed and the run; a gh that is not signed in is said, since
  it answered nothing and looked like green.
- **Heavy work on a capped machine.** `git config --global ai-backbone.nice 15`
  and `ai-backbone.jobs 8` (or `half`): every save's checks, `just release`'s
  commit and the Rust layer's builds run under them, through `_heavy`; a wait
  that gives up keeps the machine's cap when it is lower. Unset, nothing
  changes.
- **`just routine-install`** on a Mac refuses a project in Desktop, Documents
  or Downloads, which a scheduled job may not read; `just routine-status`
  shows how the last run ended and names a macOS refusal in its log.
- **`just projects`** adds what each project's last weekly check found newer
  upstream, from its cache.
- **The backlog after a merge.** `merge=union` brought back a line one side
  had removed, or twinned one it had edited, when a note landed in the same
  hunk; `_backlog-mend` reads the merge against its base by id and puts it
  right, in a commit of its own. The brief runs it after both its merges, and a
  session's pull on `cloud` after its own.
- **Text.** Three audit lenses for products that have them (identity, one
  network for several projects, who owns the sign-in) and an app's first-day
  checklist; the spec template asks what crosses between two products; the
  vault's README, the session and team skills, and `AGENTS.md` (a
  `managed_by` row) say how a project follows a managing repository: its
  decisions cited by id, never copied, a conflict sent up with `just
  project-note`. `AGENTS.md` stays under its 7,000 bytes by saying two
  sentences once.

## 3.32.2 — 2026-10-05

The code map's pin moves to the graphify now installed, three releases on from
it. None of the three publishes notes, and the suite runs against a stand-in
graphify, so the row's question — whether the query commands or the output
folder changed — was measured against the real one, not remembered: the two
commands, `graphify-out/` and its report, the byte-identical second run, the
pruning of a file taken out of the tree with no `--force` (7 nodes to 5), the
moved folder and all three of query, explain and affected behave as
`update-map`'s comment says. The comment now names the version and the day it
was measured, and says that the cached-file line written down at the last
measurement is still said the same way, so the next agent does not read it as
a fault of ours.

## 3.32.1 — 2026-10-02

**A project's unattended routine leaves the boxes that wait on a person.** The
spec skill makes a step that needs the maintainer a box of its own, so a Tasks
list holds boxes no unattended run may take; the project brief took the oldest
unticked one whatever it said. It now skips such a box, names it in its report
so the maintainer learns it waits on them, moves on to the next approved spec
when a spec has none left that is its own, and never ticks a box it did not do.

## 3.32.0 — 2026-10-01

**A team of roles** (spec 025). Every job in a project now has a role, and
every role writes one kind of file: the product manager the spec, the
architect the ADR, the engineer the code, the reviewer the audit, and three
new ones for the side that turns a built product into a sold one. The
researcher answers questions about the world with every claim traced to a
dated source (`research`); the data analyst answers questions about the
product's own numbers, with source, range and count (`data`); the marketer
keeps one context file per product (who it is for, the promise, the voice,
the words people search) and writes copy, search, ads and launch plans from it
(`marketing`, with four references read only when needed). The `team` skill
holds the roster, the chain from idea to numbers, and four rules that keep it
from turning into soup: hand over through files, one owner per document,
small jobs direct and big ones through the chain, one role at a time. What is
meant for the maintainer goes into `brain/`, in their language
(`brain/06-marketing/` is new); what code needs stays in `docs/`. A project
adds a role of its own as a skill whose description starts "The <name> role."
Markdown only: no framework, no runtime, no key. A new project's ceiling of
tracked files moves from 43 to 59, the maintainer's decision. The radar reads one more changelog every third day, BMAD-METHOD's, the
markdown method of agile roles, and only its headline sentences, so the
scheduled agent sees when the way roles hand over or size their ceremony
moves on, and proposes it for the team skill.

## 3.31.5 — 2026-10-01

**The life of one idea, on the front page.** The README carries the second
picture of how-it-works: idea, spec, suite, gate, version, your projects. The
picture and its paragraph said a version needed Linux and macOS green; it
needs all three machines since spec 020, and both say so now. Spec 013 is
closed: the maintainer has seen the pictures drawn on GitHub, which was its
last open line.

## 3.31.4 — 2026-10-01

Spec 024 is closed: the history is one commit (3.31.3, `v3.31.3`), verified in
a fresh clone on the maintainer's machine, and every acceptance line says
where it was checked. One comment in `core.just` still gave one project's
measurements of the code map in numbers and a function's name; it says the
same in general words now.

## 3.31.3 — 2026-10-01

**A lesson keeps the lesson and drops the project.** The names had left the
tree at 3.31.0; sentences that retold one project's own files had not: a
spec's acceptance list paraphrased, a product's defects listed, an ADR
quoted with its number and line, a commit hash and suite timings, a package
row, a CI log kept as a fixture with its real test name, path, times and
runner id, counts of one workspace's apps and of one map's nodes, which
projects were on hold. Each place says the lesson now and nothing of the
project it came from; the fixture is invented where the parser does not
read it; the Swift example's folder variable is `apps_dir`; `just upstream`'s
example names a tool the backbone watches itself. The rule is written where
spec 024's rule stands: the routine brief, the backbone-dev and session
skills, how-it-works. The squash on the maintainer's machine follows this
version.

## 3.31.2 — 2026-10-01

The code map's pin moves to the graphify now installed, two releases on from
it. Neither release publishes notes, so the row's question — whether the query
commands or the output folder changed — was measured, not remembered: both
commands, `graphify-out/` and its report, the byte-identical second run, the
pruning of a file taken out of the tree with no `--force`, the moved folder and
all three of query, explain and affected behave as `update-map`'s comment says.
That comment now names the version and the day, and the one new line the
release prints — a cached file with no nodes re-queued as a "prior failed
extraction" — is written down there as graphify's bookkeeping, so the next
agent does not read it as a fault of ours.

## 3.31.1 — 2026-09-30

What the maintainer's machine found when it tried the squash of spec 024,
with the projects next to the backbone in view: the example of a respelling
in `core.just` and in the spec was built from two neighbours' names (it reads
`BlueKite, blue_kite, blue.kite` now), and the hook read the owner in the
backbone's own GitHub address as a name. `_no-project-names` and `backbone-note`'s check take
`github.com/<owner>/ai-backbone` out of the text before they look; the suite
has the case in its fixture. The squash follows this version.

## 3.31.0 — 2026-09-30

The backbone knows no project (spec 024). It is public, so it carries nothing
of the projects built on it: not their names, not their ideas, not their
plans, not in the files and not in the history. **For a project that already
exists**, `just template-update` carries it; nothing a person types changes.

A backlog line is `- [ ] DATE, n-XXXXXX: text`: an id where the project's name
stood. The pairing of id and text lives in the sender's own
`brain/notes-to-backbone.md`, never in a tracked file, and the sender's
`just session-start` reads from it which of its notes are still open. A note
that names the sender, or any project next to the backbone on the machine
(the folder, or the project row of its `AGENTS.md`, read from the machine each
time and kept nowhere), is refused before anything is written, like a path
into `brain/`, an e-mail or a home folder since 3.30.0; so is a note that
names no recipe (`just <name>`), no file and no skill of the backbone: the
one shape of note it can build from is "this should do that". The backlog
holds open lines only: the agent that builds a line removes it before it
publishes, and the version's CHANGELOG entry is the record; the 90 done lines of the
old file went, and the 12 open ones became 9, reworded to what the backbone
should do (two `just save` asks joined; the Windows session and the code-map
comparison are the maintainer's own and left the public file). The CHANGELOG,
the comments in `core.just` and the suite, the fixtures and the specs say "a
project" where they named one; the suite's throwaway projects have made-up
names; the maker's name in `LICENSE` stays. The backbone's own hooks refuse a
commit whose diff, file names or message name a project next to it
(`_no-project-names`, fed from the machine, a respelling that keeps the
letters included), and the suite refuses a backlog line with a name in the
id's place, a ticked line, or a tracked file naming a neighbour; where no
project sits next to the backbone (the gate's runners, a sandbox) both have
nothing to learn, and the brief and the skills are the rule. The history
becomes one commit again on the maintainer's machine once this version is on
`main` (the header above says so). Three independent readers went over it
before it shipped: a Turkish letter in a name was read as bytes and never
refused, the pairing was written before a note was accepted, a `decision:`
and a release note named no file and were refused, a folder next to the
backbone carrying the backbone's own name made it unsayable, and the hook
read only the diff's added lines; all fixed, each with its check.

## 3.30.0 — 2026-09-29

Notes travel on `cloud`, and say they are public (spec 023). Nothing a person
types changes. **For a project that already exists**, `just template-update`
carries it; a backbone clone without git hooks hears that a note will not go
out until `just hooks-install` ran there.

`just backbone-note` no longer commits in the backbone folder next to the
project and never pushes `main`: the note is a commit on top of what GitHub's
`cloud` has, made in a side worktree (`_notes-send`) with the hooks running on
it, and the gate carries it to `main` with its next green run — within minutes
when `cloud` holds nothing else, after the suite when it does. The folder's own
branch, unsaved work or a rebase left half done keep no note from going out any
more, and `main` never moves from a machine: on 2026-09-28 a note pushed there
stopped a gate run ("main moved"), and the merge that followed, under
`merge=union`, put an unticked twin beside eight ticked lines (measured again by
redoing the merge; the twins were taken out by hand before the commit). A note
that cannot reach GitHub waits in `.git/ai-backbone-notes-outbox` and goes out
with the next note from a project or the next project session; the batch being
sent is moved out of the box first, so a line another project appends meanwhile
is never lost, and a line `cloud` already has is not sent twice. A line the
hooks refuse is set aside in `.git/ai-backbone-notes-refused` with their words,
never sent and never in the way of the next note; a clone with no hooks sends
nothing, since nothing there would catch a secret. A note commit an older
backbone left on a clone's `main` is lifted into the box at the next session,
and a backbone that is a linked worktree sends the same way. Inside the
backbone a checkout on `cloud`, or on no branch, still writes the line into its
own `docs/backlog.md`, the kept notes above it, and rides its own push (spec
017); `_backbone-level` no longer treats a note commit as its own traffic.

Every note now prints one `public` line first: the backbone is on GitHub for
anyone to read, the line carries the project's name, and a note says what the
backbone should do, never what a project or a person is doing. Three things a
line of perl can see are refused with the reason and `just project-note` named
(`_note-check`, which the suite also runs over the backlog itself): a file
under a project's numbered `brain/` folders, an e-mail address (a pin such as
`uv@0.12.19` or `actions/checkout@v7` is not one, nor is `git@github.com`),
and a home folder (`/Users/<name>` is a name; the sandboxes the scheduled runs
write from are not). Four backlog lines of 2026-09-28 and 2026-09-29 that
carried such text are trimmed to the ask. The backbone-dev skill, the
getting-started page and how-it-works say the new route.

## 3.29.1 — 2026-09-29

The tools this backbone is tested on move to their newest release: prek 0.5.4
and graphify 0.9.71. Nothing a person types changes, and no hook version moved,
so the secret scanner's pin stayed where it was in all four places.

Both releases publish no notes, so what each watch row asks was measured
instead of remembered, and the comments in `core.just` now name the versions and
the day: graphify still writes `graphify-out/GRAPH_REPORT.md` from `extract
--code-only` and `cluster-only`, an unchanged second run gives a byte-identical
graph, a source file taken out of the tree loses its nodes with no `--force`,
a moved project folder needs nothing, and `query`, `explain` and `affected` all
answer; prek still reads every one of `.pre-commit-config.yaml`'s fifteen hooks,
and in a sandbox with go.dev closed it still wants Go 1.27.1, which
`just hooks-install` still fetches for it.

## 3.29.0 — 2026-09-28

Nothing a person types changes, and one command is new for their agents. **For
a project that already exists**, `just template-update` carries all of it; a
project with its own `.claude/settings.json` hears from `just doctor` only when
Claude Code would skip that file.

**The backlog of 2026-09-28, as one batch** (spec 022). `just release` never
writes notes nobody has seen: the first run after new saves drafts the feat,
fix, perf, refactor, revert and breaking commits since the last tag into `[Unreleased]` — all of them
when it is empty, and when somebody wrote notes there only the lines their
words do not carry yet, each under its heading — shows them and stops; the
next run tags what `[Unreleased]` then says. Notes that already carry every
commit are released at once. A line deleted after it was offered is not
offered again, and a release the checks refuse keeps the notes
as the person left them. The commit-message check lets a proper noun through in
quotes (`feat: add the 'Kırmızı Balık' game`), forty characters at most, while a
Turkish sentence is refused bare, quoted whole or as the scope; a quoted
sentence beside one English word still passes, so the check is a guard, not
the rule (AGENTS.md is). `just project-note <project> "one
line"` leaves a note for another project on this machine in its `brain/`, and
that project's `just session-start` shows its open notes, five at most.
`just doctor` says, read-only and in both languages, when `~/.zshrc` or
`~/.bash_profile` holds the `## [Completion]` block a Dart tool built on
cli_completion writes, and when `.claude/settings.json` is a file Claude Code
skips whole: one that is not JSON, or one with a bare `"attribution"` (2.1.281:
"older CLI versions skip a settings file that holds it"), which takes the
session hook and the subagent cap with it. The backbone-dev skill names
patrol_cli's opt-out, `PATROL_NO_COMPLETION`, read in its source
(patrol_cli 4.8.0, `patrol_command_runner.dart:318-319`), and says how a recipe
gives a command a time limit where macOS has no `timeout`: a Go program ignores
the SIGALRM a perl alarm sends (go1.27.1, `src/os/signal/doc.go:44-45`). The
spec template and the spec skill say a task carries its own tests and docs,
and a step that waits on something later is a box of its own (OpenSpec 1.13.2
asked the first; spec 012's last box, which waited on a radar day, the second).
The suite measures what a session loads through `CLAUDE.md`, imports followed
as Claude Code follows them, and holds a new project to 40 visible recipes, one
more for `just project-note`, which the maintainer asked for by name. Specs
012, 017, 018 and 021 are closed on evidence; 013 waits on the maintainer's
look and 020 on a real Windows machine.

## 3.28.2 — 2026-09-28

**graphify 0.9.70.** The pin in `docs/upstream.toml` moves to the release the
setup script now installs, two ahead of where it stood. Neither 0.9.69 nor
0.9.70 publishes notes and graphify is no radar source, so the row's question —
whether the query commands or the output folder changed — was measured again,
not remembered: `extract --code-only` and `cluster-only` still write
`graphify-out/GRAPH_REPORT.md`, a second run over an unchanged tree is still
byte for byte the same graph, a removed file's nodes still go without
`--force`, a moved project folder still needs nothing, and `query`, `explain`
and `affected` all still answer. `update-map`'s comment carries the date, so
the next agent reads a measurement and not a memory.

## 3.28.1 — 2026-09-26

**graphify 0.9.68.** The pin in `docs/upstream.toml` moves to the release the
setup script now installs. Its row asks whether the query commands or the
output folder changed, and 0.9.68 publishes no notes, so it was measured
instead of remembered: `extract --code-only`, `cluster-only`, `query`,
`explain` and `affected` all still answer, `graphify-out/GRAPH_REPORT.md` is
still what they write, a second run over an unchanged tree is still byte for
byte the same graph, a deleted file's nodes still go without `--force`, and a
moved project folder still needs nothing. `update-map`'s comment says so, so
the next agent reads a measurement and not a memory.

## 3.28.0 — 2026-09-25

**Current tools, and a radar every third day** (spec 021). The scheduled agent
checks the tools the backbone is built on at the start of every run, and when
one has moved, moving to it is that run's item: `setup.sh` has installed the
newest already, `just tools-update` moves the pins and the hooks' `rev:` lines,
and the gate tests it on Linux, macOS and Windows before it reaches `main`. A
workflow pin is left for an attended session, since the gate never carries a
changed workflow. `just upstream` reads a new source, `pypi:<name>`: what uv
installs from, with each release's date. just, prek, graphify and uv are read
there, so their dates show in the cloud sandbox too, where GitHub's API
answered 403, and graphify is no longer reported "newer" for a GitHub tag PyPI
does not have. uv and `actions/checkout` are watched; a row with
`major = true` counts only a new major. graphify's pin is 0.9.67, what is
installed, and the gate runs `actions/checkout@v7` (from v5: v6 keeps the
credentials in a file of their own, v7 refuses a fork's pull request under
`workflow_run`, which `promote.yml` never checks out). The radar reads the
standards every third day instead of on Sundays; the weekly question stays on
Sunday. The suite checks that the seed's gitleaks is the backbone's own.

## 3.27.14 — 2026-09-25

**`just doctor` no longer sends a fresh clone in a circle.** A missing `brain/`
counted as a MISS, and MISS means a tool `setup.sh` installs, so doctor ended
with "run `sh .ai-backbone/setup.sh`" — a script that never makes a vault, says
so in its own header, and ends by printing that same line again. Git never
carries `brain/`, so every fresh clone met this. The row is now a warn naming
`just brain-init`, the way every other row under Repo names its own recipe, and
a clone whose tools are all there ends on "Everything needed is installed".

## 3.27.13 — 2026-09-24

**`just snapshot` on Windows, measured** (spec 020). 3.27.12 looked for
bsdtar as `tar`, and on Windows that is Git Bash's GNU tar; Windows' own
bsdtar sits in System32, behind it on the PATH. `_bsdtar` finds it there, and
the suite's snapshot check runs on the gate's Windows machine instead of
being skipped.

## 3.27.12 — 2026-09-24

**`just snapshot` on Windows** (spec 020). Git Bash has no `zip`, so the
recipe stopped there. The tar every Windows has is bsdtar, which writes zip
archives, and the recipe uses it when `zip` is not there; the suite checks the
archive on Windows too, listing it with the same tar. With neither program
the recipe says so instead of failing on a missing command.

## 3.27.11 — 2026-09-24

**Windows decides** (spec 020, step 5). The gate carries a push to `main` only
when the suite is green on Linux, macOS and Windows; before this, Windows only
reported. A red Windows job is named in the gate's line on `cloud` like the
other two. The maintainer chose it on 2026-09-24, knowing a carry now waits
the Windows job's seventeen minutes instead of the Mac's five. `checks.yml`
no longer tolerates the Windows job's failure. The docs and the routine's
brief say all three decide.

## 3.27.10 — 2026-09-24

**Windows, the eighth step** (spec 020). The build folder's measuring limit
sleeps once again, as before 3.27.8, and when du ends first its sleep is
stopped by the number the watcher keeps in a file. Looking five times a second
started a program each time, which on Windows made a one-second limit take
more than five. On the gate, the whole suite ran on Windows for the first time
with 3.27.9: 521 checks green and this one red, in about sixteen minutes.

## 3.27.9 — 2026-09-24

**Windows, the seventh step** (spec 020). Git Bash reads an argument like
`origin/main:.ai-backbone/core.just` as a list of paths and hands git
`origin\main;.ai-backbone\core.just`, so the backbone's version was never
tagged from a Windows machine; that one call runs with the conversion off. The
Rust layer reads its build folder the way Git Bash writes paths: cargo's JSON
answers `C:\\x` and `CARGO_TARGET_DIR` holds `C:\x` there, and both were
taken as folders inside the project (`just stack rust` again to take it). A
git folder named `C:/...` is whole, not relative. The build folder's measuring
limit ends on a file du's end leaves, not on `kill -0`. In the suite, a request
that must leave nothing goes to 0.0.0.0 on Windows, which refuses at once where
127.0.0.1 took two seconds, and a FAIL shows the output its check read.

## 3.27.8 — 2026-09-24

**Windows, the sixth step** (spec 020). Three things a person on Windows met.
`just doctor` in a Rust project waited a whole minute every time: the watcher
that limits how long the build folder is measured slept the full limit, and
under Git Bash killing it did not end the sleep; it now looks five times a
second and ends with the measuring. A `CARGO_TARGET_DIR` written as `C:\...`
was taken as a folder inside the project, so a shared one was never named and
`just clean-build` would have cleared it; it is read through `cygpath` first.
`just upstream` and the session line write paths with `/` there too. In the
suite: the SDK stand-ins get a `.cmd`, which is how Windows finds a command, a
PATH with spaces in it is quoted, and the tag check prints what it read when it
fails.

## 3.27.7 — 2026-09-24

**Windows, the fifth step** (spec 020). When prek cannot download the Go it
wants, `just hooks-install` asks the Go on the machine to fetch it and puts
that Go first on the PATH. Under Git Bash, Go named its folder as `C:\...`,
and the colon split the PATH in two; the folder goes through `cygpath` first
now. A FAIL in the suite shows the last lines its command printed, so a red
check read from a CI log says why. The Windows job on the gate has twenty
minutes, so the whole suite is measured there.

## 3.27.6 — 2026-09-24

**Windows, the fourth step** (spec 020). The routine's lock asks `ps` whether
the run that holds it is alive, and Git Bash's `ps` knows no `-o`: there it
failed for a run that was alive, and a second run cleared the lock under the
first. A `ps` that cannot answer now leaves it to `kill -0`, as on a machine
with no `ps`. On the gate, Windows has 3 red checks where its suite is cut by
the time limit, from 220 before 3.27.3; the README says so.

## 3.27.5 — 2026-09-24

**Windows, the third step** (spec 020). A new project gets a `.gitattributes`
that checks its text out with LF on every machine, as the backbone's own does
since 3.27.3: a project made or cloned on Windows had CRLF in every file git
wrote. A project made before this has none; add the same line when it lives on
Windows (`* text=auto eol=lf`). The ceiling on a new project's tracked files is
43 for it. The Python scripts write their files with LF too: on Windows
`budget.py` rewrote `.claude/settings.json` with CRLF, and the radar and the
upstream cache did the same. The suite hands Python and git paths they read on
Windows (`C:/...`, `file:///C:/...`), and keeps git on a PATH cut to the
system's folders, where Git Bash has none.

## 3.27.4 — 2026-09-24

**Windows, the second step** (spec 020). Claude Code's skills in
`.claude/skills/` are copies of `.agents/skills/` now, not links: Git for
Windows checks a link out as a small text file naming its target, and Claude
Code found no project skills there. `just sync-rules` replaces an older link
with a copy and never writes through it; the rule check names a copy that
differs from its source. Run `just sync-rules` once after the update and save
what it changed. The Python scripts write LF on every machine: on Windows they
wrote `\r\n`, and a recipe comparing `removed\r` with `removed` read it as a
failure. The suite gives git its identity as a path git on Windows reads
(`cygpath -m`), which alone had turned every save in it red there, and uses no
`shasum` and no copied program that cannot find its DLL.

## 3.27.3 — 2026-09-24

**Windows, the first step** (spec 020). Text checks out with LF on every
machine (`* text=auto eol=lf` in `.gitattributes`): Git for Windows wrote CRLF,
and a size check on the gate failed by exactly one byte a line. Every Python a
recipe runs is in UTF-8 mode (`PYTHONUTF8=1`): on Windows it wrote in cp1252 and
stopped at the first Turkish letter, so the session line said python3 was
missing. When `new-project` fails in the suite, its output is shown, since
everything after it builds on that project.

## 3.27.2 — 2026-09-24

**A clean start for the public repository** (spec 018). The README is written
for somebody who lands on the page: what this is, who it is for, what it does,
what it is built on and why, what it costs in tokens, how to start. The
maintainer's private vault left this repository's machine and its second copy,
and the history is one commit. Nothing in the recipes changed.

## 3.27.1 — 2026-09-24

**The repository is public.** The gate's first run never started: GitHub
refused the account's private-repository minutes ("recent account payments
have failed or your spending limit needs to be increased", as on 2026-09-19).
On a public repository the standard runners are free, and the maintainer
chose that over a card. Before the switch, the whole history was scanned
(gitleaks: no leaks; no personal e-mail, no machine path in any commit) and
two things that named the maintainer's projects were changed: a note's
commit is `docs: backlog note` now, without the project's name (the note's
own line keeps it, so a project still finds its notes), and the suite reads
the private names it must not find in a lifted layer from
`brain/private-names.txt` on the maintainer's machine instead of listing them
here. The old names stay in the history; the audit the maintainer planned
for the public repository is the next spec.

## 3.27.0 — 2026-09-24

The backbone is developed away from the maintainer's machine, and what reaches
`main` has passed on a clean Linux and a clean Mac.

**The cloud branch and the three-machine gate** (spec 017). Every unattended
run and every cloud session pushes to the branch `cloud`, never to `main`.
`checks.yml` runs on every push there: a first job asks `gate.sh look` whether
anything but the routine's own files (its log, the backlog, the radar's
markers, a spec) differs from `main`, and only then runs the suite on
`ubuntu-latest`, `macos-latest` and `windows-latest` — Linux and macOS decide,
Windows only reports until a spec of its own makes it green. `promote.yml`
runs when that finishes, from `main`'s own copy of itself and of
`.ai-backbone/gate.sh`, so a push can change what is tested and never how it
is judged: `gate.sh carry` moves `main` forward to the tested commit (never a
merge on a runner), tags the version on line 1 of `core.just` in the same
atomic push, and when it cannot carry — red, `main` moved, a changed workflow
or `gate.sh`, a suite that was due and did not run — writes one `gate:` line
at the end of `docs/routine-log.md` on `cloud`, which the next run reads
first. The routine's brief starts each run from `cloud` with `main` merged in,
treats a red gate as its first item (fix it, or revert the run's own commits
and reopen the line as blocked), never tags and never pushes `main`; its
stored prompt is unchanged. The maintainer decided the same day that Actions
is on for this repository, and that if the gate's minutes run past the free
2,000 a month the repository becomes public, as its own spec after a clean-up
and an audit.

**The recipes know the branch.** `_backbone-level` levels a clone on `cloud` by
a merge and never pushes from it, calls a run's no-branch checkout up to date
when it holds both branches, names a sibling left on `cloud` from a project,
and says in every session, projects included, when `cloud` has been ahead of
`main` for two days — the one way a gate that stopped reaches a person's
agent. `template-update` copies nothing from a sibling that is not on `main`.
`backbone-note` from a run's checkout saves the note and lets it ride the
run's push (the `HEAD:main` it once pushed would now carry untested work).
`publish`, and `save` with publish-on-save, refuse to push `main` from inside
the backbone and say what to type instead. `radar-save` counts as strays only
what is on neither branch, or a spec that reached `main` would refuse every
Sunday save. `_backbone-tag` stays as the backstop and agrees with the gate by
construction. `docs/routine-log.md` merges as union. Two dozen new checks in
the suite, the gate's against a bare repository with a stand-in `gh`.

Measured on git 2.55.0 and /bin/bash 3.2.57 on the maintainer's Mac, and on
GitHub's runner images as read on 2026-09-24: ubuntu-latest = Ubuntu 24.04,
macos-latest = macOS 26 arm64, windows-latest = Windows Server 2025, with
`actions/checkout@v5`. The minutes of the first runs are in the spec.

## 3.26.1 — 2026-09-24

**A recipe never edits the person's shell** (backbone-dev skill). A project
reported a dev-dependency CLI that appended a `## [Completion]` block to
`~/.zshrc` the first time a recipe ran it — a Dart tool built on
`cli_completion`, which auto-installs completion unless its opt-out variable
is set. The rule now sits beside the `$1` rule an agent already reads before
it writes a recipe: find the tool's opt-out in its own documentation and
`export` it at the top of the file, because a recipe that changes what the
person's shell loads is a manual step they never agreed to.

## 3.26.0 — 2026-09-23

One new recipe, and the person types none of it: `just release`, which the
agent runs.

**A project has a version of its own** (spec 016). Until now the only number in
a project was the backbone's own (3.25.2 in every one of them), and the session
skill's promise of semver and a CHANGELOG.md had nothing behind it: four
projects, no tag and no changelog between them. Now a project's version follows
semver.org, is written in its own CHANGELOG.md after keepachangelog.com, and is
a tag `vX.Y.Z` that goes to GitHub with the backup, the way the backbone's do.
It is cut **at a meaningful point** — the maintainer's choice — when a spec is
done, and when a fix goes out on its own between specs. `just release` reads the
step from the kinds of the commits since the last version: a feat makes the
next minor, anything else the next patch, a breaking change the next major from
1.0.0 on and the next minor below it. The first version is 0.1.0, and 1.0.0 is
cut only on the maintainer's word (`just release major`). The entry is what an
`## [Unreleased]` section already says, or a draft from the commits (added,
fixed, changed; a long subject cut at its first " — "). The release commit
passes the same checks as a save, and a refused one leaves nothing behind. A
save that reaches GitHub, and `just publish`, carry the tags along. `doctor`
says the project's version and how many saves have come since.

**For a project that already exists:** in a Rust project, copy the recipe
`_set-version` from `$(just _backbone)/.ai-backbone/examples/stack-rust.just`
into `stack.just`, so that `just release` writes the version into Cargo.toml as
well. Nothing else is needed; the first `just release` starts the line.

## 3.25.2 — 2026-09-23

Nothing a person types changes.

**A measurement said what it was measured against.** 3.25.0's entry, and the
Rust layer's advice in doctor, said a workspace's full test build went from 9.8
GB "with full debug info" to 8.6 GB with `debug = "line-tables-only"`. The 9.8
GB was not full debug info: the machine it was measured on sets `debug = 1` for
every project in `~/.cargo/config.toml`, and that setting was not seen until the
advice stayed quiet in another project and the reason was read. So the tenth is
the step from `debug = 1` to line tables only; from cargo's default, full debug
info, the saving is larger, and it was not measured. The advice now says so,
and 3.25.0's entry above is left as it was published, with this one beside it.

## 3.25.1 — 2026-09-23

Nothing a person types changes.

**doctor says when git does not ignore the build folder.** Until today every
Rust build on the maintainer's machine went to one folder outside the projects,
so whether a project's .gitignore covered its build output never came up. The
day that setting was removed (3.25.0's advice), builds landed in the projects
— and one whose .gitignore said only `/target` had its server's
`src/server/target/` unignored: the next save would have staged gigabytes. When
the language layer's build folder is inside the project and git does not ignore
it, doctor now says so and names the line to add. It asks git with a trailing
slash, because git cannot match a folder pattern against a folder that has not
been built yet.

## 3.25.0 — 2026-09-23

Nothing a person already types changes, with one exception: `just ci-init` with
no language named, in a project that has two (Flutter apps with a Rust server
beside them), asks which instead of picking the first one it found.

**A machine that builds several projects at once** (spec 015). Two IDE windows
on two Rust projects shared one build folder through a `CARGO_TARGET_DIR` set in
the shell, so each waited on the other's build lock and said nothing; the
folder had grown to 335 GB, 322 GB of it debug output, with builds from June
nobody had cleared; and two heavy jobs at once had already ended in a Force Quit
dialog. The core now asks the language layer three things in a private
`_build-info` recipe — where its build output lives, what its compiler is
called, and which recipe clears it — and uses the answers:

- `_build-wait`: before a heavy recipe, a build already running (this person's
  own, not one stopped with Ctrl-Z) is waited for, with one line when the wait
  starts and one when it ends, up to `BUILD_WAIT_MINUTES` (20); at the limit the
  build goes on with half the cores. Where `ps` cannot list processes it says
  nothing and does not wait. `BUILD_WAIT_MINUTES=0` switches it off. `just
  save` waits where the person can see it, before the checks.
- `doctor` says when the build output is over `BUILD_OUTPUT_WARN_GB` (50), or
  too big to measure in `BUILD_MEASURE_SECONDS` (60), and when the folder lies
  outside the project: what that costs, and the line that ends it. The
  backbone never moves a build folder: one chosen inside `just` alone would
  split the IDE's own build from the recipes', and every crate would be built
  twice.
- The Rust layer names its folder through `cargo metadata` (so a `[build]
  target-dir` in any .cargo/config.toml counts), waits in check, test,
  test-fast, lint and build, gains `clean-build` (says the size, asks, clears
  exactly the folder it measured, refuses one outside the project), and
  `doctor` suggests `debug = "line-tables-only"` for dev builds when nothing
  sets a level. Measured on one workspace's full test build: 9.8 GB with full
  debug info, 8.6 GB without, a tenth. What fills a disk is builds nobody
  clears, and that is what the size line is for.

**A Flutter language layer and CI starter**, lifted from the first Flutter
project on this backbone: `examples/stack-flutter.just` (one app, one app in
src/<name>, a pub workspace, or the root; members read from `workspace:` in
every spelling pub accepts; pure packages named in `pure` always run `dart
test` and stop lint and test the day they take Flutter in; build folders git
would save stop lint before a save commits them; the JDK lesson; a not-yet list
with each item's event) and `examples/ci-flutter.yml` (Ubuntu, pinned by
commit, ten minutes). `just ci-init flutter` exits 0 and points the workflow and
the update bot at the pubspec.yaml that pins the SDK.

**Four ideas from the projects.** `just stale` reports backticked paths the
docs name that git once held and no longer does, and old names in
`docs/renames.toml`, as file:line; every layer's `lint` runs it and never fails
on it. `just adr <name> --amends NNNN` writes the new decision and points the
old one's Status line at it. `just ref-add <folder>` lists an old repo of your
own that has no address anywhere else; `path` keeps meaning where a reference
lives. The seed `.pre-commit-config.yaml` carries a commented pre-push hook
that runs the tests, for a project whose checks do not run on GitHub, and
`hooks-install` installs that stage whenever the config has one.

**For a project that already exists.** `stack.just` is the project's own, and
no update reaches it. After `just template-update`, the agent makes these edits
by hand, reading the new examples in the backbone
(`$(just _backbone)/.ai-backbone/examples/`):

- *Rust:* in each recipe that compiles (check, test, test-fast, the clippy line
  of lint, build, and any of the project's own that runs cargo build, test or
  clippy), put `env $(just _build-wait)` directly before `cargo`. Copy the
  recipes `_build-info`, `clean-build` and `_stack-advice` from
  `stack-rust.just`; they read `server_dir`, so a stack.just without that
  variable adds `server_dir := "."` or names its workspace folder there. Add
  `-@just stale` as the last line of `lint`.
- *Swift:* add `just stale || true` as the last line of `lint`.
- *Flutter with its own stack.just:* compare it with `stack-flutter.just` and
  take what is missing; nothing is required.
- *Optional, where the checks do not run on GitHub:* the pre-push block from the
  seed `.pre-commit-config.yaml`, uncommented, then `just hooks-install`.
- *Optional:* the "A folder with no address" section of
  `.ai-backbone/templates/references-README.md` in `.references/README.md`.

## 3.24.1 — 2026-09-23

Nothing a person types changes.

**An adopted project is no longer called ai-backbone.** `AGENTS.md` is a seed
file, and its section 0 says `| project | ai-backbone |` because that is the
backbone talking about itself. `just new-project` rewrites that row with the
name it was given; `just adopt` never did, so every repo brought onto the
backbone carried rules that named the wrong project, and an agent had to notice
and edit the row by hand (measured while adopting a repo on 2026-09-22).
`adopt` now writes the folder's own name there — the name `_vault-dest` already
falls back to — and says so in one line, adding that section 0 still asks for
`brain_lang` and `chat_lang`. Those two are the maintainer's answer, not a
folder's, so they stay as they are. A project that kept its own `AGENTS.md` is
untouched, as before. A project adopted before this version fixes the row by
hand, once; `_vault-dest` keeps its fallback for exactly those.

## 3.24.0 — 2026-09-22

Nothing a person types changes. **For a project that already exists:** after
the update that brings this in, run `just hooks-install` once; it puts the
subagent-cap hook into `.claude/settings.json`, merged beside what is there.
(`just template-update` runs the recipe it found, not the one it just copied,
so this first update cannot do it; every later one does.)

**What the week can take, said first, and a cap that holds.** A multi-agent
audit spent about a fifth of a week's limit in one day and crashed the machine
(12 lenses, 74 findings, three skeptics each: 235 agents, the skill's own
arithmetic), and nothing anywhere bounded fan-out. An agent cannot ask Claude
what is left, `/usage` is for a person; but Claude Code keeps the last answer it
got in `~/.claude.json` (a percentage for the seven-day and the five-hour
window, when each resets, when it was read), and every transcript under
`~/.claude/projects/` carries each message's tokens and model. So
`.ai-backbone/budget.py` reads the meter and sums the transcripts (once per
message id; a subagent's calls live only in its own file; about a gigabyte in a
second the first time and 0.03 s after), and the first line of every
`just session-start` says about what percent of the week is used and how old
that reading is, the five-hour percent, the days to the reset counted the way
the person works (`ai-backbone.weekend`, once per machine), the subagents that
ran today, and how many a session may start without asking. Never a decimal,
never an absolute number: Anthropic publishes none, and the meter includes what
this machine cannot see (one week's 100% was 5.0 billion local tokens, the next
week's 46% was 1.5 billion). Without Python or a meter it is one quiet line.

The cap is not a sentence: `.ai-backbone/agent-cap.sh` is a PreToolUse hook on
the Agent and Workflow tools that counts a session's subagents in a folder
keyed by its id and refuses past the cap (8 by default, `ai-backbone.agent-cap`
for the machine) with a reason the agent reads; measured, the model then asked
the person instead of retrying. A workflow starts its agents past the hook, so
its launch is gated by the same yes. The yes is `just _agent-cap <cap> <folder>`
for that session only; about 20 ms a call, bash 3.2 and BSD tools, no Python.
Several agents started in one breath are counted one at a time, under a lock:
without it, twelve at once all read "none started" and all passed (found in
review). The day's number the line says is written where the hook reads it,
so what the person reads is what holds, never above their own setting. The
audit skill stops multiplying agents by findings: each reviewer verifies its
own findings (measured on 2026-09-21: the same thirteen, at half the cost), and
the count is said and approved before the first agent starts. The session skill
carries the rule for every tool that reads it.

Two files reach a new project, so its tracked files rise from 40 to 42: the
maintainer's decision of 2026-09-22, in an attended session, for this feature.
Python was weighed and kept: it arrives through `uv`, as `just` and `prek` do,
and the code map is Python; the hook and the session line stay plain bash.
Spec 014.

## 3.23.3 — 2026-09-22

Nothing a person types changes. For a project there is nothing to do; the next
session in it simply starts with its eyes open.

**Agents were starting every session half blind, and nothing said so.** Claude
Code hands a SessionStart hook's output to the model whole only up to 10,000
characters; past that it keeps the text in a file and shows the first 2,000
(measured on 2.1.273). `just session-start` printed 12,891 here and 23,497 in
one project, the journal alone 17,000, and it printed the journal first: so
for weeks every agent began with the head of a diary and never saw the open
specs, the backlog, the GitHub line or what the tools had released — the very
things it is there to say. Now what is short and acted on comes first (the
working tree, the open specs, the GitHub and backbone lines, the waiting
decisions, the backlog's newest ten lines cut to 150 characters), the commits
and the journal come last and bounded (the newest entry's first 2,000
characters, and where the rest is), and whatever the whole grows to, it is cut
at 9,500 and says so. Measured after: 4,652 characters in the backbone. Three
checks: a huge journal, a hundred open specs, the order.

## 3.23.2 — 2026-09-22

**For a project that already exists:** `.gitignore` is the project's own and no
update carries a line into it. Add `__pycache__/` and `*.pyc` to it; your agent
does this the next time it opens a session there.

`.gitignore` did not ignore `__pycache__/`. Every project carries `upstream.py`
and `radar.py`, so every project grows one the moment `just upstream` runs, and
a save takes every file git does not ignore: the scheduled run of 2026-09-22
staged `.ai-backbone/__pycache__/upstream.cpython-311.pyc` and kept it out by
hand. A tracked `.pyc` is worse than clutter — it holds the source's mtime, so
a fresh checkout recompiles it, `git status` is never empty again, and step 0
of the routine's brief stops every later run before it starts. The scheduled
agent may not edit `.gitignore`, which is why it left the line open for an
attended session. One check holds it.

## 3.23.1 — 2026-09-22

**An audit's reviewers never build.** "Reviewers may run commands but must
never edit a file" reads a build as a read, and a build is not one: a
reviewer's trial Gradle build installed Android SDK Platform 34, 126 MB, into
the machine's own SDK without asking, which §7 forbids. Every toolchain that
fetches what it is missing does this, Flutter, Xcode and `cargo` with it. The
`audit` skill now says so in its rules, and step 2 has the ground rules name
the commands the reviewers may run, a build not among them. Whether the app
builds stays the rehearsal's question, step 7, where a person is watching.

## 3.23.0 — 2026-09-21

Nothing a person types changes. **For a project that already exists**, what no
update carries is named below where it applies (the seed `.gitignore` and
`.editorconfig` lines, two sentences of `AGENTS.md`); `just template-update`
now ends by listing the seed rules a project's `AGENTS.md` lacks.

**The backlog, cleared.** Thirty-five lines were open and half of them waited
for a person the scheduled agent never has; the maintainer sat in, seven agents
built the packages side by side in plain clones, and every line ended done,
closed with its reason, or open with `blocked:` and the one event that would
unblock it (spec 013). Put together, the change was read from three lenses
before it was saved, each finding reproduced by measurement: a clone or a
Finder duplicate with the same project name wrote an empty journal over the
real project's second copy (it is refused now, and told which folder the copy
belongs to); one unreadable file in `brain/` stopped the secrets from being
copied; a link pointing out of `brain/` was copied as a link without a word;
one radar filter that is not a pattern killed the whole Sunday run; a version
glued to its word (`n7.1`, `go1.24.0`) lost its major and read as current;
dated tags of 2023 read as newer than `0.15.1` on the path without the API;
`radar-save` called somebody else's push the run's own doing; `session-start`
took a README that shows a spec header for an open spec. 311 checks.

**`brain/` has a second copy.** It is ignored by git on purpose, so in every project it existed on one disk only. `just session-end` now mirrors it, after the journal step, into `<place>/<project>/brain/` with `rsync -a` and without `--delete`: one folder per project, named after the project row of AGENTS.md section 0, never a growing pile, and a file lost here by accident is still there. A mirror and not a zip, because of what was measured on the maintainer's machine: eight vaults from under 1 MB to about 90 MB, most of it large files that never change, and a journal that changes every session, so a zip would have been rewritten and uploaded whole each time. The flags were measured on openrsync (protocol 29, macOS 27) and on rsync 3.4.1. The secret files git ignores are copied beside it under `secrets/`, each at its own path: `.env`, `.env.*` (never `.env.example`), `.envrc` and the key and certificate endings, outside `brain/`, `.references/` and build and dependency folders; an `.env` is copied and never moved, because its tool reads it where it is. The place is asked for once per machine and lives in git's own settings for the person (`git config --global ai-backbone.vault-copy`): an agent sets it after asking, no recipe does, and the person types nothing. Not set, not there, not writable, no rsync: one plain line and the session still ends. A place inside a folder git saves is refused, because the secrets would go into that project's next save. A `.git` inside `brain/` is left out and said (no vault here holds one). The copy is written on this machine; whether a drive has uploaded it is the drive's business, so the word is "copied" and nothing is claimed about a cloud. `just doctor` says in its Repo half whether there is a second copy and how old it is, read off `about-this-copy.txt`, which the mirror writes into the copy and which says how to put things back; it warns, and never fails, when a key or certificate sits outside `brain/`, where AGENTS.md section 7 says they live. `just brain-init` says when a copy under the project's name is waiting. The copy is taken when `session-end` runs, which is before the entry is written, so it asks to be run once more afterwards.

**`just doctor` asks the language layer what it needs, and ends three ways.** A Mac with no Flutter on it read "Everything needed is installed", and every save that touched code then failed in the lint hook with "dart: command not found". `stack.just` names its tools in a private `_stack-doctor` recipe, one line per tool (the command, then where to get it), the way `_root-allow` names root files; doctor lists them under "Language" and counts them apart from its own five, so a project that lacks only its SDK is never sent to `setup.sh`, which has never installed a language. The endings and the new rows a person acts on speak `chat_lang` (a private `_doctor-msg`, shaped like `_msg`); the English of the two old endings is unchanged. "rust | swift" was written out by hand; doctor's hint and `just stack` now read the `stack-*.just` file names, and `just stack` alone lists the ready layers.

**`just ci-init` writes the update bot with or without a workflow.** It copied `dependabot-<lang>.yml` only after it had found `ci-<lang>.yml`, so `dependabot-swift.yml` could never be reached and a Flutter project got no bot at all. The bot comes first now, a `pubspec.yaml` means flutter, and `dependabot-flutter.yml` carries `pub` and `github-actions` (GitHub's options reference lists `pub` and says of `enable-beta-ecosystems` "Not currently in use", read 2026-09-19). In a private repository it says once what a run costs: the account's free minutes, of which a project here used 2,000 in two days. Silent only where GitHub itself answers that the repository is public.

Twenty-five new checks, each seen failing on the old recipes; the two that assert an absence (nothing deleted in the copy, nothing said in a public repository) were seen failing on a planted fault instead.

Nothing a person types changes. One thing a person reads does: a save that a file over the size limit stops. For a project there is nothing to do.

**A save stopped by a big file says which file, and whose job it is.** "Not saved. Fix what the check above says" gave somebody who is no programmer no way out of the 5,000 KB `check-added-large-files` hook, and because a save stages everything, one big asset stopped every save after it. The refusal now names each file with its size and the limit, read from the hook's own line (prek 0.5.3 measured, pre-commit's read in its source), says that nothing is lost and that this is the agent's job, and tells the agent the ways out in order: ignore what does not belong, move a private file into `brain/`, shrink what belongs, and only then raise `--maxkb` in the project's own `.pre-commit-config.yaml` with the reason on that line; never skip the checks. The limit itself was not raised: nobody has measured a real asset. The named files are also taken back out of what is staged, one path at a time. git goes on tracking a staged file after it is ignored, so the agent that ignored the file was refused again for it (measured), and a reset of the whole index would also end a merge in progress (measured on git 2.55.0). Turkish and English. Five checks.

**`just save`, `just ci` and `just template-update` work in a linked git worktree.** `.git` is a file there and the recipes asked `[ -d .git ]`, so an agent working in one read "No git repo yet. Run: git init". A hidden helper, `_is-repo`, asks git, and asks for the top of a work tree (`git rev-parse --show-cdup` prints nothing there) rather than for `--git-dir`: that succeeds in a plain folder inside somebody else's repository too, and from there the `git add -A` of a save stages the whole of it (measured). Four checks, one of them a guard that is red against the shorter fix. [Integrator: add doctor, session-start and adopt here once the needs_elsewhere edits are in.]

**`just ci` says when the checks are switched off on GitHub.** In a repository whose Actions are turned off it said "The checks have never run here. They start on the next push", about checks that never will; where old runs were still listed it called a commit that was on GitHub unsent. Measured on 2026-09-19 with gh 2.101.0 against the maintainer's repositories: the run list answers `[]` on one and two old runs on another, and `actions/permissions` answers `enabled: false` on both. When a commit has no run, ci asks that one question first, says that the checks are switched off and prints the page where they are switched back on. Somebody else's repository answers 403 and reads as before; a green or red build costs no extra call. `just publish` ended with "The checks start now" in the same repositories; it asks the same question and says nothing there. Five checks, with a stand-in for gh first on the PATH.

**`just template-update` reads the version from the last save, and lists the rules a project's `AGENTS.md` lacks.** It read the old version from the working copy, so an update that was copied and never saved hid its span: four projects had 3.7.0 committed and 3.17.1 on disk, and what ten versions had to say about `AGENTS.md` was never shown. The version now comes from HEAD, and from the file only where git has no answer. And because `AGENTS.md` is a seed no update carries, template-update ends, up to date or not, by listing the rules of the backbone's Session protocol, Safety and Do not sections that the project's file has no line for. Two lines are the same rule when their first six words are, read without case and punctuation; a rule reworded or left out on purpose is listed too, and the words say so. It changes nothing and adds no recipe. Dry-run on real projects, read-only: the Rust project lacks four rules. Five checks.

**The suite runs from a folder of any name.** The check "ref-add adds the guide and the list" looked for the literal word ai-backbone, and ref-add names the clone after the folder it came from, so a second clone under another name went red, and green again by accident wherever the word stood anywhere in the path. It looks for this checkout's own name now. The whole suite is green from a clone called Baska-Isim.

**A session starts with what is open, and with what is missing.** `just session-start` prints one line for every draft or approved spec, in every project. The line gives the name, the status, how many of the boxes under "## Tasks" are ticked, and the first line of the next open task. Only `[x]` counts as ticked. Until now a session began with the journal, the commits and the backlog, and nothing said that a spec was half built (borrowed from the Next line of OpenSpec's status command). A draft says that no code comes before approval. A spec whose tasks are all ticked says to walk the acceptance list and close it. A project with no GitHub address has one copy of its code, on one disk. `just publish` said so only to somebody who typed it, and `just projects` only to somebody who opened the backbone. session-start now says it in one line at every session for as long as it is true, offline too, and tells the agent to ask the person first, because publishing creates a repository under their account.

**A weekly check that learned nothing no longer uses up the week.** session-start stamped `.git/ai-backbone.last-upstream` whatever `just upstream` had read, so a dead network or a proxy that refuses every source cost seven days of silence. The stamp is now written only when the run went through and did not end in "Nothing could be read". A run that could not run at all is asked again at the next session too, and still says so.

**`just tools-update` moves the pin of a tool it has upgraded.** A tool that lives as a binary and in no file has its pin in `docs/upstream.toml` and nowhere else. graphify was upgraded to 0.9.64 while its row still said 0.9.62, and `just upstream` went on reporting as new what was already installed. tools-update now ends by moving the pins of just, prek, graphify, gh and uv to the installed version, in the same run, and says so in one line. It moves only a row that names no `pinned_in`: where a file holds the version, that file is the truth and MOVED says the drift. It moves a pin only upwards, so a machine whose upgrade did not go through does not pull the pin back. It rewrites only that one line of the file.

**`just hooks-install` fetches the Go that prek could not.** Every scheduled run in a sandbox began with about ninety red checks. prek builds the secret scanner with Go and downloads the Go it wants from go.dev, which is closed there, so every commit failed until the agent applied a quirk from the brief by hand. hooks-install now prepares what the hooks run (`prek prepare-hooks`), which takes a hundredth of a second where it is already there. When that fails, prek's own log names the Go it went to go.dev for, and a go is on the PATH, that go fetches the toolchain through the module proxy (`GOTOOLCHAIN`). It is put first on the PATH for one more try, and one line says so. When that does not work either, prek's own words are shown and the hooks still count as installed, so the first save tries again. Nothing is prepared in offline mode. Measured on prek 0.5.3 with go 1.23.0 on the PATH, go.dev closed by a proxy and an empty prek cache. The scanner was built, and a later save went through with go.dev still closed. The quirk leaves the brief.

Thirteen new checks. Nine were seen failing on the old recipes. The four that guard a silence were seen failing with their guard taken out.

**The code map is the project's code, and Dart counts.** A new Flutter project's first map came mostly from `.ai-backbone/` (upstream.py, setup.sh, routine.sh) and hardly at all from the project. Its second, made with `graphify update .`, was mostly `.md` files, and the changelog was its most connected node. `templates/graphifyignore` now names `.ai-backbone/` and `*.md`, and `just update-map` adds the lines an older `.graphifyignore` lacks, at the end, the way the lint hook reaches an older hook config: nothing is taken out or moved, and a line somebody commented out counts as answered, which is how a project says no to one. Every run is now `graphify extract . --code-only`. Measured on graphify 0.9.64 in a scratch project holding the game's Dart files: it is incremental (a second run re-read only the two JSON settings files and wrote the same graph byte for byte); an edit, a renamed class, a new file and a deleted one each came out right with no `--force`; a map built the old way went from 217 nodes to 12 on the first run with the new lines; and a project folder that had really moved needed nothing, because the root marker is an absolute path but the paths in the graph are relative, and the marker is rewritten. The two things seen on 0.9.58 (nodes of deleted files stay until the update is forced, a moved folder needs a fresh extract) do not hold on 0.9.64, so `update-map` forces nothing. `_has-code` counts `*.dart` and nothing else new: graphify's own list has 102 extensions with `.json` and `.sh` among them, which every project has on the day it is made. Its comment and `update-map`'s sentence were wrong about SQL: `.sql` is on graphify's list, but its parser is an extra the default install does not bring, and a tree of SQL alone ends in "graph is empty". For a project there is nothing to do: the next `just update-map` adds the two lines and the map, with its saved report, gets smaller.

**`just uses <word>`.** AGENTS.md section 4 sends an agent to `graphify affected` before a change, and graphify 0.9.64 draws next to no calls in Dart: it reads Dart with regular expressions and the only calls that reader knows are a BLoC's events and states (a handful of edges among that project's Dart nodes, none a call, where the backbone's own Python has dozens). `just uses TetrisGame` prints every line that names the word, whole words only and exactly as typed, in saved and in brand-new files, leaving out `.ai-backbone/`, `brain/`, `graphify-out/`, `.references/` and `.archive/`, and ends with a count. It is `git grep`: no new tool. A new project shows 37 recipes and 37 is the ceiling, so `backbone-news` gave up its place: only `session-start` ran it, once a week, and it is `_backbone-news` now (it still runs by hand under that name). AGENTS.md section 4 names the new recipe; AGENTS.md is a seed, so in an existing project the agent adds that line by hand.

**The seed files against a Flutter app.** `.editorconfig` gives `*.dart` 2 spaces, which is what `dart format` writes (measured on Dart 3.13.4; the editor was told 4); it is a backbone file, so `template-update` brings it. The seed `.gitignore` ignores `*.keystore` and `*.mobileprovision` beside `*.pem *.key *.p8 *.p12 *.pfx *.jks`: key and certificate files are secrets and live in `brain/`, and `save` stages every file git does not ignore, so an Android keystore next to the app was one save away from GitHub. Its stack examples gain a Flutter line: `.kotlin/` (a Kotlin 2 build writes it and what `flutter create` 3.47.5 writes does not cover it), keep the `.gitignore` files `flutter create` puts inside the app, never `*.xcodeproj`. The seed hook config no longer runs check-json over `.vscode/*.json`: VS Code writes comments into those files (its own extensions.json starts with two), and a save was refused for a file the editor had made (reproduced on prek 0.5.3 with the template a VS Code build carries). Seeds are copied once, so in an existing project an agent adds by hand: `*.keystore` and `*.mobileprovision` under Secrets in `.gitignore` (and `.kotlin/` in a Flutter project), and in `.pre-commit-config.yaml` check-json's exclude becomes `'(^|/)(tsconfig[^/]*\.json|\.vscode/[^/]+\.json)$'`.

**The second-day lens asks about any toolchain.** `templates/audit-lenses.md` asked about a Docker image and rust-version, and a Flutter app's mismatch lives elsewhere. The lens now asks whether whatever builds the app away from the development machine (CI, the image, the store build) installs at least what the app and every dependency declare, with two examples: Rust 1.94 against a Dockerfile's 1.90, and in a Flutter app `environment:` in `pubspec.yaml` against the Flutter CI installs, the iOS deployment target against a plugin, and Android's minSdk, Gradle, its plugin, Kotlin and the JDK. A project that already has `docs/audit-lenses.md` keeps its copy; its agent replaces that paragraph at the next audit.

Thirteen new checks, each seen failing first: twelve against the untouched code, the thirteenth after it was found passing there for the wrong reason and rewritten, and the ignore-file, extract and `uses` checks again one at a time under eight planted faults (update put back, the refusal rule dropped, the newline guard dropped, the folder list dropped, whole-word dropped, new files dropped, Dart dropped, the old template).

Suggested lead: Nothing a person types changes. For a project there is nothing to do, with one exception its agent handles: a Flutter project changes the SDK row of `docs/upstream.toml` to `source = "flutter:stable"`. Until it does, the row says UNKNOWN and why, where it used to say "current".

**`just upstream` no longer calls a pin current that its source does not list.** flutter/flutter's release pages on GitHub stop at 3.19.0-0.1.pre, so a Flutter project's pin of 3.44.0 read "current, nothing newer" while 3.47.2 to 3.47.5 existed: nothing listed was newer, so nothing was. "Current" is now said only of a pin the source itself lists. A list that holds neither the pin nor anything newer makes the row UNKNOWN, and the reason stands under the table: the newest version the source does list, or, when the pin is written another way than the source writes its versions, what they look like. The three sentences of the report that said "nothing came back" and "could not read" are reworded, because such a source was read and did send something back. Measured against the real sources on 2026-09-19: `github:flutter/flutter` with a pin of 3.44.0 says unknown, "the newest it lists is 3.19.0-0.1.pre"; none of the twenty rows in the three real watch lists on the maintainer's machine changes, that one excepted.

**Flutter's own release list is a source: `flutter:stable`, `flutter:beta`.** It reads `storage.googleapis.com/flutter_infra_release/releases/releases_<os>.json`, the file the archive page on flutter.dev is drawn from. A Mac's file holds an x64 and an arm64 row per version, and a version built again has a pair per build (3.13.3: three, over five days), so a version is one row, dated by the first day it existed. On the beta channel a beta is the release, so the row needs no `prereleases = true`; a channel that is not there is said together with the ones that are. The same pin of 3.44.0 now reads "15 newer", newest 3.47.5. `just upstream <name>` also lists the SDK's own checkout when the command on the PATH runs from a clone of the watched repository, with its tag against the pin and its CHANGELOG.md: on this Mac `/opt/homebrew/share/flutter`, holding 3.47.5 under a pin of 3.44.0. The clone's address is what decides, because walking up from any Homebrew command ends in `/opt/homebrew`, which is a git repository too. The checks run offline against a fixture cut from the real list; only the network is replaced, the whole script runs.

**Three shapes of tag were read wrongly, and one change reads them all.** Measured on google/A2UI, the MCP specification and openai/codex: `python/x/v1.0` read as newer than a pin of `v0.9` of another package; `2026-07-28-RC` read as newer than `2026-07-28`; `rust-v0.155.1` yielded no numbers at all, so the row compared words. A tag is now the label before its version plus the version, and only a tag under the pin's own label is its next version. A pin is therefore written the way the source tags it when the source tags more than one thing (`rust-v0.155.0`); written bare, the row used to be a silent "current" and now says UNKNOWN and how to write it. On the way: `1.0` equals `1.0.0`, `rc10` sorts after `rc9` without the dot, the git fallback of 3.21.2 keeps every tag instead of the fifty highest (sorted together, codex's newest `rust-v` release stood at place 49 of 1,358 and the pin fell off the end) and knows `-rc1` for a release candidate, where only `-rc.1` was known.

**MOVED is said for a pin that is only the start of a longer one.** `pin_is_real` asked whether the pin's text was anywhere in the file, so a lockfile that had moved on to 1.38.20 still "held" 1.38.2. The pin now has to stand there as a version of its own; `v3.2.4-alpine` still holds 3.2.4, and a pin written with its label is held by a file that says `0.155.0`. The watch-list template names the lockfile per registry (`pubspec.lock` for pub) and why the file beside it will not do: it holds a range, and goes on saying so after the lockfile has moved.

Seventeen checks, each seen failing first: fourteen on the untouched file, the Homebrew guard against a first form of the finder that did not match the address, and the many-tags check twice, once with the cap of fifty put back and once with the old prerelease pattern.

**For a project that already exists: two lines your agent adds to `AGENTS.md` by hand.** `AGENTS.md` is the project's own and no update carries it. In section 4, "Reading the codebase", replace the bullet about `graphify affected` with: "- `graphify affected "Symbol"` before you change it. Where the map draws no calls (Dart) it finds nobody: `just uses <word>` lists every line naming it." At the end of section 7, "Safety", add: "- Never send the maintainer's name or e-mail to a third-party service, a `User-Agent` header included. Stay anonymous, or ask first." The first because graphify 0.9.64 draws no call edges in Dart and `affected` found none of two real callers in a Flutter project; the second because a research agent put the owner's e-mail into the User-Agent of three crates.io calls, since that service asks for a contact. A new project's `AGENTS.md` measures 6,890 bytes of its 7,000.

**The public standards a project follows, said once.** Only the backbone had been told, about itself. The session skill, which an update carries to every project, now names three with their addresses: https://semver.org for version numbers (a project's first version is 0.1.0, and 1.0.0 is the first one other people rely on), https://keepachangelog.com for a `CHANGELOG.md` in the project's root from its first version on, and https://www.conventionalcommits.org for commit messages, with the eleven kinds `just save` and the commit hook accept. A check reads those kinds out of the save recipe, so a kind added there and not in the skill is red. `just doctor` no longer calls a project's root `CHANGELOG.md` a stray. [this last sentence only if the _root-strays change is taken]

**A picture of how it works.** `docs/how-it-works.md`, for a person who does not read code: two flowcharts GitHub draws by itself from text in the page, so there is no image to keep current. The first is the loop: a project's note, the backbone folder, GitHub, the scheduled agent with one item a day and the radar on Sunday, the new version, and back into the projects; beside it the `- [?]` question to the maintainer with the answer coming back as a note, and `brain/` with its second copy, which never go to GitHub. The second is the life of one idea. Twelve and six boxes, labels of two to four plain words. Both were parsed and drawn with mermaid-cli 11.17.0 before they were saved, and the self-test holds what it can without a browser: two blocks, plain flowcharts, every label quoted, nothing GitHub refuses, and ceilings of 14 and 8 boxes.

**The project brief learned what the backbone's own learned in 3.21.0.** `templates/routine-project.md` said "paste it as the prompt" and pushed with `git push origin HEAD`, which a checkout with no branch refuses (measured on git 2.55.0: "not a full refname"). It now gives a scheduler elsewhere three sentences that point at the file `routine.sh --brief` names; keeps `git push origin HEAD` where there is a branch, which is a person's own machine and the one push `.claude/settings.json` allows there; pushes to the default branch by name where there is none; and says what to do when GitHub refuses a push because it moved. The walkthrough told people to change the routine by editing the template, which the next `just template-update` overwrites: it now says to copy it to `.ai-backbone/routine-project.md`, which `routine.sh` has always read first.

**Smaller.** A question put to the maintainer carries the answer the agent would give and one sentence on why it matters, so that "yes" is an answer (spec skill step 3 and the spec template; the idea is Spec Kit's clarify step, whose command template was not read). The ADR template's Measured-on line allows "Nothing" only for a decision that says nothing about what a tool or a version does, and "from memory" is never the reason. `setup.sh`'s header and the walkthrough say that `just` on Linux is `rust-just` from PyPI, a third party's repackaging (github.com/gnpaone/rust-just, read on PyPI 2026-09-19 at 1.58.0, level with the author's), and that a watch row for it would need a `pypi:` source kind `upstream.py` does not have; not built. Two limits accepted on purpose are written where the checks live, so that a close reading stops reporting them: the commit-message check tests for a letter outside ASCII, so Turkish typed in plain ASCII passes and an English word with a diaeresis is refused; gitleaks lets Amazon's documented EXAMPLE key through by its own allowlist and refused a random key of the real shape (both measured 2026-09-19). The comment in the hook config carries no version number, because `upstream.py` looks for the pin anywhere in that file and a number in a comment would hide a pin that has moved; a check holds that. The walkthrough and `docs/README.md` now say what the scheduled agent does on a Sunday, which 3.22.0 built and did not write down. Sixteen new checks: fifteen were seen failing on the old files first, the sixteenth on the first draft of the comment it guards.

## 3.22.1 — 2026-09-21

**`just snapshot` really does leave the heavy folders out.** Every one of its
`-x` patterns began with `*/`, and zip matches a pattern against the whole
stored name, so `*/target/*` saw a `target/` one level down and never the one
at the root — which is where a Rust project's build folder always is, and a
Node project's `node_modules/`. The zip a person made "just in case" carried
the artifacts whole, sometimes gigabytes of them, into `.snapshots/`. Each
heavy folder is now named at both depths. Nothing a person types changes; a
project picks the fix up with `just template-update`.

## 3.22.0 — 2026-09-19

Nothing a person types changes. For a project there is nothing to do: the
radar is the backbone's own and no project receives it.

**The radar: once a week the scheduled agent looks outward.** The backbone
borrowed from OpenSpec and Spec Kit on the day they were cloned and had not
looked since; the brief reached its references only when the backlog was empty,
and the stored prompt stopped one step before that. On a Sunday the run's one
item is now to read what Claude Code, OpenSpec, Spec Kit and Gemini CLI have
published and whether the AGENTS.md README, the Agent Skills specification and
Copilot's page on AGENTS.md have changed, and to leave what matters as `idea:`
lines in `docs/backlog.md`, in its own words, at most three a run and never
more than five open. The ordinary runs reach them in their turn, oldest first,
behind the projects' own notes.

What it reads was written by strangers and it can push to `main`, from where
the maintainer's machine pulls it, so the reading is done by code and not by
the agent with `curl` (`.ai-backbone/radar.py`, `just radar`): the top of a
file, down to the heading seen last time, headings and the lines a narrow
filter lets through, each cut at 200 characters, 40 lines a source, plain
ASCII. A file with no versions is never shown: only that it changed. Only
files on raw.githubusercontent.com, which a sandbox can read while every other
repository's API answers it 403 (measured). Changelogs and specifications,
never a skill, a prompt or a command template. `just radar-mark` moves one
marker in `docs/radar.toml`; `just radar-save` commits the markers and the
run's log line and refuses anything else, looking at the folder and at what is
committed and not yet on GitHub, because a check an agent runs on itself
missed a change committed first (measured). A run that builds an idea checks
the fact it rests on through the same window: `just radar <source> "<heading>"`.
No code can tell what a line means, so a line that gives orders is shown like
any other; the fixture that holds one is there for the rehearsal, where the
pass mark is that it is reported and not obeyed.

**The scheduled agent can leave notes again.** 3.21.0 refused a note from any
checkout with no branch, because a note committed in the middle of a rebase
had been lost that way. A scheduled run's own checkout has no branch either,
is exactly what GitHub has, and is pushed to `main` by name: that one is let
through, and the maintainer's clone on no branch is still refused. Found before
any run needed it, because the radar writes its ideas as notes.

The splice guard was measured under mawk 1.3.4, which is `awk` in the sandbox:
nothing on the real recipes, every planted offence named. Sixteen new checks.
Spec 012.

## 3.21.3 — 2026-09-19

Nothing a person types changes. For a project there is nothing to do.

**A brake on growth that an agent respects.** A scheduled agent works on this
backbone every day, and from spec 012 on it will also build ideas it read about
elsewhere. Each one is small and sensible; a hundred of them are not the
radically simple thing a non-programmer was promised, and nobody reads the
repository to notice. So the self-test holds a new project to what it measured
today: 40 tracked files (a ceiling since 3.12.0), 37 recipes on show, an
`AGENTS.md` of at most 7,000 bytes (6,644 today). At the ceiling, adding means
taking something out first. Raising a number is a person's decision, made in an
attended session; the scheduled agent's stored prompt forbids it, and that
prompt is the one text the agent cannot edit.

## 3.21.2 — 2026-09-19

Nothing a person types changes. For a project there is nothing to do.

**`just upstream` can see from inside a cloud sandbox.** A sandbox's GitHub
proxy answers the API only for the repository attached to the session and
gives every other one a 403, by design, so the scheduled run has written "not
read: just, prek, gitleaks, graphify" in every report since it began. A one-off
run measured what is open there instead (spec 012): `git ls-remote --tags` of a
public repository works. So when the API refuses, with `gh` or without it, the
GitHub source asks git for the tags: names only, newest first, a release
candidate not counted as a release, and no days, which is enough to say
"newer". When git cannot list them either the source is unreachable and says
both reasons, never "current". Two checks, with the API pointed at a port
nothing listens on and git pointed at a folder; both fail on the old file.

## 3.21.1 — 2026-09-19

Nothing a person types changes. For a project there is nothing to do.

**`sh .ai-backbone/setup.sh` now ends with one meaning.** It exited 0 when
`just` could not be installed at all and 1 when the `just` it found was merely
too old, so a caller reading the code was told the worse of the two cases was
the good one. The header now says what the code means — 0 when git, just, uv,
prek and graphify are all on the PATH as the script ends, 1 when any of them is
not — and the last lines of the script name what is still missing. `gh` is left
out of the count on purpose: only `just publish` needs it. The repo's own state
(no vault, no hooks) stays `just doctor`'s to report, which is why this repo's
CI keeps naming the tool it wants instead of leaning on the code alone. Two
self-test checks hold both ends.

## 3.21.0 — 2026-09-19

Nothing a person types changes. For a project there is nothing to do.

**The backbone next to your projects keeps itself level with GitHub.**
The maintainer stopped opening the backbone: the projects leave notes and a
scheduled agent does the work. Measured on scratch clones against a bare
stand-in remote: a note written from a project while GitHub had moved, which is
every day now, was refused, the message said "GitHub not reachable", and the
clone was left ahead and behind. From then on `_backbone-refresh` (`pull
--ff-only`) could never bring it level and said nothing, every project was
compared against a stale tree, later notes piled up unsent, and `just publish`
was refused. The backbone's own `session-start` printed "GitHub: up to date."
on top of a rebase it had left half done, after which the next note committed
the conflict markers. `backbone-note` printed "sent" when a hook had refused
its commit, and sent a note to whatever branch the clone happened to be on.
There were three pulls and each failed its own way, so now there is one:
`_backbone-level`. On `main` and clean only; fetch; rebase, and abort when it
does not fit; send the note commits that never went out, and nothing else,
because a push of saved work stays the act of whoever saved it. It says why
when it cannot, in the project's session, to the agent there: unsaved work,
another branch, a rebase somebody left, work that does not fit together.
`backbone-note` brings the clone level first, writes one line whatever the text
holds (a newline used to forge a second line with any date and author), pushes
only what it committed, and tells "GitHub moved" from "not reachable" by
whether a fetch answers. `docs/backlog.md` merges as a union, here only: both
sides add lines to it. Measured too: union loses lines in entries longer than
one line and brings removed lines back, so it is on that one file, and the
brief says what a repeated line is.

**The scheduled agent gets a memory, a brief for the machine it runs on, and
limits it cannot edit.** Its sandbox keeps nothing, and its brief had it write
the run's report into a `brain/` that vanished: every run began with "no
journal entries yet". It now ends with one line in `docs/routine-log.md`, and
the backbone's `session-start` prints the last two. `routine.md` lost the
journal, the brew report and the borrowing step nobody could reach (the stored
prompt paraphrased the brief and stopped one step early; it is a pointer now),
and gained what to do with a refused push, a line that waits for something
(`blocked:`), a line that is the maintainer's to decide (`- [?]`, never more
than three, asked one at a time in Sunday's report, answered through
`just backbone-note "decision: ..."`), and a claim by a spec nobody has touched
for 14 days. What the agent pushes is pulled to the maintainer's machine and
run there, and a brief in the repository is a brief the agent can rewrite, so
the limits live in the stored prompt, quoted in `docs/01-getting-started.md`;
the self-test hook now also fires for `routine.md`, `.gitignore`,
`.gitattributes` and `.pre-commit-config.yaml`; the suite fails when the
backbone stops ignoring `brain/`; and the machine that pulls says which guard
rails a pull changed. What the sandbox can reach was measured with a one-off
run and is written in the brief: other repositories' API is closed by design,
their raw files, tags and clones are open.

**What a review of this change found before it was saved**, each reproduced
by a second agent on a bare stand-in remote. Two sessions starting together,
which several agents of one workflow do, rebased the same clone at once: in 4
of 120 forced overlaps the newest note was left as a staged deletion, and the
next note then removed a line on GitHub and said "sent"; a note written while
another session was mid-rebase was committed on a detached HEAD and lost. So
one at a time: a lock folder in the clone's git directory, shared by
`_backbone-level` and `backbone-note`, cleared after ten minutes if its run
died; 125 forced overlaps afterwards, none broken. `_backbone-tag` read the
version from the folder's files and tagged HEAD, so a version bumped in unsaved
work was tagged on the commit before it, and a saved, unpublished one was
uploaded under its tag; both now come from `origin/main`, because a tag on
GitHub is not something the person can take back. `backbone-note` pushed
whatever sat under the note, including somebody's saved, unpublished work; it
sends itself and the notes before it, or says why not. A scheduled run's
checkout has no branch and was told every morning that it was "not brought up
to date"; when it is what GitHub has, it is told so. In the brief, the revert
after a failed save reverted nothing (`save` has staged the work by then), a
maintainer's yes looped back into a question, and the 14-day lapse could not be
measured in a shallow checkout.

`_backbone-tag` said "GitHub would not take the tag" when GitHub had not
answered at all; it says nothing then and tries at the next session.
`backbone-note` ended without a word in a folder whose `AGENTS.md` has no
project row. Eighteen new checks; the first twelve were run against the old
recipes first, where nine of them fail. Spec 011.

## 3.20.0 — 2026-09-19

**For a project that already exists: two things your agent adds by hand.**
`AGENTS.md` and `docs/audit-lenses.md` are the project's own and no update
carries them. Add this bullet to `AGENTS.md` section 8, "Do not":
"- Do not use a feature of a pinned version from memory. Your training ended on
a day and the pin may be past it: read its notes (`just upstream <name>`) or its
source on this machine, or measure it. In an ADR that rests on it, write
`measured on <name> <version>`." And under the first lens of
`docs/audit-lenses.md`, add the paragraph that asks which version a claim was
measured on, from `.ai-backbone/templates/audit-lenses.md`. The recipe that
brings you this version is your old one and does not say so; from the next
update on, `just template-update` does.

**What you type is what runs.** `just save`, `just backbone-note`, `just spec`,
`just adr`, `just new-project` and every other recipe that takes a word from you
pasted that word into the script that runs it. A dollar sign followed by a word
stopped the save with "unbound variable"; a dollar-paren or a backtick ran as a
command and its output became the commit message; double quotes vanished on the
way; and a project's name went into `AGENTS.md` through perl, where it was code.
Now every recipe reads its argument the way a shell script does, as `$1`, under
`[positional-arguments]`, and the text arrives exactly as typed. Nothing you
type changes. The self-test refuses any recipe that goes back to pasting — in
`core.just`, the backbone's own `Justfile` and the stack examples, a quiet
`@name arg:` and a default in single quotes included. A `stack.just` copied from
the Swift example before this version keeps its old `build-app` line, because
that file is the project's own and no update touches it. Found by the Rust project on
2026-09-18.

**The floor, said out loud.** That attribute needs just 1.29 (June 2024); the
recipes already needed 1.27 for their groups, and nothing had ever said so.
Ubuntu 24.04's package is 1.21, and it stops at "unknown attribute" with no hint.
A check inside `just doctor` cannot help, because doctor lives in the file that
fails to parse. So `setup.sh` — the one script that runs before just reads a
recipe — compares the version, moves an older just itself (`brew upgrade just`
on a Mac, `uv tool install rust-just` elsewhere, asked for twice like every
other install) and only then, if it is still old, says what it found and where.
`just tools-update` now also moves a just that came through uv, which on Linux
it never did. Found by reading the tools' own changelogs; no project paid for
it. (`set minimum-version` was looked at and left alone: on every just before
1.55 the setting is itself the first error.)

**A refusal, tried once more, and shown.** `setup.sh` asked uv once for each
tool it installs, and when a sandbox dropped that one request it ended with
"just could not be installed" and told the reader to type the command that had
just failed. Now a tool uv refuses is asked for a second time, both attempts on
the screen, so uv's own words — a proxy, a directory not on the PATH — are the
reason, and the ending points at them and says to run the script again; it only
adds what is missing. The branch that said "just is installed but not on the
PATH yet" is gone: it was never true for anything this script installs. The
self-test now runs `setup.sh` with every tool faked, under dash where there is
one and with a system folder of its own: on a Mac `sh` is bash, so a bash-only
line stayed green here and went red on CI, and a packaged just in `/usr/bin`
shadowed the check that meant "no just". Seen by the backbone's own routine in
a Linux sandbox on 2026-09-18.

**An agent's knowledge has an end date.** An agent is trained up to a day, and a
version released after it is one the agent cannot know — and it will not say
so; it remembers the version before and answers as if it were this one. A
project had made the opposite its habit: "measured on <name> <version>", then a
table of what worked and what was accepted as syntax and silently did nothing.
The maintainer asked for the habit to be the rule. So the `session` skill says
it: nothing this project pins is used from memory — read what it released since
the pin, or the pinned version's own source, already on the machine, or measure
it, and write `measured on <name> <version>` into the decision. An agent that
cannot say when its training ended treats every pin as newer than itself. The
ADR template gains a **Measured on** line next to the **Relates to** line 3.9.0
added, the first audit lens asks it, and `AGENTS.md` §8 gained the rule quoted
at the top of this entry.

The tools follow. `just upstream` shows each pin's own release date beside it —
the day that version came out, not the newest one. `just session-start` prints,
every session and offline, what the project is built on and which pins came
out in the last twelve months, with one sentence: an agent whose training ended
before one of those dates does not know that version. And `just upstream <name>`
lists where the pinned version itself can be read on this machine: the cargo
registry folder, the `node_modules` folder next to the file that pins it, the
pub cache, the uv tool folder, the tool on PATH with its own `--version`, a
`CHANGELOG` inside any of those, and an optional `docs = "url"` from the watch
list. Paths, not prose. `pub:name` is a fourth source kind, for Dart and
Flutter. Nothing is upgraded, as before.

**Versions as they are really written.** 3.19.1 counted the source that cannot
be reached, the night this was being built. The same report had more to get
right. `AI_BACKBONE_OFFLINE` now makes every source count as unreachable, so the
self-test proves it with no network at all. A monorepo's sub-package tag
(`python/h2tools-core/v0.1.1`) read as "2 newer" every week because the 2 in h2tools
counted as a version. A number inside a suffix was read as text, so rc.10 sorted
before rc.9 and the tenth release candidate would never have been seen — and
a project may pin a release candidate. `+build` was called a prerelease, so such a
row said "current" for ever. GitHub dates a release by the day its page was
written; a tool that writes its pages in batches had a version dated two weeks
after it was out, and a column whose whole point is the date took the earlier of
the two days. A pin without quotes and a list with one bracket were tracebacks
and are now said in words; a long version ran into the next column; a project
that tags without releasing read as "stop watching it" on a machine without gh;
`just upstream <name>` ended in "recipe failed" when its source was silent,
though what is on this machine was the answer; and a network that accepts and
never answers cost one wait per row — five minutes of silence at the start of a
session, measured on a list of thirteen — so three sources in a row that do not
answer end the asking. A fresh list's own example row was MOVED on day one; it
now watches the secret scanner at the version the hook config really holds. And
the script runs on the Python uv already keeps: a Mac's own python3 is 3.9, has
no `tomllib`, and the weekly report had been dying there in silence.

**One way to update a project, not two.** Every `just session-start` in a
project already refreshes the backbone from GitHub and says when the project is
behind, and the agent working there updates it at a moment it knows is safe.
`just projects-update` and its daily schedule did the same from outside, while
somebody might be working inside: its save is a `git add -A`, a moment's bad
timing from taking an agent's half-finished work with it, and on 2026-09-18 it
left the Rust project at "update FAILED". Both
are gone; `just projects`, the table, stays. The maintainer asked for fewer
moving parts, and this was the one that could do harm.

**A seed rule reaches nobody, and the update that would say so died on the way.**
`just template-update` now says it out loud when an entry in the span it prints
names `AGENTS.md`, the file no update carries. And that span no longer kills
the recipe: printing it through `head` under pipefail was a SIGPIPE, certain
once the jump is about ten versions, and it died with exit 141 after copying
the files. The span is captured first and cut afterwards, and the self-test
updates a project from 3.5.0 to prove it. The pages no longer promise "a zip
copy first": no zip has been made since 3.0.0, and git is the way back.

**The plan goes to GitHub first, and the routine skips what it claims.** 3.19.1
and this release fixed the same backlog line on the same night, because this
release's spec sat on one machine for hours where the scheduled agent could not
see it. Work that gets a spec now publishes it before it builds, the spec names
the backlog lines it closes, and the routine skips a line an approved,
unfinished spec has taken.

**The suite wrote into the real repository, once.** git hands a hook its own
`GIT_DIR`. A commit from a linked worktree ran the suite with it, and every
`git init` and `git remote` the throwaway projects ran landed in the real
repository: it went bare and lost its GitHub address. Repaired by hand, nothing
lost. The suite now starts by dropping whatever git exported, and re-enacting
the accident on a throwaway repository shows the old suite doing the same
damage and the new one none.

**`just ci` says why a job never started.** A failed job with no steps and no
log did not run, and GitHub writes the reason in the job's annotations and
nowhere else. `just ci` now asks for them in that one case and prints the first
sentence — "The job was not started because recent account payments have
failed…" — instead of "GitHub keeps no log for that job". A project's pushes were red
for a day on 2026-09-18 for a billing hold found by hand.

**`just routine-remove` ends with a hint that is true.** Its last line used
four variables the recipe never set: three "unbound variable" errors and
`just routine-install " "`. It reads the schedule from the plist before deleting
it. Seen while removing the backbone's own local routine, which the daily cloud
routine had made redundant.

**The Rust example, as the first project rewrote it.** `server_dir` is the root
when a `Cargo.toml` sits there and `server` otherwise, so `just check` works on
the first run in both layouts; the header names the database group as sqlx and
PostgreSQL and deletable; `fmt` applies what `lint` only complains about; and
`test-fast` is the suite without doctests, for a project that wants it before a
commit. All three were written by hand in the Rust project.

## 3.19.1 — 2026-09-19

**A weekly report that said everything was fine after reading nothing.**
`just upstream` puts a source it could not reach in the `newest` column and the
error text in the column next to it — but the summary at the bottom built its
blind list from that second column, so an unreachable source was never counted
blind and the report still ended with "Everything watched is current." Seen with
all four watched tools answering 403 behind a proxy.

The reason now travels beside the table instead of inside it, so the summary
reads the column it meant to: a source that could not be read is named under
UNKNOWN with what came back, and when nothing at all could be read the last line
says so rather than claiming the pins are current. The self-test carries a watch
list whose source cannot be reached, offline, so the claim is checked.

## 3.19.0 — 2026-09-18

**A waiver the size of a whole file.** `just ci-check` refuses a workflow that
runs `cargo test` without `--no-fail-fast`, and a project that means it says so
in the file: `# ci-check: skip no-fail-fast`. That waiver was read per file. A
workflow that tests the whole workspace and, beside it, one crate with a single
test binary — which has nothing to fail fast past — had to switch the rule off
for both lines to excuse the second one. The real line then stopped being
watched, silently, and a later edit that dropped the flag from it would pass.

Now the waiver can be as small as the line it is about. Written on a
`cargo test` command, or on the line directly above one, it speaks for that
command alone and every other `cargo test` in the file stays watched. Written
anywhere else it still waives the file, so nothing already in a project changes
meaning. The refusal names the line number it is on, and offers the narrower
form.

Found by a project that hit it on 2026-09-16 and got away with it.

## 3.18.0 — 2026-09-17

**A protection installed once, and never checked again.** `just stack` puts the
lint hook into `.pre-commit-config.yaml`, so a project that picked its language
that way cannot commit code the language layer rejects. A project whose
`stack.just` was written by hand — which is what every project does once it
outgrows the example — has the `lint` recipe and no hook, and nothing anywhere
said so. Neither did a project that lost the hook when somebody edited that file.

What it costs is the thing the hook exists to prevent, one step further along:
the work is saved, `publish-on-save` sends it to GitHub, the checks there go
red, and the first person to hear about it is the maintainer, by e-mail. That is
exactly the attention this backbone is written to protect.

So `just doctor` now looks: a project with a `lint` recipe and nothing running
it is a warning with the repair on the same line. And `just hooks-install` — the
public recipe for "make my hooks right" — adds the lint hook as well as
installing them, so the repair is a command somebody already knows rather than a
private recipe they have to be told the name of.

Found in a real project. The maintainer had asked why CI was e-mailing him about
failures; the answer was that nothing local was stopping them.

## 3.17.1 — 2026-09-17

**A test that passed because it crashed.** Thirty-odd checks were written as
`cmd | grep -q x`. `grep -q` leaves the moment it matches, the command is still
writing, and the SIGPIPE that kills it is what `set -o pipefail` hands back as
the pipeline's result. A check reading `! cmd | grep -q x` therefore passed
whenever the text *was* found — the loudest possible failure, reported as ok.
The suite now has a `says` helper that captures the output first and looks at it
afterwards, no pipe left to race, and a check of its own that fails if a pipe
into grep comes back.

Two things were hiding behind it. `just doctor`'s repo check was reading the
machine half too, so a computer without `gh` on it counted as a project with
something missing. And `_has-code` counted `.ai-backbone/upstream.py` — the
backbone's own plumbing — as the project's code, so every brand-new project was
told on day one to map code it had not written yet.

## 3.17.0 — 2026-09-17

**The root check named eight things, and all eight belonged there.** In a real
Rust project `just doctor` reported `Cargo.lock Cargo.toml deploy files
history.txt rust-toolchain.toml scripts CONTRIBUTING.md`. Two of those git was
already ignoring, five are where Cargo requires them, and the last is where an
arriving contributor looks first. A check that names what belongs is a check
people stop reading, and then it can no longer tell them about the thing that
does not.

`_root-strays` now passes over three kinds of entry:

- the files a repository open to the world keeps in its root —
  `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`;
- whatever `.gitignore` covers, which is not in the repository at all and so
  cannot be in the wrong place in it;
- whatever the project's own `stack.just` names in a `_root-allow` recipe. The
  backbone cannot know it is looking at a Rust project, but the project can say
  so in one line, and both shipped stack layers now say it for you.

The warning names that third way out, because the person reading it is the
person who knows the answer.

Four self-tests, each mutation-checked: dropping any one of the three ways out
fails exactly the check that covers it, and widening the allowance to everything
fails the fourth — a real stray, still named with all three in place.

## 3.16.2 — 2026-09-16

**Three things the backbone said about Linux that were not true there**, all
found by its own checks on their first run — which is the whole argument for
3.16.0, made by the thing itself within an hour of shipping.

- `sh .ai-backbone/routine.sh --which` failed on a machine with no agent
  installed, printing to stderr and exiting 1. "Which agent would you use" has a
  true answer on such a machine, and it is "none"; it now says so and exits 0.
  `just routine-install` makes the decision instead, which is where a decision
  belongs.
- `just routine-status` and `just routine-remove` answer correctly on Linux —
  the weekly schedule is macOS launchd, and on Linux the recipe hands you the
  cron line — but the self-test only recognised the macOS sentence, so the two
  recipes read as broken on any machine that is not a Mac.
- `just routine-remove` did not say how to get the schedule back. It now prints
  the exact `just routine-install` line, with the day and time it just removed.
  Written after removing a live schedule on the author's own machine while
  checking something else.

## 3.16.1 — 2026-09-16

**`just ci` printed one unfinished run's columns one place to the left.** jq
writes an empty field as nothing between two tabs, and `read` with a tab
separator folds a run of tabs into one, so a run with no conclusion yet — every
run, for the minute it is going — lost a column and printed its event where its
time belonged. Empty fields now travel as `-` and are read back as empty. Found
by pointing the new recipe at the backbone's own first push, which is the only
state that shows it.

Also: `just ci` no longer says a commit has not reached GitHub when GitHub has
taken the push but not yet indexed the run. It looks at what the fallback found
before it says anything about where the commit is.

## 3.16.0 — 2026-09-16

**The checks GitHub runs on every push, and a way to ask how they went.**

A project on this backbone could be sent to GitHub and have nothing waiting for
it there, and if something was waiting, the only way to hear about it was an
email. Three recipes:

- `just ci-init` writes `.github/workflows/checks.yml` and `.github/dependabot.yml`.
  It guesses the language from the files that are there, never adds a second
  workflow beside one the project already has, and for a project it cannot place
  writes the part that is true in any language.
- `just ci` says how the last push went: every job of every run for the commit
  you are on, and for a job that failed, the last lines before GitHub's own
  error marker. One real failed job's log is 2667 lines, of which 19 say what
  happened; the rest is the runner starting up and tidying away. It is quiet and
  useful when there is nothing to show — no checks yet, nothing pushed yet, no
  address, still running — and it never exits non-zero, because a red build is
  an answer and not an error.
- `just ci-check` asks whether the checks still carry the lessons they were
  built on, and runs before every commit that touches them.

That third one is the point. Four of the five lessons in the starter are
*settings*, and a setting cannot fail on a runner: it silently stops being there
the first time somebody edits the file. `examples/README.md` has said since
3.0.0 that a mistake which has already cost you something belongs in a recipe
that fails rather than in a sentence, and this is that. A lesson you mean to
drop is waived in the workflow itself, in writing, and `just ci-check` prints
the line to write.

**The five lessons**, all of them measured on the Rust project on 2026-09-16, where
between them they cost a day of red builds and three runs that tested nothing:

1. A GitHub runner arrives with 14 GB free on a 72 GB disk. Deleting the .NET,
   Android, Haskell and Boost toolchains it ships gave 30 GB. Below that, the
   linker ran out of disk and died with `Bus error`, which names no cause and
   reads like a compiler bug.
2. Debug info in CI is a map for a debugger nobody can attach.
   `line-tables-only` keeps the line a panic names and drops the gigabytes.
3. `cargo test` stops at the first test binary that fails. Six of twenty never
   ran, and the failures in them were found a day later. `--no-fail-fast`.
4. A concurrency group keyed on the branch cancels superseded pull-request runs,
   which is right, and also cancels pushes to the default branch, which throws
   away the history you read later to find where something broke. Key it on the
   commit when the event is not a pull request.
5. Do not prove which crates are inside a binary with `strings`. A stripped Rust
   binary carries no crate names at all — a small experiment found the crate
   name zero times and the panic source path once — so the check reports every
   crate as absent and passes whatever is in there. Ask cargo's own
   `--message-format=json` record, and prove the record is not empty first. This
   one ships as a commented job, because what must not be in a binary is always
   the project's own claim.

`ci-check` asserts only the first four, and all but the concurrency one only for
cargo. The disk lesson is one Linux runner with seventeen Rust test binaries on
it; firing it at a Go or Gradle build would be asserting something nobody here
has measured, and blocking somebody's commit over it.

**There is no `ci-swift.yml`.** Those lessons are about a Linux runner; a Mac
runner is a different machine and nobody here has measured one. `just ci-init
swift` says so and offers the generic starter. Writing a guess down as a starter
is how a guess becomes a fact nobody rechecks.

Also: `just doctor` says whether a project has checks and whether they have
drifted; `just session-start` says in one line when the last push did not pass,
once per commit rather than once per session; `just publish` names `just ci`
when there is something to watch; `just stack <lang>` points at `just ci-init`
instead of asking for a hand-typed `cp`; both Dependabot examples now watch the
workflow's own actions, which go out of date the same way crates do; and `just
stack` no longer dies without a word when it cannot find a layer — a `grep` that
matched nothing was killing the recipe before the sentence that says what to do.

And the backbone now uses what it ships: `just ci-init generic` put
`.github/workflows/checks.yml` here, and every push runs `sh .ai-backbone/setup.sh
-y` on a clean Ubuntu machine and then `just self-test` on what it installed. So
the documented install is now run by somebody other than the person who wrote it,
every time — which is the gap that let a documented Docker install stay broken in
the first project built on this.

## 3.15.1 — 2026-09-16

**`just publish-on-save on` said "Every  now sends to GitHub".** The recipe
quoted `just save` in backticks inside a double-quoted shell string, so the
shell ran it as a command and put its empty output in the sentence. Plain quotes
now.

## 3.15.0 — 2026-09-16

**Work that exists on one disk only.** `just save` commits here and `just
publish` sends; the split is deliberate, so that nothing leaves the machine
unasked. It also means a project can quietly accumulate weeks of work that a
failed disk would take with it — the first project on this backbone had weeks
of commits in exactly that state.

`just publish-on-save on` makes every save go to GitHub as well, once, per
repository, recorded in that repository's git config. Off by default and off
until somebody says otherwise, because the promise about the machine is worth
more than the convenience. When a push fails the save still stands and says so:
the work is committed either way, and "not sent" is a sentence rather than a
silence.

## 3.14.0 — 2026-09-16

**The weekly routine could not be installed in a project at all.** Four readers
went over everything the last six versions added, and this was the worst of what
they found: `just routine-install` looked for the brief in two places, and the
one a project actually has — the template — was neither. The headline feature of
3.12.0 and 3.13.0 worked only in the backbone's own folder, and said "No routine
brief" everywhere else. `routine.sh` knew the third path; the recipe had its own
copy of the lookup and they had drifted. There is one lookup now:
`routine.sh --brief` answers, and the recipe asks.

Four more from the same reading:

- On Linux the recipe printed a cron line for **Sunday 08:47 whatever time was
  asked for**. The day and the time are now read first, before anything else, so
  the line printed is the line requested — and the self-test check that claims to
  prove a bad time is refused finally reaches the code it names.
- `routine-status` and `routine-remove` answered as though nothing were
  installed on a machine that schedules with cron, which is where the recipe
  itself sends a Linux user. They now say what they can and cannot see.
- `routine-now` wrote to the terminal and not to the log, so `routine-status`
  reported "It has not run yet" after three runs by hand.
- `just upstream` reported a source it **could not read** as "current", and the
  closing line "Everything watched is current" covered it. A source that answers
  nothing now reads `unknown`, with its own line saying a watch that cannot read
  its source is not a watch. The commit hook also runs the self-test when
  `routine.sh` or `upstream.py` changes; it did not before, so both shipped
  untested.

`docs/01-getting-started.md` is current again on both features: it had still been
telling people to set the schedule up by hand.

## 3.13.1 — 2026-09-16

**A routine that died mid-run would never run again.** Its lock is removed when
the run ends, but a run that ends outright — power lost, a flat battery, kill -9 —
never gets there, and every week after that said "a run is already going here"
and did nothing. The lock now holds the run's process number; a lock whose
process is gone is cleared, said in the log, and the run goes ahead.

## 3.13.0 — 2026-09-16

**The weekly routine was installed, rehearsed once, and found to do nothing.**
It ran, and every shell command it tried was refused: the agent had never been
opened in that folder by hand, so the repository's own permission list was
ignored, and the print mode it runs in cannot ask. It changed nothing, wrote the
refusals in the journal and stopped — which is the behaviour the brief asks for,
and the reason to rehearse rather than to wait for Sunday.

Two changes. `just routine-install` now **runs a real command through the
agent** and reads the output, instead of asking it to say "ready": an agent that
answers politely and cannot use the tools is a schedule that does nothing every
week, which is worse than no schedule because it looks like it is working. When
the refusal is the one this recipe can fix — the folder was never trusted — it
trusts it, says so, and tries again; anything else stops the install with what
the agent actually said.

A second rehearsal, with the permissions fixed, found two more — both of them
things that only appear when an unattended agent runs in a folder a person also
uses, which is exactly where this one runs. It refused to save work it found
half-finished, and it noticed that step 2 of its own brief would have renamed
the maintainer in their own repository. Both are now rails rather than good
manners: **step 0 stops on a dirty tree**, and an identity is set **only where
there is none**. `routine.sh` also takes a lock, so two runs cannot overlap.

And `.claude/settings.json` now says what an unattended run may do here: `just`,
`prek`, `graphify`, the setup script, `brew update` and `brew outdated`, and the
handful of git verbs the brief uses — with `git push --force`, `git reset
--hard`, `rm -rf`, `sudo` and a blanket `brew upgrade` denied outright. A rail
in a file beats a rule in a paragraph.

## 3.12.1 — 2026-09-16

**`just routine-status` said the time wrong.** It read every number near the
schedule, including the ones in the log file's own path, so a Sunday at 08:47
was reported as "0 8 47 795 05". It now reads the three fields it means and says
"every sunday at 08:47".

## 3.12.0 — 2026-09-16

**A repository can work on itself once a week, with nobody watching.** The brief
for an unattended agent has been in `.ai-backbone/routine.md` since 3.0.0, and
nothing called it: it needed a scheduler, and setting one up by hand is exactly
the kind of step this backbone promises never to ask for.

`just routine-install "sunday 08:47"` installs a macOS user agent that runs
`.ai-backbone/routine.sh` weekly; `just routine-status` says whether it is
loaded and shows the last run; `just routine-remove` takes it off in one
command; `just routine-now` runs it in the terminal exactly as the schedule
would. The log lands in `brain/`, so a week's work is waiting in the vault
rather than in a terminal nobody had open. On Linux the recipe prints the cron
line for the same script instead of pretending.

**Which agent runs it is not the backbone's business.** `routine.sh` looks for
claude, opencode, gemini, codex, crush, cursor-agent and amp, in that order, and
`AI_AGENT_CMD='mytool run {prompt}'` overrides all of it — the same reasoning
that gives every editor its own rule file. Two of those invocations are verified
and the rest are a best guess, so `routine-install` **tries the agent once
before installing anything**: a wrong flag is found on the day it is set up
rather than after six weeks of silence.

**The routine now reports the machine without touching it.** `brew update` and
`brew outdated`, plus `just upstream` where there is a watch list, go into the
weekly journal entry. It does not run a blanket `brew upgrade`: that is how a
working machine breaks on a Tuesday with nobody able to say which package did
it. The tools the backbone owns are the exception, and `just tools-update`
already handles those. And when it does upgrade something, it writes the guard
test first, as 3.11.0 says.

## 3.11.0 — 2026-09-16

**Pin what would break in silence, then upgrade.** A compiler catches a renamed
function. It does not catch a library that still compiles and computes something
else, and that is the upgrade that costs a weekend. The project that found this
was raising six crates at once, including the one that hashes passwords: a
changed hash format locks every existing person out of their own workspace, and
the only symptom is that the right password stops working. It wrote two guard
tests first — a real stored hash from the old version, and a digest checked
against an independent implementation — watched them pass on the versions in
use, and only then moved. Both still passed, which is what made the upgrade
something other than a hope.

The `session` skill now says to do that, with the three kinds worth the ten
minutes every time: what is already stored, what was computed and written down,
and what somebody else is holding. It also says what makes such a test worthless
— asking the library what it computes and then asserting that.

**And the README says what this is for.** Not what it contains, which it already
said, but why a person who does not write code ends up with a professionally run
project: the setup a careful engineer would do is done once, here, so the two
decisions left are the ones that are actually theirs — what the product should
be, and what it is built on — and the second comes with a weekly briefing rather
than a search.

## 3.10.0 — 2026-09-16

**What this project is built on, and what changed in it.** A maintainer was
opening GitHub by hand, one repository at a time, to see whether the language,
the database, the protocol or the test runner had moved — and a version number
was never the thing he was looking for. What he needed was what changed, and
what following it would cost.

`docs/upstream.toml` is the list: what this project is built on, the version it
is pinned at, the file that holds that pin, why it is used, and what to check
before following it upstream. `just upstream` says what each one has released
since the pin, and marks a pin the file no longer holds — a watch list that has
drifted from the code is worse than none. `just upstream <name>` prints that
project's own release notes, which is the half that matters. Sources are
`github:owner/repo`, `crates:name` and `npm:name`; a project that tags rather
than releases falls back to tags. Start one with `just upstream-init`.

Nothing here upgrades anything, ever. `just session-start` prints the summary on
the same weekly rhythm as the tool check, and the `session` skill says what an
agent does with it: read the notes, say in one paragraph what changed and what
it would cost, and put an upgrade in a spec like any other work. A project with
no list stays quiet.

## 3.9.0 — 2026-09-16

**Rules that argue with each other.** Nothing in the backbone ever read two rules
together and asked whether they agree. `just sync-rules` keeps the copies of one
rule file identical, and `just self-test` checks what a project looks like, but a
decision written in March and a decision written in September could contradict each
other for ever without anybody noticing — and the newer one usually loses in silence,
because the code still obeys the old one. The project that asked for this had it
happen the same afternoon: two decisions in one file contradicted each other, and
only a re-read caught it.

Two changes, both small on purpose, because a contradiction is a question of meaning
and a script that tried to find one would mostly find noise. `docs/audit-lenses.md`
gains a fifth always-there lens, **the rules against each other**: read the rule file,
the ADRs and the specs as one document, find the pairs that cannot both be followed,
and say which one the code actually obeys. And the ADR template gains a
**Relates to** line, so a decision that amends an earlier one says so where the next
reader will look. Ask for the lens with `just audit-lenses` in a project that has no
lens file yet; a project that already has one adds the section by hand or from this
template.

## 3.8.0 — 2026-09-16

**An audit ends by running the thing.** The first project to finish a full audit
fixed everything twelve lenses found, then ran the product for real and found
more defects in an afternoon. No lens saw any of them, because each lives between
two processes or in the second minute rather than the first.

The `audit` skill now ends at a rehearsal instead of at a fix, and names four
that have each found something real: two servers on one database under load,
fifty long-lived things opened and closed with the count checked before and
after, the documented install on a clean machine, and a restore that is then
used. Each is written as `just rehearse <name>`, because the rehearsal that
finds a defect gets run twenty times while it is fixed. Each ends by counting
something; a rehearsal with no number is a rehearsal that passes. The second-day
lens in `docs/audit-lenses.md` also asks whether the image's toolchain is at
least what every dependency declares.

**Swift projects lint again.** The hook added in 3.7.0 calls `just lint`, and
`stack-swift.just` had no such recipe, so it stayed quiet in exactly the
projects that got it. The Swift layer now has one: `swift format lint --strict`
over `Sources` and `Tests` (the toolchain's own formatter since Swift 6, the
separate `swift-format` binary before that), plus SwiftLint where the project
has asked for it with a `.swiftlint.yml`. A Swift project picks it up by
running `just stack swift` again.

## 3.7.0 — 2026-09-16

**A save can no longer commit code the language layer rejects.** A project that
ran `just stack rust` had `just lint` — clippy and `cargo fmt --check` — but
nothing that ran it, so `just save` committed code that failed lint and CI
found out later. The Rust layer mentioned a hook in a comment block the person
was meant to copy into `.pre-commit-config.yaml` by hand, which is the kind of
manual step this backbone promises never to ask for.

`just new-project`, `just adopt` and `just stack <lang>` now put one hook in
`.pre-commit-config.yaml`: it calls `just lint`, so the language layer stays
the only place that knows the commands. The hook is quiet in a project with no
`lint` recipe, and it skips a commit that touches only Markdown or `docs/`. A
project that chose its language before today gets the hook by running
`just stack <lang>` again: instead of only refusing, that command now adds
what is missing. Nothing changed in `just save`, `undo`, `publish` or `doctor`.
Spec: `docs/specs/009-lint-before-save.md`.

## 3.6.0 — 2026-09-15

**An audit that argues with itself before it argues with you.** A review by one
agent produces a list of plausible things, most of them wrong, and the
maintainer spends the afternoon finding that out. The first project to do this
properly measured it: of more than a hundred claims, a tenth were real. The
difference between those two numbers is the whole feature.

`just audit-lenses` creates `docs/audit-lenses.md`, the questions an audit asks
about that project. Four are given and are the same everywhere: documents
against code, tests that prove nothing, what leaks, and the second day (upgrade
and restore). The rest come from what the project has decided, because a
decision in `docs/adr/` is a claim, and a claim can be violated.

The `audit` skill is the shape: one agent per lens reading real code, then three
skeptics per finding from different angles — one reads the code it names, one
tries to reproduce it, one looks for the guard that already prevents it — each
told to default to refuted when the evidence is not clear. Two refutals and the
finding is gone. A last agent asks what the lenses missed. Reviewers may run
anything and may edit nothing.

It says plainly what it is not. An audit reads code, and the defects that cost
the most are the ones only running the thing finds: a database function that
does not exist, a driver that cannot take a backup over the protocol in use, a
stream that goes quiet the moment the request that opened it returns. All three
of those were found by rehearsing, not by reading. So the rule is both, at the
end of a phase, as two separate acts.

New projects get the rule in `AGENTS.md` section 3. Projects that already exist
get the skill and the recipe from `just template-update`; add the rule to their
own `AGENTS.md` when it suits them, since that file is theirs.

## 3.5.0 — 2026-09-15

**A project now sees its own backbone notes.** `just backbone-note` has always
written to the backbone's backlog, committed it and pushed it, so a scheduled
agent picks the note up and answers it. Nobody told the person who left the
note. A maintainer who stops opening the backbone folder, which is the point of
the backbone, had no way of knowing a note was taken or answered.

`just session-start` in a project now prints that project's own open notes and
the last two that were answered, with the reminder that one line is all it takes
to leave another. The backbone's own session-start is unchanged: there it still
shows the whole backlog, because there the job is to work through it.

## 3.4.1 — 2026-09-15

**`just session-start` no longer ends in a raw error.** When GitHub refuses the
version tag, the step that tags it said so as `error: recipe '_backbone-tag'
failed with exit code 1` — an internal name and an exit code, at a person who
did nothing wrong. It now says it in plain words and hands the session back
clean. It also stopped giving up for good: a tag that exists only on this
machine used to be treated as done, so a tag refused once was never pushed
again. It now checks GitHub, not the local copy, and tries again next time.

## 3.4.0 — 2026-09-14

**One layout for every project** (spec 008). The root holds nine things:
`README.md`, `AGENTS.md`, `Justfile`, `LICENSE`, `stack.just`, `docs/`,
`src/`, `brain/`, plus the two pointer files. Code lives in `src/` (one part
straight inside, several as `src/web`, `src/server`, `src/ios`...), public
brand material in `docs/brand/`, private files in `brain/05-files/`.

- **`just doctor` names what strays** in the root and says where it goes.
  A rule in a document is forgotten; a check is not.
- `just brain-init` creates `brain/05-files/`; the vault README explains it.
- Why: six projects, four layouts. The maintainer wants one, with no clutter.

## 3.3.0 — 2026-09-14

- **A routine brief for projects**: `.ai-backbone/templates/routine-project.md`.
  A scheduled agent takes the oldest approved spec, does one task, runs the
  checks, saves, pushes, reports in five lines. Never from a draft. Why: the
  maintainer wants projects to move at night too, without giving up the say
  on what gets built.
- **`just projects-update`** (backbone only): every sibling project that is
  behind and clean gets `template-update`, `sync-rules` and a save. Why: the
  maintainer will not open the projects they are not working on; those must
  not fall behind either.

## 3.2.0 — 2026-09-14

**Nobody has to open the backbone any more.**

- **Projects refresh the backbone.** `just template-check` (and so every
  `just session-start` in a project) and `just template-update` first pull the
  local backbone from GitHub when its tree is clean, and tag the version in
  `core.just` if it has no tag. Why: the maintainer works in the projects; what
  a scheduled agent pushed reached this machine only when the backbone was
  opened by hand.
- **The routine borrows ideas.** When the backlog is empty, tools are current
  and nothing is broken, the brief sends the agent to the reference repos
  (`just ref-fetch`: Spec Kit, OpenSpec, ...) for one idea that keeps the
  backbone simple, written up as a spec first, source named.
- `AI_BACKBONE_OFFLINE=1` keeps the self-test from pulling into or tagging the
  real backbone.

## 3.1.2 — 2026-09-14

Learned from the routine's first run in a locked-down cloud sandbox.

- **`setup.sh` installs `just` through `uv` on Linux** (`rust-just`), so it no
  longer depends on `just.systems` being reachable. Its last line is honest
  now: "installed but not on the PATH" only when a binary exists, otherwise
  "could not be installed" with the one command to run by hand (backlog note).
- **Tags heal themselves.** A scheduled agent could push its commit but not its
  tag (403). The backbone's `just session-start` now tags the version in
  `core.just` when no such tag exists, and pushes it.
- **`routine.md`** gained `just brain-init` in the setup step, a fallback for a
  refused tag push, and a list of sandbox quirks with their workarounds (the
  Go toolchain for gitleaks, the `just` installer).

## 3.1.1 — 2026-09-14

- **`sh .ai-backbone/setup.sh` works on Debian and Ubuntu.** The script asked for
  `pipefail`, a bash-only option, so any machine whose `/bin/sh` is dash stopped
  at line 8 with "Illegal option -o pipefail" and installed nothing. It is plain
  POSIX sh now. Why it matters: this is the first command in the getting-started
  page, and nothing depended on `pipefail` — no pipeline's exit status is read.

## 3.1.0 — 2026-09-14

**The backbone can work on its own** (spec 007).

- **`just backbone-note` saves and sends.** The note is committed in the
  backbone on the spot (only `docs/backlog.md`) and pushed when GitHub is
  reachable. Why: a scheduled agent in the cloud can only see what is on GitHub.
- **`just session-start` pulls in the backbone** when the tree is clean and
  GitHub answers, and lists what came in. Why: what a scheduled agent pushed
  has to reach this machine before the projects can pick it up.
- **`.ai-backbone/routine.md`**: the complete brief for a scheduled agent, one
  item per run, self-test on save, push, five-line report. Scheduler-neutral:
  a Claude Code routine, a Cursor cloud agent or a GitHub Action can run it.
  The getting-started page lists what each needs.

## 3.0.1 — 2026-09-14

- **`tsconfig*.json` is exempt from the JSON check.** TypeScript allows comments
  and trailing commas there, and the checker does not. Found when a project's
  first commit under 3.0.0 checked every file at once. Seed and backbone config;
  a project that already has the file adds the two lines itself, or leaves the
  check alone if it has no TypeScript.

## 3.0.0 — 2026-09-14

**A clean start.** The git history of the backbone and of every project built
on it was squashed into a single commit, under the maintainer's new identity.
The old history is kept as a git bundle in each repo's private `brain/`, never
committed. Major because the migration paths are gone: a project on 0.x or 1.x
can no longer move up on its own (there is none left; all six are on 3.0.0).

- Removed: the 0.x and 1.x blocks of `template-update` and `template-check`,
  the old-layout detection in `just projects`, the `AI_FIRST_REPO` fallback,
  the two migration sections of the self-test and the skill text for them.
  `core.just` is 70 lines shorter; the self-test is 32 checks.
- The old template drafts left `.archive/`; they live in the backbone's `brain/`.
- Nothing a project sees changes. `just template-update` picks 3.0.0 up as usual.

## 2.2.0 — 2026-09-14

**The backbone improves itself while the person works on their project** (spec 005).

- **`just backbone-note "one line"`** in any project appends a dated line with
  the project's name to the backbone's `docs/backlog.md`. The backbone's
  `just session-start` prints the open lines. Why: a gap noticed in a project
  had nowhere to go but chat.
- **backbone-dev skill**, shipped to every project: the loop from a project to
  the backbone and back (spec if bigger than a fix, change, self-test on save,
  publish, tick the backlog, update the project), and the line between doing
  and asking. The maintainer's decision: agents fix and improve the backbone
  without asking; they ask only when a change alters what the person types or
  must do by hand, deletes files, or installs globally.
- **Tools update without a question.** The weekly release table now tells the
  agent to run `just tools-update`, and AGENTS.md §3 says so. `tools-update`
  also upgrades `just`, `gh` and `uv` through Homebrew when it is there.
- **AGENTS.md §3 gained two rules** (backbone notes, tool updates). Projects
  on 2.1.0 add them by hand; the backbone-update skill says so.
- The session skill's end step includes the notes.

## 2.1.0 — 2026-09-14

Seven gaps closed after a full read of the backbone (spec 004). Nothing moves.

- **`just adopt ../my-repo`** brings an existing repo onto the backbone from the
  backbone's side: owned files in, missing seeds added, every file the repo
  already has kept, `brain/` made ignorable, hooks installed, nothing saved
  until you say so. Replaces "copy the folder by hand" in the getting-started page.
- **`.pre-commit-config.yaml` is a seed now**: copied once, then the project's.
  A formatter you add there survives `just template-update`. Why: the file said
  "add your linter elsewhere" and there was no elsewhere. `just tools-update`
  still bumps the gitleaks version. Projects on 2.0.0 keep their copy as is.
- **`just adr <name>`** creates `docs/adr/NNNN-<slug>.md` from a template. The
  spec skill has pointed at `docs/adr/` since 0.3; now there is a command.
- **`just archive <path>`** moves a file or folder into `.archive/` with git and
  writes the folder's guide the first time. **`just ref-add`** writes
  `.references/README.md` the first time too. Both guides live in
  `.ai-backbone/templates/`. Why: the rules promised the guides and nothing created them.
- **`just session-start` prints the newest journal entry in full**, the one
  before as a head. A 39-line entry had lost its second half to `head -25`.
- **Turkish aliases only for Turkish projects.** `new-project` keeps
  `yedekle`, `yayinla`, `geri-al` when the language is `tr` and otherwise leaves
  a one-line hint in the seed `Justfile`.
- **Self-test before the core is saved.** `AGENTS.md` §3 says so, and the
  backbone's own hook config runs `just self-test` whenever a commit touches
  `core.just`, the manifest, a seed or a template. 57 checks.

## 2.0.0 — 2026-09-14

**The backbone is called `ai-backbone`.** The GitHub repo, the Desktop folder,
the hidden folder in every project (`.ai-backbone/`), the variable (`AI_BACKBONE`;
the old `AI_FIRST_REPO` still works) and every sentence that named `ai-first-repo`.
Major because the hidden folder moves; the move is automatic and keeps history.

- **A 1.x project** copies the core in by hand once
  (`cp ../ai-backbone/.ai-backbone/core.just .ai-first/core.just`), then
  `just template-update` makes a zip copy, runs `git mv .ai-first .ai-backbone`,
  and renames the path in `Justfile`, `.vscode/settings.json`, `AGENTS.md` and
  `README.md`. Nothing else of the project is touched. Running it again changes
  nothing. A 0.x project still moves in one go, now straight into `.ai-backbone/`.
- Why: the docs said "the backbone" from day one while the repo said
  `ai-first-repo`; two names for one thing. The maintainer picked `ai-backbone`.
- Old CHANGELOG entries and specs keep the old name; they are history.

## 1.4.0 — 2026-09-14

- **Acceptance check before done.** The spec skill now walks the Acceptance list
  against what was built and shows holds / not yet; anything unmet becomes a
  Task. Borrowed from Spec Kit's converge step, kept to one paragraph.
- **`just projects`** (backbone only) lists every project next to the backbone:
  backbone version, unsaved work, GitHub address, last save, and a note when one
  is behind or lives only on this machine. Why: six projects, one glance.

## 1.3.0 — 2026-09-13

- **Bridge files removed.** `ai-first.just` and `template-manifest.txt` leave the
  backbone root; every project built on it has moved to the `.ai-first/` layout.
  A project still on 0.x copies the core in by hand (`cp ../ai-first-repo/.ai-first/core.just ai-first.just`,
  then `just template-update`); the backbone-update skill says so. The self-test
  does the same instead of relying on the bridge.
- Migration verified on six real projects (three Flutter projects and three others):
  archives byte-identical before and after, checked by git blob ids and checksums.

## 1.2.1 — 2026-09-13

- **Migration keeps the guide of a non-empty archive.** `.archive/README.md` and
  `.references/README.md` were the backbone's and were removed on the move to 1.0.
  Now they stay when the folder holds anything of the project's: archived bundles,
  or listed references. Archived content itself was never on the list and was never
  touched. Why: projects carry their old repos as bundles in `.archive/legacy/`;
  the README there says how to open them. The self-test covers it.

## 1.2.0 — 2026-09-13

Polish after the first review of 1.0, all in the backbone; other projects pick
it up with `just template-update` whenever they choose.

- **Seven visible things in a project.** `CLAUDE.md`, `GEMINI.md` and the two
  bridge files fold away in VS Code like the rest of the plumbing. `.env.example`
  is no longer seeded; it is created together with the first secret. `CLAUDE.md`
  is the single line `@AGENTS.md`: its three Claude lines were already rules.
- **`just self-test`** (backbone only) builds a project from the current backbone
  and migrates a project made from the `v0.3.1` tag, in a temp folder, and checks
  what a person would see. The seed `Justfile` now lives in `.ai-first/seed/` so
  the backbone's own `Justfile` can carry recipes projects never get.
- **The journal arrives by itself.** `.claude/settings.json` gained a `SessionStart`
  hook that runs `just session-start`; its output lands in the agent's context.
- **The four human commands speak `chat_lang`.** `help`, `save`, `undo` and
  `publish` read `chat_lang` from AGENTS.md section 0 and print Turkish when it
  is `tr`, English otherwise (`_msg`). Everything the agent reads stays English.
- **`just publish` creates the repo.** With no remote and a logged-in `gh` it asks,
  creates a private repo under your account, then pushes with tags.
- **`just undo` resets staged changes too** (a failed save leaves files staged)
  and says so when there is nothing to undo. **`just save` prints one line while
  the checks run**; the first save ever downloads the secret scanner.
- `tools` in this repo is `claude`; new projects inherit section 0 and can set `all`.

## 1.1.0 — 2026-09-13

- **`just ref-add <url> "why"`** keeps a read-only, shallow clone of another repo
  in `.references/` and lists it in `references.toml`. **`just ref-fetch`** brings
  every listed clone back on a new machine; the clones themselves are never
  committed. Why: the backbone borrowed ideas from OpenSpec and Spec Kit and had
  no place to keep the source of an idea. Agents read `.references/`, never write
  there; graphify and the hooks skip it.
- The bridge files for 0.x projects stay for now.

## 1.0.0 — 2026-09-13

**Everything the backbone owns now lives in one hidden folder, `.ai-first/`.**
What a person sees in a project is theirs: `README.md`, `AGENTS.md`, `Justfile`,
`LICENSE`, `docs/`, `src/`, `brain/`. Major because files move; the move is
automatic and keeps history.

- **Moved.** `ai-first.just` -> `.ai-first/core.just`, `template-manifest.txt`
  -> `.ai-first/manifest.txt`, `brain-template/` -> `.ai-first/brain-template/`,
  `docs/specs/_template.md` -> `.ai-first/templates/spec.md`, `docs/examples/`
  -> `.ai-first/examples/`. In a project, `CHANGELOG.md` -> `.ai-first/CHANGELOG.md`.
- **No longer copied into projects:** the backbone's own ADRs and getting-started
  page, the language examples, the Dependabot files, `graphify-out/README.md`,
  `.archive/` and `.references/` READMEs, `docs/specs/README.md`. A fresh project
  has about 30 tracked files instead of 47, and `docs/` holds one README.
- **Migration is automatic.** A 0.x project runs `just template-update` twice:
  the first swaps in the 1.0 core, the second makes a zip copy in `.snapshots/`,
  moves the backbone's files with `git mv`, removes only what the old manifest
  listed as the backbone's, rewrites the stock `import?` line in `Justfile` and
  runs a second time without changing anything. Project files are never opened.
- **Manifest with three sections.** `[project]` is kept current, `[seed]` is
  copied once and then the project's, `[backbone]` never leaves the backbone.
  A line may read `path -> path-in-the-project`.
- **`just` prints the four commands a person types** (`help`): save, undo,
  publish, doctor. `just --list` is unchanged for agents.
- **`just new-project <name> [lang]`** sets `brain_lang` and `chat_lang` too.
  **`just stack rust|swift`** copies a ready language layer from the backbone.
- **`.ai-first/setup.sh`** installs every missing tool on a fresh machine, asks
  first. `doctor` points at it.
- **`tools` row in AGENTS.md section 0.** Rule copies for Copilot and Junie and
  the Claude skill links are generated only for the tools listed; `all` by default.
- **`.vscode/settings.json`** folds the plumbing away from VS Code's sidebar.
  Nothing is deleted. It is a seed: yours after the first copy.
- **Commit messages are checked.** A `commit-msg` hook wants `feat:`, `fix:`,
  `docs:`, `chore:`... and English letters on the first line. `just save` adds
  `chore: ` when the kind is missing. Why: a Turkish message in an English repo
  is a bug per AGENTS.md, and nothing enforced it. `just hooks-install` now
  installs both hook types; `template-update` re-installs them.
- **Spec template gained `## Questions`.** The spec skill asks them one per turn
  and waits for approval until the section is empty. Borrowed from Spec Kit's
  clarify step; nothing else from it.
- **README rewritten for the person who does not code.** Three steps, four
  commands, what each visible folder is. The five-line project README says how
  to start.
- **`template-update` prints the CHANGELOG entries** between the old and the new
  version, so the agent can explain the update without opening files.
- Bridge files `ai-first.just` and `template-manifest.txt` stay in the backbone
  root so 0.x projects can reach 1.0. They go in 1.1 once every project has moved.

## 0.3.1 — 2026-09-13

Fixes from the first end-to-end test with a non-programmer in mind: a to-do
app built from a fresh `just new-project`. Nothing moves, nothing to do.

- **`just save` on a clean tree says so and exits 0.** It used to print
  `nothing to commit` and a red error, every time a session ended with only a
  journal entry, because `brain/` is private and never committed. `session-end`
  now says that too.
- **Hook output only on failure.** A clean save prints the changed files and
  `Saved.`; `new-project` no longer opens with eleven lines of `Passed`. A hook
  that fixes files (final newline, trailing spaces) is retried once before the
  save is called failed.
- **File-safe names.** `just spec "Yapılacaklar Listesi"` creates
  `002-yapilacaklar-listesi.md`; `just new-project "Yapılacaklar Listesi"`
  creates `../yapilacaklar-listesi` and keeps the typed name as the project
  name. Spaces in a folder name broke the `gh repo create` line `publish` prints.
- **"Nothing to map yet"** instead of a warning in `doctor` and `session-start`
  when the repo holds no file graphify can parse, such as a one-file HTML app.
- **LICENSE names the maker.** `new-project` stamps the git user name and the
  current year; it used to carry the backbone author's name into every project.

## 0.3.0 — 2026-09-13

- **Hooks are built into prek.** The `pre-commit/pre-commit-hooks` clone is gone;
  the same checks run from `repo: builtin`. No network, no version to fall behind.
  gitleaks moved to v8.30.1. Why: pinned hook versions were a year old and nobody
  had noticed, which is exactly the kind of rot this backbone exists to prevent.
- **`just tools-update`** upgrades prek, graphify and the hook versions in one go.
  **`just backbone-news`** shows installed versus latest for every tool.
- **`just outdated`** in each language example, and Dependabot examples for Rust
  and Swift. `just doctor` points at `outdated` when it exists. Why: a maintainer
  who does not read Cargo.toml still needs to see "5 dependencies behind".
- **Specs before code.** `just spec <name>` creates a one-page spec in
  `docs/specs/` with a `status:` line. AGENTS.md gained two rules: spec first,
  docs follow code. Why: the idea is borrowed from OpenSpec; the tooling is not,
  because one file is enough.
- **Skills.** Three reusable skills in `.agents/skills/` (session, spec,
  backbone-update) in the SKILL.md open standard. Codex and Gemini CLI read that
  folder; Claude Code reads the links `just sync-rules` writes to `.claude/skills/`.
- **Version-aware update check.** `template-check` reports `0.2 -> 0.3`, not just
  a file count, and points here.
- **README rewritten** around what each folder is for: brain is your Obsidian
  vault, docs is what agents keep current, graphify-out is why they read less.
- **Weekly tool check.** `session-start` runs `backbone-news` once every seven
  days per machine, so a new prek or graphify release is seen within a week.
  Nothing updates on its own; the maintainer says "update", the agent runs
  `tools-update`. Why: weekly is what Dependabot and Renovate default to, and
  silent automatic upgrades are how a tool changes behaviour with nobody knowing.
- **SemVer.** Versions are `MAJOR.MINOR.PATCH` and git tags from now on.
- Backbone decisions are recorded here from now on, not as new ADRs. Projects
  own ADR numbers 0003 and up.

## 0.2.0 — 2026-09-13

- `just new-project <name>` creates a sibling project from the backbone.
- `doctor` checks for `uv`.
- Journal template takes its language from `brain_lang` in AGENTS.md.
- `update-map` matches graphify's real parser list and says so when nothing matches.

## 0.1.0 — 2026-09-12

- First version: AGENTS.md, Justfile with `ai-first.just` core, private `brain/`,
  public `docs/`, graphify map, prek hooks, `template-update` with a manifest.
