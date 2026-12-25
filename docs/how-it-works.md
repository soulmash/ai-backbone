# How it works

Two pictures, for a person who does not read code. GitHub draws them by itself
from the text in this file, so there is no image to keep current: when the
backbone changes, the words below change and the picture follows.

## The loop

```mermaid
flowchart TD
    you(["You"])
    proj["Your project"]
    memo["A note"]
    folder["Backbone folder"]
    hub["GitHub"]
    todo["The to-do list"]
    news["News from other tools"]
    agent["Scheduled agent"]
    gate["The gate on GitHub (Linux and macOS)"]
    ver["New version"]
    ask["A question for you"]

    subgraph kept ["Never goes to GitHub"]
        brain["brain/ notes"]
        spare["Second copy"]
    end

    proj -->|"just backbone-note"| memo
    memo --> folder
    folder -->|"sends it to cloud"| gate
    gate -->|"carried to main"| hub
    hub --> todo
    news -->|"every second run: the radar"| todo
    todo -->|"one item every third day"| agent
    agent -->|"pushes to cloud"| gate
    gate -->|"green on Linux and macOS"| ver
    gate -->|"red: a line for the next run"| agent
    ver -->|"next session"| folder
    folder -->|"just template-update"| proj

    agent -->|"Sunday report"| ask
    ask --> you
    you -->|"yes or no"| proj

    proj --> brain
    brain -->|"after every session"| spare
```

Start at **Your project**. An agent working there notices something about the
backbone (a fault, a gap, an idea) and leaves a note with
`just backbone-note`. The note goes through the backbone folder that sits next
to your projects to the branch `cloud` on GitHub, where the gate carries it to
`main` and it joins the to-do list (`docs/backlog.md`, which anyone can read:
the line carries an id and never a project's name: the backbone knows no project, and a lesson that
comes from one keeps the lesson and drops the project: no quote from its documents, no decision or
spec number, no commit hash, no test name or log line from its CI, no list of its plans or defects,
no set of its pins). That path needs the right to push to the backbone's
repository, which only its maintainers have. You cannot push to it and do not
need to: new versions still reach you, because a session in the backbone folder
takes what GitHub's `main` has. A note your agent leaves with
`just backbone-note` stays in your copy, unsent (it waits in the folder's
`.git/ai-backbone-notes-outbox`). The first refused push says so once and names
the fork path, `just fork-draft <fork> issue <owner/repo> "Backbone notes" <box>`
from a forks shell, and later sessions leave the box alone instead of saying
"not sent" each time; send it as an issue. Fork first if you want a
backbone of your own that grows. A backbone that stays on one machine says
`[backbone] publish = false` in its `.ai-backbone/project.toml`: then no recipe
reads from or writes to GitHub. `just backbone-note` writes the line in its own
`docs/backlog.md`, commits it there and says `kept local`; `just publish`,
`just session-start`, `just template-update` and `just carry` leave the remote
alone. The line is off by default, so every project and every backbone keeps
today's behaviour until somebody adds it. A scheduled agent takes one item from that list every
third day, builds it, tests it and pushes it to the branch `cloud`. A gate on GitHub
tests that push again on clean Linux and Mac machines. Those two green jobs
carry the push to `main`, code included (spec 017). Green docs (a note, a log
line, a spec) also go to `main` on the
checks run. `just carry` still moves a green commit now. The carried commit becomes a
new version, tagged. `STABLE` is still marked by a session you are in.
Red leaves one line that the next run reads first and fixes. Before the list, each run checks
the tools the backbone is built on: when one has a new release, the run moves
to it, and the gate tests it on Linux and macOS before it reaches `main`.
Every second run the agent looks outward instead: the radar reads what the
standards and agent tools around the backbone have published and adds what
matters to the same list, as ideas. The next time an agent opens any
of your projects, the backbone folder takes the new version from GitHub. The
agent in that project sees "behind" and takes the version in with
`just template-update`. You never open the backbone folder; it only has to
stay where it is.

Two smaller loops run beside the big one. What only you can decide waits on
the list as a line that begins `- [?]`, never more than three of them. Sunday's
report asks you the oldest one as a question that yes or no answers, you tell
the answer to the agent in any project, and it travels back as a note that
begins `decision:`. And `brain/`, your private notebook, never goes to GitHub.
It stays on your computer. A second copy is written into the place you named
once for this machine, at the start of a session, at most once an hour while
a session is open, after a delegate job is accepted, every few hours from the
desk, and at the end of a session. The desk runs `just vault-sweep` for every
sibling project, or `just vault-sweep-install` so Claude Code runs that sweep
at most once every 3 hours. That is not a scheduled job: a scheduled job cannot
read the Desktop. A project that turned that
copy off stays off. When a copy is older than 24 hours, `just doctor` and the
session name the project and the age. Secrets live in `brain/secrets/`,
inside that copy, until `just secrets-to-keystore` moves a token file into the
operating system's keystore. `just with-secret` reads one account onto a
command's standard input at the moment of use. A night step that needs a secret is skipped and named in the morning.
CI does not call the reader; the key stays in the platform's own store.

## The life of one idea

```mermaid
flowchart TD
    idea["A note or an idea"]
    spec["One-page spec"]
    build["The agent builds"]
    test["just self-test"]
    gate["The gate on GitHub (Linux and macOS)"]
    ver["New version"]
    projs["Your projects"]

    idea --> spec
    spec --> build
    build --> test
    test -->|"red"| build
    test -->|"green: pushed to cloud"| gate
    gate -->|"red"| build
    gate -->|"green on Linux and macOS"| ver
    ver -->|"just template-update"| projs
```

Every change to the backbone goes the same way, whoever starts it. A note from
a project, or an idea the radar brought in, becomes a one-page spec in
`docs/specs/` when it is bigger than a small fix. Before approval or delegation,
`just fresh-read <file>` can have a fresh, read-only agent read the spec or task
text without the conversation and flag anything it had to guess. The agent builds it, and
`just self-test` tries it out on throwaway projects. Red means it is not saved,
and the agent goes back to building. Green is pushed to the branch `cloud`,
where GitHub runs the same suite on clean Linux and Mac machines. When both
are green, it becomes a new version on `main`, tagged, with an entry in
`CHANGELOG.md` (spec 017). Each of your projects takes the new version in the
next time an agent works there. Whatever would change
something you type waits for your yes first, as a question in the loop above.

## The weekly review

Workers write most of the code, and a model that reads its own work repeats its
own blind spots. `just review-week` (spec 042) has a different model read what
reached `main` since the last review: from the commit in
`docs/reviews/.last-review`, or the last 7 days the first time. `review.toml`
at the project's root lists the reviewers the project has an account with, in
order, and `security` may give the security lens to one of them. A reviewer
missing from that list is never called. claude, opencode, glm (opencode
with the GLM model `glm_model` names) and chatgpt (the Codex CLI) can review,
each held to reading. kimi can too while it is on its way out; grok is refused,
as it has no read-only mode, and agy has no review adapter yet.

Each commit has an author: the worker `just delegate-accept` recorded for it,
or the desk's model (claude) for work done in the session. The reviewer is the
first name on the list that wrote none of the range. When every name on it
wrote some of it, the recipe refuses and says who wrote what: nobody reviews
their own work. Before anything is sent, the backbone's secret scan (and
gitleaks, when it is installed) reads the range; a secret stops the review and
no reviewer is called. Then design, security and tests are one read-only call
each, split by top-level folder when the range is large. The findings go to
`docs/reviews/<YYYY>-W<ww>-<reviewer>.md`, each with its file and line, lens,
claim, failure scenario and severity, and all marked unverified until the desk
has checked them. `just review-week --dry-run` shows who wrote what and who
would review, and calls nobody.

The desk is reminded at the start of its session. When `review.toml` says
`cadence = "weekly"` (or names no cadence), `just session-start` prints one
line naming `just review-week` once the commit in `docs/reviews/.last-review`
is more than seven days old, when that file names no commit here, and, as a
first review, when there is no such file yet. With `cadence = "per-release"`,
with no `review.toml`, or with a review in the last seven days, it says
nothing.

## The one screen

`just panel` answers "where do things stand?" in one screen of short tables, in
the language you write your notes in: what runs now, what comes next, how much
of the week's and the five hours' allowance is left, the disk and whether the
machine is too busy, what waits for your yes (draft specs, notes that wait for
a decision), your own list (`brain/owner-tasks.md`), what finished in the last
day, and one suggestion. A project with no fleet sees the parts that are not
about the fleet. `docs/fleet.md` says what each row reads.

## What the permission list is, and is not

`.claude/settings.json` lists the commands Claude Code may run without asking
(`just`, `git commit`, ...) and some it must never run (`git push --force`,
`rm -rf` and its other spellings, `sudo`). It guards habits: it stops the
command the way an agent usually writes it. It is not a security boundary.
Claude Code matches the text of the command, so `/bin/rm -rf` or
`bash -c 'rm -rf x'` is not the same text and is not stopped by it (Claude
Code's own permissions page says so, read 2026-10-18). Other agents (Codex,
Gemini CLI, Cursor, Zed's own agent) do not read this file at all. What really
holds is elsewhere: the gate, which nothing on `cloud` can change, your yes
before code reaches `main`, and `brain/` never leaving your machine.

The file is a seed. A new project gets a copy, and after that the file is the
project's. `just template-update` does not replace it. When `WORKER` is
`claude`, `opencode`, `agy`, `kimi` (on its way out) or `grok` (retired), a new project and `just template-update` add
four allow rules, so Claude Code may run `just delegate`, `just delegate-status`,
`just delegate-accept` and `just delegate-drop` without asking. A rule the
project wrote stays. With `WORKER` unset or `off`, nothing is added. The same
merge runs on `just hooks-install` and on `just adopt`. What `just hooks-install`
writes there (these rules, the subagent cap, the hourly vault copy) belongs to
the machine, so when the file is saved in git and had no unsaved edits, a
change it makes is hidden from git (`skip-worktree`) and a fresh clone stays
clean. A file you were already editing is left as it is.
