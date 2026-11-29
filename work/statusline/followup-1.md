Code review found issues in your implementation of /Users/cboyfly/Documents/repos/agentic-coding/work/statusline/plan.md. You are resuming in the same worktree on branch wt/statusline.

Failure output:
```
HIGH (codex) — The gate effectively requires `jq`, though it is documented as optional. harness/tests/test-scripts.sh (~line 3487) expects cost output unconditionally in most new statusline cases. On a machine without `jq` the statusline correctly omits the cost, those cases fail, and so `harness gate` fails. Fix: when `jq` is not on PATH, skip or adapt the cost-dependent cases (assert the line without the cost suffix, or skip them explicitly), while keeping the explicit no-`jq` case, which builds its own PATH without jq.

MEDIUM (Claude) — The detached-HEAD skip in harness/scripts/gate.sh (~line 27, record_gate guard) is not pinned. Removing `-n "$gate_branch" && ` from the guard still passes every `status gate` case: on a detached HEAD the mutated gate writes `.git/harness-gate-` (empty branch suffix), but the detached case only checks `harness-gate-wt_x`, `harness-gate-HEAD` and `harness-gate-unborn`. Fix: in the detached-HEAD and unborn-HEAD cases, assert that no `harness-gate-*` file exists at all (for example `! compgen -G "$repo/.git/harness-gate-*" >/dev/null`), then confirm the mutation above fails the case.

LOW (Claude), fix while here — harness/scripts/statusline.sh (~line 13) formats the cost with `printf '$%.2f'`, which follows LC_NUMERIC; under a comma-decimal locale the amount is wrong. Fix: run that printf with `LC_ALL=C`.
```

Fix the reported findings. Stay inside the plan's footprint. For each test change, show that the guard it pins fails the case when mutated (scratch copy, mutation confirmed to have landed), and check that the suite still passes with `jq` removed from PATH for the cost cases. Re-run harness gate until it passes, then print an updated summary. If a finding cannot be fixed within the plan's scope, stop and explain why instead of working around it.
