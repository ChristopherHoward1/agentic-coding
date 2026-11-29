The implementer contract precedes this handoff — it is your contract.
Follow its build-discipline section while staying inside the plan footprint.

Work unit: /Users/cboyfly/Documents/repos/agentic-coding/work/statusline/plan.md  (read it in full; it is your source of truth)
Branch: wt/statusline (already checked out in this worktree — verify with `git branch --show-current` before changing anything)

Footprint (from the plan, repeated here as the hard boundary):
- harness/scripts/statusline.sh (new)
- harness/scripts/gate.sh (the result record only)
- harness/tests/test-scripts.sh
- README.md (a `statusline.sh` line in the Layout block; `jq` as optional in Requirements; a short "Statusline (opt-in)" section with the snippet `"statusLine": {"type": "command", "command": "harness statusline"}`)
- ARCHI.md (targeted edit: a `statusline.sh` line, the gate's result record, and both places that say the gate result is out of scope for `state` — the Layout `state.sh` text and the Entry points `harness state` line)

Do NOT touch: harness/scripts/state.sh, harness/scripts/install.sh, harness/skills/*, PLAN.md (the orchestrator owns its Now line), anything under work/.

Every edit the plan names is authorized; stop only for an edit outside the footprint.
Nothing is committed while you work, so reads through `HEAD` (`git archive`, `git show HEAD:…`) will not see your changes.

Key constraints:
- The plan's Approach and Acceptance criteria are the spec. Every criterion except the diff-inspection ones needs a hermetic case in harness/tests/test-scripts.sh, in the existing fixture style (temporary git repos, a bare-remote origin where needed, a temporary HARNESS_HOME, canned JSON on stdin). Never touch the real ~/.claude or the network.
- Read knowledge/test-helper-contract.md and knowledge/silent-no-op-hazards.md before writing tests (Decisions 2026-08-27, 2026-08-28, 2026-11-26). In particular: gate fixtures run with only bash/git/awk on PATH (`setup_gate_fixture`), so the gate.sh record must use builtins plus git only; macOS bash 3.2 does not stop on a mid-body failing `[[ ]]`, so chain assertions with `&&` or `|| exit 1`.
- gate.sh: capture branch, HEAD sha, the `--no-optional-locks status --porcelain -- ':/' ':(exclude,top)work'` result and the common-dir path once, right after `cd "$PROJECT_ROOT"`; write at the preflight-failure exit and the final exit only; skip detached or unborn HEAD; a failed write must change neither the exit code nor any output (stdout or stderr).
- statusline.sh: `set -uo pipefail`, shellcheck-clean, Bash 3.2-compatible. It must always exit 0 and print exactly one line; stderr to /dev/null; `resolve_project` (sourced from lib/project.sh) only inside a subshell or command substitution, since it can `exit 2`. Call siblings via `$HERE` (`bash "$HERE/state.sh"`), not the installed `harness` binary.
- Mutation-check, in a scratch copy, every guard in the plan's Mutations list; confirm each mutation landed and fails its named case; report which you verified.
- Run the plan's Demonstration block yourself under `bash -e` from the repo root once the gate passes.

When done:
1. Run harness gate from the repo root — it must pass.
2. Print a final summary: what changed and why, criteria partially met (if any), out-of-scope observations.
