# Retro — cost-ledger (v2026.11.13)

1. **What did the gate miss that a reviewer caught?**
   - Codex caught that a removed worktrees dir silently dropped the implementer rows.
   - Mutation testing caught that the `/1-plan` marker and look-ahead rules were unpinned.

   Both are fixed, and tests now cover them. → `not worth keeping`: the mutation-testing practice that caught the second is already a Decision (2026-08-28).
2. **What did every check miss?** Nothing known yet. Four reviewer pins were deferred to `deferrals.md`, which names the next unit to touch `cost.sh`. → `not worth keeping`: the deferral ledger already tracks them.
3. **What got re-derived that a doc would have prevented?** The Claude and codex transcript formats: usage repeats per content block, subagent `toolUseId`, task-notification strings, cumulative codex `token_count`, and input that includes cached tokens. The orchestrator and the fresh reviewer re-derived them from raw files in each of six plan rounds. → `contextual`: `knowledge/transcript-formats.md`.
4. **What friction repeated from a prior retro?** Plan-review churn on a design the Owner later cut. This also happened in `harness-publish` (2026-10-19). Round 1 offered a simpler version, a single orchestrator row. The orchestrator chose the bigger per-stage split without asking. Rounds 2–3 hardened a command parser, then the Owner took the simple version. → `process`: a `PLAN.md` Decision (2026-11-29).

## Cost

The orchestrator row is partial because the ledger was taken mid-retro.

| Stage | Actor | Model | Input | Cache write | Cache read | Output |
|---|---|---|---|---|---|---|
| plan | plan-reviewer | claude-opus-5-5 | 316 | 528483 | 6251159 | 125066 |
| implement | implementer | gpt-6.1-terra | 134491 | 0 | 6450304 | 22758 |
| review | code-reviewer | claude-opus-5-5 | 96 | 406574 | 1984484 | 39920 |
| review | codex-reviewer | gpt-6.1-terra | 60899 | 0 | 253824 | 2467 |
| all | orchestrator | claude-opus-5-5 | 200 | 531464 | 12171852 | 66929 |
| total |  | claude-opus-5-5 | 612 | 1466521 | 20407495 | 231915 |
| total |  | gpt-6.1-terra | 195390 | 0 | 6704128 | 25225 |
