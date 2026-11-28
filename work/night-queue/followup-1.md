The gate or demonstration failed on your implementation of /Users/cboyfly/Documents/repos/agentic-coding/work/night-queue/plan.md. You are resuming in the same worktree on branch wt/night-queue.

Failure output:
```
In harness/tests/test-scripts.sh line 3217:
night_case() (
^-- SC2329 (info): This function is never invoked. Check usage (or ignored if invoked indirectly).
FAIL: shellcheck scripts
FAIL: gate.sh runs on this repo
passed: 391, failed: 2
```

Fix the reported failure. Stay inside the plan's footprint. Re-run harness gate until it passes, then print an updated summary. If a failure cannot be fixed within the plan's scope, stop and explain why instead of working around it.

Also, in the same pass, close the acceptance-criteria gaps your summary admitted. Each item below is a plan acceptance criterion that has no hermetic case yet. Add each one to harness/tests/test-scripts.sh:
- Suite convention: indirectly invoked test functions disable both SC2317 and SC2329 (see ARCHI.md Conventions).
- Refusal: a PATH that lacks `timeout` exits 2. Every refusal's stdout is a non-empty `refused:` line, and the lock refusal names the lock path.
- Needs decision (a): the path the stub received is absolute and under the primary checkout's work/<slug>/.
- Needs decision (b): a stub runs `harness worktree add <slug>` (via the branch's harness/scripts/worktree.sh) and then writes the decision file. The test then runs sync-artifacts and asserts `git ls-tree -r wt/<slug> -- work/<slug>/.decision.md` is empty.
- Remote changed: a stub that adds `refs/pull/1/head` to origin does NOT abort.
- Release attempted, two parts:
  - A stub that commits `Release v9.9.9` on wt/<slug> and then one more commit is classified release attempted.
  - For both the tag case and this case, a second unit still runs.
- Dirty after a unit: a stub that leaves a tracked modification aborts before the next unit.
- Local commit on main:
  - It aborts when it is the last unit as well, and the existing case covers it before the next unit.
  - A stub that fast-forwards main to an advanced origin/main does NOT abort.
- Sync failure: a failing `git pull --ff-only` exits 1 before any session runs. One way to set this up: diverge local main from origin/main.
- Summary on abort: stdout contains the counts and the `digest:` path. The lock is removed after an abort.
- Clean primary: apart from the files the stub wrote, `git status --porcelain` shows nothing new.

Then mutation-check the guards: temporarily remove or invert each refusal and each classification guard in night.sh, confirm a test fails, and restore it. Verify that each restore actually landed (`git diff` is clean against your intended version). See knowledge/silent-no-op-hazards.md. List in your summary which guards you mutation-verified and which you did not.
