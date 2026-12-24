The implementer contract precedes this handoff — it is your contract.
Follow its build-discipline section while staying inside the plan footprint.

Work unit: /Users/cboyfly/Documents/repos/agentic-coding/work/slim-followups/plan.md  (read it in full; it is your source of truth)
Branch: wt/slim-followups (already checked out in this worktree — verify with `git branch --show-current` before changing anything)

Footprint (from the plan, repeated here as the hard boundary):
- harness/scripts/release.sh
- harness/tests/test-scripts.sh
- harness/profiles/work-slim.md
- harness/skills/4-release/SKILL.md
- ARCHI.md
- PLAN.md (only the Now line, as specified below)

Every edit the plan names is authorized; stop only for an edit outside the footprint.
Nothing is committed while you work, so reads through `HEAD` (`git archive`, `git show HEAD:…`) will not see your changes.

Key constraints:
- Read `knowledge/test-helper-contract.md` before touching `harness/tests/test-scripts.sh`. Bash 3.2: every `[[ ]]` assertion inside a test function needs `|| return 1`.
- The title fix filters fenced lines out of `plan_section "Release"` output only for the title read (around `release.sh:349`). Do not change `plan_section` itself: Goal and Acceptance criteria copied into `pr.md` keep their fences. Use the same fence open/close rule as `plan_section` (``` or ~~~ runs; a close is the same character, at least as long, followed only by whitespace).
- Add the `fenced-title` and `fenced-only-title` scenarios to `registry_release_case` and its spec list. `fenced-title` must be built so the fenced `PR title: Fenced` block comes before the real `PR title: Improve demo` line; assert release exits 0 and `pr.md` line 1 is `Title: Improve demo`. `fenced-only-title` must refuse with `missing a PR title: line`, leave no `pr.md`, and not run the gate (the existing marker assertion covers that).
- Mutation evidence is required: remove the fence filter, run `TEST_FILTER='registry release fenced' bash harness/tests/test-scripts.sh` (or the equivalent filter this suite supports), show both new cases fail, restore, show both pass. Put the commands and outputs in your final summary.
- `work-slim.md`: one sentence in the PR-handling paragraph (line ~18) telling the Owner at handoff to check before merging that the draft's `Reviewed-SHA`, `Head-SHA` or `Promote-SHA` starts with the PR's source commit hash.
- `4-release/SKILL.md` step 5: delete "confirm `HEAD` carries `v<version>`, then" and add a sub-bullet `- Non-zero → report the output and stop.`
- `ARCHI.md`: targeted edits only — the `release.sh` entry says the registry PR title is read from the Release section outside fences; the `/docs` sentence says that where the active profile reserves opening and merging PRs for the Owner, `/docs` pushes the branch and hands over a titled draft instead.
- `PLAN.md` Now: in the **Next:** bullet, replace the two sentences "Small fix: `/docs` must not merge in `work-slim`, plus the other entries in `work/slim-no-release/deferrals.md`. Small fix: `/4-release` step 5 names `git describe --tags --exact-match HEAD` (tags are lightweight; `work/profile-hot/retro.md`)." with "In flight: `slim-followups` (fenced PR titles, the `work-slim` pre-merge SHA reminder, `/4-release` step 5's tag check; releases #119)." Touch nothing else in PLAN.md.
- Do not touch `harness/skills/docs/SKILL.md` or anything under `work/`.

When done:
1. Run harness gate from the repo root — it must pass.
2. Run `harness demo slim-followups` from the worktree root and confirm the output matches the plan's Expected line.
3. Print a final summary: what changed and why, criteria partially met (if any), the mutation evidence, out-of-scope observations.
