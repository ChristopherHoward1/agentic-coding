# Implementer notes — cost-ledger

## Dispatch 1 summary

Implemented `harness cost <slug>` and added the retro, README, and architecture updates. The ledger reads Claude and Codex transcripts, attributes usage by unit and actor, and prints per-model totals.

Validation passed: `harness gate` reported 467 script tests and 6 publish tests passing. `harness archi-fresh` passed, and the pinned `statusline` and `notebook-gate` demonstration totals matched.

The hermetic fixture covers most requested cases, but it does **not** include an explicit plain Bash `harness …` tool-use entry with usage after the plan write. That acceptance criterion is therefore only partially met. No out-of-scope files were changed.

## Demo (dispatch 1, exit 0)

```
| Stage | Actor | Model | Input | Cache write | Cache read | Output |
|---|---|---|---|---|---|---|
| plan | plan-reviewer | claude-opus-5-5 | 84 | 261293 | 1144235 | 63922 |
| implement | implementer | gpt-6.1-terra | 107970 | 0 | 6080128 | 16811 |
| review | code-reviewer | claude-opus-5-5 | 64 | 109342 | 1280826 | 23369 |
| review | codex-reviewer | gpt-6.1-terra | 51300 | 0 | 328192 | 1768 |
| all | orchestrator | claude-opus-5-5 | 170 | 98038 | 16537957 | 55714 |
| total |  | claude-opus-5-5 | 318 | 468673 | 18963018 | 143005 |
| total |  | gpt-6.1-terra | 159270 | 0 | 6408320 | 18579 |
| all | orchestrator | claude-opus-5-5 | 170 | 98038 | 16537957 | 55714 |
| implement | implementer | gpt-6.1-terra | 107970 | 0 | 6080128 | 16811 |
| review | codex-reviewer | gpt-6.1-terra | 51300 | 0 | 328192 | 1768 |
| plan | plan-reviewer | claude-opus-5-5 | 84 | 261293 | 1144235 | 63922 |
| review | code-reviewer | claude-opus-5-5 | 64 | 109342 | 1280826 | 23369 |
| total |  | claude-opus-5-5 | 318 | 468673 | 18963018 | 143005 |
| total |  | gpt-6.1-terra | 159270 | 0 | 6408320 | 18579 |
| plan | plan-reviewer | claude-opus-5-5 | 42 | 134969 | 600354 | 39920 |
missing exit=1
```

## Followup 1 summary

Updated the hermetic fixture in [test-scripts.sh](/Users/cboyfly/Documents/repos/agentic-coding-worktrees/cost-ledger/harness/tests/test-scripts.sh) with three Bash tool-use entries after the plan write. Each has a distinct message ID and non-zero usage; the expected orchestrator and model totals include them.

`harness gate` passed. The reported acceptance criterion is met, and the new case exposed no need to change `cost.sh`. No requested work remains partially met or was left out of scope.

## Demo (followup 1, exit 0)

```
| Stage | Actor | Model | Input | Cache write | Cache read | Output |
|---|---|---|---|---|---|---|
| plan | plan-reviewer | claude-opus-5-5 | 84 | 261293 | 1144235 | 63922 |
| implement | implementer | gpt-6.1-terra | 107970 | 0 | 6080128 | 16811 |
| review | code-reviewer | claude-opus-5-5 | 64 | 109342 | 1280826 | 23369 |
| review | codex-reviewer | gpt-6.1-terra | 51300 | 0 | 328192 | 1768 |
| all | orchestrator | claude-opus-5-5 | 170 | 98038 | 16537957 | 55714 |
| total |  | claude-opus-5-5 | 318 | 468673 | 18963018 | 143005 |
| total |  | gpt-6.1-terra | 159270 | 0 | 6408320 | 18579 |
| all | orchestrator | claude-opus-5-5 | 170 | 98038 | 16537957 | 55714 |
| implement | implementer | gpt-6.1-terra | 107970 | 0 | 6080128 | 16811 |
| review | codex-reviewer | gpt-6.1-terra | 51300 | 0 | 328192 | 1768 |
| plan | plan-reviewer | claude-opus-5-5 | 84 | 261293 | 1144235 | 63922 |
| review | code-reviewer | claude-opus-5-5 | 64 | 109342 | 1280826 | 23369 |
| total |  | claude-opus-5-5 | 318 | 468673 | 18963018 | 143005 |
| total |  | gpt-6.1-terra | 159270 | 0 | 6408320 | 18579 |
| plan | plan-reviewer | claude-opus-5-5 | 42 | 134969 | 600354 | 39920 |
missing exit=1
```

## Review-round-1 followup summary

Implemented the review fixes in [cost.sh](/Users/cboyfly/Documents/repos/agentic-coding-worktrees/cost-ledger/harness/scripts/cost.sh) and [test-scripts.sh](/Users/cboyfly/Documents/repos/agentic-coding-worktrees/cost-ledger/harness/tests/test-scripts.sh).

The ledger now resolves worktree paths when directories are missing and skips invalid JSONL lines. The fixture covers those cases, a trailing null token event, and the marker and look-ahead boundaries. All three requested mutations failed the fixture and were reverted.

`harness gate` passed: 467 script tests and 6 publish tests. No requested criteria remain partially met. The parquet case was skipped because `pyarrow` was unavailable.

## Demo (review followup 1, exit 0)

```
| Stage | Actor | Model | Input | Cache write | Cache read | Output |
|---|---|---|---|---|---|---|
| plan | plan-reviewer | claude-opus-5-5 | 84 | 261293 | 1144235 | 63922 |
| implement | implementer | gpt-6.1-terra | 107970 | 0 | 6080128 | 16811 |
| review | code-reviewer | claude-opus-5-5 | 64 | 109342 | 1280826 | 23369 |
| review | codex-reviewer | gpt-6.1-terra | 51300 | 0 | 328192 | 1768 |
| all | orchestrator | claude-opus-5-5 | 170 | 98038 | 16537957 | 55714 |
| total |  | claude-opus-5-5 | 318 | 468673 | 18963018 | 143005 |
| total |  | gpt-6.1-terra | 159270 | 0 | 6408320 | 18579 |
| all | orchestrator | claude-opus-5-5 | 170 | 98038 | 16537957 | 55714 |
| implement | implementer | gpt-6.1-terra | 107970 | 0 | 6080128 | 16811 |
| review | codex-reviewer | gpt-6.1-terra | 51300 | 0 | 328192 | 1768 |
| plan | plan-reviewer | claude-opus-5-5 | 84 | 261293 | 1144235 | 63922 |
| review | code-reviewer | claude-opus-5-5 | 64 | 109342 | 1280826 | 23369 |
| total |  | claude-opus-5-5 | 318 | 468673 | 18963018 | 143005 |
| total |  | gpt-6.1-terra | 159270 | 0 | 6408320 | 18579 |
| plan | plan-reviewer | claude-opus-5-5 | 42 | 134969 | 600354 | 39920 |
missing exit=1
```
