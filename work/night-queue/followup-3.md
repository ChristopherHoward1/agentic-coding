Review round 2 requested changes on your implementation of /Users/cboyfly/Documents/repos/agentic-coding/work/night-queue/plan.md. You are resuming in the same worktree on branch wt/night-queue.

Fix every item below. Stay inside the plan's footprint. Re-run `harness gate` until it passes, then print an updated summary. If an item can't be fixed within the plan's scope, stop and explain why instead of working around it.

**HIGH 1: remote snapshots miss a separate push URL.**
- `git ls-remote <remote>` reads only the fetch URL. A remote with its own `pushurl` can be pushed to while both snapshots stay identical.
- Fix: for every remote, snapshot the heads and tags of each distinct URL among its fetch URL and its push URLs (`git remote get-url --all <remote>` and `git remote get-url --push --all <remote>`, deduplicated).
- Add a hermetic case: a remote whose `pushurl` points at a second bare repo, and a stub that pushes to it. That must abort with `remote changed`. Mutation-check it.

**HIGH 2: a later unit can become ineligible after validation.**
- Slugs are validated only once, before the sync. If an earlier session pulls an `origin/main` where a later unit's plan is now tracked (shipped elsewhere), that unit still runs.
- Fix: re-run the same per-slug eligibility checks immediately before each dispatch. Factor them into one function used both up front and per unit. A unit that fails the re-check gets the digest line `<slug>: skipped (<reason>)`, and the night continues.
- Add a hermetic case: unit a's stub pulls an `origin/main` that tracks b's plan, and b is then skipped without a session. Mutation-check it.

**MEDIUM: Ctrl-C does not stop a night.**
- `timeout` puts its child in its own process group, so SIGINT to the night leaves the `bypassPermissions` session running, and `night.sh` moves on to the next unit.
- Fix: run `timeout` in the background, record its PID and `wait` on it. Install a trap for INT and TERM that kills the `timeout` PID (which signals its group), writes `aborted: interrupted` to the digest, prints the summary, removes the lock and exits 1.
- Add a hermetic case: send TERM to `night.sh` while a stub sleeps. The stub's process must be gone, no later unit may run, the lock must be removed and the exit code must be 1.

**LOW items, all cheap, same pass:**
- Quote stripping is untested. Add a case whose `night.command` is a single-quoted value containing spaces and an env-var prefix, for example `'FOO=bar /path/stub arg'`, and assert the stub ran and saw `FOO=bar`.
- A `remote changed` abort increments no counter. Count it under `needs attention`.
- Revert the unrelated `SC2016` addition to `test_install`'s shellcheck directive, unless the gate needs it. If it does, say why.

Finally, update ARCHI.md's description of night.sh to match: push-URL snapshots, per-unit re-validation with `skipped`, and the interrupt handling.
