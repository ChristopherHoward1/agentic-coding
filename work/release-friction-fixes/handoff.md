The implementer contract precedes this handoff — it is your contract.
Follow its build-discipline section while staying inside the plan footprint.

Work unit: C:/Dev/repos/agentic-coding/work/release-friction-fixes/plan.md  (read it in full; it is your source of truth)
Branch: wt/release-friction-fixes (already checked out in this worktree — verify with `git branch --show-current` before changing anything)

Footprint (from the plan, repeated here as the hard boundary):
Modify:
- harness/scripts/gate.sh — the src-on-PYTHONPATH prepend, right after `cd "$PROJECT_ROOT"`
- harness/scripts/install.sh — `export MSYS="${MSYS:+$MSYS }winsymlinks:nativestrict"` before the link loop; per-target `-L` check
- harness/skills/4-release/SKILL.md — repo-mode step 4: wait for checks, merge with `gh pr merge <n> --rebase`; /5-retro PR merged the same way
- harness/tests/test-scripts.sh — ADD cases for criteria 1–3; no existing check changes
- ARCHI.md — the `gate.sh` and `install.sh` descriptions in the `harness/scripts/` bullet, and the `/4-release` line
Do NOT touch: harness/scripts/release.sh, PLAN.md (the Orchestrator already edited it), work/.

Every edit the plan names is authorized; stop only for an edit outside the footprint.
Nothing is committed while you work, so reads through `HEAD` (`git archive`, `git show HEAD:…`) will not see your changes.

Key constraints:
- **Gate prepend:** port `C:/Dev/repos/ai_feature_discovery/scripts/gate.sh` lines 12–31 verbatim in logic, using
  `$PROJECT_ROOT` for `$gate_root`. Guarded on `[[ -d "$PROJECT_ROOT/src" ]]`. Prepend, never replace.
- **Gate fixtures:** port `C:/Dev/repos/ai_feature_discovery/tests/test-scripts.sh` lines 1020–1083 (fake `cygpath`,
  `gate.d` hook asserting `EXPECTED_PYTHONPATH`) onto this repo's `setup_gate_fixture` (harness/tests/test-scripts.sh
  ~line 619). Add case (d): `PYTHONPATH=/keep/me`, no cygpath → exactly `<repo>/src:/keep/me`.
- **Install:** write the link as `if ! ln -sfn "$src" "$target"; then <error>; exit 1; fi`, then `[[ -L "$target" ]]`
  or the same error. Message: `Error: could not create symlink: <target> (on Windows, enable Developer Mode)` to stderr.
  Fake-`ln` fixtures live in a fixture-only bin dir put first on PATH only for the `harness install` call; the `msys`
  fake calls the real ln via `real_ln=$(command -v ln)` resolved beforehand. Source is `${@: -2:1}`, target is `${!#}`.
- **Skill text:** the exact strings in criterion 3 must appear in the new step-4 text; the prohibition line is
  "Use only the rebase strategy, never a merge commit or squash: `tag-after-merge` needs the `Release v<version>`
  commit at `origin/main`'s tip." with no `gh pr merge` prefix. No line may match `gh pr merge.*--(merge|squash)`.
- **Mutation checks** (PLAN.md Decision 2026-08-28; how-to: `knowledge/silent-no-op-hazards.md` and
  `knowledge/test-helper-contract.md`): for criteria 1, 2 and 3, temporarily remove the guard/text, show the new
  checks fail, confirm the mutation landed, restore it. Report each in your summary.
- **Windows gate caveat:** this Windows PC's harness gate fails on unchanged `main` (≈199 self-test failures, mostly
  symlink-dependent fixtures). Run `bash harness/tests/test-scripts.sh` and `harness gate` anyway and report exact
  pass/fail counts and exit codes, and which of YOUR new checks pass or fail locally. Do not "fix" pre-existing
  Windows failures. The Orchestrator runs the authoritative gate in WSL (Linux), and CI is the final authority. If
  Git Bash cannot start in your sandbox, say so.
- **Off-limits:** do not run `harness install` against the real HOME — only with `HOME` set to a temp dir. Do not run
  the plan's Demonstration block (the Orchestrator runs it). No network.

When done:
1. Run harness gate from the repo root — report its exit code (see the Windows caveat above).
2. Print a final summary: what changed and why, criteria partially met (if any), out-of-scope observations.
