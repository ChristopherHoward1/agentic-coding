The implementer contract precedes this handoff — it is your contract.
Follow its build-discipline section while staying inside the plan footprint.

Work unit: /Users/cboyfly/Documents/repos/agentic-coding/work/slim-no-release/plan.md  (read it in full; it is your source of truth)
Branch: wt/slim-no-release (already checked out in this worktree — verify with `git branch --show-current` before changing anything)

Footprint (from the plan, repeated here as the hard boundary):
- harness/scripts/release.sh
- harness/scripts/state.sh
- harness/tests/test-scripts.sh
- harness/CONSTITUTION.md
- harness/profiles/work-slim.md
- harness/profiles/work.md
- harness/skills/1-plan/SKILL.md
- harness/skills/1-plan/prompts/plan.tpl
- harness/skills/2-implement/SKILL.md
- harness/skills/3-review/SKILL.md
- harness/skills/4-release/SKILL.md
- harness/skills/5-retro/SKILL.md
- README.md
- ARCHI.md
- work/slim-no-release/mutations.md (new)

PLAN.md is the orchestrator's: do not edit it.

Every edit the plan names is authorized; stop only for an edit outside the footprint.
Nothing is committed while you work, so reads through `HEAD` (`git archive`, `git show HEAD:…`) will not see your changes.

Key constraints:
- Read knowledge/test-helper-contract.md before touching the suite: macOS Bash 3.2 ignores a failing mid-function `[[ ]]` under `-e`, so every assertion in a case ends in `|| return 1`.
- Read knowledge/silent-no-op-hazards.md before the mutation checks. For each mutated guard, prove the mutation landed (diff), show the failing check, then restore it. Record this in work/slim-no-release/mutations.md. Use TEST_FILTER=<regex> for fast runs.
- Mutate at least: the missing/empty PR title refusal, its position before the gate, and the retro.md non-empty check in state.sh.
- Existing registry cases in harness/tests/test-scripts.sh need edits: the next_action/stage assertions in registry_flow and registry_release_flow, and a `PR title:` line in the registry_release_flow and registry_release_case plan fixtures. Add no-title and empty-title scenarios. Leave repo-mode cases unedited.
- Repo-mode behavior of release.sh and state.sh must not change.
- The exact state string is `write the PR draft (/3-review step 8)`. Keep step 8 as the number of the hand-off step in /3-review, so the reference stays right.
- In plan.tpl the `PR title:` line must be clearly marked registry mode only, and an unfilled or explanatory placeholder must not be placed so that it reads as a second real `PR title:` line.
- Prose: plain, short, imperative, matching the surrounding style. CONSTITUTION.md is hot context, so add as few lines as possible. In work-slim.md keep the Explore and Promote lanes and the PR description section intact except where the plan names a change; renumber Promote to 3.
- The wording in work-slim.md is read cold by a session that tends to fall back to the full loop. Say plainly in the Ship lane that there is no release stage: no /4-release, VERSION, CHANGELOG or tag.

When done:
1. Run harness gate from the repo root — it must pass.
2. Run the plan's demonstration with `harness demo slim-no-release`; it must exit 0 with the expected output.
3. Print a final summary: what changed and why, criteria partially met (if any), out-of-scope observations.
