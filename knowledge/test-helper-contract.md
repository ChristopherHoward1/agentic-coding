# tests/test-scripts.sh — helper contract

Cited when writing or reviewing cases in `tests/test-scripts.sh`. Not hot context.

Written after `ds-hygiene-hook` (v2026.8.9) re-derived this three times — once while
planning, twice under code review — at roughly a review round each.

## What each helper actually asserts

| Helper | Exit code | stdout | stderr |
|---|---|---|---|
| `check` | must be 0 | discarded | discarded |
| `check_fails` | must be non-zero | discarded | discarded |
| `check_exit <desc> <code> <substr>` | must equal `<code>` | discarded | grepped for `<substr>` |

Three consequences that have each cost a round:

1. **A script under test must write diagnostics to stderr** if a case wants to assert the
   message. `check_exit` greps stderr only. `gate.sh` captures both streams, so writing to
   stderr costs nothing in implementer feedback.
2. **There is no absence assertion.** `check_exit` proves a substring is present, never that
   one is missing. Asserting "X is not flagged" needs an inline `bash -c`:

       check "desc" bash -c 'out=$(bash hook 2>&1); ! grep -q needle <<<"$out"'

3. **There is no emptiness assertion, and `$(...)` discards exit status.** This shape is a
   trap — it passes for a command that exits 1 silently:

       check "desc" bash -c '[ -z "$(cmd 2>&1 >/dev/null)" ]'          # status ignored

   Capture both when the criterion names both:

       check "desc" bash -c 'err=$(cmd 2>&1 >/dev/null); s=$?; [[ $s -eq 0 && -z "$err" ]]'

## A green suite is not a real suite

Every vacuous test found in this repo has passed the gate. The gate cannot distinguish a
test that proves something from one that cannot fail.

Before trusting a case that asserts a guard exists, delete the guard and re-run. If the
suite stays green, the case is decoration. Three cases in `ds-hygiene-hook` failed this and
were caught only by reviewers doing it by hand.

Common vacuity: a fixture that violates two checks at once, asserted with a single non-zero
exit. The assertion cannot tell which check fired, so it survives the deletion of either.
Give each guard a fixture that violates **only** the thing that guard controls.

A second vacuity shape, from `gate-tool-preflight` (v2026.8.10): a fixture too impoverished to
exhibit the behaviour at all. The case asserted the gate's preflight aborts *before* running
checks, by grepping for absence of the `▶` run marker — but the fixture had no runnable tool,
so no implementation could ever print one. Deleting the abort left the suite green. When
asserting that something does **not** appear, first confirm the fixture can produce it.

## The suite runs *inside* the gate, so environment hermeticity is bidirectional

`scripts/gate.d/test-scripts.sh` runs this suite as a gate hook, so `harness gate`
executes the suite, which executes fixture gates. Any variable `gate.sh` reads therefore
flows in both directions, and both cost a review round in `gate-tool-preflight`:

- **Outbound:** a case that `export`s such a variable leaks it into the nested gate run and
  into every later case. Set it per-command instead — `VAR=x bash -c '…'`.
- **Inbound:** a value already in the environment reaches the hook and then every fixture.
  `GATE_REQUIRED_TOOLS=shellcheck harness gate` failed 8 of 15 new cases this way —
  nothing was broken; the inherited requirement aborted each fixture gate before it could
  run, because fixtures deliberately use a restricted `PATH`.

Neutralise the inbound direction once, structurally, next to the suite's `cd "$ROOT"` rather
than immediately above the affected block — a guard that works only because of where it sits
is silently lost by the next case added above it:

    unset GATE_REQUIRED_TOOLS   # the suite runs nested inside gate.sh; see above

Check both directions when adding a variable `gate.sh` reads: `grep -n export tests/test-scripts.sh`
for outbound, and one full-suite run with the variable set for inbound.

## Proving cross-platform behaviour on one platform

The gate runs on whichever platform invoked it, so a portability bug can sit behind a fully
green suite. `ds-hygiene-hook` shipped a `stat` probe to review that worked on macOS and
silently disabled its check on every Linux box.

Where behaviour branches on a tool's platform variant, stub the other variant on `PATH` and
run against it, rather than reasoning about the flags:

    # GNU-shaped stat: -c succeeds, -f fails
    printf '#!/bin/sh\ncase "$1" in -c) echo 21;; *) exit 1;; esac\n' >"$stub/stat"
    chmod +x "$stub/stat"
    PATH="$stub:$PATH" bash scripts/gate.d/the-hook.sh

Note the failure that made this necessary: GNU `stat -f %z` does **not** fail. `-f` is
`--file-system` there, an unrecognised directive prints `?` and exits 0. Probes of the form
"try the BSD flag, fall back if it fails" are therefore inverted; order the GNU form first
and fall back to the BSD one, which does exit non-zero on an unknown flag.

## Adding a script, or a file that scripts source

The suite builds fixtures by copying individual scripts, so a change to how scripts find each
other breaks fixtures in ways the plan doesn't predict. Plan review for `harness-registry`
raised all three of these in its first two rounds, at a cost of two of its three rounds:

- **Stripped `PATH`.** Gate fixtures run `gate.sh` with only `bash`, `git` and `awk` on `PATH`.
  Code that `gate.sh` runs, or sources, cannot use `dirname`, `basename`, `sed`, `head` or
  `realpath`. Use parameter expansion such as `${BASH_SOURCE[0]%/*}` (with a no-slash fallback)
  and `cd -P`/`pwd`.
- **Per-script copies.** Fixtures copy `scripts/<name>.sh` one at a time, and one copies
  `worktree.sh` to the repo root as `wt.sh`. A new sibling or sourced file must be copied into
  every such fixture, at the matching relative path, before the fixture's first commit, so
  porcelain comparisons stay clean.
- **Literal pins.** Static greps in the suite pin exact strings in skills, agents and scripts,
  for example `work/<slug>/review-round` and `git show "main:config.yaml"`. Before rewording a
  path or command in prose or in a script, grep the suite for that literal.

## `bash -e` does not catch a failing `[[ ]]` on macOS

macOS `/bin/bash` is 3.2.57. There, a failing `[[ ... ]]` that is not the last command of a
function or `-c` body does not trigger `set -e`; execution continues. Bash 4.1+ (CI's Linux)
does stop. So a case like this can never fail locally:

    check "desc" bash -e -c 'out=$(cmd); [[ $out == wt/p ]]; other_cmd'   # inert on 3.2

Give every non-final test command an explicit exit: `[[ ... ]] || return 1` inside a function,
`|| exit 1` at the top level of the body. `stacked-units` (v2026.10.9) sent nine such
checks to review. The implementer's five mutations each still failed a case, so the evidence
looked complete; the reviewer's mutations of mid-body checks passed. Mutate a mid-body check too.

The same applies with no `-e` at all. In a subshell or function without errexit, only the last command's status counts.
Appending a step after an assertion that used to be last makes that assertion inert. In `release-friction-fixes`
(v2026.11.12), a followup added an `if` after the install message `grep`, and a message mutation then passed 9/0. When a
followup edits a test body, re-run that test's mutations; the first round's evidence no longer covers it.

## Advance a fixture's origin from a separate clone

To make origin move while the work repo's `refs/remotes/origin/<b>` stays stale (a "pushed but not fetched" case), push from a **separate clone** of the bare origin. Do not push from the work repo or one of its worktrees, even by URL. Git 2.56, on CI's Ubuntu, updates the local tracking ref on a push to a URL that matches a configured remote's URL; local git 2.47 doesn't. So the case passes locally and fails only on CI:

    git clone -q "$REG/origin.git" "$REG/other"
    git -C "$REG/other" fetch -q "$WT" HEAD
    git -C "$REG/other" push -q origin "$sha":main

`pr-release` (v2026.11.5) lost a release-PR CI run, a traced debug PR and a dropped release commit to this.

## Testing a signal handler

A case that signals a script under test and waits for it can race. Plan review for `night-queue-followups` (v2026.11.10) found four such races in a round. Each one either fails the case for no reason or lets a mutation pass:

- **Order the stub's setup so the readiness file comes last.** The test signals as soon as the stub's PID file appears. Set the stub's trap first, then fork any long `sleep`, then write the PID file. Otherwise the signal can land before the trap is set, or before the child exists, leaving it orphaned. Any action the case later checks for (a push, a `set-url`) must also finish before the PID file is written.
- **The stub's cleanup must ignore the signal.** `timeout` sends the signal to the whole process group, both GNU (CI) and BSD (macOS). A stub handler that runs `sleep 2; git tag x` gets its `sleep` killed at once unless the handler begins with `trap "" TERM`. Then the "no wait" mutation can race to a pass.
- **Bound the wait, and clean up on a miss with KILL.** Poll for the script to exit, about 10s against a 600s stub. On a miss, send `kill -KILL` to the script (its handler may ignore TERM), `pkill -KILL -P` to the stub's children, and `kill -KILL` to the stub, then fail. Never let a case wait out the stub.
- **Leftover processes have to be checked outside codex's sandbox.** It denies `ps` and `pgrep`, and its mutation runs left two `sleep 600` orphans. Have the orchestrator run `pgrep -fl 'sleep 600'` after dispatch, and leave the inventory criterion to the Claude reviewer.

## An optional tool must not become a gate requirement

`harness gate` runs this suite, so a case that needs an optional tool makes that tool required for every gate run. In `statusline` (v2026.11.11), codex's round-1 HIGH caught 21 cost cases that needed `jq`, which the README calls optional. Cases that need an optional tool skip when it is missing. Exactly one case removes the tool on purpose: it builds a bin folder of links that leaves the tool out, the way `setup_gate_fixture` builds `GATE_BIN`. Editing `PATH` isn't enough on macOS, where `/usr/bin` holds `jq` alongside `git`.
