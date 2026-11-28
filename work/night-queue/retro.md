# Retro: night-queue (v2026.11.9)

1. **What did the gate miss that a reviewer caught?**
   - **Five HIGHs over two code-review rounds, all gaps in the guard set rather than broken code:**
     - the `pushurl` env broke fixture remotes;
     - the prompt skipped the step-7 ARCHI check;
     - snapshots missed separate push URLs;
     - later units weren't re-validated after the sync;
     - Ctrl-C left the session running (MEDIUM, fixed).
   - **Round-3 mutation testing then found that `night interrupt` doesn't pin the Ctrl-C fix.** Both the foreground-`timeout` bug and the missing kill pass that test.
   - **Routing:** `mechanical`. This becomes `/1-plan night-queue-followups`, which closes the three `deferrals.md` MEDIUMs and the round-3 LOWs. It edits `harness/`, so it is outside the retro boundary.
2. **What did every check miss?** Whether a long foreground command survives in a headless session is still unknown. Claude Code's foreground-sleep guard blocked the `sleep 660` probe the plan specified. → `contextual`: `knowledge/unattended-sessions.md` (probing section). The Owner's first real night is the test.
3. **What got re-derived that a doc would have prevented?** Git's push-block and push-detection semantics: the env reaches fixtures, `pushInsteadOf` doesn't apply to an explicit `pushurl`, and `ls-remote` reads the fetch URL. This took plan rounds 3–4 and code-review rounds 1–2. → `contextual`: `knowledge/unattended-sessions.md`.
4. **What friction repeated from a prior retro?**
   - **Review latency, as in `deferral-sweep`.** The Owner asked at 1h27m whether this was taking too long. This time the cause is known: each re-review round mutation-tested the whole diff again.
   - **Fix:** the Owner scoped round 3 to the guards that had changed, and it found the one real test gap.
   - **Routing:** `process`. A `PLAN.md` decision line (2026-11-28).
- **Orchestrator slip:** the plan-review round-3 dispatch included a severity rule. It is recorded in the plan's Review section. → `not worth keeping`: a one-off, and the reviewer definition already owns severity.
- **Plan review:** four rounds. The Owner approved over round 4's REVISE.
- **Implementation:** one dispatch and three followups (one gate fix, two from code review).
- **Code review:** three rounds; both reviewers approved round 3. Four MEDIUMs are deferred to `night-queue-followups` (`deferrals.md`).
