# Notes — statusline

## Implementer summary (dispatch 1)

Implemented the opt-in statusline and gate result records. The statusline shows the in-flight unit, stage, next action, gate state, and session cost where applicable. The README and architecture documentation now describe the feature.

Validation passed: `harness gate`, the plan’s demonstration, and all 11 named mutation checks. No acceptance criteria are partially met, and no out-of-scope changes were made.

## Gate (orchestrator)

GATE: PASS (passed: 447, failed: 0; publish suite passed: 6, failed: 0)

## Demo (orchestrator, exit 0)

```
statusline · review · gate pass
before: demo-unit · implement · next: /2-implement · gate none · $0.42
Preparing worktree (new branch 'wt/demo-unit')
branch 'wt/demo-unit' set up to track 'origin/main'.
HEAD is now at 5151b80 init
after:  demo-unit · review · gate pass · $0.42
synced: demo-unit · review · gate pass · $0.42
stale:  demo-unit · review · next: run harness gate · gate stale · $0.42
demo-unit · review · next: run harness gate · gate stale
 exit=0
?? work/
```

## Implementer summary (followup 1)

Fixed all three findings within the plan’s footprint:

- Cost-dependent tests skip when `jq` is unavailable; degraded-input tests still run.
- Detached and unborn HEAD tests assert that no gate record exists.
- Cost formatting uses the C locale.

Confirmed the relevant tests fail under scratch-copy mutations, and the statusline cases pass with `jq` removed from PATH. **`harness gate` passed**, including 448 script cases and 6 publication checks. No acceptance criteria were left partially met.

## Gate + demo after followup 1 (orchestrator)

GATE: PASS (passed: 448, failed: 0; publish 6/6). Demo exit 0:
```
statusline · review · next: /3-review · gate pass
before: demo-unit · implement · next: /2-implement · gate none · $0.42
Preparing worktree (new branch 'wt/demo-unit')
branch 'wt/demo-unit' set up to track 'origin/main'.
HEAD is now at e9eb9d3 init
after:  demo-unit · review · gate pass · $0.42
synced: demo-unit · review · gate pass · $0.42
stale:  demo-unit · review · next: run harness gate · gate stale · $0.42
demo-unit · review · next: run harness gate · gate stale
 exit=0
?? work/
```
