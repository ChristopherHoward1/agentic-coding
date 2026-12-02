---
name: 4-release
description: Run the release script for a work unit, then push, PR, and tag autonomously (full TRIP).
---

# /4-release — release

Input: a work unit slug.

## Steps

Lane check: read `profile:` from `$(harness project)/config.yaml`; if `$(harness root)/profiles/<profile>.md` has a `## Lanes` section, continue only for a Loop-lane unit, otherwise stop and name the lane that applies.

1. In registry mode, run `harness release <slug>`. If it exits non-zero, report the output and stop before touching `pr.md`, pushing, or opening a PR. Fill in Out of scope and any profile-required `EVAL_METRIC` for model or data changes in `pr.md`; a re-run overwrites it. The Owner or profile pushes and opens the PR. Before merging, check that `Reviewed-SHA` starts with the PR source commit hash. On a base refusal, rebase and re-run `/3-review`; never re-stamp. Step 2 applies to both modes; steps 3–6 are repo-only. In repo mode, **run the release script:** from the repo root, run `harness worktree sync-artifacts <slug>`, then `harness release <slug> --confirm-delta "none"` (full TRIP: no in-session confirmation; `Confirm-delta` is logged as `none`).
2. **React to the exit code:**
   - Exit 0 → in registry mode, report the `pr.md` path. In repo mode, report the bump commit on the release branch, that no tag exists yet, and that `main` was untouched.
   - Non-zero → report the script output and stop.
3. **Check README drift:** confirm README's loop, skills and Layout sections still match the shipped skills and scripts; fix drift via the small-fix path, never mentioning dogfood-only scripts (README is published).
4. **Push the release branch and open the PR** against `main` autonomously; never push `main` directly. `main` stays protected, so a PR + merge is still required. Wait for checks before merging. If the repo has any file under `.github/workflows/`, run `gh pr checks <n> --watch`. If it prints `no checks reported`, retry every 15 seconds for up to 2 minutes because checks may not be registered yet. If checks still have not appeared, stop and report it; never merge unchecked. If a check fails, report it and stop. Never stack a fix on the `Release v<version>` commit: drop it, commit the fix, re-review, re-run the release, then `--force-with-lease` push. Only when `.github/workflows/` is absent or empty may `no checks reported` mean proceed. Once checks pass, merge with `gh pr merge <n> --rebase`.
   Use only the rebase strategy, never a merge commit or squash: `tag-after-merge` needs the `Release v<version>` commit at `origin/main`'s tip.
   After the PR merges, run `harness release tag-after-merge <slug>`. If it exits non-zero, report the output and stop. If it succeeds, run `git push origin v<version>`.
5. **Refresh after the release:** check each primary-checkout untracked `work/<slug>/` copy against `origin/main`, delete matching copies, then run `git pull --ff-only`, followed by `harness install`.
   If `scripts/publish.sh` exists, confirm `HEAD` carries `v<version>`, then run `bash scripts/publish.sh`.
   - `up to date` → nothing to do.
   - A printed branch → work from the printed clone so `gh` resolves the template repo. Push the printed branch with `--force-with-lease` so a retry replaces an earlier failed attempt, then run `gh pr create` against `main`. Use `gh pr list` / `gh pr close` to close any older open `template-sync/*` PR as superseded. Merge the open sync PR with `gh pr merge --rebase` (full TRIP); the public repo has no CI.
6. **Invoke `/5-retro`** for the released unit. After its checks pass, merge its PR with the same rebase strategy and rules as step 4.

## Rules

- The release script is the source of truth for the release result.
- Full TRIP: the Orchestrator runs the release, push, PR, and tag without an in-session Owner confirmation. (The harness may still independently gate the PR merge into protected `main`; that is a platform guard, not a framework confirmation.)
