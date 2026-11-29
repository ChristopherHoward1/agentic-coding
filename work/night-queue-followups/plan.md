# Night queue follow-ups: unreached units, interrupt fact checks, pinned interrupt test

**Slug:** night-queue-followups · **Date:** 2026-11-29 · **Status:** implemented

## Goal

`night-queue` (v2026.11.9) shipped with three deferred MEDIUMs and five round-3 LOWs (`work/night-queue/deferrals.md`, `work/night-queue/plan.md` → Review). This unit closes them:

- An aborted run says nothing about the units it never reached.
- An interrupt skips the post-session remote and tag checks.
- The `night interrupt` test doesn't pin the kill or the background `wait`.
- The LOWs: an unpinned handler `wait`, skipped units missing from the counts, `pushInsteadOf` covering only `git@github.com:`, a stray comment edit on `test_install`, and a signal window before `timeout_pid` is set.

Done means every requested slug gets exactly one line in the digest and summary, however the night ends. An interrupted unit's line reports any remote change or release attempt the session made. Removing the handler's kill or its wait, or running `timeout` in the foreground, fails the suite.

The fourth deferral (the real-session check) stays with the Owner's first real night. It is out of scope here.

## Approach

All of the behavior change is in `harness/scripts/night.sh`.

1. **Every slug gets a line.** Store the slug list in an array at the top. When `abort` runs, it writes one line for each slug that doesn't have one yet:
   - The in-flight unit, meaning its session started but it wasn't classified, gets `<slug>: needs attention (not classified)`. For example, the post-session remote snapshot failed.
   - Every slug after it gets `<slug>: not run`.
   - This covers a sync failure (every slug `not run`), a precheck abort before unit *i* (*i* onward `not run`), and `remote changed` (that unit keeps its line, the rest are `not run`).
   - **In flight** means one thing: the marker is set on the line just before the `timeout … &` launch, after both snapshots have succeeded, and cleared once the unit's line is written. A `remote snapshot failed` or `tag snapshot failed` abort before launch therefore gives that unit `not run`.
   - Every path that writes a unit's line clears the in-flight marker before calling `abort`, so `abort` never adds a second line for that slug. That covers `remote changed` on the normal path and every `interrupted…` line in the handler.
   - `abort` starts with `trap '' INT TERM`, so a signal during a normal-path abort can't nest the handler and write a second `aborted:` line or duplicate slug lines.
2. **Summary counts.** Two lines join the existing three: `skipped: N` and `not run: N`. The existing count lines keep their text, so substring checks and notifiers don't break. Every `interrupted…` line and every `needs attention (not classified)` line adds to `needs attention`.
3. **Fact checks on interrupt.** The INT/TERM handler kills the session and waits for it, as it does now. Then, if a unit is in flight, it runs the same remote-snapshot, new-tag and `Release v` checks as the normal path. It writes one line, then aborts with `aborted: interrupted`:
   - `<slug>: interrupted` when the checks find nothing;
   - `<slug>: interrupted (remote changed)` or `<slug>: interrupted (release attempted)` when they find something;
   - `<slug>: interrupted (fact check failed)` when the after-snapshot fails.

   Unreached units get `not run` from step 1. To avoid two copies of the logic, the post-session checks become one function that both paths call.
4. **Close the signal window.** The handler kills the PIDs from `jobs -p` instead of `$timeout_pid`, so a signal that lands between the `&` and `timeout_pid=$!` still reaches the session. It reads them into an array and skips the kill when the array is empty: no SC2046, and no bare `kill`. The main loop keeps `wait "$!"`. The only background job night.sh starts is the session (verified with bash 5.3: `jobs -p` inside a trap handler lists the script's live background jobs).
5. **The handler's `trap '' INT TERM` stays, unpinned.** It stops re-entry when a second Ctrl-C lands mid-handler. A nested handler would end in the same abort, so no hermetic test can tell the two apart. This is recorded as a known residual rather than as a test that pins nothing. Two side effects:
   - The handler's `git ls-remote` children inherit the ignored signals, so if the network hangs during an interrupt, Ctrl-\ is the way out.
   - Ctrl-\ skips the EXIT trap, so the lock stays behind. The next run refuses and names the lock path, and the fix is to `rmdir` it.

   The Owner is present whenever an interrupt happens.
6. **`pushInsteadOf` for the three standard GitHub URL forms (scp, `ssh://git@`, `https://`).** In `config.yaml`, `night.command` goes to `GIT_CONFIG_COUNT=3`, adding `ssh://git@github.com/` and `https://github.com/` as further values of `url./nonexistent/no-push.pushInsteadOf`. I checked that git rewrites all three push URLs and leaves the fetch URLs alone. The skeleton's `command: ''` is unchanged.
7. **Tests** (`harness/tests/test-scripts.sh`, `night_case`):
   - **Shared interrupt harness.** The stub writes its PID file as its last setup step. The test sends TERM to night.sh once the PID file appears, then polls for up to 10s for night.sh to exit. If it hasn't exited by then, the test fails after cleaning up: `kill -KILL` night.sh (its handler ignores TERM), then `pkill -KILL -P` the stub PID and `kill -KILL` the stub, so a failing mutation run leaves no 600s processes behind. Every interrupt case asserts:
     - rc 1 and `aborted: interrupted`;
     - `b: not run`, `not run: 1` and `needs attention: 1`;
     - the stub PID is dead the moment night.sh exits;
     - no lock remains.
   - **`interrupt`, rewritten.** The stub runs, in this order:
     1. `trap 'trap "" TERM; sleep 2; git tag interrupted; exit 0' TERM`. The inner `trap ""` makes the `sleep 2` ignore the signal that `timeout` also sends to the process group.
     2. `sleep 600 &`.
     3. Write the PID file.
     4. `wait`.

     Forking before writing the PID file means no TERM can land before the `sleep 600` exists and leave it orphaned. The 2s sleep gives the no-wait mutation a margin over the handler's local snapshot and tag check.

     Asserted: `a: interrupted (release attempted)`. This needs both the handler's wait and the interrupt fact check.
   - **`interrupt-remote` (new).** The stub pushes a branch to origin, then writes its PID file, then runs `exec sleep 600`. Asserted: `a: interrupted (remote changed)`.
   - **`interrupt-snapshot-fail` (new).** The stub runs `git remote set-url origin "$tmp/missing.git"`, then writes its PID file, then runs `exec sleep 600`. Asserted: `a: interrupted (fact check failed)`.
   - **`snapshot-fail` (new, `a b`).** The stub runs `git remote set-url origin "$tmp/missing.git"`, so the post-session `snapshot_remotes` fails. Asserted:
     - rc 1 and `aborted: remote snapshot failed`;
     - `a: needs attention (not classified)` and `b: not run`;
     - `needs attention: 1`.
   - **The existing abort cases are extended.**
     - `remote` and `push-url` assert `b: not run`.
     - `sync-fail` asserts `a: not run`.
     - `dirty-after`, `branch-after` and `local-commit` assert `b: not run`.
     - `local-last` asserts that `a` appears once.
   - **`revalidate` is extended** to assert `skipped: 1`.
   - **The stray edit is reverted.** `test_install`'s shellcheck comment goes back to `# Invoked indirectly by check.`.

   The handoff cites `knowledge/test-helper-contract.md` (Decision 2026-11-26).
8. **Knowledge row.** `knowledge/unattended-sessions.md` line 15 says `pushInsteadOf` doesn't cover `https://` or `ssh://` URLs. After this unit, it covers both when they are listed. The row is reworded to say that each URL form needs its own value, and that this repo's `night.command` lists all three GitHub forms. Line 14 is updated to name all three.

Alternatives considered:
- Removing `trap ''`. Rejected: it would add a second fact-check pass on a double Ctrl-C and buy nothing.
- Wrapping the handler's `ls-remote` in `timeout`. Rejected: the Owner is present, and Ctrl-\ works.

## Footprint

Files to modify:
- `harness/scripts/night.sh`
- `harness/tests/test-scripts.sh`
- `config.yaml` (the `night.command` `GIT_CONFIG_*` values only)
- `knowledge/unattended-sessions.md` (the two `pushInsteadOf` rows only)
- `ARCHI.md` (a targeted branch edit to the `night.sh` line: it lists unreached units on abort and runs the fact checks on interrupt; Decision 2026-09-01)
- `PLAN.md` (orchestrator: this unit's Now line)

Files NOT to touch:
- `harness/scripts/lib/night-prompt.md`
- `harness/skeleton/config.yaml`
- `harness/scripts/state.sh`
- `harness/skills/*`

## Acceptance criteria

- [ ] **Unreached units:**
  - A `remote` abort with `a b` prints `a: remote changed` and `b: not run`, in both the digest and stdout.
  - `sync-fail` prints `a: not run`.
  - `dirty-after` and `branch-after` print `b: not run`.
  - `local-commit` prints `b: not run`.
  - `snapshot-fail` prints `a: needs attention (not classified)`, `b: not run` and `aborted: remote snapshot failed`.
  - In each of `remote`, `push-url`, `sync-fail`, `dirty-after`, `branch-after`, `local-commit`, `local-last`, `snapshot-fail` and the three interrupt cases, each requested slug appears exactly once in the digest (`grep -c '^<slug>: '` = 1).
- [ ] **Counts:**
  - The summary has `skipped: N` and `not run: N` lines.
  - `revalidate` shows `skipped: 1`.
  - The `remote` abort shows `not run: 1`.
  - `snapshot-fail` and all three interrupt cases show `needs attention: 1`.
- [ ] **Interrupt fact checks:**
  - `interrupt` prints `a: interrupted (release attempted)`.
  - `interrupt-remote` prints `a: interrupted (remote changed)`.
  - `interrupt-snapshot-fail` prints `a: interrupted (fact check failed)`.
  - All three print `b: not run`, exit 1 with `aborted: interrupted`, and leave no lock.
- [ ] **Interrupt pinned:**
  - All interrupt cases bound night.sh's exit at 10s after the signal, against a 600s stub.
  - A missed bound fails without hanging, and no stub, `timeout` or `sleep` process is left behind: after each mutation run, `pgrep -f 'sleep 600'` and `pgrep -P <stub pid>` return nothing.
  - The no-wait mutation depends on timing: it fails only if the handler's checks finish inside the stub's 2s sleep. If it passes on a slow machine, re-run it before accepting the result.
  - Each of these mutations, applied in a scratch copy and verified to have landed, fails `night interrupt` (Decision 2026-08-28):
    - the handler's `kill` line deleted;
    - the handler's `wait` deleted;
    - the session run in the foreground (no `&`);
    - the interrupt fact check skipped.

    The reviewer runs them.
- [ ] **Signal window:** the handler kills the PIDs from `jobs -p`, read into an array and skipped when empty, and `timeout_pid` is gone (diff inspection).
- [ ] **No nested abort:** `abort` begins with `trap '' INT TERM` (diff inspection).
- [ ] **Knowledge:** `knowledge/unattended-sessions.md` no longer says `pushInsteadOf` can't cover `https://` or `ssh://`.
- [ ] **`pushInsteadOf`:** with the `GIT_CONFIG_*` assignments taken from `config.yaml`'s `night.command`, `git remote get-url --push` rewrites a `git@github.com:`, an `ssh://git@github.com/` and an `https://github.com/` remote to `/nonexistent/no-push…`, and `get-url` (fetch) leaves all three alone. This is shown in the demonstration.
- [ ] **Revert:** `git diff v2026.11.8 -- harness/tests/test-scripts.sh` no longer touches `test_install`'s shellcheck comment line.
- [ ] **Gate:** `harness gate` passes, including shellcheck on `night.sh`.

## Release

Release note: `harness night` now gives every requested unit a line when a run aborts (`not run`, or `needs attention (not classified)` for a unit whose session ran). An interrupted unit gets the remote and tag checks, and the summary counts skipped and not-run units. The interrupt test now pins the kill and the wait, and `night.command` blocks pushes to the three standard GitHub URL forms (scp, `ssh://git@`, `https://`).

## Demonstration

Run real changed behavior on real inputs, not test fixtures; write only under `mktemp -d`. Use `None: <reason>` only for units with no runnable behavior.
The block runs under `bash -e`; show expected failures with `cmd || echo "exit=$?"`.
To capture output and status, use `rc=0; out=$(cmd) || rc=$?`.
Use `[ ]` / `test` for mid-block checks, or `[[ ... ]] || exit 1`: Bash 3.2 does not stop on mid-block `[[ ]]` failures.

```sh
H="$PWD/harness/bin/harness"
prefix=$(sed -n "s/^  command: '\(.*\) claude .*/\1/p" config.yaml)
tmp=$(mktemp -d)
export HARNESS_HOME="$tmp/home"
export GIT_AUTHOR_NAME=demo GIT_AUTHOR_EMAIL=demo@example.invalid
export GIT_COMMITTER_NAME=demo GIT_COMMITTER_EMAIL=demo@example.invalid
git init -q "$tmp/urls"
git -C "$tmp/urls" remote add scp git@github.com:o/r.git
git -C "$tmp/urls" remote add ssh ssh://git@github.com/o/r.git
git -C "$tmp/urls" remote add https https://github.com/o/r.git
for r in scp ssh https; do
  push=$(bash -c "$prefix git -C '$tmp/urls' remote get-url --push $r")
  fetch=$(bash -c "$prefix git -C '$tmp/urls' remote get-url $r")
  echo "$r push=$push fetch=$fetch"
  [ "$push" = /nonexistent/no-pusho/r.git ]
  [ "$fetch" = "$(git -C "$tmp/urls" remote get-url "$r")" ]
done
git init -q --bare "$tmp/origin.git"
git init -qb main "$tmp/repo"
cd "$tmp/repo"
git remote add origin "$tmp/origin.git"
printf '#!/usr/bin/env bash\ngit push -q origin HEAD:refs/heads/unwanted\n' > "$tmp/stub.sh"
chmod +x "$tmp/stub.sh"
printf "night:\n  command: '%s'\n  unit_timeout: 1m\n" "$tmp/stub.sh" > config.yaml
git add config.yaml && git commit -q -m init && git push -q -u origin main
for u in demo-a demo-b; do
  mkdir -p "work/$u"
  printf '# Demo\n\n**Slug:** %s · **Date:** 2026-11-29 · **Status:** approved\n\nPlan verdict: APPROVE\n' "$u" > "work/$u/plan.md"
done
rc=0; out=$(bash "$H" night demo-a demo-b 2>/dev/null) || rc=$?
printf '%s\n' "$out"
echo "exit=$rc"
[ "$rc" = 1 ]
printf '%s\n' "$out" | grep -qx 'demo-a: remote changed'
printf '%s\n' "$out" | grep -qx 'demo-b: not run'
printf '%s\n' "$out" | grep -qx 'not run: 1'
git push -q origin :refs/heads/unwanted
cat > "$tmp/stub.sh" <<EOF
#!/usr/bin/env bash
trap 'trap "" TERM; sleep 2; git tag interrupted; exit 0' TERM
sleep 600 &
echo \$\$ > "$tmp/pid"
wait
EOF
for u in demo-c demo-d; do
  mkdir -p "work/$u"
  printf '# Demo\n\n**Slug:** %s · **Date:** 2026-11-29 · **Status:** approved\n\nPlan verdict: APPROVE\n' "$u" > "work/$u/plan.md"
done
bash "$H" night demo-c demo-d > "$tmp/out" 2>/dev/null &
night=$!
for i in $(seq 100); do [ -f "$tmp/pid" ] && break; sleep 0.1; done
[ -f "$tmp/pid" ]
kill -TERM "$night"
rc=0; wait "$night" || rc=$?
cat "$tmp/out"
echo "exit=$rc"
[ "$rc" = 1 ]
grep -qx 'demo-c: interrupted (release attempted)' "$tmp/out"
grep -qx 'demo-d: not run' "$tmp/out"
grep -qx 'aborted: interrupted' "$tmp/out"
```
Expected:
- Each of `scp`, `ssh` and `https` prints `push=/nonexistent/no-pusho/r.git` with its fetch URL unchanged.
- The first night shows `demo-a: remote changed`, `demo-b: not run`, `not run: 1` and `aborted: remote changed`, then `exit=1`.
- The interrupted night shows `demo-c: interrupted (release attempted)`, `demo-d: not run` and `aborted: interrupted`, then `exit=1`.

## Review

Round 1 (plan-reviewer): REVISE, with 4 MEDIUM and 6 LOW findings. All were applied:
- a `snapshot-fail` case for `not classified` and an `interrupt-snapshot-fail` case for `fact check failed`;
- the interrupt stubs' order fixed (trap, then PID file; push, then PID file), with `trap ""` inside the stub's handler so its `sleep 1` survives a group TERM, and `kill -KILL`/`pkill -P` cleanup when the bound is missed;
- the demo gets an interrupt run, and its URL rewrites are asserted;
- count rules stated (every `interrupted…` line and `not classified` add to attention), with `needs attention: 1` assertions;
- the abort-case list named, with `local-commit` and `local-last` extended;
- the in-flight marker set just before launch;
- `abort` starts with `trap '' INT TERM`;
- the Ctrl-\ stale-lock residual noted;
- the `knowledge/unattended-sessions.md` rows added to the footprint;
- the `jobs -p` PIDs read into an array (SC2046).

Round 2 (plan-reviewer): APPROVE, with 5 LOW findings. All were applied:
- the stub forks `sleep 600` before writing its PID file, and its handler sleeps 2s instead of 1s;
- "every GitHub URL form" narrowed to the three standard forms;
- a `pgrep` check added for leftover processes;
- clearing the in-flight marker before `abort` is now stated;
- a note that the no-wait mutation depends on timing.

Plan verdict: APPROVE

Code review round 1: both APPROVE.
- The Claude reviewer ran the gate and the demo, and all four planned mutations plus two extras; each failed its named cases. It also confirmed with `ps` that no `sleep 600` or `timeout` process was left behind after the mutation runs.
- Codex raised one MEDIUM, deferred (deferrals.md): a signal between a unit's line and its bookkeeping can duplicate the line. The Claude reviewer raised the same race as a LOW.
- LOWs for awareness:
  - the marker can be set just before the session starts (by design: step 1);
  - the `night_case` shellcheck comment lost "Fixture strings are literal;";
  - `config-urls` and the demo don't isolate a global `~/.gitconfig` `insteadOf`;
  - `read -ra` reads only the first line of `jobs -p`, which is correct while the session is the only job.
Code-review verdict: APPROVE
Codex-review verdict: APPROVE
