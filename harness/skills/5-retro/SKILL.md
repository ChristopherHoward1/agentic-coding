---
name: 5-retro
description: Close a work unit by recording lessons and routing each one to the smallest durable project artifact.
---

# /5-retro — retro

Input: a released unit, or in registry mode a unit whose `pr.md` is written; standalone retros for abandoned units are also allowed.

## Steps

1. In registry mode, write directly under `$(harness project)` with the same file boundary; use no retro worktree or PR and skip steps 7–8. In repo mode, **create the retro branch:** from the primary checkout, run `harness worktree add retro-<slug>` and work in the returned worktree on branch `wt/retro-<slug>`. If the worktree already exists, reuse it instead of running worktree.sh add again.
2. **Answer the four questions:**
   - What did the gate miss that a reviewer caught?
   - What did every check miss?
   - What got re-derived that a doc would have prevented?
   - What friction repeated from a prior retro?
3. **Route each answer to exactly one label:**
   - `mechanical` — a `gate.d/` hook or script fix.
   - `contextual` — a `knowledge/` doc, following `knowledge/README.md`: the doc that would have prevented this instance, no bigger.
   - `process` — one line in `PLAN.md` under Decisions.
   - `not worth keeping` — say so explicitly, with why.
4. **Write the retro:** in repo mode, create `work/<slug>/retro.md` on the retro branch. In registry mode, prepare its contents now but write the file only after step 5, as the last action of the stage: a non-empty `retro.md` advances state. Run `harness cost <slug>` and include its output under `## Cost`; on exit 1 write `No usage found.` instead. The orchestrator row is partial because the ledger is taken mid-retro. "Nothing learned" is a valid lesson.
5. **Apply every routing on the retro branch** (in registry mode, in place). An unapplied routing means the stage is not done. In registry mode, then write `work/<slug>/retro.md` as specified in step 4.
6. **Respect the mechanical file boundary:** the retro branch may only touch `knowledge/`, `PLAN.md`, and `work/<slug>/retro.md`. In registry mode, mechanical fixes to the state dir's `scripts/gate.d/` may be applied in place; write any routing that would edit `harness/` in the retro for the Owner to carry to the harness repo. In repo mode, any routing that would edit `harness/` or root `scripts/gate.d/` becomes a `/1-plan` unit named in the retro instead of being applied here.
7. **Publish for review:** push `wt/retro-<slug>` and open a PR to `main`.
8. **Clean up after merge:** run `harness worktree remove retro-<slug>` after the PR merges.

## Rules

- In repo mode, `/5-retro` can run after `/4-release` or standalone for abandoned units.
- Lessons go to one durable place each. Do not duplicate the same lesson across labels.
