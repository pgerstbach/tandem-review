# Manual test: install and reviewer list

What `tests/run-tests.sh` cannot check: installing by hand as the README
says, discovery by the agents in new sessions, and real review rounds.

Paste the prompt below into a **new** Claude Code session, started in an
empty directory, not in the repository. Replace `<SRC>` with the path of
your working copy and `<BRANCH>` with the branch under test (`main` if
unsure). Most checks use a fake reviewer and cost no quota; step 6 sends two
real review rounds.

The prompt assumes the development layout: `~/.claude/skills/tandem-review`
and `~/.agents/skills/tandem-review` are links to `<SRC>`. It ends with the
commands to go back to it.

````text
Test the install and the reviewer list of the tandem-review skill on this machine. The source repository is <SRC>, the branch under test is <BRANCH>. Do not change anything in <SRC>: no commits, no branch switches, no pushes. Do not post anything to GitHub. Record every result as PASS or FAIL with the command and its relevant output. Stop and report if a step fails in a way that blocks the next ones.

Use a scratch directory for everything temporary (call it $W below):
  W=$(mktemp -d "${TMPDIR:-/tmp}/tr-test.XXXXXX")
If your shell does not keep variables between commands, repeat the variable settings in each command.

## 0. Save the current state
1. Show `ls -la ~/.claude/skills/tandem-review ~/.agents/skills/tandem-review` and their `readlink` targets. Both are expected to be symlinks to <SRC>.
2. Show the settings file, if there is one: `cat ~/.config/tandem-review/settings`. This test does not change it; step 7 checks that.
3. Record the state of <SRC>: `git -C <SRC> branch --show-current` and `git -C <SRC> status --short`. Steps 1 and 7 compare against it.

## 1. Uninstall manually (as the README describes it for this layout)
1. Remove the two links: `rm ~/.claude/skills/tandem-review ~/.agents/skills/tandem-review`. Use `rm` on the links only. Never `rm -r`, and never delete <SRC>.
2. Check: both paths are gone, and <SRC> still exists, unchanged (`git -C <SRC> status --short` shows the same as before).

## 2. Install the new way: the README commands by hand
1. Clone from the local repository and switch to the branch under test:
     git clone <SRC> ~/.agents/skills/tandem-review
     git -C ~/.agents/skills/tandem-review switch <BRANCH>
2. Read the "Install" section of ~/.agents/skills/tandem-review/README.md and run its Claude Code line exactly as written.
3. Check: `~/.claude/skills/tandem-review` is a link to the clone, and the clone is a real directory, not a link.
4. Run the test suite in the clone: `tests/run-tests.sh` must end with "0 failed".

## 3. The installer with the new layout
1. Remove only the Claude link: `rm ~/.claude/skills/tandem-review`.
2. Run `~/.agents/skills/tandem-review/scripts/install.sh` and press Enter at every question (defaults). Use `printf '\n\n\n' | …` if you cannot type interactively.
3. Expect:
   - exit code 0
   - "Installed: …/.claude/skills/tandem-review"
   - no question about Codex (the clone in ~/.agents/skills is already the Codex install)
   - no attribution question, and no settings file written by the installer
4. Run the installer a second time. Expect exit 0 and "Already installed" for both paths.

## 4. Discovery by the agents
These need new sessions. Ask the human to do them and report back, or run them yourself if you can start the CLIs non-interactively:
1. A new Claude Code session lists the tandem-review skill (for example via /skills, or by asking "which skills do you have?").
2. A new Codex session (`codex`) lists the tandem-review skill, read from ~/.agents/skills.

## 5. Reviewer list: selection with a fake reviewer (no quota)
These cases run with a scratch HOME, so neither your settings nor an inherited TANDEM_REVIEWERS can change the result, and your real settings are never edited. Make a throwaway repository with one uncommitted change, and a fake reviewer that prints a valid verdict:
     mkdir "$W/repo" && cd "$W/repo" && git init -q && echo a > a.txt && git add a.txt \
       && git -c user.name=t -c user.email=t@t commit -qm init && echo b >> a.txt
     printf '#!/bin/bash\ncat >/dev/null\nprintf "## Verdict\\nAPPROVE\\n\\n## Reason\\nfake\\n"\n' > "$W/fake" && chmod +x "$W/fake"
     R=~/.agents/skills/tandem-review/scripts/review.sh   # before HOME changes
     export HOME="$W/home" TANDEM_CLAUDE_CMD="$W/fake" TANDEM_CODEX_CMD="$W/fake"
     unset TANDEM_REVIEWERS
     mkdir -p "$HOME/.config/tandem-review"
The last stderr line contains `response=…-r<n>-<reviewer>.…`. Read the chosen reviewer from it.

| # | Command (in $W/repo) | Expected |
|---|---|---|
| a | `TANDEM_ROLE=claude $R auto` | exit 0, reviewer codex |
| b | `TANDEM_ROLE=codex $R auto` | exit 0, reviewer claude |
| c | `TANDEM_ROLE=agy $R auto` | exit 0, reviewer claude (default list) |
| d | `TANDEM_ROLE=agy TANDEM_REVIEWERS="codex claude" $R auto` | exit 0, reviewer codex |
| e | `TANDEM_ROLE=codex TANDEM_REVIEWERS="codex,claude" $R auto` | exit 0, reviewer claude (own entry skipped, commas work) |
| f | `echo 'reviewers=codex claude' > "$HOME/.config/tandem-review/settings"`, then `TANDEM_ROLE=agy $R auto` | exit 0, reviewer codex |
| g | with f still in place: `TANDEM_ROLE=agy TANDEM_REVIEWERS=claude $R auto` | exit 0, reviewer claude (env wins over settings) |
| h | with f still in place: `printf 'reviewers=claude\n' > .tandem-review; TANDEM_ROLE=agy $R auto` | exit 0, reviewer codex (.tandem-review ignored); then `rm .tandem-review` |
| i | `TANDEM_ROLE=agy TANDEM_REVIEWERS="codex claude" TANDEM_CODEX_CMD=/nonexistent $R auto` | exit 2, "not found in PATH", no fallback to claude |
| j | `TANDEM_ROLE=claude TANDEM_REVIEWERS=claude $R auto` | exit 2, error names TANDEM_REVIEWERS |
| k | `TANDEM_ROLE=agy TANDEM_REVIEWERS="gemini claude" $R auto` | exit 1, "unknown reviewer 'gemini'" |
| l | `env -u TANDEM_ROLE -u CLAUDECODE $R auto` (run from a plain shell outside the agent if your environment sets Codex variables) | exit 2, "cannot tell which agent you are" |
| m | `TANDEM_ROLE=agy $R codex` | exit 0, reviewer codex (explicit target wins) |

Afterwards go back to your real home: `export HOME=<your home directory>` (the real CLIs in step 6 need their logins).

## 6. Reviewer list: two real rounds (uses quota, a tiny diff only)
`unset TANDEM_CLAUDE_CMD TANDEM_CODEX_CMD`, and check that HOME is your real home again. In $W/repo, with the one-line change from step 5:
1. `SUMMARY="test change" TANDEM_ROLE=agy TANDEM_REVIEWERS=claude $R auto`: a real Claude review. Expect a valid verdict (exit 0, 10, 20, or 30 if the reviewer asks a question; report the question) and reviewer claude in the status line.
2. `SUMMARY="test change" TANDEM_ROLE=agy TANDEM_REVIEWERS=codex $R auto`: a real Codex review. Same expectations, reviewer codex.
On a login or usage-limit error, stop and report it. Do not retry.

## 7. Clean up and restore
1. `cat ~/.config/tandem-review/settings`: it should match step 0.
2. Leave the new install (the clone in ~/.agents/skills plus the Claude link) in place. In the report, give the commands to go back to the development layout:
     rm ~/.claude/skills/tandem-review
     # moved aside, not deleted: delete it yourself once nothing in it is needed
     mv ~/.agents/skills/tandem-review ~/tandem-review-test-clone.$(date +%Y%m%d%H%M%S)
     ln -s <SRC> ~/.claude/skills/tandem-review
     ln -s <SRC> ~/.agents/skills/tandem-review
   Run these only if the human asks.
3. `rm -rf "$W"`.
4. Confirm <SRC> is unchanged: same branch as before, same `git status --short`.

## Report
- A table of every step: PASS or FAIL, plus the output for each FAIL.
- Anything in the README install section that was unclear or did not match what happened.
- What you could not test (for example, discovery in a new session), and why.
````
