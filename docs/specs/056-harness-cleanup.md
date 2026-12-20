---
status: done
approved: 2026-12-10 (the maintainer approved this cleanup by name in the task that started it)
date: 2026-12-10
---

# 056 — Rules and skills without harness leftovers

## What

The text every project's agents read — `AGENTS.md` and its generated copies,
`.agents/skills/*/SKILL.md`, the preamble `just delegate` gives a worker and
the templates — stops asking current Claude models for work they now do on
their own. Each rule that stays says when it applies and why, in one clause.

## Why

Source: Anthropic, "Unhobbling agent harnesses",
https://claude.dev/blog/unhobbling-agent-harnesses/ (2026-12-08). It lists
leftovers that made earlier models reliable and now only cost: verification
rituals ("double-check your work"), review after every intermediate step,
scripted reasoning, fixed step lists where order does not matter, mandatory
delegation and fixed sub-agent roles, hidden or undersized time and token
limits, and emphasis words (IMPORTANT, MUST, CRITICAL). On its benchmark these
added 11% to 89% cost per task with no accuracy gain. That benchmark is a toy
and is not ours, so a change here is kept only where the reason is clear on
its own.

The audit was run with the `prompt-audit` guide of the claude-api skill,
applied by hand to this repository. What it found:

1. `AGENTS.md` §3 asks for "every finding argued by three skeptics"; the
   audit skill replaced that on 2026-09-21 with each lens verifying its own
   findings (same real findings, half the cost). Two rules disagree.
2. The audit skill fixes the shape of the run (one agent per lens, one more for
   the completeness pass, "exactly the lenses") where the session can decide;
   the count it says and the maintainer's yes are what hold.
3. The worker preamble hides the job's real limits: `DELEGATE_TIMEOUT` stops
   the worker, and `DELEGATE_IDLE` stops a quiet worker with a clean tree, but
   the worker is never told either, nor when it started.
4. The preamble forbids sub-agents with no reason; the reason exists (other
   lanes share the machine and the week) and is now said.
5. The `WORKER` rule is mandatory delegation by design: the person chose it
   per machine because Claude's tokens are the scarce resource (spec 034). It
   stays, with that reason in one clause.
6. The design skill's description is 536 characters; the others are under 500.
7. No emphasis word (IMPORTANT, MUST, CRITICAL, NEVER, ALWAYS) is in the rules
   or skills. A check keeps it that way.

## Kept, and why

These measure something; they are not rituals: the gate on every job, the
audit's verdict on every finding before the maintainer reads it, the desk's
"verify before accepting" (one check of the finished work against written
criteria), "two failed tries go to the maintainer", every rule in §7, every
ask-first rule and the subagent cap's ask. The team roster stays: a role is a
hat the one session wears, not a sub-agent, and the skill already says when a
sub-agent is worth it. The desk's hand-off at half context stays: nothing
measured says it is too early.

## Not doing

- No change to what the maintainer types or does by hand.
- No eval of the changes: there is no task set to run them against. The
  changes are small and each one's reason is written above.
- No rewrite of skills for length alone.

## Acceptance

- [x] `rg -n "\b(IMPORTANT|MUST|CRITICAL|NEVER|ALWAYS)\b" AGENTS.md .agents/skills` shows only quoted examples or command output, and the self-test holds it.
- [x] Every skill's description is at most 500 characters and still says when to use it; the self-test holds it.
- [x] No rule or skill fixes a sub-agent count or a set of specialist roles where the session can decide; where delegating is discussed, it says when it is worth it.
- [x] The `just delegate` preamble tells the worker its start time and its `DELEGATE_TIMEOUT` minutes (and the idle stop when it is on); the self-test reads them in the prompt a worker receives.
- [x] `just sync-rules` has run and the copies match; `CHANGELOG.md` says what changed and why; docs that describe the changed behaviour changed in the same commits.
- [x] `just self-test` is green.

## Tasks

- [x] `AGENTS.md`: the audit line says findings are verified (the audit skill's way), and the `WORKER` line says why.
- [x] Audit skill: the session decides how the counted agents are shaped; the count and the yes hold.
- [x] Design skill: a description under 500 characters.
- [x] `just delegate`: the preamble says the start time and the limits, and why there are no sub-agents; skill and self-test follow.
- [x] Self-test: no emphasis words in rules and skills; descriptions at most 500 characters.
- [x] `just sync-rules`, `CHANGELOG.md`, then `just self-test`.
