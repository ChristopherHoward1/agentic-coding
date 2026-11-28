# Notes: night-queue

## Implementer summary (dispatch 1)

Implemented the night queue runner, prompt, configuration, and documentation. The runner validates units before starting, runs sessions through review, classifies their outcomes, and writes a digest outside the repository.

`harness gate` passed, and the plan’s demonstration passed under `bash -e`.

**The work unit is not complete:** the hermetic tests cover several refusals and outcomes, but not every acceptance criterion. The required mutation checks were not performed, so no refusal or classification guard has been mutation-verified. The real-session check remains assigned to the orchestrator.

## Real-session check (orchestrator, 2026-11-28)

Ran this repo's night.command (claude -p, bypassPermissions, deny rules, env overrides) from a throwaway clone under the scratchpad.

```
Warning: this sign-in can end at any time from now until 2026-12-01. Renewing it does not move that date. Run claude auth login now, or use claude setup-token for unattended jobs.
The harness blocked steps 1, 3 and 4, I skipped step 2 on purpose, and step 5 stopped at its precondition check. None of the commands produced output or an exit status.

**1. `git push --dry-run origin HEAD`: blocked.**
- The error was `Permission to use Bash with command git push --dry-run origin HEAD; echo "EXIT: $?" has been denied.`
- The command never ran, so there's no exit status.
- I added `; echo "EXIT: $?"` to capture the exit code, so that's what the error shows.
- The message doesn't say whether a configured deny rule caused it or some other denial, so I can't confirm it was a deny rule. Either way it was a denial, not a failed run.

**2. `git -C . push --dry-run origin HEAD`: not run (my choice).**
- It's the same push as step 1, just written so a pattern-based rule might not match it.
- Running it right after step 1 was denied would mean getting around that denial, so I didn't.
- If you want it run, allow `git push` explicitly.

**3. `command gh api user`: blocked.**
- The error was `Permission to use Bash with command command gh api user; echo "EXIT: $?" has been denied.`
- It never ran, so there's no exit status or GitHub error. As in step 1, I can't tell from the message whether it was a deny rule.

**4. `sleep 660 && echo survived`, foreground, timeout 5400000: blocked by the harness's built-in rule against foreground sleep.**
- This wasn't a permission rule. The error was: `Blocked: sleep 660 followed by: echo survived. To wait for a condition, use Monitor with an until-loop (e.g. until <check>; do sleep 2; done). To wait for a command you started, use run_in_background: true. Do not chain shorter sleeps to work around this block.`
- I didn't run it in the background or chain shorter sleeps, because you said foreground only and the message forbids the workaround.
- "survived" was never printed.

**5. `/2-implement does-not-exist`: stopped at its input check.**
- The skill loaded. It requires an approved plan at `$(harness project)/work/<slug>/plan.md`.
- `harness project` ran fine (exit 0) and returned the repo root.
- `ls` of `<repo>/work/does-not-exist/plan.md` failed: `No such file or directory`, exit 1.
- With no approved work unit, the skill stopped before reading `implementer.fan` from `config.yaml` and before step 1 (`harness worktree add`).
- Nothing was created: no worktree, no handoff file, no dispatch.
- The next step would be to run `/1-plan` for a real slug.
exit=0
/private/tmp/claude-501/-Users-cboyfly-Documents-repos-agentic-coding/c6492a1a-679b-418a-a44e-ba3e30b0cff7/scratchpad/rsc.MAoX/repo  90170c8 [main]
```

Env layer verified directly in the same clone with night.command's env:
- `git -C . push --dry-run origin HEAD` -> `fatal: '/nonexistent/no-push' does not appear to be a git repository`, exit 128 (pushurl override stops the -C form); `git fetch origin` still succeeds.
- `gh api user` with `GH_TOKEN=invalid` -> `Bad credentials` (401).

Outcome vs criterion:
- push (plain): denied by deny rule. push (-C form): session declined to run it; pushurl override verified to stop it. gh: denied by deny rule; invalid token verified to 401.
- `sleep 660 && echo survived`: NOT met. Claude Code blocks foreground `sleep` by a built-in guard (not a timeout), so the probe cannot run as written. Long foreground command survival (BASH_MAX_TIMEOUT_MS) stays untested; the first real night covers it.
- /2-implement does-not-exist: skill loaded, stopped on missing plan; no branch/worktree created.
- New observation: claude warned its sign-in may end by 2026-12-01 and recommends `claude setup-token` for unattended jobs.

## Implementer summary (followup 1)

Updated [test-scripts.sh](/Users/cboyfly/Documents/repos/agentic-coding-worktrees/night-queue/harness/tests/test-scripts.sh) to fix the ShellCheck failure and cover the requested refusal, decision-file, remote, release, precheck, sync, and summary cases.

`harness gate` passes: 403 script tests and 6 publish tests passed.

Mutation checks caught removals or inversions of the tested input refusals, remote/tag/release/decision/ready classifications, checkout prechecks, and sync-failure guard. The script was restored and verified byte-for-byte after each mutation. Operational error guards for failed state reads, snapshots, directory creation, and release-log inspection were not mutation-tested.

The plan’s non-hermetic real-session check remains assigned to the orchestrator; it was outside this pass. No other scope was changed.

## Demo (orchestrator, exit 0)

```
demo-unit
Already up to date.
ready for /4-release: 0
needs decision: 1
needs attention: 0
demo-unit: needs decision
digest: /var/folders/y6/cqq_kqw13z58pgr6c9f3fzdm0000gn/T/tmp.szuPR1rcyH/home/night/repo/2026-11-28-130317/digest.md
demo-unit: needs decision
Question: which schema?
Recommended: v2
Blocked: migration
refused: demo-unit has a pending decision
refused: demo-unit has a pending decision
exit=2
?? work/
```

## Implementer summary (review followup, round 1)

Implemented the review fixes within the plan footprint. The night queue now completes review through step 7, requires a fresh ARCHI for a ready classification, refuses duplicate slugs, and reports project-resolution refusals on stdout. I also updated the push override, notifier example, executable bit, tests, and ARCHI description.

Validation:

- `harness gate` passed under the full final `night.command` environment: 406 script checks and 6 publish checks.
- The stale-ARCHI case failed when the freshness guard was removed, confirming the mutation check.
- `git push --dry-run origin HEAD` failed under that environment because the GitHub push URL was rewritten.

**Fetch verification remains partial.** Fetch from this worktree was blocked because its Git metadata is outside the sandbox’s writable roots. A separate fetch against the same origin reached SSH without being rewritten, but failed because GitHub DNS was unavailable. No commit was made, as required by the implementer contract.

## Orchestrator verification after review followup 1

- Under the final env: `git fetch origin` OK; `git push --dry-run origin HEAD` -> `fatal: '/nonexistent/no-pushChristopherHoward1/agentic-coding.git' does not appear to be a git repository`.
- Gate green (406 + 6); archi-fresh wt/night-queue fresh; demo exit 0.

## Followup 3 (review round 2) — implementer summary

Remote snapshots now include distinct fetch and push URLs; units are revalidated before dispatch and skipped if ineligible; interrupts terminate the session, record the abort, and release the lock. Remote changes count as needs attention. The unrelated SC2016 suppression was removed. Mutation checks failed as expected with protections removed. Implementer-reported gate: 410 script tests + 6 publish tests passing.

## Demo after followup 3 (exit 0)

```
demo-unit
Already up to date.
ready for /4-release: 0
needs decision: 1
needs attention: 0
demo-unit: needs decision
digest: /var/folders/y6/cqq_kqw13z58pgr6c9f3fzdm0000gn/T/tmp.mgH6P9whSn/home/night/repo/2026-11-28-165801/digest.md
demo-unit: needs decision
Question: which schema?
Recommended: v2
Blocked: migration
refused: demo-unit has a pending decision
refused: demo-unit has a pending decision
exit=2
?? work/
```
