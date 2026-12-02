The implementer contract precedes this handoff — it is your contract.
Follow its build-discipline section while staying inside the plan footprint.

Work unit: /Users/cboyfly/Documents/repos/agentic-coding/work/profile-hot/plan.md  (read it in full; it is your source of truth)
Branch: wt/profile-hot (already checked out in this worktree — verify with `git branch --show-current` before changing anything)

Footprint (from the plan, repeated here as the hard boundary):
- harness/scripts/register.sh
- harness/tests/test-scripts.sh
- harness/CONSTITUTION.md
- harness/skills/init/SKILL.md
- harness/skills/1-plan/SKILL.md
- harness/skills/2-implement/SKILL.md
- harness/skills/4-release/SKILL.md
- README.md
- ARCHI.md (targeted edit only: the `lib/project.sh`/`register.sh` paragraph and the hot-tier Layout line)

Do not touch `harness/profiles/*.md` or `PLAN.md`.

Every edit the plan names is authorized; stop only for an edit outside the footprint.
Nothing is committed while you work, so reads through `HEAD` (`git archive`, `git show HEAD:…`) will not see your changes.

Key constraints:
- `register.sh` runs under `set -euo pipefail`. The profile read must not fail when `config.yaml` is absent, has no `profile:` line, or has an empty value. Use `awk` (or builtins), not a `grep | sed` pipeline.
- All validation (an unknown or invalid profile name, and the existing argument checks) must happen before any write. The writes are the state dir, `CLAUDE.md`, `CLAUDE.local.md` and `info/exclude`. A refused call leaves the existing generated `CLAUDE.md` byte-identical.
- The argument defaulting applies only in registry mode and only to flags that were omitted. `--name` defaults to `${STATE_DIR##*/}` and `--subdir` to `PROJECT_SUBDIR`. Explicit arguments that differ from the existing entry still die at the existing check.
- Invert the test assertion at `harness/tests/test-scripts.sh:2555` (`registry_run register --name repo-app && exit 1`), as the plan describes. Do not weaken any other existing assertion.
- `CONSTITUTION.md` must end at 50 lines or fewer (it starts at 47). Edit the existing Hot/Warm tier lines and the existing Config paragraph in place.
- Use the lane-guard wording from the plan's Approach verbatim (substituting real backticks/paths), as the first line under `## Steps` in each of the three skills.
- Match the surrounding style. Bash 3.2 compatibility (macOS) matters for `register.sh`.

When done:
1. Run harness gate from the repo root — it must pass.
2. Print a final summary: what changed and why, criteria partially met (if any), out-of-scope observations.
