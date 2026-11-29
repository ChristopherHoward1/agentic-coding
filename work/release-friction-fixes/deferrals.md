# Deferrals — release-friction-fixes

- **Round 1, code-reviewer LOW 3 — `gate.sh`: a failing `cygpath -wp` silently drops the inherited PYTHONPATH.** Deferred: ported unchanged from the work repo's shipped block (plan: "keep the rest unchanged"); unlikely in practice. Lands: a future harness gate unit if it ever bites.
- **Round 1, code-reviewer LOW 4 — `/5-retro` SKILL.md does not itself state the rebase-and-wait merge rule** (only `/4-release` step 6 does), so a standalone `/5-retro` run won't see it. Deferred: outside this unit's footprint. Lands: a later small fix to `harness/skills/5-retro/SKILL.md`.
