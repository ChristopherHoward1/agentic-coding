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
