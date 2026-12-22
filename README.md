# tandem-review

Let **Claude Code** and **Codex** review each other's work. The agent that
made a change asks the other one for a review, fixes what is right, rejects
what is wrong with a reason, and repeats until the review is clean. You are
only asked when the reviewer has a question that needs a human decision, or
when the two agents do not converge. Mistral Vibe and Google's Antigravity
CLI (agy) work as experimental reviewers.

It is a skill for both CLIs plus one shell script. No server, no
dependencies beyond `bash`, `git` and `perl`.

```
you:     Add integer division to calc.sh, then let Codex review it.
agent:   …implements, runs scripts/review.sh auto…
         tandem-review: verdict=CONCERNS questions=0 changed=no response=…
         …fixes the division-by-zero finding, rejects one suggestion with a
         reason, runs round 2…
         tandem-review: verdict=APPROVE questions=0 changed=no response=…
agent:   Review done: 2 rounds with Codex, final APPROVE. Fixed: … Rejected: …
         Tests: ./test.sh run by the reviewer, passing.
```

<details>
<summary>An actual review response (excerpt)</summary>

```markdown
## Verdict
CONCERNS

## Findings

### Bugs
- `calc.sh:5` — `div 6 0` hits bash's "division by 0" arithmetic error.
  Nothing in `div()` checks for a zero divisor or reports it clearly. […]

### Quality
- `calc.sh:5` — Bash `/` truncates toward zero (`-7 / 2` gives `-3`), which
  is not floor division. […]

## Tests
`./test.sh` → `ALL PASS`

## What I did NOT check
- […]
```

</details>

## Requirements

- macOS or Linux, `bash` ≥ 3.2, `git`, `perl` (for the time limit)
- **The CLIs you use installed and logged in.** The desktop apps are not enough;
  they do not put `claude` or `codex` in your PATH:

  ```bash
  curl -fsSL https://claude.ai/install.sh | bash && claude   # log in once
  brew install --cask codex && codex login && codex login status
  ```

  For Vibe, install the [Vibe CLI](https://docs.mistral.ai/vibe/code/cli/install-setup)
  and sign in. For agy, install the [Antigravity CLI](https://antigravity.google/docs/cli/reference)
  and sign in; it also needs perl's JSON::PP (part of perl on macOS and most
  Linux distributions).

- Every review round uses the reviewer's subscription quota or API credits.

## Install

```bash
# Codex, Vibe and agy read ~/.agents/skills directly
git clone https://github.com/pgerstbach/tandem-review ~/.agents/skills/tandem-review
# Claude Code
mkdir -p ~/.claude/skills && ln -s ~/.agents/skills/tandem-review ~/.claude/skills/tandem-review
```

Or run `~/.agents/skills/tandem-review/scripts/install.sh` after cloning
instead of the last line. It asks whether to install for Claude Code, and
for Codex only when the clone is somewhere else (both default to yes). It
links what is missing and never replaces an existing path. `git pull` in the
clone updates every agent.

An existing clone elsewhere, linked into both folders as earlier versions of
this README described, keeps working.

**Optional attribution.** The first time the agent writes a pull request
description for a reviewed change, it asks whether such descriptions should
end with a line like
`Reviewed with [tandem-review](https://github.com/pgerstbach/tandem-review): Codex, 3 rounds`.
The answer is stored as `attribution=yes` or `attribution=no`
in `~/.config/tandem-review/settings`; edit that line to change it. The
line is added only after a clean review, never to commits or issues.

Start a new session afterwards. To uninstall:

```bash
rm ~/.claude/skills/tandem-review          # the Claude Code link
rm -rf ~/.agents/skills/tandem-review      # the clone
```

With a clone elsewhere (the older layout), remove only the two links and
keep your clone:

```bash
rm ~/.claude/skills/tandem-review ~/.agents/skills/tandem-review
```

## Use

Ask your agent for a review by the other agent — "let Codex review this",
"have Claude check your changes". The skill (`SKILL.md`) does the rest:
rounds, triage, escalation, and a final summary.

**Optional contributor feedback.** If you haven’t set a contributor
preference yet, the skill asks at the start of your next interactive review,
including after an update, whether to offer to report problems with
tandem-review. It saves your choice as `contributor=yes` or `contributor=no` in
`~/.config/tandem-review/settings`. Edit that line to change your choice.
When enabled, the skill can suggest an issue once per review for any concrete
problem the tandem-review maintainers could investigate, including problems
you worked around. It shows the full draft and asks for approval before
posting to [the tandem-review repository](https://github.com/pgerstbach/tandem-review/issues).

Tell the reviewer how to run your tests, once per project:

```bash
echo 'test_cmd=npm test' > .tandem-review
echo .tandem-review >> .git/info/exclude     # or commit it
```

Without a test command a Claude reviewer cannot run tests at all.

A Codex reviewer can only read the repository and system/tool directories
(see below). If your tests need a toolchain in your home directory, allow
it explicitly:

```
codex_read=~/.nvm
codex_read=~/.pyenv
```

By hand, one round:

```bash
SUMMARY='Adds div() with tests' FOCUS='edge cases' \
  ~/.agents/skills/tandem-review/scripts/review.sh codex          # uncommitted changes only
SUMMARY='Adds div() with tests' \
  ~/.agents/skills/tandem-review/scripts/review.sh codex main     # everything since main
```

Nothing has to be committed. The default base `HEAD` reviews exactly the
uncommitted changes.

For a second opinion on an approach rather than a code review — an
architecture decision, a proposal, a migration plan — use design mode. It
asks for a judgement of the approach (`sound | sound with changes |
reconsider`), weighs findings by who is really affected, requires a simpler
alternative, and needs no diff when documents are given:

```bash
TANDEM_MODE=design DOCS="docs/decisions/0012-x.md" \
SUMMARY='Goal, constraints, affected projects' \
  ~/.agents/skills/tandem-review/scripts/review.sh codex
```

## Where your code goes — read this first

The reviewer runs **live in your working directory** (agy: in an empty
directory, reading the repository by path) with the permissions below, and everything it reads is sent to its vendor's API: Anthropic for a
Claude reviewer, OpenAI for a Codex reviewer, Mistral (or the provider set
in your Vibe config) for a Vibe reviewer, Google for an agy reviewer. The
same is already true for
the agent you work with; the review adds the other vendor.

| | Claude reviewer | Codex reviewer |
|---|---|---|
| Can read | files in the repository, including git-ignored ones such as `.env` | the repository (incl. git-ignored files), system directories, the Codex and Homebrew/`/usr/local` installs, Command Line Tools (macOS), and directories you add with `codex_read` — **not** your home directory, other repositories or shared temp directories |
| Can run | only the exact `git diff` commands and the test command | any command, inside the Codex sandbox |
| Can write | nothing (no write tools); the test command may | the repository and a private temp directory |
| Network | the test command is not sandboxed; the reviewer has no network tools | blocked by the sandbox |
| MCP servers, user config | not loaded (`--strict-mcp-config`, `--restricted`) | not loaded (`--ignore-user-config`) |

**Vibe reviewer (experimental).** Vibe's shell allowlist matches command
prefixes, not exact commands, so the Vibe reviewer gets no shell: the diff
is in its prompt, and the script runs the test command itself, with
`TANDEM_TIMEOUT` as its limit, and passes on the exit code and the last 200
lines. Vibe runs headless with `--enabled-tools read_file`, with MCP,
connectors and subagents off and access outside the working directory
denied. This is Vibe's own approval layer, not an OS sandbox, and Vibe still
reads your Vibe config; it is not equivalent to the Codex permission profile.
In a real run with Vibe 3.1.2 a shell call was denied and a file read
worked. A large diff may exceed the model's context. A test command that
writes files not covered by `.gitignore` makes every Vibe round report
`changed=yes`.

**agy reviewer (experimental).** agy's command rules match prefixes too, so
the agy reviewer also gets no shell and receives the diff and the test
result in its prompt, as above. agy runs the hooks, MCP servers and plugins
in its workspace's `.agents/` folder, even in a folder you never trusted
(checked with agy 1.5.26). So the script starts agy in an empty directory,
lets it read the repository only through a `read_file` allow rule, and
denies every command, file write, URL and MCP call with deny rules passed
in `--settings` (not saved to your settings). A read outside the repository
needs an approval that headless agy cannot get: agy denies it and ends the
turn, and the round fails with exit 8. This is agy's own approval layer,
not an OS sandbox, and agy still reads your agy config, including your
global hooks. In real runs with agy 1.5.26 a command, a write and a fetch
were denied, a planted repository hook did not run, and reads inside the
repository worked.

Consequences:

- **The test command runs project code** — and comes from `.tandem-review`
  in the working tree, so a change can alter it. That edit shows up in the
  reviewed diff only when `.tandem-review` is committed or not ignored; an
  ignored one (`.git/info/exclude`) is read all the same. For a Vibe or
  agy reviewer the script runs the command with your permissions before
  the reviewer starts.
- Every reviewer can read secrets inside the repository, such as `.env`.
- The Claude reviewer itself is confined to the repository, but the test
  command it runs is not sandboxed. The Codex reviewer's commands, including
  the test command, run in a Codex permission profile; it was verified with
  `codex exec` on macOS and with the Codex sandbox on Linux.
- This design assumes you trust the agents and the project equally. It does
  not isolate the review from your working tree.

Repository content is treated as data: the reviewer is told not to follow
instructions found in files or diffs and to report them as security
findings. In a test, Codex reported a planted prompt injection instead of
following it. That is a mitigation, not a guarantee.

## How it works

1. `scripts/review.sh` snapshots the working tree — tracked changes plus
   untracked, non-ignored files — as a git tree object through a throwaway
   index. Your index, branches and files are not touched.
2. It starts the other agent's CLI headless in the working directory (agy
   in an empty directory outside it), with
   the prompt on stdin: review instructions, `git diff <base> <snapshot>`
   as the exact command to run, your summary and focus, the previous
   round's review, and your answers to earlier questions. A Vibe or agy
   reviewer gets the diff itself instead, and the result of the test command, which
   the script runs first.
3. The response must follow a fixed format. The verdict becomes the exit
   code:

   | Exit | Meaning |
   |------|---------|
   | `0` / `10` / `20` | APPROVE / CONCERNS / BLOCK |
   | `30` | The reviewer has questions for you (any verdict) |
   | `6` | Malformed response (e.g. no verdict, unfilled template) |
   | `7` / `8` | Reviewer timed out / CLI failed |
   | `1` / `2` | Usage or snapshot error, nothing to review / CLI missing |

   The last stderr line is a status, also on exits 7 and 8:
   `tandem-review: verdict=… questions=… changed=… response=<path>`.
4. After the run the script snapshots again and reports `changed=yes` if
   the working tree changed during the review (`unknown` if it could not
   check). A changed tree needs another review before the loop may finish.
5. Every run is recorded in its own directory under `.git/tandem-review/`:
   prompt, diff, response, full CLI output, the test output of a Vibe or
   agy round, agy's event stream, and metadata (snapshot hashes,
   exit codes, duration). `TANDEM_LOG=0` keeps only the response.
6. On a timeout the reviewer and all its child processes are terminated
   before the script returns.

In code mode, `SKILL.md` turns the exit codes into the loop: fix or reject
each finding, re-run with the previous response, stop at APPROVE (open
suggestions are optional), stop and ask you on exit 30, retry 6/7/8 once,
escalate after `TANDEM_MAX_ROUNDS` (default 3), when the agents disagree on
the same finding twice, or when rounds bring only new edge cases in the same
place. In design mode the agent hands every round's findings to you, with a
recommendation for each, and changes nothing before you decide.

## Configuration

All inputs are environment variables; the full list is in the header of
`scripts/review.sh`. The ones you are most likely to set:

| Variable | Default | Purpose |
|---|---|---|
| `TEST_CMD` | `test_cmd=` in `.tandem-review` (code mode) | Test command the reviewer may run (for Vibe and agy, the script runs it) |
| `TESTS_RUN` | — | Tests the implementer ran, shown to the reviewer as reported |
| `TANDEM_MODE` | `code` | `design` for a second opinion on an approach |
| `DOCS` | — | Files in the repository the reviewer reads first (colon-separated) |
| `TANDEM_MAX_ROUNDS` | `3` (design: `2`) | Rounds before escalating to you |
| `TANDEM_TIMEOUT` | `1200` | Seconds per review, and separately for the test a Vibe or agy round runs (`0` = no limit) |
| `TANDEM_CLAUDE_ARGS` / `TANDEM_CODEX_ARGS` | — | Extra reviewer arguments, e.g. model and effort |
| `TANDEM_ALLOW_MAX_EFFORT` | — | `1` allows an effort above `high` (refused otherwise) |
| `TANDEM_CODEX_READ` | `codex_read=` lines in `.tandem-review` | Extra directories a Codex reviewer may read (colon-separated) |
| `TANDEM_LOG_DIR` / `TANDEM_LOG=0` | `.git/tandem-review` | Where runs are recorded / record only the response |
| `TANDEM_REVIEWERS` | `reviewers=` in `~/.config/tandem-review/settings`, else `claude codex` | Reviewers for `auto`, in order of preference |
| `TANDEM_ROLE` | detected | Your own agent's name, for agents other than Claude Code and Codex |

**Choosing the reviewer.** `auto` takes the first reviewer in the list that
is not the implementer itself: with the default, Claude is reviewed by Codex
and every other agent by Claude. Agents other than Claude Code and Codex are
not detected: they set `TANDEM_ROLE` or name the target, otherwise `auto`
exits with 2. Set the order once in
`~/.config/tandem-review/settings`, e.g. `reviewers=codex claude`. The
names are `claude`, `codex`, `vibe` and `agy`; with `reviewers=agy claude`,
for example, agy reviews Claude and Codex, and Claude reviews agy. The list is
never read from `.tandem-review`, so a repository cannot choose where your
code is sent, and a missing reviewer CLI is an error rather than a silent
switch to the next one. Naming the target (`review.sh codex`) always wins.

Reviewer model or effort, added to the normal call:

```bash
TANDEM_CLAUDE_ARGS="--model opus --effort high"
TANDEM_CODEX_ARGS="-m <model> -c model_reasoning_effort=high"
```

They are split on whitespace, without quoting, and placed before the
restrictions, so repeating `--tools` does not override Claude's (the later
value wins). For Codex, sandbox and permission options (`-s`,
`--sandbox`, `sandbox_mode`, `default_permissions`, `--full-auto`,
`--dangerously-…`) are refused with exit 1, because any sandbox mode makes
Codex silently ignore the permission profile. For Claude, options that add
permissions (`--allowedTools`, `--dangerously-skip-permissions`) still
loosen the restrictions: whoever sets these variables is responsible for
what they pass. `TANDEM_CLAUDE_CMD` / `TANDEM_CODEX_CMD` replace
the call entirely and drop all restrictions; they exist for wrappers and
tests.

## Limits

- A review takes minutes. The implementing agent has to call the script with
  a long tool timeout or in the background; the skill tells it to.
- A Codex reviewer can only write to the repository and its private temp
  directory. Tools that ignore `TMPDIR` and write to fixed per-user caches
  can fail there. The clang/Swift module cache is redirected
  (`CLANG_MODULE_CACHE_PATH`) and rebuilt each round, so Swift builds are
  slower; warnings about the SwiftPM or `xcrun` caches are harmless. If
  another tool fails this way, please open an issue.
- **Swift on macOS: a Codex reviewer cannot run `swift test`.** Tested on a
  real project: with the module cache redirected and SwiftPM's own sandbox
  off (`--disable-sandbox`; macOS does not nest sandboxes), the build still
  fails with an I/O error in its own build directory — most likely because
  Foundation writes through the per-user temp directory
  (`/var/folders/…/T/TemporaryItems`), which the profile denies. That
  directory is shared by all your apps' in-progress saves, so it stays
  denied. Other toolchains that write to fixed per-user directories can hit
  the same wall.
- If a project's tests cannot run under the Codex sandbox, either leave its
  test command unset for Codex reviews (the reviewer then reads the code and
  says it did not run tests; the implementer runs them and reports the
  result in `SUMMARY`), or use the Claude reviewer (`review.sh claude`),
  whose test command runs outside any sandbox but may only be that one
  command. If Claude is also the implementer, that is a self-review.
  There is deliberately no switch to run the Codex reviewer unsandboxed: the
  agent calls the script, so it could set such a switch just as well as you,
  and an unsandboxed Codex reviewer can read your home directory again.
- When you ask Codex for a tandem review with Claude Code, the request
  authorizes sending the review prompt, the diff against the chosen base
  (or selected documents in design mode), and relevant repository files to
  Anthropic, including in follow-up rounds. Codex requests the network
  permissions needed by the Claude CLI directly. If its approval system
  denies the call, Codex stops and reports the reason. Switching to another
  reviewer requires your explicit approval.
- Without `perl` there is no time limit (the script warns).
- Self-review (same model on both sides) works, with a warning, but loses
  the point of a second model.
- **No isolated mode.** A review in a separate git worktree would protect the
  working tree, but it lacks ignored files (`node_modules`, virtual envs,
  build output), so tests would fail without a per-project setup step.

## Status

Tested with Claude Code 2.1.318 and Codex 0.166 on macOS and Linux:

- `tests/run-tests.sh` with fake reviewer CLIs (exit codes, parsing,
  snapshots, recording, timeouts incl. child processes).
- Real loops in a throwaway repository in both directions. Claude
  implementing, Codex reviewing: two rounds, Codex reported a planted prompt
  injection instead of following it. Codex implementing, Claude reviewing:
  round 1 BLOCK with three real bugs the passing tests missed, round 2
  APPROVE; Codex found the skill on its own.
- This repository's own changes are reviewed with the skill.

The CLIs change quickly. If a reviewer call breaks after an update, run the
script by hand and check `cli.log` in the recorded run.

Mistral Vibe (experimental) was tested with Vibe 3.1.2 on macOS: fake-CLI
tests for its call and prompt, and a real review round (see above for its
limits). Vibe as the implementer was tested by hand: it followed the skill,
called `review.sh claude` and ended the loop with Claude's `APPROVE`. Vibe
also finds the skill with only the `~/.agents/skills` link.

agy (experimental) was tested with agy 1.5.26 on macOS: fake-CLI tests for
its call, prompt and JSON handling, real runs of its permission rules, and
two real review rounds (a normal change, and one with a planted hook and
prompt injection, which agy reported as a security finding). agy as the
implementer was tested headless (`agy -p` with all permissions, in a
throwaway repository): it found the skill in `~/.agents/skills`, set
`TANDEM_ROLE=agy` and ended the loop with Claude's `APPROVE`. The manual
test (`tests/manual/agy.md`) passed with agy 1.5.27, and its interactive
implementer step with 1.5.28 (three rounds, `PREV_RESPONSE` passed on,
ending with `APPROVE`).

## Development

```bash
tests/run-tests.sh     # bash and git; uses shellcheck if installed
```

What the suite cannot check (installing by hand, discovery in new sessions,
real reviewer CLIs) is in `tests/manual/`: prompts to paste into a new agent
session.

Contributor notes are in `AGENTS.md` (also read by Claude Code through
`CLAUDE.md`). CI runs the tests on Ubuntu and macOS.

## License

MIT, see `LICENSE`. Parts of `scripts/review.sh` are adapted from
[ai-collab-bridge](https://github.com/owgit/ai-collab-bridge).
