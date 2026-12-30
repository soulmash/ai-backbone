# Shells: public code with private specs, forks, many repositories

Part of the [getting-started guide](01-getting-started.md), for later: skip it
on day one. A shell is a private folder around public repositories: the specs,
notes and rules stay in the shell, and only the code goes public.

## A public project: the private shell

A project whose code is public keeps what is ours out of its public history
(spec 047). The project folder is a private **shell**: the backbone,
`brain/`, `docs/specs/`, `AGENTS.md`, the `Justfile` and `stack.just`. The
code that goes to GitHub lives in `repo/` inside it, a git repository of its
own that the shell's `.gitignore` names. One line says so:

```toml
# .ai-backbone/project.toml
layout = "shell"
```

Without that line a project is a single repository, as before.

| In `repo/` (public) | In the shell (private) |
|---|---|
| `README.md`, `LICENSE`, `CONTRIBUTING.md`, `CHANGELOG.md`, user docs, `.github/workflows/`, the code and its tests | `docs/specs/`, ADRs about our own process, `AGENTS.md` and its copies, `brain/`, `.ai-backbone/`, `Justfile`, `stack.just` |

You type the same commands:

- `just test`, `just lint` and the other recipes of the language layer run
  inside `repo/`. A layer finds it through its `code_dir` variable (the
  examples in `.ai-backbone/examples/` all have it); a recipe of your own in
  `stack.just` or the `Justfile` writes `cd {{code_dir}}`. If `repo/` has a
  Justfile of its own, a command typed in the shell still runs the shell's
  recipe, including every nested backbone call. To run `repo/`'s own recipe,
  change into `repo/` and run `just <recipe>` there.
- `just save "message"` commits the code in `repo/` and the specs and notes in
  the shell, each in its own history with the same message. Named paths go
  where they are: `just save "fix: x" repo/src/a.rs` touches `repo/` only. The
  code is linted unless only Markdown or `docs/` changed.
- `just publish` sends `repo/` to its public remote and the shell to its own
  private one, or keeps the shell on this machine when it has none.
- `just release` cuts a version of the code: the notes, the commit and the tag
  are in `repo/`.
- `just ci`, `just ci-init` and `just update-map` read and write `repo/`, where
  the public workflows, code and map live. `just session-start` also shows
  `repo/`'s branch and unsaved work; in a shell it makes no network call.

Before `repo/` is pushed, `just publish` scans what would leave: every commit
of the branch that the public remote does not have yet (the lines it adds, the
names of its files, its message), the branch's name, and the message of every
annotated tag that `--follow-tags` would send, even one on an old commit. It
looks for secrets
(GitHub, GitLab, AWS, Google, Slack, Stripe, npm and AI-provider keys, private
keys, a long password or key written into an assignment) and for the names in
`brain/private-names.txt`, one a line, matched whatever the case or the
separators (`Zephyr Quill` also finds `zephyr-quill`). On a match it pushes
nothing and says the kind and the place, never the value. The scan is part of
`publish` itself, so a commit made with `--no-verify` meets it all the same.
The same scan runs earlier as `repo/`'s own hooks (on each commit, its
message, and a plain `git push`), so `just save` refuses there already. A line
holding `publish-scan:allow` is not read for secrets, for a test's fake key; a
private name on it is still found.

Next to it, the leak check (spec 052) reads every tracked file of `repo/` at
the tip that would leave, and the lines and file names the outgoing commits
add. It refuses four kinds of thing a public repository must never hold:

| Kind | What |
|---|---|
| `backbone-entry` | a tracked path under `.ai-backbone/`, `brain/`, `lanes/`, `.agents/`, `.junie/`, `.claude/`, `graphify-out/` or `.cache-wt/` |
| `backbone-recipe` | a backbone recipe run as a command (`just session-start`, `just save`, `just backbone-note`, every public recipe of `core.just`), in any file but `CHANGELOG.md` |
| `machine-path` | `/Users/<x>/`, `/home/<x>/`, `~/Desktop`, `/private/tmp`, `/Volumes/`, `.cache-wt/` |
| `private-name` | a name from `brain/private-names.txt` (in a group, also `brain/<name>/private-names.txt`) |

A recipe counts where it reads as a command: at the start of a backticked
span, of a line, or after `&&`, `;`, `|`, a `$` prompt or a YAML `run:`;
prose such as "you can just save it" does not. A recipe the repository's own
Justfile defines is its own to name. Each hit is one line, the kind and the
file (with the commit, or `(staged)`), never the matched text, and nothing
is pushed. `repo/`'s hooks repeat it: a commit is refused for what it adds,
a plain `git push` for what it sends, and `just publish` reads it again
after a `git commit --no-verify`. There is no allow-list: a README that
names a machine path in an example is changed in the project. A leak in a
commit not yet public stays refused after a later commit deletes it, as a
secret does. A forks shell, a fork or the backbone in a group, and
`public_check = false` are exempt. The lists live in one file,
`.ai-backbone/profile_check.py`, which `just repo-check` reads too.

A group repository registered with `visibility = "private"` may hold the first
three kinds; secrets and private names are refused there too. Before a push, the
real remote is asked (`gh`; a folder on this machine counts as private). A public
remote behind a private registration is refused, and one that cannot be confirmed
as private gets the full check. No `visibility` written means public.

The group shell's own repository holds the backbone files by design, so it is
read like a private repository only when it is known to be private: write
`visibility = "private"` at the top of `.ai-backbone/project.toml` (above any
`[repos.*]` table) and `just publish shell` checks the remote the same way, or
leave it out and the forge's answer decides. A shell marked `public`, on a
public remote, or whose remote cannot be confirmed gets the full check.

To turn a private group repository public, in this order:

1. Write `visibility = "public"` in its table in `.ai-backbone/project.toml`, and
   take out `public_check = false` if it is there.
2. Run `just _public-ready <name>`. It fetches, then reads every branch, tag, commit
   and message, the ones the private remote already has included, as if they went to a
   new public remote, and runs `just repo-check <name>`.
3. Only when it passes, change the visibility on the forge. Issues and pull requests
   turn public too, and no check reads those.

An existing project becomes a shell with one command, run by the agent (it is
left out of `just --list`, since it runs once per project):

```bash
just shell-convert        # one repository -> a shell with the code in repo/
just shell-convert back   # and back again
```

It refuses, with nothing moved, on unsaved work, a red test, or a
`stack.just` with no `code_dir` yet (its tests would run in the wrong folder).
Then it scans every commit of every branch for secrets: the history goes
public as it stands, and it is never rewritten. After that the project's
`.git` becomes `repo/.git`, so `repo/` keeps the whole history, its branches,
tags, remote and settings; the public files move into `repo/`; `repo/` drops
the backbone files in one ordinary commit (they stay in its older commits,
which hold no secret); the shell gets a repository of its own for what stayed,
with no remote until you give it a private one; and the tests run again, now
inside `repo/`. If `repo/` refuses the mid-way commit, convert restores the
original layout, files and hooks itself. A red test after the move also goes
back on its own. The way back moves the
files into one folder again, keeps `repo/`'s history, and adds one commit that
brings the backbone files back; the shell's own history is kept in
`brain/shell-git-<time>`.

Once converted, it runs `just public-profile` (below), so `repo/` gets the
public profile files it is missing, not saved yet. Fill what it lists, then save;
the way back refuses while they are unsaved.

## Several forks in one private shell

Forks are contributions rather than products, so they share one private shell.
Set `.ai-backbone/project.toml` to `layout = "forks"` and keep `repos/` in the
shell's `.gitignore`. Each fork is an ordinary nested git repository; no backbone
file, private note or agent configuration is installed into its history.

```bash
just fork <our-fork-url> <upstream-url>  # clone into repos/<name>/
just fork-sync <name>                    # local default branch, fast-forward only
just fork-push <name>                    # separately approved push to origin
just fork-push <name> <branch>           # push that branch, no checkout needed
just fork-refresh                        # refresh every fork's cache
just fork-refresh <name>                 # or only one
```

`fork-sync` fetches `upstream` and refuses a dirty checkout, a topic-branch
checkout, or a diverged default branch. It never merges, rebases, forces or
pushes. After it, `fork-push` is the explicit remote-write step. `just publish`
also passes every fork through the same secret and private-name gate before
pushing its current branch to `origin`, then publishes the shell only to its own
private remote. Neither command pushes to `upstream`.

With a branch name, `fork-push` sends that local branch (`git push origin <branch>`)
and leaves the fork's checkout alone, so a desk can push a pull-request branch
without checking it out in the shared clone. The same scan runs over that
branch's commits and tags instead of `HEAD`. A missing branch or a `delegate/*`
branch sends nothing, and says so before the rules check.

Workers and rule checks use the fork's local default branch. When it is checked
out, uncommitted edits to tracked rules count too. Otherwise Git reads its tip.
Tracked links are followed only inside the repository. Untracked and ignored
files still do not count. A fork with ignored rule files or CRLF line endings
needs one `fork-rules-ack` after updating. With or without a branch name,
`fork-push` also refuses rules that the topic branch changed since it split
from the default branch, until you check that branch out and run `fork-rules-ack`.

In a fork, that scan (before `fork-push`, `just publish` and a plain
`git push` alike) leaves out every commit a ref of `upstream` already has:
those are public in upstream already. So a fork that is behind its upstream is
not refused for a test key in upstream's own commits, while a secret or a
private name in a commit of ours on top of them is still refused, by file and
kind, its value not shown. Only a remote named exactly `upstream` counts, and
only the refs the clone already holds: the scan fetches nothing, so a stale
upstream ref means more is scanned, never less. Tag messages are scanned as
before.

Before the first job, read the fork's root and nested `AGENTS.md` and
`CONTRIBUTING.md` files, then run `just fork-rules-ack <name>`. Delegation and
pushing stop when their combined digest is new or changed, until the new text is
acknowledged. In a forks shell, name the fork explicitly:

```bash
just delegate <name> "the task"
```

The worker runs inside only `repos/<name>/`; its task includes the upstream rule
text, with nearer files taking precedence. It uses the upstream's toolchain and
commits locally, never pushes or posts. When the rules say nothing about builds
or tests, the task requires the smallest relevant checks with that toolchain.

`fork-refresh` is the explicit network operation. It records upstream lag, open
pull requests, review-comment counts and the refresh time in the shell's private
`brain/forks/<name>/cache.json`. Session start prints one line per fork with its
branch, unsaved-work count, cached lag, open pull requests, review comments and
cache age (marking data older than a day stale). It reads this cache only; it
never refreshes it or calls the forge.

For each of our open pull requests `fork-refresh` also reads the merge state and
the check runs of the head commit, and the upstream's queue of waiting workflow
runs with how many are ours (spec 057). Session start then adds one plain line
per problem: checks waiting for upstream runners, a failed check, a conflict, a
block by the upstream's rules, and a warning to hold new pull requests while
our runs are 50 or more, or a fifth, of the queue. A fork with nothing wrong adds
no line.

Issue, pull-request and comment text has a three-step gate. Start the body from the
upstream's own template and keep it in a file outside the public fork. A draft
records the exact target, title and body; a pull request also records its base
and topic branch:

```bash
just fork-draft <name> issue <owner/repo> "Title" path/to/body.md
just fork-draft <name> pr <owner/repo> "Title" path/to/body.md <base> <branch>
just fork-draft <name> comment <number> "" path/to/body.md
just fork-approve <name> issue   # or pr <branch>, comment <number>: prints and approves the exact fields
just fork-post <name> issue      # or pr <branch>, comment <number>: the only command that posts it
```

A `comment` is a reply on an existing upstream issue or pull request. Its target
is the number; the repository is the fork's recorded upstream, which must be an
`owner/repo` address, and is part of the approved text. A comment has no title,
so the title is `""` (anything else is refused). Each number keeps its own draft,
`drafts/comment-<number>.json`, and `fork-post` sends it to
`repos/<owner>/<repo>/issues/<number>/comments`, which GitHub also uses for a
pull request's conversation.

A pull request goes from your fork into the upstream, so its head is
`<fork-owner>:<branch>`. `fork-draft` reads the owner from the fork's `origin`
URL (https or ssh form) and records the head with the draft; when the owner
cannot be read, the draft is refused rather than sent with a bare branch. Each
pull request keeps its own draft, `drafts/pr-<branch>.json`, so drafting a
second branch does not overwrite the first. `fork-approve` and `fork-post`
take the branch; without it they pick the one pending pull-request draft, and
name the branches when there are several. An old single `drafts/pr.json` is
moved to its branch name once and must be approved again.

Approval covers every recorded field as one exact text. Changing even one
character of the target, title, body, base, branch, head or repository makes `fork-post`
refuse; read and approve the changed draft again. A worker cannot approve, post
or push. The draft and approval stay in `brain/forks/<name>/drafts/`, never in
the fork.

## Several projects in one group shell

A group keeps the backbone and private material in one shell and each ordinary
repository in `repos/<name>/`. Set `layout = "group"` in
`.ai-backbone/project.toml` and give every repository its own table:

```toml
layout = "group"

[repos.example]
kind = "own"                 # own or fork
visibility = "private"      # public or private
remote = "../example.git"
# fleet_ports = ["E2E_PORT"] # optional: a fleet lane's own port for each (docs/fleet.md)

[repos.contribution]
kind = "fork"
visibility = "public"
remote = "../contribution.git"
upstream = "../upstream.git" # required for a fork
```

`just session-start` validates every table before creating project material. Each
project has `docs/specs/<name>/`, `brain/<name>/` (with journal and research
folders), and `docs/rules/<name>.md`; existing rules are never overwritten. ADRs stay
in `repos/<name>/docs/adr/` so the project's own tests can read them. Spec numbers and
notes therefore stay separate. `just project-note <name> "one line"` reaches a
repository of a group or forks shell on this machine (a shell beside the backbone,
or the one it sits in) and writes into the shell's
`brain/<name>/notes-from-projects.md`, in that project's `brain_lang`, and only when
the shell's git ignores that path. Typed inside `repos/<name>/`, the note is sent as
`<name>`, never as the shell, the sender's record goes to the shell's
`brain/<name>/notes-to-projects.md`, and `just backbone-note` checks the note
against `<name>`. `just session-start` typed in `repos/<name>/` shows that
project's open notes; from the shell itself, every project's. The shell ignores
both `repos/` and `lanes/`; helper worktrees belong in `lanes/<name>-<n>/`.
The repositories themselves contain no backbone files. The earlier
`layout = "forks"` remains valid and unchanged.

One editor window that opens several shells at once (a multi-folder
workspace) gives Claude Code each shell as a working folder, and it loads
every shell's `.claude/skills/`: each backbone skill is then listed once per
shell, a few thousand tokens at every start, and shells on different backbone
versions show two versions of one skill. Open one shell per window, or bring
every shell to the same backbone version with `just template-update`. Whether
folders named in `permissions.additionalDirectories` load their skills too is
not measured yet (backlog n-23e0bf).

A new group may start with only `layout = "group"` and no repository tables.
Session start then says that the group has no projects yet and names `just
group-add <path-to-project>` as the way to add one. Commands that operate on a
project still refuse until a project exists. Applying the first addition writes
that project's `[repos.<name>]` table automatically.

Name the project in its everyday commands:

```bash
just test <name>
just lint <name>
just spec <name> "idea"
just save <name> "feat: what changed"
just publish <name>
just delegate <name> "the task"
just delegate-accept <name>        # a group shell: accept that repository's delegate branch
just save shell "chore: what changed"   # the shell's own files, no repository
just publish shell                 # the shell to its own remote, no repository
```

In a group, `just delegate` works only on member repositories. Edit the
shell's own files directly in its worktree. For a member job, run
`just delegate <name> "the task"` from the checkout containing `repos/<name>/`.

`just save <name>` also takes the shell's own files that changed (its
Justfile, `.gitignore`, `AGENTS.md`, `.ai-backbone/`, `docs/rules/` and the
like) into the shell's commit. `shell` names the shell itself unless a
repository is called `shell`. The shell's own commit and push hooks lint and
test the shell itself: with no project named they never take the route to a
repository (which would refuse "name the project"), and when the shell has no
lint or test of its own they pass. A named save runs that repository's lint.
The hooks run the saved backbone, not the copy on disk: prek sets unsaved
changes aside before a hook runs. A backbone update that `just template-update`
copied works in the hooks only once it is saved, and until then
`just template-check` (in `just session-start` and `just doctor`) says so.

With exactly one repository, `<name>` may be left out. A repository under
`repos/` that the tables do not list is still namable in `test`, `lint` and
`save`. `delegate-accept <name>` reads that repository
instead of the shell: it fast-forwards the repository's default branch onto its
single delegate branch and deletes the branch, refusing with both names when
the repository holds more than one; with no name, or with a `delegate/<…>`
branch, it reads the checkout it runs in, as it always did. Tests and lint run the
project's own Justfile in `repos/<name>/` whether or not the shell has a stack of
its own; a missing test recipe is a successful no-op. Specs use independent number
sequences.
Save commits that repository and only its own shell material, and a save's
publish-on-send promise reads the repository's own `ai-backbone.publish-on-save`
setting, not the shell's. Publish pushes only
that repository's current branch to `origin`, after scanning its outgoing commits,
messages, file and branch names, and tags with the same gate as a single-project
shell. When the shell's current branch holds commits `origin` is not known to
have, the last line gives the unpublished shell commit count. Use
`just publish shell` to send them unless a project named `shell` takes that name.
The private-name lists are both `brain/private-names.txt` for the whole
shell and `brain/<name>/private-names.txt` for that project; either can refuse
the push without printing the matched value.
Every repository also carries the shell's own hooks in its `.git` — never a
backbone file in the repository itself. Before a commit the shell's scans and
`gitleaks protect --staged` run on the staged files; the message meets the
commit-message check; a push meets the gate again. A repository that kept its
own `.pre-commit-config.yaml` runs it alongside, both nets and not one instead
of the other. `group-add`, `group-strip` and `group-repair` install these
hooks, `just hooks-install` refreshes them in every repository under `repos/`,
`just hooks-install <name>` one named one, and a save in the repository does
too. The hooks always name the shell's own folder, even when a temporary
worktree of the shell (a delegate job's) writes them. A temporary copy of the
shell whose `repos/<name>` still reaches a repository the copy does not hold
(a link to the real one) leaves that repository's hooks alone and says so, and
`just doctor` names a repository whose hook runs a shell's `Justfile` that is
gone, since every commit there fails. A never-push repository
keeps its refusing pre-push hook through all of it. For every repository whose `visibility` is `public`, also turn on the forge's own
secret scanning and push protection. That server-side second net complements the
local gate; it does not replace it.
Delegate locks are per repository, so jobs in two projects may run at once while
a second job in the same project is refused. Session start prints each project's
branch, unsaved-work count, open-spec count and last journal line using local
reads only; it makes no network call.

A group worker may read its repository (including its ADRs), its own
`docs/specs/<name>/`, `brain/<name>/`, `docs/rules/<name>.md`, the shell's
`AGENTS.md`, and the shared skills. The project rules file is included in its
task. Every worker adapter denies other projects' repositories and shell folders,
`brain/secrets/`, stack/account notes and credential paths; writes are limited to
`repos/<name>/`. A group fork also follows the upstream acknowledgement and
changed-digest checks from `layout = "forks"`, with its state in `brain/<name>/`.

Before adding an existing project, run the read-only plan from the group shell:

```bash
just group-add <path-to-project>
```

The plan names the `repos/<name>/` destination and every spec, brain and rules-file
move, and shows ADRs staying in `repos/<name>/docs/adr/`. It also lists path-bearing
launch or systemd jobs, untracked and
ignored files with their sizes, and local branches that are not fully on `origin`.
Build output and dependency caches are left out of that file list. The command
changes nothing. It reports all clashes together and refuses the plan when a
destination file, a Justfile recipe, an upstream entry, a job path or the project
name is already used by the group. The two-path form
`just group-add <group-path> <project-path>` is also accepted.

After resolving every clash and sending all local branches to the remote yourself,
apply the same plan:

```bash
just group-add <path-to-project> --apply
```

Apply refuses uncommitted tracked changes, a running delegate job, failing tests,
or any local branch that is absent from `origin` or has commits not on it; the
refusal names every such branch. It never pushes. A remote-backed project is
cloned from `origin` into `repos/<name>/`; its old folder is not moved or deleted.
Specs, brain files and rules are copied into their per-project shell folders, while
ADRs stay in `repos/<name>/docs/adr/`. Old absolute paths in project scripts and
matching launch or systemd jobs are rewritten. After the copies are verified, one
ordinary local commit named
`chore: move the backbone and private notes to the workspace shell` removes every
manifest-owned backbone path and every file moved into the shell. This includes
agent rules and copies, hook and editor configuration, graphify files, specs and
private notes. README, LICENSE, CHANGELOG, source, tests, user docs, ADRs, deploy
files and the project's CI workflows stay. A Justfile that imported the backbone
becomes standalone: its own `stack.just` import and custom recipes remain, while
the backbone import, default command and aliases go. Calls in the repository's
Justfile or `stack.just` to core helpers such as `_heavy`, `_build-wait` and `_py`
are rewritten to use the shell's `../../Justfile`; helpers defined by the project,
including its own `_version`, stay local. Direct commands such as `just test` or a
desktop launcher's `just mac-app no` therefore keep working without any backbone
file in the repository. The tests then run again in the clone. Nothing is pushed.
Then the moved repository gets its public profile (`just public-profile <name>`,
below), not saved yet.
Untracked and ignored files are copied byte for byte:
specs and brain material keep those per-project destinations, an untracked ADR is
copied into the repository and included in the strip commit, while every other local
file (including `.env`-style files and editor or agent settings) goes to
`brain/<name>/local/` with its relative path preserved. Build output and dependency
caches such as `target/`,
`node_modules/`, `.dart_tool/` and `build/` are named in the plan and skipped.
After verification, the copied local files are removed from the new repository; an
untouched old remote-backed folder keeps its copies. Before any strip commit, every
removed file outside the manifest's `[project]` section must already exist in the
shell with the same content (path-only move rewrites included), or its original is
copied to `brain/<name>/from-repo/<path>` and checked byte for byte. A failed or
conflicting copy stops the strip and names the file. The final report counts removed,
backbone-owned, shell-copied, newly preserved and remaining repository files.

Before the move, `brain/<name>/group-add-inventory.json` records every tracked
and copied file outside those folders with its size and SHA-256 checksum. After
the copy, every destination must exist with the same size and checksum; a
missing or changed file stops the command and is named, with no success report.
The inventory also covers copied agent memory. Claude memory from
`~/.claude/projects/<old-path-key>/memory` is copied to the new repository
path's key without deleting the old memory. An existing project vault-copy
setting is carried to the group when the group has none, and the local vault is
refreshed once after verification. The success message names the untouched old
folder as the way back.

If an earlier move left backbone or private shell files in a repository, finish it
from the group with `just group-strip <name>`. It refuses any tracked or untracked
change, runs the project's tests before and after, and makes the same local strip
commit. It never pushes. A project with no files left to strip is already done.

For a repository already stripped before helper forwarding was added, run
`just group-repair <name>` from the shell. It applies the same Justfile and
`stack.just` rewrite, runs the tests, and makes one local commit named
`fix: restore backbone helper calls after the group move` when something changed.
Running it again changes nothing and makes no commit. It never pushes.

Before a repository goes public, run the readiness check from the shell:

```bash
just repo-check              # every repository in repos/*, or repo/ in a layout = "shell" project
just repo-check <name>       # one repository of a group
```

Each repository gets a PASS or FAIL line for the standard public files
(`README.md`, `LICENSE` or `LICENSE-*`, `CONTRIBUTING.md`, `SECURITY.md`,
`CHANGELOG.md`, `.gitignore`), for backbone traces (a tracked file under one of
the leak check's backbone entries, a backbone recipe run as a command, a
generated rules file, or an `AGENTS.md`, `CLAUDE.md` or `GEMINI.md` that names
the backbone), for the leak check's machine paths in tracked files (the line
still says "absolute home paths"), and for private names in tracked files. These
come from the same lists `just publish` refuses on (the private shell, above). A repository's own contributor-focused `AGENTS.md` is fine;
`CLAUDE.md` may only be `@AGENTS.md`. If `gitleaks` is installed, its working-tree
scan is a PASS or FAIL; without it the line says SKIP. A missing
`CODE_OF_CONDUCT.md` or a README with no build/test section is a WARN, not a
failure. The command prints a summary and exits 1 when any repository fails.

It also checks the public profile (spec 052), one PASS/FAIL line per rule, each
naming the file and what is wrong: `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`,
`.github/pull_request_template.md` and a bug and an idea template in
`.github/ISSUE_TEMPLATE/` (a file name starting `bug`, and one starting `idea` or
`feature`) exist; `CLAUDE.md` and `GEMINI.md` are only the line `@AGENTS.md`;
`AGENTS.md` names a fast and a full command, and a workflow in
`.github/workflows/` runs each one as written; every `skills/<name>/SKILL.md` has
front matter with `name: <name>` and a non-empty `description`; `CONTRIBUTING.md`
has an `## AI-assisted contributions` heading. `AGENTS.md` names its commands in a
table, as the public template writes it: the row whose first cell says `fast`
holds the fast command, the row whose first cell says `gate` the full one, each
as the first `backticked` text of the last cell:

```markdown
| Fast tests, while you work and before every commit | `cargo test --lib` |
| The full gate, before every pull request | `cargo xtask check` |
```

A command still written `{{fast}}` or `{{gate}}` fails. No `ARCHITECTURE.md` (at
the root or in `docs/`) and an `AGENTS.md` over 150 lines are warnings. In a
`layout = "shell"` project the check reads `repo/` and takes no name.

A `layout = "forks"` shell is exempt. A group repository can be exempted with
`public_check = false` in its `[repos.<name>]` table, and the whole shell with
`public_check = false` at the top of `.ai-backbone/project.toml`.

### The public profile, per repository

```bash
just public-profile          # into repo/ (layout = "shell")
just public-profile <name>   # into repos/<name>/ (a group)
```

Spec 052's files that let any person or coding agent work in a public
repository without the backbone: `AGENTS.md` (purpose, layout, the fast and the
full command, conventions, a never-do list), `CLAUDE.md` and `GEMINI.md` (the
one line `@AGENTS.md`), `CONTRIBUTING.md` with its AI-assisted contributions
section, `.github/pull_request_template.md` with an AI disclosure box,
`.github/ISSUE_TEMPLATE/` (a bug and an idea), `docs/ARCHITECTURE.md`,
`SECURITY.md` (a reporting address the maintainer fills) and `CHANGELOG.md`.
Their templates are in `.ai-backbone/templates/public/`. Every missing one is
written; one that exists, even an empty one, is never touched, so a second run
writes nothing. The project's name fills `{{project}}`. The fast and the full
command come from the stack layer: a `_public-fast` and a `_public-gate` recipe
in `stack.just` (in a group, in `repos/<name>/`), each printing one command in
the stack's own tool, never `just`. With none, `{{fast}}` and `{{gate}}` stay
and the output says so. It prints what it wrote and what is left to fill (the
`<!-- fill: ... -->` markers and the holes). A forks shell, a fork and the
backbone's own repository are refused: forks follow upstream (047). Nothing is
committed: the agent fills the list, then saves.

### Stale docs, per repository

```bash
just docs-audit              # every repository in repos/* (or this project)
just docs-audit <name>       # one repository
```

The report prints `file:line` candidates and a count, and exits 0 whatever it
finds. The weekly review includes the report when available. The audit reads
each repository's README, `AGENTS.md`, `CONTRIBUTING.md`, source skills
(`.agents/skills/*/SKILL.md`) and `docs/`, skipping generated skill copies,
changelogs, review reports,
logs and the backlog. In specs it checks only Usage, Current usage and Commands
sections of done specs.

For commands in backticks or fenced blocks, `checked` means the recipe is
absent from the repository and shell Justfiles the audit could load. It
recognises stack examples too. A flag the audit cannot find in a recipe or
its scripts is `suspected`, as are broken relative links and missing local
paths. The audit skips generated files and historical sentences while still
checking other sentences on the same line.

The audit also checks the repository's `docs/` and, in a group, the shell's
`docs/specs/<name>/` and `brain/<name>/` for notes marked `status: active`
whose date is older than 60 days and that have not changed in 60 days (by
their last commit, or their file time when untracked). Each line is a
candidate to read and decide on: update the doc, mark the note
`status: abandoned`, or leave it.

### The backbone's own repository in a group

The backbone's source may sit in a group's `repos/`, for example
`repos/ai-backbone/`. The shell recognises it by its files (a
`.ai-backbone/core.just` and `.ai-backbone/self-test.sh` at its root), with or
without a table; a table for it needs only the kind:

```toml
[repos.ai-backbone]
kind = "backbone"
```

It is then a project like the others for `just delegate ai-backbone "<task>"`,
`just save ai-backbone "<msg>"`, `just lint ai-backbone` and
`just test ai-backbone`, which runs its `self-test`. It always counts as
`public_check = false`, so `repo-check` skips it. It is never the one-project
default, so a shell with one project beside it still takes `just test` without
a name. `group-repair` and `group-strip` refuse it and change nothing (a strip
would take its own core away), the shell's hooks leave its own hooks alone,
and `just publish ai-backbone` refuses: the backbone publishes through its own
gates with `just publish` inside `repos/ai-backbone/`. The shell itself still
installs a released backbone, never this working copy.

A project with no `origin` is moved instead of cloned. Only that kind of project
accepts `--fresh-history`: its repository then starts with one commit and the
complete earlier Git history is kept in `brain/<name>/archive/`. The command
prints how to move the folder back. New repository tables default to
`visibility = "private"`; change that entry for a public project. An empty
`remote` is valid for an own project with no remote.

A project whose `AGENTS.md` says the repository is never pushed or has no remote,
whose local-only setting is on, or whose pre-push hook unconditionally refuses every
push also moves instead of being cloned, even when `origin` is configured. The dry run
names that reason. Apply does not read or clone the remote, removes `origin`, and keeps
an always-refusing pre-push hook active in the new repository, including after fresh
history and later hook installation. The remote-branch completeness check does not
apply to these no-remote projects.
