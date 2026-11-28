The implementer contract precedes this handoff — it is your contract.
Follow its build-discipline section while staying inside the plan footprint.

Work unit: /Users/cboyfly/Documents/repos/agentic-coding/work/night-queue/plan.md  (read it in full; it is your source of truth)
Branch: wt/night-queue (already checked out in this worktree — verify with `git branch --show-current` before changing anything)

Footprint (from the plan, repeated here as the hard boundary):
- harness/scripts/night.sh (new)
- harness/scripts/lib/night-prompt.md (new)
- harness/tests/test-scripts.sh
- harness/skeleton/config.yaml
- config.yaml
- README.md (Layout night.sh line; short "Night queue (opt-in)" section with the terminal run and one line on why cron isn't supported yet; `timeout` in Requirements)
- ARCHI.md (targeted edit describing night.sh and night-prompt.md, in the existing Layout/Entry points style)

Do NOT touch: harness/skills/*, harness/scripts/release.sh, harness/scripts/state.sh, harness/scripts/worktree.sh, PLAN.md (the orchestrator owns its Now line), anything under work/.

Every edit the plan names is authorized; stop only for an edit outside the footprint.
Nothing is committed while you work, so reads through `HEAD` (`git archive`, `git show HEAD:…`) will not see your changes.

Key constraints:
- The plan's Approach and Acceptance criteria are the spec. Every acceptance-criteria bullet except "Real-session check" (orchestrator-run, not hermetic) needs a hermetic test case in harness/tests/test-scripts.sh, using the suite's existing `check` / `check_exit` helpers and fixture style (bare-remote origin under $TMP, a temporary HARNESS_HOME, canned `night.command` stub scripts). Never invoke real `claude` or the network in tests.
- Tests that assert a guard exists must fail with that guard removed: read knowledge/test-helper-contract.md and knowledge/silent-no-op-hazards.md before writing tests (Decisions 2026-08-27 and 2026-08-28). Mutation-check each refusal and classification guard and say in your summary which ones you verified.
- night.sh: `set -uo pipefail`, must pass shellcheck, Bash 3.2-compatible (macOS). Resolve the project with `source "$HERE/lib/project.sh"; resolve_project` and stacked units with `stack_parent` from lib/stack.sh, like state.sh does. Call sibling scripts via $HERE (e.g. `bash "$HERE/state.sh"`), not the installed `harness` binary, so the branch copy is what runs.
- Config read: section-scoped awk starting at `^night:`, stopping at the next top-level key, ignoring `#` comment lines, stripping surrounding single quotes. A night: section with no command must NOT fall through to reviewer.command.
- Keep the summary on stdout (including `refused: <reason>` lines on refusals), diagnostics on stderr. Exit 0 complete / 1 aborted / 2 refusal or usage.
- night-prompt.md names the decision file exactly once, on its own line: `Decision file: {{DECISION_PATH}}`.
- This repo's config.yaml gets the exact `night.command` string from the plan; harness/skeleton/config.yaml gets the night: section commented out. Vendor/tool names live only in config files.
- README is published to the public template: do not name dogfood-only scripts (scripts/publish.sh) there.
- The plan's Demonstration block must work against your night.sh as written (it calls `bash harness/bin/harness night ...` from the repo root); run it yourself under `bash -e` from the repo root once the gate passes.

When done:
1. Run harness gate from the repo root — it must pass.
2. Print a final summary: what changed and why, criteria partially met (if any), out-of-scope observations.
