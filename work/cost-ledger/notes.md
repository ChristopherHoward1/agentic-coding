# Implementer notes — cost-ledger

## Dispatch 1 summary

Implemented `harness cost <slug>` and added the retro, README, and architecture updates. The ledger reads Claude and Codex transcripts, attributes usage by unit and actor, and prints per-model totals.

Validation passed: `harness gate` reported 467 script tests and 6 publish tests passing. `harness archi-fresh` passed, and the pinned `statusline` and `notebook-gate` demonstration totals matched.

The hermetic fixture covers most requested cases, but it does **not** include an explicit plain Bash `harness …` tool-use entry with usage after the plan write. That acceptance criterion is therefore only partially met. No out-of-scope files were changed.
