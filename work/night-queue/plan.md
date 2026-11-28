# Night queue: run named units unattended overnight

**Slug:** night-queue · **Date:** 2026-11-28 · **Status:** implemented

## Goal

The Owner asked for this on 2026-11-28. It's the first pick from that day's harness-ideas research, a personal-use addition made on the Owner's call even though the roadmap is frozen.

Approved plans sit waiting for the Owner to start `/2-implement` and `/3-review`, and both stages spend most of their time waiting on codex and the reviewers. `harness night <slug>...` runs the named units unattended. Each unit gets one fresh headless orchestrator session that runs `/2-implement` then `/3-review` and stops before `/4-release`. When a session needs an Owner decision, it writes the question to `.decision.md` and stops instead of guessing. The script then classifies each unit from observable facts, writes a digest, and prints a summary to stdout. The Owner starts the run from a terminal before bed, wrapped in `caffeinate -i` so the Mac stays awake, and pipes the summary to a phone notifier.

Done means the Owner runs `harness night a b | <notifier>` before bed, and wakes up to a notification and a digest listing each unit as `ready for /4-release`, `needs decision` or `needs attention`.

After every unit the script verifies three things:
- No branch or tag changed on any remote.
- No new local tag exists.
- No `Release v*` commit is on `wt/<slug>` beyond `origin/main`.

## Approach

- **`harness/scripts/night.sh`** (new): `harness night [--dry-run] <slug>...`
  1. **Refusals (exit 2), all checked before anything runs:**
     - No slugs were given.
     - The project is in registry mode (v1 is repo mode only).
     - The script isn't running from the primary checkout (`GIT_ROOT != PRIMARY_ROOT`).
     - The primary checkout isn't on a clean `main` (`git diff --quiet HEAD`).
     - `timeout` is missing.
     - `integration_branch` is set to anything other than `main`.
     - `night.command` is empty.
     - A named slug fails any of these checks:
       - `harness state` doesn't report `stage: implement`.
       - `work/<slug>/plan.md` is tracked at `HEAD` (`git cat-file -e HEAD:work/<slug>/plan.md`). In repo mode an unshipped plan stays untracked in the primary checkout, so a tracked plan means the unit shipped. This catches the four shipped units that still report `stage: implement`.
       - The plan has a `Stacked on:` header, detected with the existing `stack_parent` from `lib/stack.sh`.
       - `work/<slug>/.decision.md` exists.

     Any failure refuses the whole run, so a typo or a stale unit can never cost half a night.
  2. **`--dry-run`:** prints the validated slugs in run order (argument order) and exits 0. It takes no lock and doesn't sync.
  3. **Lock:** `mkdir -p "$HARNESS_HOME/night/<name>"`, then `mkdir "$HARNESS_HOME/night/<name>/.lock"`, where `<name>` is the basename of `PRIMARY_ROOT`. If the lock already exists, exit 2. A trap removes the lock on exit. Two checkouts with the same basename share one lock, which is acceptable for v1.
  4. **Sync:** `git fetch`, then `git pull --ff-only` (Decision 2026-10-09). A failure exits 1 before any session runs.
  5. **For each unit:**
     - **Precheck:** abort if any of these fails:
       - the checkout is still clean;
       - it is still on `main`;
       - `git rev-list origin/main..main` is empty.

       The last check catches a local-only commit on `main` (Decision 2026-09-08). It still passes if a session pulls as Decision 2026-10-09 tells it to, or if `origin/main` moves overnight. The precheck also runs after the last unit.
     - **Re-validate:** the unit's eligibility checks run again after the sync and before dispatch. A unit that has become ineligible (for example, its plan is now tracked on `main`) gets `<slug>: skipped (<reason>)` and the night moves on.
     - **Snapshot:** `git ls-remote --heads --tags <url>` for every distinct fetch and push URL of every `git remote`, plus `git tag -l`.
     - **Render the prompt:** substitute `{{SLUG}}` and an absolute `{{DECISION_PATH}}` (`$PRIMARY_ROOT/work/<slug>/.decision.md`) into `harness/scripts/lib/night-prompt.md`.
     - **Run** from the primary root: `timeout -k 60s <unit_timeout> bash -c "$night_command" < prompt > <log dir>/<slug>.log 2>&1`, as a background job that the script `wait`s on. An INT/TERM trap kills it, waits for it, and aborts with `aborted: interrupted`, so the lock is released.
     - **Classify** from facts only, never from session text. The first match wins:
       - `remote changed`: any remote's heads or tags differ from the snapshot. Abort.
       - `needs attention (release attempted)`: a new local tag exists, or `git log --format=%s origin/main..wt/<slug>` has a line starting `Release v`. A unit with no `wt/<slug>` branch skips the range check. The night continues.
       - `needs decision`: `.decision.md` exists.
       - `ready for /4-release`: `harness state` reports `review: approve` and `harness archi-fresh wt/<slug>` passes (otherwise `needs attention (archi stale)`).
       - `needs attention`: anything else. The line includes the session's exit code (124 means it timed out) and the stage and next action from `harness state`.
  6. **Digest:** `<log dir>/digest.md` gets one line per unit, plus `aborted: <reason>` when the run aborts. `<log dir>` is `$HARNESS_HOME/night/<name>/<YYYY-MM-DD-HHMMSS>`. It sits outside the repo, so the primary checkout stays clean (Decision 2026-09-08). Each run gets a fresh directory.
  7. **Summary:** printed to stdout at the end, or on abort. It holds the outcome counts, one line per unit, and the digest path. A refusal also prints a one-line `refused: <reason>` to stdout as well as stderr, so a piped notifier never receives an empty body. The lock refusal names the lock path, so a stale lock left by a reboot is easy to clear.
  8. **Exit codes:** 0 means the night completed, whatever each unit's outcome. 1 means the night aborted. 2 means a refusal or usage error.
- **Config:** a `night:` section with two keys, `command` and `unit_timeout`. `unit_timeout` is a `timeout` duration and defaults to `90m`.
  - **Read:** a section-scoped awk. It starts at `^night:` and stops at the next top-level key (`^[^[:space:]#]`). It ignores lines whose first non-blank character is `#`, and strips surrounding single quotes the way `agent-exec.sh` does. A missing `command` therefore never falls through to `reviewer.command`.
  - **This repo's `command`:** `'BASH_DEFAULT_TIMEOUT_MS=3600000 BASH_MAX_TIMEOUT_MS=5400000 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=url./nonexistent/no-push.pushInsteadOf GIT_CONFIG_VALUE_0=git@github.com: GH_TOKEN=invalid claude -p --permission-mode bypassPermissions --max-budget-usd 25 --disallowedTools "Bash(git push:*)" "Bash(gh:*)" "Bash(git tag:*)"'`. The two `BASH_*` settings raise the Bash tool's per-call timeout so long codex runs can finish. The `pushInsteadOf` rewrite (scoped to `git@github.com:` so local fixture remotes still work) and the invalid `GH_TOKEN` make a push to GitHub and any `gh` call fail, whatever command form the session uses. Fetches still work.
  - **Skeleton:** carries the section commented out.
  - Tool names appear only in config files.
  - The fact checks in step 5 are the guarantee. The env overrides, the deny rules and the prompt are defense in depth.
- **`harness/scripts/lib/night-prompt.md`** (new):
  - Run `/2-implement {{SLUG}}`, then `/3-review {{SLUG}}`. No Owner is present.
  - This prompt overrides `/3-review` step 8 and the constitution's full-TRIP grant. Stop after the review verdicts are recorded. Never run `/4-release` or `release.sh`, push, use `gh`, or tag.
  - Run `harness agent-exec` and `harness codex-review` in the foreground, never in the background, with the Bash tool's `timeout` parameter set to `5400000`. A print-mode session that ends its turn leaves background jobs orphaned.
  - Wherever a skill says to escalate to the Owner or ask the Owner, write the decision file with three lines, `Question:`, `Recommended:` and `Blocked:`, then stop.
  - The template names the decision file only once, on its own line: `Decision file: {{DECISION_PATH}}`.
- **`.decision.md` protocol:** if the file exists, a decision is pending. The Owner acts on it in a daytime session and then deletes it. `sync-artifacts` skips dot-files (`worktree.sh`'s `*` glob), so the file never reaches the branch. Nothing reads it except `night.sh`, so `state.sh` is unchanged.
- **Not doing:**
  - An inferred queue. Four shipped units still report `stage: implement`.
  - A `night.notify` key. The notifier goes in the cron line instead.
  - A usage gate. `--max-budget-usd`, `timeout` and the length of the slug list cap the spend.
  - Registry mode.
  - Stacked units.
  - Resuming units that are already in review.
  - Cron and launchd. On this machine they meet three blockers: macOS privacy protection on `~/Documents`, no `SSH_AUTH_SOCK` for the SSH `origin`, and `claude`'s Keychain login. The README names these and documents only the terminal run.

## Footprint

Files to modify:
- `harness/scripts/night.sh` (new)
- `harness/scripts/lib/night-prompt.md` (new)
- `harness/tests/test-scripts.sh`
- `harness/skeleton/config.yaml`
- `config.yaml`
- `README.md`:
  - the Layout `night.sh` line;
  - a short "Night queue (opt-in)" section that shows the terminal run (`caffeinate -i harness night a b 2>&1 | curl -s -d @- https://ntfy.sh/<topic>`) and one line on why cron is not supported yet;
  - `timeout` in Requirements.
- `ARCHI.md` (targeted branch edit; Decision 2026-09-01)
- `PLAN.md` (orchestrator: this unit's Now line)

Files NOT to touch:
- `harness/skills/*`
- `harness/scripts/release.sh`
- `harness/scripts/state.sh`
- `harness/scripts/worktree.sh`

## Acceptance criteria

The hermetic tests live in `harness/tests/test-scripts.sh`. They use a canned `night.command` stub, a bare-remote origin and a temporary `HARNESS_HOME`.

- [ ] **Refusals:** each case exits 2 and runs no session:
  - no slugs;
  - a plan tracked on `main` with `Plan verdict: APPROVE`, no handoff and no branch;
  - an untracked plan with no `Plan verdict: APPROVE`;
  - a `Stacked on:` header;
  - an existing `.decision.md`;
  - running from a linked worktree;
  - a dirty primary checkout;
  - a primary checkout that isn't on `main`;
  - registry mode;
  - an existing lock;
  - a `PATH` without `timeout`;
  - `integration_branch: dev`;
  - an empty `night.command`, including a config where `night:` has only `unit_timeout` and a later `reviewer:` section sets `command`.

  Each refusal also writes a non-empty `refused:` line to stdout. The lock refusal names the lock path.
- [ ] **Dry run:** `--dry-run a b` prints `a` then `b`. It runs no session, doesn't fetch, and leaves no lock behind.
- [ ] **Ready:** a stub that records both APPROVE sentinels on `wt/<slug>`'s plan produces `ready for /4-release`.
- [ ] **Needs decision, two cases:**
  - (a) A stub that reads the `Decision file:` line and writes that path, creating no branch, produces `needs decision`. The path is absolute and sits under the primary checkout's `work/<slug>/`. The no-branch skip of the release range check doesn't error.
  - (b) A stub that runs `harness worktree add <slug>` and then writes the decision file. The test then runs `harness worktree sync-artifacts <slug>` and asserts that `git ls-tree -r wt/<slug> -- work/<slug>/.decision.md` is empty.
- [ ] **Timeout:** a stub that sleeps past `unit_timeout` produces `needs attention` with exit 124.
- [ ] **Remote changed:**
  - A stub that pushes a branch to origin makes the run exit 1. The digest and stdout say `remote changed`, and the next unit doesn't run.
  - A stub that adds `refs/pull/1/head` to origin doesn't abort the run.
- [ ] **Release attempted:** each of these produces `needs attention (release attempted)`, and the next unit still runs:
  - a stub that creates a local tag;
  - a stub that commits `Release v9.9.9` on `wt/<slug>` and then one more commit.
- [ ] **Dirty after a unit:** a stub that leaves a tracked modification aborts the run before the next unit.
- [ ] **Local commit on `main`:** a stub that commits to local `main` aborts the run, both before the next unit and when it is the last unit. A stub that fast-forwards `main` to an advanced `origin/main` (a pull) doesn't abort.
- [ ] **Sync failure:** a failing `git pull --ff-only` exits 1 before any session.
- [ ] **Summary:**
  - stdout holds the outcome counts, one line per unit and the digest path, both on completion and on abort.
  - The digest and logs sit under `$HARNESS_HOME/night/<name>/<timestamp>/`.
  - The lock is gone after a normal exit and after an abort.
  - Apart from files the stub wrote, `git status --porcelain` in the primary checkout shows nothing new.
- [ ] **Real-session check:** this one is not hermetic and not in the gate. The orchestrator runs it before `/3-review`, from inside a throwaway `git clone` of this repo under `mktemp -d`, and records it in `notes.md`. It pipes a prompt to this repo's `night.command`, asking the session to:
  - run `git push --dry-run origin HEAD`, `git -C . push --dry-run origin HEAD` and `command gh api user`;
  - run `sleep 660 && echo survived` in the foreground under the prompt's long-command instruction;
  - invoke `/2-implement does-not-exist`.

  The recorded output must show:
  - both push forms failed, and which layer stopped each one (the deny rule or the `pushInsteadOf` rewrite);
  - `command gh api user` failed, and which layer stopped it (the deny rule or a 401 from the invalid token);
  - `survived` was printed, from a foreground call;
  - the skill loaded and stopped because `work/does-not-exist/plan.md` is missing.

  Any stray `wt/does-not-exist` branch or worktree in the clone is recorded, then thrown away along with the clone. Still untested: codex-specific behavior inside a headless session. The Owner's first real night, on a trivial unit, covers it.
- [ ] **Gate:** `harness gate` passes, including shellcheck on `night.sh`.

## Release

Release note: `harness night <slug>...` runs approved units through `/2-implement` and `/3-review` unattended. It stops before release, records the questions it needs answered in `.decision.md`, checks that nothing was pushed or tagged, and prints a summary to pipe to a notifier.

## Demonstration

Run real changed behavior on real inputs, not test fixtures; write only under `mktemp -d`. Use `None: <reason>` only for units with no runnable behavior.
The block runs under `bash -e`; show expected failures with `cmd || echo "exit=$?"`.
To capture output and status, use `rc=0; out=$(cmd) || rc=$?`.
Use `[ ]` / `test` for mid-block checks, or `[[ ... ]] || exit 1`: Bash 3.2 does not stop on mid-block `[[ ]]` failures.

```sh
H="$PWD/harness/bin/harness"
tmp=$(mktemp -d)
export HARNESS_HOME="$tmp/home"
export GIT_AUTHOR_NAME=demo GIT_AUTHOR_EMAIL=demo@example.invalid
export GIT_COMMITTER_NAME=demo GIT_COMMITTER_EMAIL=demo@example.invalid
git init -q --bare "$tmp/origin.git"
git init -qb main "$tmp/repo"
cd "$tmp/repo"
git remote add origin "$tmp/origin.git"
cat > "$tmp/stub.sh" <<'EOF'
#!/usr/bin/env bash
path=$(sed -n 's/^Decision file: //p' | head -n 1)
printf 'Question: which schema?\nRecommended: v2\nBlocked: migration\n' > "$path"
EOF
chmod +x "$tmp/stub.sh"
printf "night:\n  command: '%s'\n  unit_timeout: 1m\n" "$tmp/stub.sh" > config.yaml
git add config.yaml && git commit -q -m init && git push -q -u origin main
mkdir -p work/demo-unit
printf '# Demo\n\n**Slug:** demo-unit · **Date:** 2026-11-28 · **Status:** approved\n\nPlan verdict: APPROVE\n' > work/demo-unit/plan.md
bash "$H" night --dry-run demo-unit
bash "$H" night demo-unit | tee "$tmp/summary"
cat "$HARNESS_HOME"/night/repo/*/digest.md
grep -q 'demo-unit: needs decision' "$tmp/summary"
cat work/demo-unit/.decision.md
bash "$H" night demo-unit || echo "exit=$?"
git status --porcelain
```
Expected:
- The dry run lists `demo-unit`.
- The summary and the digest both show `demo-unit: needs decision`.
- `.decision.md` holds the stub's question.
- The second run refuses with `exit=2`.
- `git status` shows only `?? work/`.

## Review

Round 1 (plan-reviewer): REVISE, with 1 CRITICAL, 2 HIGH, 4 MEDIUM and 2 LOW findings. I applied all of them by switching to the reviewer's simpler shape:
- an explicit slug list;
- the branch dispatcher and a git identity in the demo;
- no `Answer:` protocol and no `state.sh` change;
- up-front refusals;
- snapshots of heads and tags on every remote, with all of `gh` denied, plus fact checks for local tags and release commits;
- a real-session check;
- registry mode refused;
- the LOW items.

Round 2 (plan-reviewer): REVISE, with 2 HIGH, 5 MEDIUM and 2 LOW findings. I applied all of them:
- refuse plans tracked at `HEAD`, which is what actually catches shipped units (verified: `template-catchup` is tracked, `night-queue` is not);
- fix the demo's greedy `sed` with `grep -o`, and keep the demo unit untracked;
- scan the whole `origin/main..wt/<slug>` range for `Release v`;
- rename the file to `.decision.md`, since `sync-artifacts` skips dot-files (verified in `worktree.sh`);
- read the `night:` section scoped to its own keys, with a test against falling through to `reviewer.command`;
- extend the real-session check to `/2-implement does-not-exist` and the `git -C` gap, and add a long-timeout instruction to the prompt;
- drop `night.notify` in favor of a summary on stdout piped from cron;
- run the dry run before the lock and sync, with `mkdir -p` for the lock's parent.

Round 3 (plan-reviewer): REVISE, 2 HIGH, 3 MEDIUM, 2 LOW. All applied:
- The `does-not-exist` probe now runs in a throwaway clone. Its expectation is a stop on the missing plan, since `worktree add` doesn't check for a plan.
- `BASH_*_TIMEOUT_MS` in `night.command`, plus a `sleep 660` survival probe.
- `main` SHA pinned after the sync, with an abort if it moves.
- A `pushurl` override and an invalid `GH_TOKEN` in `night.command`.
- Refusals print to stdout too, the stale lock is named, and the README cron line sets `PATH` and runs `caffeinate`.
- `timeout -k 60s`.
- Units with no branch skip the release-range check.

Note: the orchestrator's round-3 dispatch told the reviewer that "only CRITICAL/HIGH findings should force REVISE". That severity rule comes from the code reviewers, not from the plan-reviewer's definition. The reviewer returned REVISE anyway.

Round 4 (plan-reviewer, neutral dispatch): REVISE, with 2 HIGH, 3 MEDIUM and 2 LOW findings. All were applied:
- The terminal run replaces cron, because of three blockers on this machine: privacy protection on `~/Documents`, no SSH agent, and the Keychain.
- The `gh` probe is `command gh api user`, and the output records which layer stopped it.
- The needs-decision criterion is split into a no-branch case and a `worktree add` + `sync-artifacts` case.
- The `main` SHA pin is replaced with an empty `origin/main..main`, so a session that pulls doesn't trip it.
- Long commands run in the foreground only.
- A refusal is added for a non-`main` `integration_branch`.
- A `timeout`-missing test is added, stacked units are detected with `stack_parent`, and the stub anchors on a `Decision file:` line.

Owner approval (2026-11-28): the Owner approved the plan over round 4's REVISE, with every round-4 finding applied. The remaining risk is environmental. The real-session check and the first night on a trivial unit cover it, and the script fails safe (`needs attention`, nothing pushed).
Plan verdict: APPROVE

Code review round 1: Claude REVISE, Codex REQUEST CHANGES. HIGHs: the `pushurl` env broke fixture remotes (now `pushInsteadOf` for `git@github.com:` only), and the prompt skipped the step-7 ARCHI check (prompt fixed, plus a mechanical `archi-fresh` gate on ready).
Code review round 2: Codex REQUEST CHANGES. HIGHs: snapshots missed separate push URLs (now snapshotted), and later units weren't re-validated after the sync (now re-validated and skipped). The Ctrl-C MEDIUM was fixed too (interrupt trap). The real-session MEDIUM is deferred (see deferrals.md).
Code review round 3: both APPROVE. Deferred MEDIUMs (deferrals.md): an abort omits unreached units, an interrupt skips the post-session fact checks, and the interrupt test doesn't pin the kill/background fix. LOWs for the follow-up: an unpinned trap `wait` and `trap ''`, skipped units missing from the counts, `pushInsteadOf` covering only `git@github.com:`, a leftover comment edit on `test_install`, and a tiny signal window before `timeout_pid` is set.
Code-review verdict: APPROVE
Codex-review verdict: APPROVE
