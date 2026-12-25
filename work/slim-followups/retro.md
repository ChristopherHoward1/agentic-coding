# Retro: slim-followups (v2026.12.2)

1. **What did the gate miss that a reviewer caught?** Codex (round 1, HIGH) found that a fence indented by up to three spaces still let an example `PR title:` through. The plan had copied `plan_section`'s column-1 rule on purpose. → `not worth keeping`: one followup fixed it, and the rule now lives in one place in `release.sh`. `demo.sh` still reads column-1 fences only, recorded as a LOW in the plan's Review.
2. **What did every check miss?** Nothing that shipped broken. Three LOWs stay open: `/docs` step 4's condition is broader than its action (from #119; queued as a small fix in `PLAN.md → Now`), an info string containing backticks still opens a fence, and `demo.sh` and `plan_section` handle indented fences differently. → `not worth keeping` as lessons; the first is queued and the other two need an unusual plan to matter.
3. **What got re-derived that a doc would have prevented?** The queued `/4-release` step 5 fix (name `git describe --tags`) turned out redundant, because `scripts/publish.sh` already refuses an untagged HEAD. The plan-reviewer caught it with ARCHI's "enforcement never lives in skill prose". → `not worth keeping`: the rule already exists and worked at plan review.
4. **What friction repeated from a prior retro?** Plan review again ended on a wording-level REVISE that the Owner approved over (also in `slim-no-release`). After the followup, ARCHI went stale before round 2, and the 2026-11-25 decision healed it without spending a review round, as intended. → `not worth keeping`: both worked as designed.

## Cost

| Stage | Actor | Model | Input | Cache write | Cache read | Output |
|---|---|---|---|---|---|---|
| plan | plan-reviewer | claude-opus-5-5 | 38 | 83930 | 443068 | 17778 |
| implement | implementer | gpt-6.1-terra | 73307 | 0 | 1918928 | 6798 |
| review | code-reviewer | claude-opus-5-5 | 94 | 249366 | 1615914 | 21311 |
| review | codex-reviewer | gpt-6.1-terra | 44439 | 0 | 198513 | 1232 |
| all | orchestrator | claude-opus-5-5 | 120 | 349643 | 5718530 | 26791 |
| total |  | claude-opus-5-5 | 252 | 682939 | 7777512 | 65880 |
| total |  | gpt-6.1-terra | 117746 | 0 | 2117441 | 8030 |
