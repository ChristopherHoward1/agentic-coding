- **MEDIUM — Unreadable transcripts are silently omitted.** In [cost.sh](/Users/cboyfly/Documents/repos/agentic-coding-worktrees/cost-ledger/harness/scripts/cost.sh:71), the `grep` pre-filter treats every nonzero exit as “no match” and suppresses its error. The Codex loop does the same at line 89. If a transcript cannot be read, the command can print a partial ledger with exit 0, or report “No usage found” with exit 1, rather than reporting a tooling error. Distinguishing `grep`’s no-match exit from an error would make the result reliable in that case.

I reviewed the diff and resolver; I did not run the test suite.

Codex verdict: APPROVE
