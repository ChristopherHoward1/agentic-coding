# Retro: night-queue-followups (v2026.11.10)

1. **What did the gate miss that a reviewer caught?** Nothing blocking. Code review approved in round 1, with one MEDIUM (deferred) and four LOWs. The one criterion the gate couldn't cover, that a missed bound leaves no processes behind, was verified only by the Claude reviewer's mutation runs, because codex's sandbox denies `ps`/`pgrep`. → Covered by lesson 3; not routed separately.
2. **What did every check miss?** Nothing new. The night-queue real-session check is still open and waits for the Owner's first real night. → `not worth keeping`: it is already in `work/night-queue/deferrals.md`.
3. **What got re-derived that a doc would have prevented?** The races in a signal-handler test:
   - the order of the stub's setup;
   - `timeout` signalling the whole process group;
   - KILL cleanup when the bound is missed;
   - leftover processes from codex's sandboxed mutation runs, which left two `sleep 600` orphans.

   Plan review round 1 raised the first three, and the orchestrator found the orphans. → `contextual`: a "Testing a signal handler" section in `knowledge/test-helper-contract.md`.
4. **What friction repeated from a prior retro?** None. Review latency, the friction in `night-queue`, didn't recur: plan review took two rounds (night-queue took four) and code review took one. Re-recording the deferrals as a named follow-up unit worked as intended. → `not worth keeping`: there's nothing to change.
