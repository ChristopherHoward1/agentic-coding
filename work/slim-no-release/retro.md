# Retro: slim-no-release (v2026.12.1)

Review took four rounds. The code-reviewer approved every round; codex blocked the first three, each time on a session resuming after an interruption.

## What did the gate miss that a reviewer caught?

Four HIGH findings, all the same shape: `harness state` moves on when a file appears, but the stage still had work left after writing it.

- `pr.md` advanced the state before the draft was finished (round 1), then before it was handed over (round 2).
- `retro.md` advanced the state before its routings were applied (round 2).
- The resume rule jumped past the ARCHI heal, so release would refuse on every later session (round 3).

Each fix was one sentence or one `grep`. Finding them one round at a time was the cost. → `process`: list the interruption points at plan time.

## What did every check miss?

#116 merged on 2026-12-08 and never reached the public template, so the work machine had v2026.12.0 at best and the Owner reported the problem again. The rule that a small fix ships only with the next release was already recorded (2026-11-23), but nothing makes the Orchestrator say so when it hands over the fix. → `process`: say so at hand-off.

## What got re-derived that a doc would have prevented?

Nothing. The handoff cited `knowledge/test-helper-contract.md` and `knowledge/silent-no-op-hazards.md`, and every new guard was pinned in the first round. → `not worth keeping`.

## What friction repeated from a prior retro?

Protocol prose drew review rounds again, as in `integration-branch`. The first process line above narrows that lesson to state transitions.

## Cost

| Stage | Actor | Model | Input | Cache write | Cache read | Output |
|---|---|---|---|---|---|---|
| implement | implementer | gpt-6.1-terra | 129489 | 0 | 10854446 | 23431 |
| review | code-reviewer | claude-opus-5-5 | 62 | 397462 | 1218436 | 33094 |
| review | codex-reviewer | gpt-6.1-terra | 139357 | 0 | 582586 | 3514 |
| all | orchestrator | claude-opus-5-5 | 104 | 284738 | 7804061 | 26696 |
| total |  | claude-opus-5-5 | 166 | 682200 | 9022497 | 59790 |
| total |  | gpt-6.1-terra | 268846 | 0 | 11437032 | 26945 |
