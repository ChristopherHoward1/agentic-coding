# Retro: release-friction-fixes (v2026.11.12)

1. **What did the gate miss that a reviewer caught?**
   - **Codex's HIGH:** `install.sh` reported the failed link but left the copy `ln` made, so every later install refused that target. The Goal said "never leaves a copy", but no criterion asserted the copy was gone. → `not worth keeping`: the dual review caught it in round 1, as designed. One fix round, then both reviewers approved.
2. **What did every check miss?**
   - **Followup 1 made the install message check vacuous.** It added an `if` after the `grep`, inside a subshell with no `set -e`. The `grep` was no longer the last command, so its failure was ignored. The gate was green, and the implementer reported success. Only the Orchestrator's mutation re-run after the followup caught it: the message mutation passed 9/0. → `contextual`: one paragraph in `knowledge/test-helper-contract.md`'s non-final-command section.
3. **What got re-derived that a doc would have prevented?**
   - **How to gate and release this repo from the Owner's Windows PC.** The harness gate fails about 199 cases under Git Bash even on unchanged `main`, and `MSYS=winsymlinks:nativestrict` does not fix that. The implementer's sandbox could start neither Git Bash nor WSL. The working path was all re-derived: gate and mutations in a WSL clone, and `release.sh` in a WSL clone (main primary plus a branch worktree), with the release commit carried back via a temporary ref. → `contextual`: new `knowledge/windows-wsl-gate.md`.
4. **What friction repeated from a prior retro?**
   - **The release-PR merge strategy.** v2026.11.2 merged with `--merge`, and v2026.11.7 was rebased with CI still pending. This unit put the rule into `/4-release` (wait for checks, `gh pr merge <n> --rebase`). It was first exercised on PR #110: CI passed in 4m34s, the rebase merge went through, and `tag-after-merge` succeeded. → `process`: a `PLAN.md` Decision, and the PR-merge Risk marked as mitigated.
