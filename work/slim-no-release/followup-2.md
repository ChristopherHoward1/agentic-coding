Independent review requested changes to your implementation of /Users/cboyfly/Documents/repos/agentic-coding/work/slim-no-release/plan.md. You are resuming in the same worktree on branch wt/slim-no-release. PLAN.md and the plan are not yours to edit. These are text edits only: no script or test changes.

Principle: harness state advances on pr.md's placeholder line and on a non-empty retro.md, so each must be the last action of its stage. Otherwise a session that stops midway makes the next one skip the rest.

1. HIGH — harness/skills/3-review/SKILL.md step 8, registry mode: the `_Fill in before opening the PR._` line is replaced before the draft is handed to the Owner. Reorder: rewrite the draft (leaving that line in the file), do any push the profile assigns to Claude, report the verdict, findings summary and gate status and hand over the draft with its real Out of scope text, and only then replace the line in pr.md with that text. Then go to /5-retro. Make the order unambiguous in the prose, and say why in a few words.
2. HIGH — harness/skills/5-retro/SKILL.md: retro.md is written (step 4) before its routings are applied (step 5). In registry mode, retro.md must be written last, after every routing is applied, because a non-empty retro.md marks the stage done. Keep repo mode's order and the step numbers unchanged.
3. LOW — harness/profiles/work-slim.md, the pre-merge check: name the draft's Promote-SHA too, next to Reviewed-SHA and Head-SHA.
4. LOW — harness/profiles/work-slim.md, the Promote PR title template hardcodes "dev"; use `<integration>`.

Check harness/profiles/work-slim.md (handoff paragraph, Lessons) and ARCHI.md for wording that contradicts the new order, and fix it there. Keep prose short. Stay inside the plan's footprint. Run harness gate until it passes, then print an updated summary.
