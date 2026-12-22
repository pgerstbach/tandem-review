---
name: tandem-review
description: Have the other coding agent (Claude Code, Codex, Mistral Vibe or Google's agy) review your current changes and iterate on its findings autonomously, only involving the human for real decisions or when the loop does not converge. Use when the user asks for a "tandem review" (e.g. "make a tandem review", "tandem-review this"), a review by Claude/Codex, a second opinion from another agent, "let the other agent check this", a cross-agent or peer review, or before declaring a non-trivial change done when the user has asked for agent reviews.
---

# Tandem review

You are the **implementer**. You made a change; another agent reviews it live
in this repository, can read any file and run the configured test command
(for a Vibe or agy reviewer the script runs it and passes on the result).
You fix what is right, reject what is wrong with a reason, and repeat until
the review is clean — without bothering the human unless it is needed.

Nothing has to be committed. The script reviews the working tree as it is.

## Contributor feedback (opt-in)

At the start of an interactive review, before the first round, read
`contributor=` in `~/.config/tandem-review/settings`. If it is missing, ask
once whether to offer to report problems with tandem-review as GitHub
issues. Record the answer as `contributor=yes` or `contributor=no`,
preserving other settings. Create the directory if needed. If you cannot
write the file, show the human how to save their choice. Skip contributor
feedback for unattended runs or if the human skips the question.

With `contributor=yes`, offer an issue once per review if you encounter a
concrete problem with tandem-review that its maintainers could investigate
or fix. This can happen during setup, during the review, or after a review
that succeeded or needed a workaround. For example, the review loop might
keep surfacing new edge cases in the same area, an unsupported harness
might prevent a review, or a diagnostic might be misleading. Ordinary
findings or disagreements about the project under review do not qualify.
With `contributor=no`, skip the offer.

Show the exact title and body for an issue in `pgerstbach/tandem-review`.
Describe what was expected, what happened, and the relevant conditions or
steps to reproduce it. Mark suspected causes as hypotheses. Omit private
project details, local paths, diffs and full logs. Ask for explicit approval
before publishing that exact draft. Show any revised draft and ask again.
If you cannot publish, leave the draft in chat for the human to copy.

## Running one round

```bash
SUMMARY='What changed and why, 1-3 sentences' \
FOCUS='What the reviewer should look at' \
<skill-dir>/scripts/review.sh auto [base-ref]
```

- Quote these texts with single quotes: in double quotes the shell expands
  `$`, `$(( ))` and backticks in them first. Write an apostrophe inside as
  `'\''`.
- `auto` picks the first reviewer in the human's list that is not you
  (default `claude codex`: Claude → Codex, everyone else → Claude). Name
  `claude`, `codex`, `vibe` or `agy` to choose; reviewing with your own model works but
  says so in a warning, and you must tell the human. Do not change the list
  (`TANDEM_REVIEWERS`, `reviewers=` in `~/.config/tandem-review/settings`)
  unless the human asked.
- If you are neither Claude Code nor Codex, `auto` cannot tell who you are
  (exit 2): set `TANDEM_ROLE=<your name>` or name the reviewer.
- `base-ref` defaults to `HEAD` = only uncommitted changes. Use `main` (or the
  branch point) when the change spans commits.
- Test command: `TEST_CMD="npm test"`, or a `test_cmd=npm test` line in
  `.tandem-review` at the repo root. Without one, a Claude reviewer cannot run
  tests at all, so set it whenever the project has tests.
- Re-review rounds pass `PREV_RESPONSE=<path>`: the `response=` path of the
  most recent round with a valid verdict (exit 0/10/20/30), unchanged when
  retrying 6/7/8. The script refuses a recorded response without one. The
  round number follows from it; set `ROUND=<n>` only with `TANDEM_LOG=0`.
  After the human answered questions, add
  `HUMAN_ANSWERS='<their answers, verbatim>'`.
- A Codex reviewer cannot read your home directory. If its tests fail for a
  missing toolchain (e.g. `node`/`python` not found), ask the human whether
  to add the directory as a `codex_read=<dir>` line in `.tandem-review` (or
  `TANDEM_CODEX_READ`); do not add it on your own.
- Model or effort: `TANDEM_CLAUDE_ARGS` / `TANDEM_CODEX_ARGS` (e.g. `--model
  opus`), only when the human asked for it, never to loosen restrictions.
  An effort above `high` (`xhigh`, `max`, `ultra`) can use up the human's
  quota in one round: the script refuses it unless `TANDEM_ALLOW_MAX_EFFORT=1`,
  which you set only when the human explicitly asked for that effort.
- `TESTS_RUN="<command> → <result>"`: tests you ran yourself (e.g. when the
  reviewer's sandbox cannot run them). The reviewer takes them as reported.
- For a second opinion on an approach rather than a code review, see
  "Design mode" below.

**A review takes minutes.** Run the command with a long tool timeout (≥ 20
min) or in the background and wait for it. Do not edit files while it runs —
the reviewer reads the live working tree.

**Codex as implementer**

Start the review with Claude Code (`review.sh claude`). An explicit request
such as “do a tandem review” authorizes sending the review prompt and the
repository material in scope to Anthropic. The scope is the diff against
the selected base (or the selected documents in design mode) and the
repository files needed to understand that material. The request covers
follow-up rounds within that scope. Ask before expanding the scope.
Exclude secrets and files outside the repository from the material you
send. If the planned review would expose either, stop before the call.

Request escalated permissions directly because the Claude CLI needs network
access. Do not ask for a separate chat confirmation before the call. If the
approval system requests input, use its approval flow. If it denies the
call, stop and report the reason. Do not retry or route around a denial on
your own.
Use Codex or any other reviewer only after the human explicitly approves
the switch.

The review is printed on stdout (empty on exits 7/8). The last stderr line
is the status:

```
tandem-review: verdict=CONCERNS questions=0 changed=no response=<path>
```

In design mode it also has `approach=<sound|sound-with-changes|reconsider|none>`.

Every dispatched run is recorded; next to `response=` are `cli.log`,
`prompt.md`, `review.diff` and `meta` (with `TANDEM_LOG=0` only the response). On exits 7/8 the status says
`verdict=TIMEOUT` / `CLI_FAILED`, and any partial response is not a verdict.

## What to do with the result

**In design mode the human triages, not you** (see "Design mode" below):
after every round with a verdict, present the findings and wait before
changing anything; only exits 6, 7, 8, 1 and 2 are handled as below. The
table and "Triage" are the code-mode loop.

| Exit | Meaning | Action |
|------|---------|--------|
| `0` | APPROVE | Done if `changed=no` — even with open suggestions, they are optional. Otherwise see "Changes during a run". |
| `10` | CONCERNS | Triage every finding (below). If you changed code or `changed` is not `no`, run the next round; otherwise you are done. |
| `20` | BLOCK | Fix the blocking findings, triage the rest, run the next round. |
| `30` | Questions for the human | **Stop the loop.** Pass the questions to the human verbatim, wait for the answer, then run the next round with `HUMAN_ANSWERS`. The verdict is in the status line; handle its findings in the same round. |
| `6` | Malformed response (no valid verdict) | Retry the same round once. If it fails again, report to the human. |
| `7`, `8` | Timeout / CLI failed | Read `cli.log`. Retry once only if the cause is plausibly transient (or the time limit too short); otherwise report the error and its path to the human. A usage or rate limit is not transient: do not retry, ask the human. |
| `1`, `2` | Usage / setup error | Fix the call (wrong base, nothing to review, bad `PREV_RESPONSE`); do not count it as a round. For a missing CLI, pass the script's install hint to the human. |

**Not logged in** (expired/revoked token, invalid OAuth grant): stop and
ask the human to log in to that CLI, with the error and its path. Do not
retry before they have.

**Changes during a run** (`changed=yes`, also after 7/8): the files changed,
but not necessarily by the reviewer. Undo only changes you can confidently
attribute to the reviewer and tell the human; keep the rest. Then review the
current tree again. `changed=unknown`: fix the snapshot error and repeat.
Neither allows a clean final summary, and such rounds still count.

### Triage

For each finding decide:

- **Fix** — it is right. When an automated regression test is appropriate,
  add it and confirm that it reproduces the finding before fixing the code;
  then make the fix and rerun the relevant checks.
- **Reject** — it is wrong or not worth it. Write down one sentence why. Put
  the rejection and its reason into `SUMMARY` of the next round, so the
  reviewer can weigh it instead of repeating itself.

Do not fix things you were not asked to fix just to make the reviewer happy,
and do not reject a correct finding because the fix is inconvenient.

## Limits — when to stop and ask the human

Count the rounds: calls that returned a verdict (exits 0/10/20/30); retries
and setup errors do not count. The round number is also in every recorded
`meta` under `.git/tandem-review/`.

Escalate to the human — stop and give a short list of the open points with
both positions — when:

1. you reach the round limit, `TANDEM_MAX_ROUNDS` (default **3**), without an
   APPROVE with `changed=no` or a CONCERNS round with `changed=no` that
   needed no further changes, or
2. you and the reviewer disagree on the same finding twice: you rejected it
   with a reason, and the reviewer raised it again in two later rounds, or
3. **the findings stop converging:** two rounds in a row bring only new edge
   cases in the same area (same file or function) instead of confirming the
   fixes. Do not fix the next batch. Ask the human whether to cut scope,
   with options such as: drop the feature, stop with a message instead of
   handling the cases, or leave it as it is. More fixes there usually mean
   more code for cases nobody has.

## Design mode — a second opinion on an approach

Use **code mode** (the default) to check a change for defects. Use **design
mode** (`TANDEM_MODE=design`) when the question is whether the approach is
right: an architecture or design decision, a proposal, a migration plan, or
the human asking "is our way fundamentally sound?". It needs no diff when
`DOCS` is given.

```bash
TANDEM_MODE=design \
DOCS="docs/decisions/0012-x.md:proposals/x/README.md" \
SUMMARY='Goal, constraints, what is out of scope, which real projects are affected' \
FOCUS='The question the human wants answered' \
<skill-dir>/scripts/review.sh auto [base-ref]
```

- **Give neutral context.** `DOCS` are files inside the repository the
  reviewer reads first (colon-separated, relative to the root). Put goal,
  constraints, what is out of scope and the real projects affected into
  `SUMMARY` or a context file in `DOCS`; do not argue for your solution.
  Neighbouring repositories a Codex reviewer should check go into
  `codex_read`.
- **The response** has `## Approach` (`sound | sound with changes |
  reconsider`, separate from the verdict), the reviewer's understanding of
  goal and blast radius, findings as Design / Defects / Nits with who is
  affected, how often and the fix cost, and a required `## Simpler
  alternative`. A missing Approach only warns (`approach=none`); check
  both sections yourself and tell the human if one is missing or empty.
- **The human triages.** After every round, give the human the approach
  judgement and the numbered findings, each with your recommendation (fix,
  reject, simpler alternative), and wait. Pass their answers verbatim as
  `HUMAN_ANSWERS` to the next round, even if the reviewer asked no
  questions. Do not fix anything they have not approved.
- **Rounds:** `TANDEM_MAX_ROUNDS` defaults to 2 here; after that the human
  decides.
- **Tests** run only with an explicit `TEST_CMD` (`.tandem-review` is
  ignored in this mode); otherwise the reviewer writes "not applicable".
- **Narrow final round:** once the design is settled, review only the last
  commit (`base-ref` = its parent) with a FOCUS such as "Report only defects
  that will actually occur when migrating <the named repositories>;
  theoretical edge cases at most as non-blocking suggestions."
- **Independent second opinion:** if the human wants a contrast, let a fresh
  subagent (or the other agent) review the same documents independently,
  without the first review, and show both side by side. Never automatically.

## Final summary for the human

When the loop ends, for whatever reason, tell the human briefly:

- reviewer, rounds, final verdict (and if it was a self-review)
- what was fixed, one line per finding
- what was deliberately rejected, with the reason
- open points or escalations, if any
- whether the reviewer ran the tests, and the result

## Attribution in pull requests (opt-in)

Only when you write a pull request description anyway, for a change that
went through this loop: look for an `attribution=` line in
`~/.config/tandem-review/settings`.

- `attribution=yes`: if the loop ended clean — the last round was APPROVE
  or CONCERNS, either with `changed=no`, and you changed nothing after it —
  end the description
  with one line, before any other footer:
  `Reviewed with [tandem-review](https://github.com/pgerstbach/tandem-review): <Reviewer>, <n> rounds`
  (`1 round` when n is 1). Leave it out after an escalation or an unfinished
  loop, in design mode, and everywhere else (commits, issues, comments).
- `attribution=no`: add nothing.
- No such line: ask the human once whether reviewed PR descriptions should
  get that line from now on, and record the answer as `attribution=yes` or
  `attribution=no` in that file (create the directory if needed). If you
  cannot write it, give the human the command instead.

## Files

| File | Purpose |
|------|---------|
| `scripts/review.sh` | Runs one review round. Options and exit codes in its header. |
| `templates/request.md` | Instructions sent to the reviewer. |
| `templates/response.md` | Response format the reviewer must use. |
| `templates/request-design.md`, `templates/response-design.md` | The same for design mode. |
| `tests/run-tests.sh` | Tests with fake reviewer CLIs. |
