# Registry mode drops the release stage; PR drafts carry a title

**Slug:** slim-no-release · **Date:** 2026-12-17 · **Status:** implemented

## Goal

The Owner's work sessions on `work-slim` still run the full TRIP. They want every code PR there to go `/1-plan` → `/2-implement` → `/3-review` → `/5-retro` with no release stage, and the PR draft to open with a title.

Causes, checked in the source:

1. The harness text sends them to release. The hot-tier constitution declares the five-stage loop and "Full TRIP autonomy", `/3-review` step 8 says "proceed through the full `/4-release` TRIP", and `harness state` returns `/4-release` for an approved registry unit.
2. `work-slim.md` itself calls `/4-release` in the Loop lane, skips `/5-retro`, and has a Ship lane with neither plan nor retro.
3. `harness release` writes `pr.md` with no title. The title exists only as profile prose added in #116, and #116 never reached the public template (last sync: v2026.12.0), so work machines don't have it.

Done means a registry unit goes from review approval to a titled `pr.md` to `/5-retro` without any text or script naming `/4-release`, and the change is released so the template carries it and #116.

Owner decisions (2026-12-17): keep `/2-implement`; the flow applies to all code PRs, not only big changes.

## Approach

Keyed on registry mode, not on the profile. Registry mode already has no version, changelog, tag or forge call, so `/4-release` there only runs one script. `state.sh` already branches on mode.

- **`harness/scripts/release.sh`, `registry_release`:** read one line `PR title: <title>` from the plan, the same way `extract_release_note` reads the release note. Refuse when it is missing or empty, before the fetch and the gate, with a message containing `missing a PR title: line` that also says the fix: add `PR title: <title>` to the plan's Release section and re-run. Plans already approved at work lack the line; no re-review is needed, because a registry plan isn't in the reviewed commit. Write `Title: <title>` and a blank line above `## What`. Everything else in the registry path is unchanged. The script keeps its name: it's the deterministic PR-draft writer, called by `/3-review`. Repo mode never reads the line.
- **`harness/scripts/state.sh`, registry branch, after review approval:**
  - `pr.md` missing, its SHA differs from the plan's, or it still has the script's `_Fill in before opening the PR._` line → `stage: pr`, `next_action: write the PR draft (/3-review step 8)`. It must differ from the plain `/3-review` that means "needs review", or a cold session restarts an approved review.
  - otherwise `retro.md` missing or empty → `stage: retro`, `next_action: /5-retro`
  - otherwise not merged → `stage: pr`, `next_action: merge the PR (work/<slug>/pr.md)`
  - otherwise `done` / `none`
  - Retro comes before merge because the Owner merges later in the Bitbucket UI, when the session is gone. Repo-mode output is unchanged.
- **`/3-review`:** add an entry rule: in registry mode, when `harness state` says `write the PR draft` and `wt/<slug>` is still at `Reviewed-SHA`, resume at step 7 (the ARCHI heal), then step 8. Step 3's "moves an approved unit to `release`" becomes `pr`. Step 8 in registry mode: run `harness release <slug>`, which re-gates the reviewed SHA and writes `pr.md`. On a non-zero exit, report the output and stop; on a base refusal, rebase and re-run `/3-review`, never re-stamp. Then fill in Out of scope and any profile-required `EVAL_METRIC`, follow the profile's PR description rules, keep the `Title:` and `Reviewed-SHA:` lines, hand the draft over as the profile says (the Owner or the profile pushes and opens the PR; before merging, check that `Reviewed-SHA` starts with the PR source commit hash), and go to `/5-retro`. A re-run overwrites `pr.md`. Repo mode keeps the `/4-release` handoff.
- **`/4-release`:** replace the lane check with "Registry mode has no release stage: stop and point to `/3-review` step 8." Remove the registry text from steps 1 and 2.
- **`/5-retro`:** the input is a released unit, or in registry mode a unit whose `pr.md` is written. In registry mode a routing that would edit `harness/` is written in the retro for the Owner to carry to the harness repo, not turned into a `/1-plan` unit.
- **`/1-plan`, `/2-implement` lane checks:** "continue only for a Loop-lane unit" → "continue only when the chosen lane runs this skill". Add a `PR title:` line to `plan.tpl`'s Release section, marked registry mode only, imperative and under 70 characters. `/2-implement`'s rule that `wt/<slug>` reaches `main` only through `/4-release` is scoped to repo mode.
- **`CONSTITUTION.md`:** state under the loop that registry mode has no `/4-release`: `/3-review` ends by writing the PR draft, then `/5-retro`. Scope "Full TRIP autonomy" and invariant 5 to repo mode.
- **`work-slim.md`:** three lanes.
  - *Explore* unchanged.
  - *Ship* covers every code change that reaches a PR: `/1-plan` → `/2-implement` → `/3-review` → `/5-retro`, never `/4-release`. It replaces both Ship and Loop. Keep the move-out-of-notebook-with-tests rule, the Owner handoff, and the squash/rebase note. Constitution small fixes (typos, one-liners, config tweaks) still skip the loop, with a gate run and a titled, unreviewed PR draft.
  - *Promote* unchanged.
  - Update the intro, the **Lessons** section ("No retro stage" is no longer true) and the Implementer runtime line ("for the rare change that runs `/2-implement`").
- **`work.md` line 18:** "use the base PR-merge release flow" becomes: none in registry mode; `/3-review` writes the PR draft.
- **`PLAN.md`:** add one Decisions line superseding the 2026-10-19 `work-slim` lane decision.
- **`README.md`, `ARCHI.md`:** update the lane list, the loop description for registry mode, the state stages, and the `pr.md` title.

Alternative considered: key it on `work-slim` only. Rejected because `state.sh` would need profile parsing, and other registered projects would keep a release stage that releases nothing.

## Footprint

Files to modify:
- `harness/scripts/release.sh`
- `harness/scripts/state.sh`
- `harness/tests/test-scripts.sh` (follow `knowledge/test-helper-contract.md`)
- `harness/CONSTITUTION.md`
- `harness/profiles/work-slim.md`
- `harness/profiles/work.md`
- `harness/skills/1-plan/SKILL.md`
- `harness/skills/1-plan/prompts/plan.tpl`
- `harness/skills/2-implement/SKILL.md`
- `harness/skills/3-review/SKILL.md`
- `harness/skills/4-release/SKILL.md`
- `harness/skills/5-retro/SKILL.md`
- `README.md`
- `ARCHI.md`
- `work/slim-no-release/mutations.md` (new: each mutation, proof it landed, the failing check)
- `PLAN.md` (orchestrator: this unit's Now line and the superseding Decisions line)

## Acceptance criteria

- [ ] In a registry fixture, `harness release demo` writes a `pr.md` whose first line is `Title: <the plan's PR title>`, whose second line is blank, and whose last line is still `Reviewed-SHA: <sha>`.
- [ ] A plan with no `PR title:` line, or an empty one, makes `harness release` exit non-zero with `missing a PR title: line`, write no `pr.md`, and not run the gate (the fixture's gate marker is absent).
- [ ] Repo-mode release succeeds on a plan without a `PR title:` line (existing cases stay green, unedited).
- [ ] For an approved registry unit, `harness state` reports in order: `pr` + `write the PR draft (/3-review step 8)`; the same while `pr.md` still has the `_Fill in before opening the PR._` line; `retro` + `/5-retro` once `pr.md` matches and is filled in; `pr` + `merge the PR (work/demo/pr.md)` once `retro.md` is non-empty; `done` once the SHA is in the integration ref. An empty `retro.md` still reports `/5-retro`. The suite asserts that none of these outputs contains `/4-release`.
- [ ] Repo-mode `harness state` cases are unedited and pass.
- [ ] `grep -nE '^[0-9]+\. \*\*' harness/profiles/work-slim.md` returns exactly Explore, Ship and Promote.
- [ ] Every hit of `grep -rnE '4-release|harness release' harness/CONSTITUTION.md harness/skills harness/profiles` is scoped to repo mode, says registry mode doesn't run the stage, or is `/3-review` step 8's `harness release` call.
- [ ] The title refusal and the retro check have each been shown to fail the suite when mutated, with the mutation verified to have landed (`knowledge/silent-no-op-hazards.md`), recorded in `mutations.md`.
- [ ] `harness gate` passes; `harness archi-fresh wt/slim-no-release` exits 0.

## Release

Release note: Registry mode has no release stage: `/3-review` ends by writing the PR draft and `/5-retro` follows; `pr.md` opens with a `Title:` line taken from the plan's new `PR title:` line, and `harness release` refuses without it; `work-slim` runs every code PR through plan, implement, review and retro, uses `dev` as its integration branch, and leaves Bitbucket PR creation and merging to the Owner.

## Owner steps after release (not a review criterion)

On the work machine: pull the template, run `harness install`, run `harness register` in each work repo, and confirm the state dir's `CLAUDE.md` imports `profiles/work-slim.md`. Without that import the lanes never load, whatever this unit changes. Units already merged there without a `retro.md` will show `/5-retro` in `harness state`; ignore them or write a one-line retro.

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
printf '## Goal\n\nWhy it matters.\n\n## Acceptance criteria\n\n- works\n\n## Release\n\nRelease note: More output.\n\nPlan verdict: APPROVE\nCode-review verdict: APPROVE\nReviewed-SHA: %s\n' "$sha" >"$S/work/demo/plan.md"
bash "$H" release demo 2>&1 || echo "refused exit=$?"
printf '\nPR title: Print more output from ok.sh\n' >>"$S/work/demo/plan.md"
bash "$H" state demo | tail -n 1
bash "$H" release demo >/dev/null 2>&1
head -n 3 "$S/work/demo/pr.md"
bash "$H" state demo | tail -n 1
sed -i.bak 's/^_Fill in before opening the PR\._$/Nothing else./' "$S/work/demo/pr.md"
bash "$H" state demo | tail -n 1
echo learned >"$S/work/demo/retro.md"
bash "$H" state demo | tail -n 1
```
Expected: a `missing a PR title: line` refusal with `refused exit=1`, `next_action: write the PR draft (/3-review step 8)`, then `Title: Print more output from ok.sh`, a blank line and `## What`, then the same draft action while the draft is unfinished, then `next_action: /5-retro`, then `next_action: merge the PR (work/demo/pr.md)`.

## Review

**Round 1 (plan-reviewer): REVISE.** Applied all nine findings: a distinct state action plus a `/3-review` entry rule (1); `work.md` in the footprint (2); the push and SHA-check instructions moved to step 8 (3); two stale lines named (4); grep-checkable criteria and a suite assertion (5); Owner steps after release (6); a superseding decision (7); a refusal that states its fix (8); the small-fix exemption raised with the Owner (9). The reviewer prototyped the change and the demonstration told old from new.

Owner approval (2026-12-17): approved over the round-1 REVISE with all nine findings applied, including registry-wide scope, the small-fix exemption, and release to `main` and the public template.
Plan verdict: APPROVE

**Code review round 1:** code-reviewer APPROVE, codex REQUEST CHANGES. Codex HIGH: `state` moved to `/5-retro` as soon as the script wrote `pr.md`, so an interrupted session left an unfinished draft. Fix: the script's Out of scope placeholder marks the draft unfinished, and step 8 replaces it last. The `state` bullet, its criterion and the demonstration are updated to match.

**Code review round 2:** code-reviewer APPROVE, codex REQUEST CHANGES. Two codex HIGHs, both about a session stopping between two steps. The draft marker was replaced before the handoff, and `retro.md` was written before its routings were applied. Fix: reorder the prose so the file that advances `state` is written last in both stages. No script change.

**Code review round 3:** code-reviewer APPROVE, codex REQUEST CHANGES. Codex HIGH: resuming at step 8 skips step 7's ARCHI heal, so `harness release` refuses a stale `ARCHI.md` and every later session repeats it. Fix: resume at step 7, and step 8 heals a stale `ARCHI.md` before one re-run. Two LOW wording fixes from #116 in `work-slim.md` go in the same pass.

Owner approval (2026-12-17): a fourth review round past the 3-round cap, and release if both reviewers approve.

**Code review round 4:** both reviewers APPROVE. One MEDIUM and two LOW findings are in `deferrals.md`.

Code-review verdict: APPROVE
Codex-review verdict: APPROVE
