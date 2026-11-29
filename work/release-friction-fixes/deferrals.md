# Deferrals — release-friction-fixes

- **Round 1, code-reviewer LOW 3 — `gate.sh`: a failing `cygpath -wp` silently drops the inherited PYTHONPATH.** Deferred: ported unchanged from the work repo's shipped block (plan: "keep the rest unchanged"); unlikely in practice. Lands: a future harness gate unit if it ever bites.
- **Round 1, code-reviewer LOW 4 — `/5-retro` SKILL.md does not itself state the rebase-and-wait merge rule** (only `/4-release` step 6 does), so a standalone `/5-retro` run won't see it. Deferred: outside this unit's footprint. Lands: a later small fix to `harness/skills/5-retro/SKILL.md`.
- **Round 2, code-reviewer LOW — `install.sh`: a mid-loop `ln` failure leaves a partial install** (earlier targets relinked, later ones untouched). Deferred: no copy is left, a rerun recovers; the plan does not ask for all-or-nothing. Lands: only if it bites.
- **Round 2, code-reviewer LOW — `install.sh`'s `rm -rf` on a non-symlink target relies on the preflight having refused non-symlinks.** Deferred: correct today. Lands: whoever loosens the preflight (e.g. a `--force`) must revisit that line.
