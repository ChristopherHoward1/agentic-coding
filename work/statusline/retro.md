# Retro: statusline (v2026.11.11)

1. **What did the gate miss that a reviewer caught?**
   - **Codex's HIGH:** 21 new cases needed `jq`, which the README calls optional, so the gate needed it too. → `contextual`: a new section in `knowledge/test-helper-contract.md`.
   - **Claude's MEDIUM:** the detached-HEAD guard wasn't pinned, even though the implementer reported all 11 mutations as verified. → `not worth keeping`: Decision 2026-08-28 already says reviewer-run mutations are what pin a guard, and this is that rule working.
2. **What did every check miss?** Nothing known. The real statusline was wired after release and printed `no unit in flight · $12.35` from this checkout.
3. **What got re-derived that a doc would have prevented?** The loop keeps committing to `wt/<slug>` after a gate run: `sync-artifacts`, review verdicts and deferrals. This took plan-review round 1. → `not worth keeping`: the gate record now encodes the rule, since a record stays current across commits that touch only `work/`. `ARCHI.md` describes it, so the next unit that keys on a branch SHA can read it there.
4. **What friction repeated from a prior retro?** Four plan-review rounds again, as in `night-queue`. → `not worth keeping`: every round found real defects (stale for the whole review stage, a test that couldn't fail, a status line in every repo, `exit 2` from `resolve_project`), and round 4 approved. Code review took two rounds.
