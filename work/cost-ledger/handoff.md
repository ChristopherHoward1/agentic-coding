The implementer contract precedes this handoff — it is your contract.
Follow its build-discipline section while staying inside the plan footprint.

Work unit: /Users/cboyfly/Documents/repos/agentic-coding/work/cost-ledger/plan.md  (read it in full; it is your source of truth — the Approach rules 1–5, output format, and every acceptance-criteria fixture case are the spec)
Branch: wt/cost-ledger (already checked out in this worktree — verify with `git branch --show-current` before changing anything)

Footprint (from the plan, repeated here as the hard boundary):
- `harness/scripts/cost.sh` (new)
- `harness/tests/test-scripts.sh` (hermetic cases)
- `harness/skills/5-retro/SKILL.md` (step 4: `## Cost` section from `harness cost <slug>`, or `No usage found.` on exit 1; the orchestrator row is partial because the ledger is taken mid-retro)
- `README.md` (scripts-list line for `cost.sh` next to `statusline.sh` (~line 128); the `jq` line (~line 181) keeps jq optional and notes `harness cost` requires it)
- `ARCHI.md` (targeted edit: add `cost.sh` to Layout and Entry points; do not regenerate the file)

Do NOT touch `PLAN.md`, `harness/scripts/agent-exec.sh`, `harness/scripts/codex-review.sh`, or `config.yaml`.

Every edit the plan names is authorized; stop only for an edit outside the footprint.
Nothing is committed while you work, so reads through `HEAD` (`git archive`, `git show HEAD:…`) will not see your changes.

Key constraints:
- Read `knowledge/test-helper-contract.md` before touching the test suite — especially "What each helper actually asserts", "The suite runs *inside* the gate, so environment hermeticity is bidirectional", "Adding a script, or a file that scripts source", "`bash -e` does not catch a failing `[[ ]]` on macOS", and "An optional tool must not become a gate requirement" (jq-dependent cases print `skip:` when jq is unavailable; the no-jq exit-2 case uses a bin folder of symlinks that omits jq — editing PATH is not enough, `/usr/bin/jq` sits beside git/grep on macOS). Also read `knowledge/silent-no-op-hazards.md`: every exclusion in the fixture must be shown to matter (the exact-table assertion does this only if each excluded case would otherwise add or change a row).
- Bash 3.2 compatible (macOS `/bin/bash`): no associative arrays, no `mapfile`, no `${var,,}`. `set -uo pipefail`, shellcheck-clean. Resolve project state by sourcing `harness/scripts/lib/project.sh` and calling `resolve_project` (gives `PRIMARY_ROOT`, `STATE_DIR`, `PROJECT_MODE`, `PROJECT_SUBDIR`); resolve the worktrees dir exactly as `harness/scripts/worktree.sh` lines ~50–55 do, from `$STATE_DIR/config.yaml`.
- Do the transcript parsing in jq (one program per file is fine), not line-by-line bash. Never feed `cat`/`jq` an empty file list — it blocks on stdin; guard every list. Real data is ~61 MB across `~/.claude/projects/*`, so avoid quadratic jq (no `range` + index lookups over a whole slurped file per entry); a single `reduce`/`foreach` pass per file is the expected shape.
- Read-only: the script writes nothing anywhere (temp files, if any, under `mktemp -d` and removed on exit). The test asserts the fixture tree and the repo's `git status --porcelain` are unchanged.
- Fixture `cwd` strings must be physical paths (`cd -P`; on macOS `mktemp` paths resolve to `/private/var/…`). Use `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `WORKTREES_DIR` to point at the fixture; never read the real home directories from the suite.
- Exit codes: 0 ledger printed; 1 nothing attributable (`No usage found for <slug>` on stderr); 2 usage/tooling error (missing jq, slug not matching `^[a-z0-9][a-z0-9-]*$`).
- Output format exactly as the plan's Approach states (header, separator row, plain integers, row order stage→actor→model, `| total |  | <model> | … |` rows sorted by model).
- After implementing, you may sanity-run `bash harness/scripts/cost.sh statusline` against the real home directories; the plan's Demonstration lists the exact expected numbers. Do not add that run to the suite.

When done:
1. Run harness gate from the repo root — it must pass.
2. Print a final summary: what changed and why, criteria partially met (if any), out-of-scope observations.
