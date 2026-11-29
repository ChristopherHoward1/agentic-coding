# Statusline: the in-flight unit, its stage, the last gate result and the session cost

**Slug:** statusline · **Date:** 2026-11-29 · **Status:** implemented

## Goal

The Owner asked for this on 2026-11-29. It is #2 on the harness-ideas backlog, a personal-use addition made on the Owner's call even though the roadmap is frozen.

Today, finding out where a unit stands means running `harness state <slug>` by hand, and nothing records whether the gate last passed. `harness statusline` prints one line for Claude Code's `statusLine` command: the in-flight unit, its stage and next action, the last gate result on the unit's branch, and the session's cost so far.

Done means that with `statusLine` pointed at `harness statusline`, the primary checkout shows a line like this:

```
statusline · review · next: /3-review · gate pass · $1.84
```

The line stays fast (it runs only `harness state` and a few git reads), always exits 0, and prints nothing alarming outside a harness project.

## Approach

- **`harness/scripts/gate.sh`** records its result just before it exits.
  - **Which exits record:** the final `exit $fail` and the required-tool preflight failure (`FAIL`). The two early `cd` failures write nothing.
  - **When the facts are captured:** at the start, right after `cd "$PROJECT_ROOT"`, so files the gate's own checks or hooks leave behind (for example `__pycache__/`) never make the record dirty. Three values are captured there, and the result is written with them at exit:
    - the current branch;
    - the HEAD SHA;
    - the common-dir path, which is relative and so valid only from that directory.
  - **What it writes:** `PASS|FAIL <HEAD sha> clean|dirty` into `<common-dir>/harness-gate-<branch>`, with each `/` in the branch name replaced by `_`. `dirty` means that at the start, `git --no-optional-locks status --porcelain -- ':/' ':(exclude,top)work'` printed anything. Uncommitted files under `work/` don't count, matching the gate-field rule below. `:/` keeps the pathspec correct when the gate runs from a registry subfolder, and `--no-optional-locks` keeps the capture from taking the index lock.
  - **When it skips:** on a detached HEAD or an unborn HEAD (no commits yet).
  - **Builtins only:** the write uses `printf` and a redirect, never `mkdir` or `mv`, because gate fixtures run with only `bash`, `git` and `awk` on `PATH`.
  - **It never affects the gate:** a failed write (for example, codex's sandbox can't write the common dir) is silent and doesn't change the exit code or the output.
  - **Where the file lives:** inside `.git`, so the tree stays clean, and linked worktrees share it through the common dir, so the primary checkout can read a unit worktree's result.
- **`harness/scripts/statusline.sh`** (new), run as `harness statusline`:
  1. **Input.** Reads Claude Code's status JSON from stdin. A terminal stdin (`[ -t 0 ]`) is treated as empty, so running it by hand never blocks. If `jq` is present, it takes `.workspace.current_dir` (falling back to `$PWD`) and `.cost.total_cost_usd`. Without `jq`, or with JSON it can't parse, it uses `$PWD` and shows no cost.
  2. **Harness project.** A directory counts as a harness project only when all of these hold:
     - it is in repo mode;
     - it is the primary checkout (`GIT_ROOT == PRIMARY_ROOT`);
     - the git toplevel has a `work/` directory, or a `config.yaml` with a top-level `profile:` line.

     Anything else gets no unit field, so the line is only the cost: any other git repo, any linked worktree, any registry-mode project (see Not doing), and anywhere outside git. This matters because `statusLine` applies to every repo the Owner opens. Linked worktrees are left out because interactive sessions run in the primary checkout and implementers run headless. That also avoids `state.sh` giving a different answer from inside a worktree, where `STATE_DIR` is the worktree's own top folder.
  3. **Which units:** the `work/*/plan.md` files that exist but aren't tracked at `HEAD` (`git cat-file -e HEAD:work/<slug>/plan.md` fails). This is the rule `night.sh` uses.
  4. **Per unit.** It runs `bash "$HERE/state.sh" <slug>`. A failure gives `<slug> · state unknown`.
  5. **Gate field.** It reads `harness-gate-wt_<slug>`. A record is current when both hold:
     - it is `clean`;
     - `git diff --quiet <sha> wt/<slug> -- ':/' ':(exclude,top)work'` exits 0, so nothing outside `work/` differs between the gated tree and the branch.

     Any non-zero exit means `stale`: 1 for a difference, 128 for an unreachable SHA. No ancestor check is needed. A restack brings the parent's changes into the diff, which makes the record stale. A rewrite that leaves the code identical correctly stays current.

     This matters because the loop keeps committing to `wt/<slug>` after a gate run: `sync-artifacts`, review verdicts and deferrals all add commits that touch only `work/`. The field is then:
     - `gate pass` or `gate fail` for a current record;
     - `gate stale` for any other record;
     - `gate none` when there's no record.
  6. **Output.** Always exactly one line, with fields joined by ` · `:
     - **One unit:** `<slug> · <stage> · next: <next_action> · <gate>`. The `next:` field is dropped when `next_action` is `run harness gate` and the gate field is `gate pass`. This is because `state.sh` doesn't read gate results, and it is listed below as not to be touched.
     - **Several:** `<slug> <stage>` for each, comma-separated, with no next action or gate.
     - **None, in a harness project:** `no unit in flight`.
     - **Not a harness project** (as defined in step 2): no unit field.
     - **Cost**, when known, ends the line as `$<two decimals>`.

     The script always exits 0, and stderr goes to `/dev/null`. `resolve_project`, and any other sourced helper that can `exit`, runs only inside a subshell or command substitution, so a registry error can't end the script before it prints its line.
- **Not doing:**
  - **Registry-mode unit discovery.** Every plan in a registry state dir is untracked, so "not tracked at `HEAD`" can't separate in-flight units from shipped ones, and running `state` over every old unit would be slow. A registry branch never carries the plan either. So registry mode shows only the cost, everywhere.
  - **Hook leftovers outside `.gitignore`.** The start-of-run capture keeps one run's leftovers out of that run's own record. If a hook leaves files the tree doesn't ignore, though, the next run starts dirty and records `dirty`, by design. Fix that in `.gitignore`, not in the gate.
  - **Known false gate states.** Both of these are cosmetic:
    - The release commit touches `VERSION` and `CHANGELOG.md`, outside `work/`, so a unit at the release stage shows `gate stale` even though `release.sh` just gated it.
    - `fan-exec adopt` moves `wt/<slug>` to a sample's SHA, which was gated as `wt/<slug>-fan-<k>`, so it shows `gate none` until the next gate run.
  - **Colors.**
  - **Cleaning up gate records.** Each branch gets one small file in the common dir, and the files are never removed.
  - **Teaching `state.sh` to read gate results.** That's a possible follow-up, now that a record exists.
  - **A cache.** `harness state` takes about 80ms here.
  - **Editing `~/.claude/settings.json`.** `harness install` stays unchanged. The README shows the `statusLine` snippet. This machine's existing `statusLine` is a third-party wrapper, so the orchestrator wires it up with the Owner after release.

## Footprint

Files to modify:
- `harness/scripts/statusline.sh` (new)
- `harness/scripts/gate.sh` (the result record only)
- `harness/tests/test-scripts.sh`
- `README.md`:
  - a `statusline.sh` line in the Layout block;
  - `jq` in Requirements, as optional for the statusline's cost and directory;
  - a short "Statusline (opt-in)" section with the `settings.json` snippet `"statusLine": {"type": "command", "command": "harness statusline"}`.
- `ARCHI.md` (targeted branch edit; Decision 2026-09-01):
  - add a `statusline.sh` line;
  - describe the gate's result record;
  - update both places that say the gate result is out of scope for `state` (the Layout `state.sh` text and the Entry points `harness state` line), so they point at the new record.
- `PLAN.md` (orchestrator: this unit's Now line)

Files NOT to touch:
- `harness/scripts/state.sh`
- `harness/scripts/install.sh`
- `harness/skills/*`

## Acceptance criteria

The hermetic tests live in `harness/tests/test-scripts.sh`. They use temporary git repos and canned JSON, and never touch the real `~/.claude`.

- [ ] **Gate record:**
  - A passing gate on branch `wt/x` with a clean tree writes `PASS <sha> clean` to `<common-dir>/harness-gate-wt_x`.
  - A failing gate writes `FAIL <sha> clean`.
  - A gate run with an uncommitted change writes `dirty`.
  - A gate run from a linked worktree writes into the primary's common dir.
  - A detached HEAD writes nothing, and so does an unborn HEAD.
  - A required-tool preflight failure (`GATE_REQUIRED_TOOLS=missingtool`, as in the existing fixture) writes `FAIL <sha> clean`.
  - A gate hook that creates an untracked file still records `clean`.
  - An uncommitted file under `work/x/` still records `clean`.
  - **Unwritable common dir:** `<common-dir>/harness-gate-wt_x` is made a directory, so the write fails. The test compares that run with a baseline run on the same fixture: the exit code and the combined `2>&1` output are identical, with no extra stderr.
- [ ] **One unit:** a repo-mode primary has one untracked approved plan `u`, a `wt/u` worktree, `work/u/review-round` present in the primary checkout (so `next_action` is `/3-review`), and a clean `PASS` record that matches `wt/u`. For `{"workspace":{"current_dir":"<repo>"},"cost":{"total_cost_usd":1.234}}` it prints exactly `u · review · next: /3-review · gate pass · $1.23`.
- [ ] **Gate states:** with the same fixture:
  - a `FAIL` record gives `gate fail`;
  - a `PASS` record followed only by a commit under `work/u/` still gives `gate pass`, and a `FAIL` record followed the same way still gives `gate fail`;
  - a record followed by a commit outside `work/` gives `gate stale`;
  - a record whose SHA doesn't exist in the repo gives `gate stale`;
  - a `dirty` record gives `gate stale`;
  - no record gives `gate none`.
- [ ] **Next-action suppression:** a review-stage unit with `next_action: run harness gate` and a current `PASS` record prints `u · review · gate pass`, with no `next:` field. With a `FAIL` record it keeps `next: run harness gate`.
- [ ] **Unit discovery:**
  - Run from a linked worktree, whether `wt/u` or `wt/retro-x`, it prints only the cost.
  - A plan tracked at `HEAD` in the primary isn't shown.
  - Two untracked plans give `a <stage>, b <stage>`.
  - No candidates give `no unit in flight`.
  - A registry-mode primary shows no unit field.
  - A plain git repo with no `work/` and no `profile:` in `config.yaml` prints only the cost.
- [ ] **Degraded input:** each of these exits 0 and prints exactly one line:
  - no `jq` on `PATH`: no cost field, and the unit is resolved from `$PWD`. This machine's `jq` is `/usr/bin/jq`, next to `git`, so the case builds a bin folder of links that leaves `jq` out, the way `setup_gate_fixture` builds `GATE_BIN`. The folder holds every tool `statusline.sh` and `state.sh` call. The cases that assert a cost need `jq`, which is new to the suite: it is installed locally and on the CI runner;
  - invalid JSON;
  - empty stdin;
  - a `current_dir` outside any git repo: the line is only the cost;
  - two registry entries pointing at the same root, which makes `resolve_project` exit 2: the line is only the cost;
  - a `state.sh` failure for a candidate: `<slug> · state unknown`.
- [ ] **Mutations** (Decision 2026-08-28): each mutation below, confirmed to have landed, turns the named case red.
  - Detached-HEAD skip removed: the detached-HEAD case fails.
  - Silent write failure removed (the write error reaches the exit code or the output): the unwritable case fails.
  - The clean/dirty field forced to `clean`: the dirty-record case fails.
  - The `work` exclusion dropped from the dirty capture: the uncommitted-`work/` case fails.
  - The non-`work/` diff check removed: the outside-`work/` commit case fails.
  - `resolve_project` called outside a subshell: the duplicate-registry case fails.
  - The primary-checkout rule removed: the linked-worktree case fails.
  - The untracked-at-`HEAD` filter removed: the tracked-plan case fails.
  - The `next:` suppression removed: the suppression case fails.
  - The start-of-run capture moved to exit time: the untracked-hook-file case fails.
  - The harness-project test removed: the plain-repo case fails.
- [ ] **Terminal stdin:** `statusline.sh` skips reading stdin when `[ -t 0 ]` is true. This is checked by reading the diff. The guard matters only when the command is run by hand (Claude Code always pipes stdin), and testing it needs a pty, which may not open inside codex's sandbox.
- [ ] **README** names `statusline.sh` in Layout, lists `jq` as optional under Requirements, and shows the snippet. Diff inspection.
- [ ] **Gate:** `harness gate` passes, including shellcheck on `statusline.sh`.

## Release

Release note: `harness statusline` prints the in-flight unit, its stage and next action, the last gate result on its branch, and the session cost for Claude Code's `statusLine`. `harness gate` now records its result in the git common dir.

## Demonstration

Run real changed behavior on real inputs, not test fixtures; write only under `mktemp -d`. Use `None: <reason>` only for units with no runnable behavior.
The block runs under `bash -e`; show expected failures with `cmd || echo "exit=$?"`.
To capture output and status, use `rc=0; out=$(cmd) || rc=$?`.
Use `[ ]` / `test` for mid-block checks, or `[[ ... ]] || exit 1`: Bash 3.2 does not stop on mid-block `[[ ]]` failures.

```sh
H="$PWD/harness/bin/harness"
real=$(git worktree list --porcelain | awk 'NR == 1 {print substr($0, 10)}')
printf '{"workspace":{"current_dir":"%s"}}' "$real" | bash "$H" statusline
tmp=$(mktemp -d)
export HARNESS_HOME="$tmp/home"
export GIT_AUTHOR_NAME=demo GIT_AUTHOR_EMAIL=demo@example.invalid
export GIT_COMMITTER_NAME=demo GIT_COMMITTER_EMAIL=demo@example.invalid
git init -q --bare "$tmp/origin.git"
git init -qb main "$tmp/repo"
cd "$tmp/repo"
git remote add origin "$tmp/origin.git"
printf 'worktrees:\n  dir: %s/wts\n' "$tmp" > config.yaml
git add config.yaml && git commit -q -m init && git push -q -u origin main
mkdir -p work/demo-unit
printf '# Demo\n\n**Slug:** demo-unit · **Date:** 2026-11-29 · **Status:** approved\n\nPlan verdict: APPROVE\n' > work/demo-unit/plan.md
json=$(printf '{"workspace":{"current_dir":"%s"},"cost":{"total_cost_usd":0.4213}}' "$tmp/repo")
before=$(printf '%s' "$json" | bash "$H" statusline)
echo "before: $before"
wt=$(bash "$H" worktree add demo-unit | tail -n 1)
(cd "$wt" && bash "$H" gate >/dev/null)
after=$(printf '%s' "$json" | bash "$H" statusline)
echo "after:  $after"
printf 'notes\n' > work/demo-unit/notes.md
bash "$H" worktree sync-artifacts demo-unit >/dev/null
synced=$(printf '%s' "$json" | bash "$H" statusline)
echo "synced: $synced"
printf 'code\n' > "$wt/code.txt"
git -C "$wt" add code.txt && git -C "$wt" commit -q -m code
stale=$(printf '%s' "$json" | bash "$H" statusline)
echo "stale:  $stale"
case "$before" in "demo-unit · implement · next: /2-implement · gate none · \$0.42") ;; *) exit 1 ;; esac
[ "$after" = "demo-unit · review · gate pass · \$0.42" ]
[ "$synced" = "demo-unit · review · gate pass · \$0.42" ]
case "$stale" in "demo-unit · review · "*"gate stale · \$0.42") ;; *) exit 1 ;; esac
printf 'not json' | bash "$H" statusline; echo " exit=$?"
git status --porcelain
```
Expected:
- The first line is this repo's real status line, read from the primary checkout. It is printed but not asserted.
- `before:` shows `demo-unit · implement · next: /2-implement · gate none · $0.42`.
- After a real gate run in the unit's worktree, `after:` shows `demo-unit · review · gate pass · $0.42`. `state.sh` reports `next_action: run harness gate` here, so the `next:` field is dropped.
- After a `sync-artifacts` commit that touches only `work/`, `synced:` still shows `gate pass`.
- After a code commit in the worktree, `stale:` shows `gate stale`.
- Invalid JSON still prints a line and `exit=0`.
- `git status` shows only `?? work/`.

## Review

Round 1 (plan-reviewer): REVISE, with 8 findings. All were applied:
- A gate record stays current across commits that touch only `work/`, based on an ancestor check and a diff outside `work/`, so `sync-artifacts` and the review commits don't make it `stale`.
- The demo now covers `sync-artifacts`, then a code commit (`stale`), with exact assertions.
- The preflight failure records `FAIL`, and the `cd` failures write nothing.
- The guards to mutate are named, each with its case.
- `next:` is dropped when `state.sh` says `run harness gate` and the gate passed.
- A terminal stdin counts as empty.
- Other linked worktrees print `no unit in flight`.
- Both ARCHI "gate result out of scope" mentions are in the footprint, and leftover records are listed under Not doing.

Round 2 (plan-reviewer): REVISE, with 5 spec gaps and 3 minor findings. All were applied:
- "Harness project" is defined (repo mode with `work/` or a `profile:` line), and a plain repo shows only the cost.
- Registry mode shows only the cost everywhere, since its branches never carry plans.
- The One-unit fixture has `review-round`, so the line keeps `next: /3-review`.
- The gate captures its facts (branch, SHA, clean/dirty, common dir) at the start and skips an unborn HEAD, with a case for an untracked file left by a hook.
- The terminal-stdin case runs under `script` with a platform split and a 2s poll.
- The unwritable case compares `2>&1` output against a baseline run.
- Discovery uses `night.sh`'s `git cat-file -e HEAD:` test.
- The release-commit `stale` and the fan-adopt `none` are listed as known false states.
- The demo prints this repo's real line first.

Round 3 (plan-reviewer): REVISE, with 4 findings and 1 minor. All were applied:
- The terminal-stdin case keeps the pty's input open with a `sleep 5 |` pipe, since a `/dev/null` stdin passes even with the guard removed, and it matches output by substring.
- The dirty capture excludes `work/` with `:/`-anchored pathspecs and `--no-optional-locks`, so an uncommitted `deferrals.md` doesn't make the record stale.
- The ancestor check is dropped, since the non-`work/` diff alone decides, and exits 1 or 128 mean stale.
- `resolve_project` runs only in a subshell, with a duplicate-registry case.
- Hook leftovers outside `.gitignore` are listed under Not doing.

Round 4 (plan-reviewer): APPROVE, with 6 non-blocking findings. All were applied:
- Units are shown only in the primary checkout, and linked worktrees show only the cost. This takes the reviewer's optional simplification. It also removes the mismatch where `state.sh` gives a different answer inside a worktree, where `STATE_DIR` is the worktree's own top folder.
- The One-unit fixture puts `review-round` in the primary checkout.
- The no-`jq` case builds a bin folder of links, and `jq` is noted as new to the suite.
- README Requirements lists `jq` as optional.
- The terminal-stdin test and its mutation are dropped. The `[ -t 0 ]` guard is checked by reading the diff.

Plan verdict: APPROVE

Code review round 1: Claude APPROVE, Codex REQUEST CHANGES.
- HIGH (codex): the tests needed `jq`. Fixed: cost cases skip without `jq`, and the no-`jq` case still runs.
- MEDIUM (Claude): the detached-HEAD skip wasn't pinned. Fixed: the detached and unborn cases assert that no record exists.
- LOW (Claude): the cost printf followed the locale. Fixed with `LC_ALL=C`.

Code review round 2: both APPROVE. Every changed guard was mutation-pinned, and a suite run without `jq` passed. LOWs for awareness:
- the file-wide shellcheck disable at the top of the suite;
- skip lines ignore `TEST_FILTER` and don't add to the skip count;
- without `jq`, the cost cases skip rather than run without the cost;
- the locale case skips where `de_DE.UTF-8` is missing;
- the README `jq` bullet has a blank line before it;
- a statusline refresh can catch the record mid-rewrite and briefly show `stale`.
Code-review verdict: APPROVE
Codex-review verdict: APPROVE
