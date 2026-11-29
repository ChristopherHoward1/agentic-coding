# Notes — night-queue-followups

## Implementer summary (dispatch 1)

Implemented the night queue follow-ups: aborted runs list unreached units, interrupted sessions receive remote and release fact checks, and summaries count skipped and not-run units. The GitHub push rewrite now covers all three specified URL forms, with corresponding tests and documentation updates.

`harness gate` passed, and the plan’s demonstration passed under `bash -e`. All six requested mutations landed and failed their targeted cases: kill, wait, foreground session, interrupt fact check, not-run listing, and not-classified listing.

The process-cleanup criterion is **partially verified**: interrupt cases check that the stub PID is dead, but the sandbox denied `pgrep` and `ps`, so I could not independently confirm the requested post-mutation process inventory. The real-session check remains out of scope for the Owner’s first real night.

## Gate (orchestrator)

GATE: PASS (passed: 414, failed: 0; publish suite passed: 6, failed: 0)

## Demo (orchestrator, exit 0)

```
scp push=/nonexistent/no-pusho/r.git fetch=git@github.com:o/r.git
ssh push=/nonexistent/no-pusho/r.git fetch=ssh://git@github.com/o/r.git
https push=/nonexistent/no-pusho/r.git fetch=https://github.com/o/r.git
ready for /4-release: 0
needs decision: 0
needs attention: 1
skipped: 0
not run: 1
demo-a: remote changed
demo-b: not run
aborted: remote changed
digest: /var/folders/y6/cqq_kqw13z58pgr6c9f3fzdm0000gn/T/tmp.HI4uOSswrT/home/night/repo/2026-11-29-080958/digest.md
exit=1
ready for /4-release: 0
needs decision: 0
needs attention: 1
skipped: 0
not run: 1
demo-c: interrupted (release attempted)
demo-d: not run
aborted: interrupted
digest: /var/folders/y6/cqq_kqw13z58pgr6c9f3fzdm0000gn/T/tmp.HI4uOSswrT/home/night/repo/2026-11-29-080959/digest.md
exit=1
```

## Orchestrator observation (for /3-review)

After dispatch, two orphaned `sleep 600` processes (PPID 1) were running, started 08:01:27 and 08:01:39 — during the codex dispatch (which ended 08:06), i.e. from its mutation runs. The codex sandbox denied `pgrep`/`ps` (and plausibly `pkill`), so the missed-bound cleanup path may not have been able to run there. Killed them; a fresh unsandboxed `TEST_FILTER='night (interrupt|snapshot)'` run on the passing code left no `sleep 600` behind. The missed-bound cleanup criterion ("no stub, `timeout` or `sleep` process is left behind") is therefore unverified by the implementer and needs the reviewer's mutation runs plus `pgrep -f 'sleep 600'`.
