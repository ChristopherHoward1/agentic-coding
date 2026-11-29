The implementer contract precedes this handoff — it is your contract.
Follow its build-discipline section while staying inside the plan footprint.

Work unit: /Users/cboyfly/Documents/repos/agentic-coding/work/night-queue-followups/plan.md  (read it in full; it is your source of truth)
Branch: wt/night-queue-followups (already checked out in this worktree — verify with `git branch --show-current` before changing anything)

Footprint (from the plan, repeated here as the hard boundary):
- harness/scripts/night.sh
- harness/tests/test-scripts.sh
- config.yaml (the `night.command` `GIT_CONFIG_*` values only: `GIT_CONFIG_COUNT=3`, adding `ssh://git@github.com/` and `https://github.com/` as `GIT_CONFIG_KEY_1`/`_2` = `url./nonexistent/no-push.pushInsteadOf`)
- knowledge/unattended-sessions.md (the two `pushInsteadOf` table rows, lines 14–15, only)
- ARCHI.md (targeted edit to the `harness/scripts/night.sh` Layout line: lists unreached units on abort, runs the fact checks on interrupt)

Do NOT touch: harness/scripts/lib/night-prompt.md, harness/skeleton/config.yaml, harness/scripts/state.sh, harness/skills/*, PLAN.md (the orchestrator owns its Now line), anything under work/.

Every edit the plan names is authorized; stop only for an edit outside the footprint.
Nothing is committed while you work, so reads through `HEAD` (`git archive`, `git show HEAD:…`) will not see your changes.

Key constraints:
- The plan's Approach and Acceptance criteria are the spec. Every acceptance-criteria bullet needs a hermetic case in `night_case` in harness/tests/test-scripts.sh (or an extension of an existing one), using the existing fixture style: a bare-remote origin under the case's tmp dir, a temporary HARNESS_HOME, canned stub scripts. Never invoke real `claude` or the network.
- Read knowledge/test-helper-contract.md and knowledge/silent-no-op-hazards.md before writing tests (Decisions 2026-08-27, 2026-08-28, 2026-11-26). Bash 3.2 trap: a mid-function `[[ ]]` failure does not stop the function; chain assertions with `&&` or `|| exit 1` as the existing night_case checks do.
- Mutation-check, in a scratch copy, each of: the handler's `kill` line deleted; the handler's `wait` deleted; the session run in the foreground (no `&`); the interrupt fact check skipped; the unreached-unit `not run` listing removed; the in-flight `not classified` line removed. Confirm each mutation landed and fails the named case; report which you verified.
- Interrupt cases must be bounded: poll up to 10s for night.sh to exit after the TERM; on a miss, `kill -KILL` night.sh, `pkill -KILL -P <stub pid>`, `kill -KILL` the stub, then fail. Never let a case hang 600s. Stub ordering is in the plan (trap, then `sleep 600 &`, then PID file, then `wait`; the push or `set-url` happens before the PID file).
- night.sh: `set -uo pipefail`, shellcheck-clean, Bash 3.2-compatible (macOS `/bin/bash`; no `mapfile` — use `read -ra` or a loop for the `jobs -p` array). Keep summary on stdout, diagnostics on stderr, exit codes 0/1/2 unchanged. The existing three count lines keep their exact text; `skipped: N` and `not run: N` are added after them.
- Revert the `test_install` shellcheck comment to `# shellcheck disable=SC2317,SC2329 # Invoked indirectly by check.` (as at v2026.11.8).
- Run the plan's Demonstration block yourself under `bash -e` from the repo root once the gate passes.

When done:
1. Run harness gate from the repo root — it must pass.
2. Print a final summary: what changed and why, criteria partially met (if any), out-of-scope observations.
