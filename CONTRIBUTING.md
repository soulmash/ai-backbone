# Contributing

Thank you for helping. One rule set for people and coding agents.

## What needs an issue first

- **No issue needed:** a bug fix, a speed-up, a test, a documentation fix.
  Open the pull request.
- **An issue and agreement first:** a new feature. It should be something that
  cannot live in a project of its own, that many users need, that works on
  macOS and Linux, and whose cost (time, tokens, disk) is measured.

Looking for something to do? Issues labelled `good first issue` are small and
self-contained; `help wanted` marks those where outside help is most useful.
A security problem is never an issue: see [SECURITY.md](SECURITY.md).

## Set up

On macOS or Linux, from a clone of your fork:

```bash
sh .ai-backbone/setup.sh   # the tools, after asking
just brain-init            # the private notes folder a clone does not carry
just doctor                # what is still missing
```

**Windows** has two tiers (spec 055). Neither is measured by the maintainer yet;
if you measure one, tell us what you found.

- **Git Bash, native, for the daily commands** that spec 055 puts there (`just
  save`, `publish`, `spec`, `recall`, `doctor` and the others listed in
  [docs/01-getting-started.md](docs/01-getting-started.md#windows)). Prerequisites:
  Git for Windows (its Git Bash and `perl`), `just`, `uv` (it brings Python),
  `gh`, `graphify`, `prek` and `cargo-audit`. Run them from Git Bash, not
  PowerShell or cmd. `just doctor` names what is missing.
- **WSL2 only:** the fleet, `delegate` and its follow-up recipes, the keystore
  and secrets moves, `vault-sweep`, and the second copy of `brain/` at session
  end. Those recipes print one line saying so on native Windows. Use WSL2 (Debian
  or Ubuntu) and keep the project in its Linux file system, for example
  `~/projects`, not under `/mnt/c`.

## The pull request

1. Branch from `cloud` and open the pull request against `cloud`. `main` only
   receives what passed there.
2. One pull request, one thing.
3. Bring evidence: a test for a fix or a feature, screenshots for anything a
   person sees.
4. Run `just self-test` before you send it, and say how it ended.
5. Change the docs your change makes untrue, and write your changelog entry
   in a new file `changes/<short-name>.md` (lower case, words joined by `-`),
   not in `CHANGELOG.md`: the entry you would have put under `[Unreleased]`,
   one sentence on what a user sees, bold first sentence; the story goes in
   the spec. Two pull requests then never touch the same lines. At a release
   `just changelog-fold <version>` puts the fragments, by file name, under the
   new version and removes them; `just changelog-check origin/cloud` says
   whether a branch keeps the rule.
6. Code, comments and commit messages are in English. A commit message starts
   with its kind: `feat:`, `fix:`, `docs:`, `chore:`.

**How it is reviewed.** First `.github/workflows/checks.yml` must be green on
macOS and Linux; GitHub may hold a first-time contributor's run until the
maintainer allows it. Then the maintainer reviews it.

## Your commits stay yours

A merged contributor's commits keep their own author. The maintainer's own
commits carry one name and no credit line (`Co-Authored-By` and the like), and
a commit-msg hook checks that. The rule is not for your commits:

- The hook reads a message only when it is written in a clone with the hooks
  installed. A merge reads the merge's own message, never the messages of the
  commits it brings in, so a credit line in yours does not block it.
- If you ran `just hooks-install` in your clone and the hook refuses your credit
  line, skip that one check: `SKIP=no-credit-trailers git commit`.

## AI-assisted contributions

AI-written work is welcome.

- The person who opens the pull request is responsible for every line in it.
- Tests are required and the full gate must be green.
- AI help is disclosed in the pull request description (which tool, which parts).
- A pull request nobody has read is closed.

## Licence

What you contribute comes in under the licence the project goes out under,
[MIT](LICENSE). There is no contributor agreement to sign.
