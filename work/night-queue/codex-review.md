- **MEDIUM — Aborted runs omit outcomes for the remaining units.** In [night.sh](/Users/cboyfly/Documents/repos/agentic-coding-worktrees/night-queue/harness/scripts/night.sh:71), `abort` prints the digest as it stands. If the first of several units changes a remote, fails a precheck, or encounters a sync failure, the remaining requested units have no line in either the digest or summary. The plan requires one line per unit on abort, so the Owner cannot tell from the notification which units never ran.

- **MEDIUM — Interrupts bypass the post-session fact checks.** The interrupt handler in [night.sh](/Users/cboyfly/Documents/repos/agentic-coding-worktrees/night-queue/harness/scripts/night.sh:90) terminates the session and immediately aborts. If the session changed a remote or created a local tag before receiving the signal, the digest reports only `aborted: interrupted`; it does not report the change that the plan requires checking after every unit.

Codex verdict: APPROVE
