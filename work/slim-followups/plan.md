# slim-followups: fenced PR titles, pre-merge SHA reminder, release #119

**Slug:** slim-followups · **Date:** 2026-12-24 · **Status:** implemented

## Goal

Three small gaps remain after v2026.12.1, and #119 (`/docs` follows the profile's PR rules, so it never merges in `work-slim`) is on `main` but unreleased.

1. Registry `harness release` reads the PR title from any `PR title:` line in the plan's Release section, including one inside a fenced example. A fenced example placed before the real line becomes the PR title (`work/slim-no-release/deferrals.md`, codex round 4).
2. The `work-slim` pre-merge SHA check runs only while Claude's session is alive. `/3-review` step 8 already says to check that `Reviewed-SHA` starts with the PR source commit hash, but `Head-SHA` and `Promote-SHA` drafts have no such line, and nothing tells the Owner to make the check when merging later (code-reviewer round 4).
3. `/4-release` step 5 asks for a manual "confirm `HEAD` carries `v<version>`" check that is easy to get wrong on a lightweight tag (`work/profile-hot/retro.md`). `scripts/publish.sh` already refuses an untagged HEAD with `git tag --points-at HEAD`, so the prose check is redundant.

Deferrals ledger: entry 1 (`/docs` merging) was closed by #119. Entry 3 (the `/docs` "never goes through `/3-review` or `/4-release`" line names a stage registry mode lacks) is dropped: the line is true in both modes, and it names stages to rule them out, not to call them. Entries 2 and 4 are items 1 and 2 above.

Done means a fenced `PR title:` line is never read as the title, the `work-slim` handoff tells the Owner what to compare, step 5 drops the manual check, and the release ships #119 to the template.

## Approach

- `release.sh`: read the title from the Release section with fenced lines dropped. Add a small awk filter after `plan_section "Release"` that skips lines from an opening ```` ``` ````/`~~~` fence to its matching close, using the same fence rule as `plan_section`. `plan_section` itself stays as is: the Goal and Acceptance criteria copied into `pr.md` keep their fences.
- `work-slim.md`: in the PR-handling paragraph, after the `git fetch origin` check, add one sentence: the handoff tells the Owner to check, before merging, that the draft's `Reviewed-SHA`, `Head-SHA` or `Promote-SHA` starts with the PR's source commit hash (Bitbucket shows a short hash).
- `4-release/SKILL.md` step 5: delete "confirm `HEAD` carries `v<version>`, then" so it says to run `bash scripts/publish.sh`; the script enforces the tag. Add a sub-bullet: non-zero → report the output and stop.
- `ARCHI.md`: the `release.sh` entry says the title is read outside fences, and the `/docs` sentence says a profile that reserves opening and merging PRs for the Owner gets a handed-over draft instead. This also heals the staleness from #119.

Out of scope: `extract_release_note` reads `Release note:` from the whole plan, fences included, in both modes. Fixing it changes repo-mode behavior and many tests; it goes to `work/slim-followups/deferrals.md` for the next `release.sh` change. `work/slim-no-release/deferrals.md` stays as the record of that unit; this Goal says where each entry went.

## Footprint

Files to modify:
- `harness/scripts/release.sh`
- `harness/tests/test-scripts.sh`
- `harness/profiles/work-slim.md`
- `harness/skills/4-release/SKILL.md`
- `ARCHI.md`
- `PLAN.md` (orchestrator: this unit's Now line, replacing the queued `/docs` and `git describe` small fixes)
- `work/slim-followups/deferrals.md` (orchestrator: the `extract_release_note` entry)

Handoff: cites `knowledge/test-helper-contract.md` (the footprint includes `harness/tests/test-scripts.sh`).

Files NOT to touch:
- `harness/skills/docs/SKILL.md` — #119 already landed; this unit only releases it.

## Acceptance criteria

- [ ] In `registry_release_case`, a new `fenced-title` scenario puts a fenced block containing `PR title: Fenced` in the Release section before the real `PR title: Improve demo`. Release exits 0 and `pr.md`'s first line is `Title: Improve demo`.
- [ ] A new `fenced-only-title` scenario puts the only `PR title:` line inside a fenced block. Release refuses with `missing a PR title: line`, writes no `pr.md` and never runs the gate.
- [ ] Mutation: the implementer reports `test-scripts.sh` output showing `registry release fenced-title` and `registry release fenced-only-title` failing with the fence filter removed, then passing with it restored.
- [ ] The existing `bold-title`, `no-title`, `empty-title` and `template-title` scenarios still pass, and `registry_release_flow`'s existing assertions that fenced Goal and Acceptance-criteria content survives in `pr.md` still pass.
- [ ] `harness/profiles/work-slim.md` contains a sentence telling the Owner, at handoff, to check before merging that the draft's `Reviewed-SHA`, `Head-SHA` or `Promote-SHA` starts with the PR's source commit hash.
- [ ] `harness/skills/4-release/SKILL.md` step 5 contains no manual tag check, still says to run `bash scripts/publish.sh` (`publish.sh` already refuses an untagged HEAD), and has a sub-bullet saying a non-zero exit is reported and stops.
- [ ] `ARCHI.md`'s `/docs` sentence says that where the profile reserves opening and merging PRs for the Owner, `/docs` hands over a draft instead, and its `release.sh` entry says the registry title is read outside fences (diff inspection).
- [ ] `harness gate` passes and `harness archi-fresh wt/slim-followups` exits 0.

## Release

Release note: Registry `harness release` ignores fenced `PR title:` examples; `work-slim` handoffs remind the Owner to compare the PR's source commit with the draft's SHA; `/4-release` step 5 drops the manual tag check, which `publish.sh` already enforces; ships #119 (`/docs` follows the profile's PR rules and never merges in `work-slim`).

Registry mode only: write an imperative title under 70 characters.

PR title: Ignore fenced PR titles and remind the Owner to check the SHA

## Demonstration

```sh
H="$PWD/harness/bin/harness"
T=$(cd -P "$(mktemp -d)" && pwd)
export HARNESS_HOME="$T/home"
g() { git -c user.name=d -c user.email=d@d "$@"; }
git init -q -b main "$T/repo"
cd "$T/repo"
printf '#!/usr/bin/env bash\necho ok\n' >ok.sh
git add -A; g commit -qm init
git init -q --bare "$T/origin.git"
git remote add origin "$T/origin.git"; git push -q origin main
S=$(bash "$H" register 2>/dev/null)
printf 'worktrees:\n  dir: %s/wts\n' "$T" >"$S/config.yaml"
WT=$(bash "$H" worktree add demo 2>/dev/null)
echo 'echo more' >>"$WT/ok.sh"; g -C "$WT" commit -qam change
sha=$(git -C "$WT" rev-parse HEAD)
mkdir -p "$S/work/demo"; touch "$S/ARCHI.md" "$S/work/demo/handoff.md"
plan() { printf '## Goal\n\nWhy it matters.\n\n## Acceptance criteria\n\n- works\n\n## Release\n\nRelease note: More output.\n\n```\nPR title: Example only\n```\n%s\n\nPlan verdict: APPROVE\nCode-review verdict: APPROVE\nReviewed-SHA: %s\n' "$1" "$sha" >"$S/work/demo/plan.md"; }
plan ''
bash "$H" release demo 2>&1 || echo "refused exit=$?"
head -n 1 "$S/work/demo/pr.md" 2>/dev/null || echo "no pr.md"
plan 'PR title: Print more output from ok.sh'
touch "$S/ARCHI.md"
bash "$H" release demo >/dev/null 2>&1
head -n 1 "$S/work/demo/pr.md"
```
Expected: a `missing a PR title: line` refusal with `refused exit=1` and `no pr.md`, then `Title: Print more output from ok.sh` (before the fix: `Title: Example only` both times).

## Review

Round 1 (plan-reviewer): REVISE, 7 findings, all applied. The demo now puts the fenced example before the real title and prints the first-run draft. Step 5's manual tag check is deleted instead of reworded, since `publish.sh` enforces it. The Goal accounts for all four deferrals. ARCHI's `/docs` sentence is in scope. `extract_release_note`'s fence gap is named out of scope. The mutation and work-slim criteria are concrete.

Round 2 (plan-reviewer): REVISE, 6 findings, all applied. The SHA prefix check now runs the right way round (the draft's full SHA starts with Bitbucket's short hash). The release note matches the approach. Step 5 says what to do when `publish.sh` refuses. The ARCHI `release.sh` wording has a criterion. The ledger moves and the handoff citation are named.

Owner approval (2026-12-24): approved over round 2's REVISE; all findings were applied and were wording-level, so no third round.
Plan verdict: APPROVE

Code review round 1: code-reviewer APPROVE (3 LOWs). Codex REQUEST CHANGES, one HIGH: fences indented by up to three spaces still let an example title through. Fixed in followup 1: `release.sh` defines one fence rule shared by `plan_section` and the title filter, accepting 0–3 space indentation, with `indented-fenced-title` and `tilde-fenced-title` tests (mutations recorded in `notes.md`). This also closed both round-1 LOWs about the copied rule and the missing `~~~` test.
Code review round 2: both APPROVE. Open LOWs, not blocking: `/docs` step 4's condition ("if the profile says who opens and merges PRs") is broader than its action (from #119); an info string containing backticks is still treated as an opening fence (unchanged); `demo.sh` still reads only column-1 fences, while `plan_section` now accepts indented ones.
Code-review verdict: APPROVE
Codex-review verdict: APPROVE
