# Retro — profile-hot (v2026.12.0)

1. **What did the gate miss that a reviewer caught?**
   - Codex caught that clearing `profile:` left a stale profile import in place. The CONSTITUTION refresh rule only fired on a named mismatch.
   - Code-reviewer mutation testing caught two unpinned guards: the profile-name regex (`../CONSTITUTION` exists, so the file-exists check alone let it through), and omitted `--name` defaulting to the stored entry.

   Both were fixed in followup 1 and are now pinned by tests. → `not worth keeping`: the mutation-testing practice that caught them is already a Decision.
2. **What did every check miss?**
   - **The original bug.** For many sessions, work-slim's lanes were missing from the hot tier, and nothing noticed. The constitution said "read `config.yaml` at session start", which is an instruction, not a mechanism, and fresh sessions skipped it. → `process`: a `PLAN.md` Decision (2026-12-02).
   - **Linked registry worktrees load no harness context at all.** This predates the unit; the Owner deferred it to its own unit. → `mechanical`, outside the retro boundary (`harness/scripts/worktree.sh`). It becomes `/1-plan` unit `registry-worktree-imports`, queued in `PLAN.md → Now`.
3. **What got re-derived that a doc would have prevented?** `/4-release` step 5 says "confirm `HEAD` carries `v<version>`". The obvious check, `git describe --exact-match HEAD`, fails because `tag-after-merge` creates a lightweight tag, so I re-derived that it needs `--tags`. → `mechanical`, outside the retro boundary (`harness/skills/4-release/SKILL.md`). It becomes a small-fix: name `git describe --tags --exact-match HEAD` in step 5. Queued in `PLAN.md → Now`.
4. **What friction repeated from a prior retro?** Plan-review churn: four rounds. In round 1 the reviewer offered a simpler version (guard plus constitution line, no import). The orchestrator declined it in the plan without putting the choice to the Owner. That repeats `cost-ledger` (2026-11-29), and the Decision written then already covers it, so it went unfollowed, not missing. The Owner later asked for round 4 rather than approving over the round-3 REVISE. → `not worth keeping`: the existing 2026-11-29 Decision is the rule. A duplicate line wouldn't make it more likely to be followed.

## Cost

The orchestrator row is partial because the ledger was taken mid-retro.

| Stage | Actor | Model | Input | Cache write | Cache read | Output |
|---|---|---|---|---|---|---|
| plan | plan-reviewer | claude-opus-5-5 | 82 | 183356 | 1214426 | 43909 |
| implement | implementer | gpt-6.1-terra | 86761 | 0 | 1494400 | 5830 |
| review | code-reviewer | claude-opus-5-5 | 60 | 125113 | 890507 | 18680 |
| review | codex-reviewer | gpt-6.1-terra | 45995 | 0 | 209408 | 1514 |
| all | orchestrator | claude-opus-5-5 | 156 | 84589 | 7226755 | 34775 |
| total |  | claude-opus-5-5 | 298 | 393058 | 9331688 | 97364 |
| total |  | gpt-6.1-terra | 132756 | 0 | 1703808 | 7344 |
