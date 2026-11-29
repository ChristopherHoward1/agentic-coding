Review round 1 of /Users/cboyfly/Documents/repos/agentic-coding/work/cost-ledger/plan.md requested changes. You are resuming in the same worktree on branch wt/cost-ledger.

Findings to fix:
```
1. CRITICAL (codex) — harness/scripts/cost.sh:19-22: the worktrees dir is normalized only while it exists. If `../<repo>-worktrees` has been removed (e.g. after release cleanup), WT_DIR keeps a literal `..` while transcript cwds are physical paths, so no implementer session matches and the implementer rows silently drop while the command still exits 0.
   Fix: normalize WT_DIR without requiring the final directory to exist (resolve the nearest existing ancestor with `cd -P` and re-append the remaining components, collapsing `.`/`..` lexically). Add a fixture case where the worktrees dir does not exist on disk and the implementer row is still reported.

2. MEDIUM (code-reviewer) — harness/tests/test-scripts.sh `cost_case`: the fixture leaves two cost.sh rules unpinned — the string slash-command marker test (cost.sh:33) and the 1-plan look-ahead to the next plan.md write (cost.sh:40-47). There is no usage between the prose `/1-plan` marker and the plan.md write, so these mutations all pass the suite: replacing the string-marker test with `test("^NEVERMATCH")`; changing `($item.next // ($cmd.args | token))` to `($cmd.args | token)`; never resetting `.next` at a command. On real data the first mutation changes the statusline orchestrator row.
   Fix: add assistant entries with distinct message ids and non-zero usage immediately after the prose `/1-plan` marker and between the other-file Write and the plan.md Write, and update the expected orchestrator and total rows. Confirm each of the three mutations above now fails the case (then revert the mutation).

3. LOW (code-reviewer) — cost.sh:86: the `info: null` skip is unpinned because the null event comes first. Add a codex session whose LAST token_count event has `info: null` after a non-null one; the non-null totals must be used.

4. LOW (code-reviewer) — cost.sh:64,76,82: each transcript is slurped with `jq -s`, so one truncated/invalid JSONL line (e.g. the live orchestrator session being appended while /5-retro runs `harness cost`) aborts the whole ledger with exit 2. Fix: parse line-by-line tolerating invalid lines (e.g. `jq -R 'fromjson? // empty'` piped into the existing program, or equivalent). Add a fixture line that is truncated JSON in an included session; the ledger still prints.
```

Stay inside the plan's footprint (cost.sh and test-scripts.sh only for these). Do not edit ARCHI.md. Re-run harness gate until it passes, then print an updated summary. If a fix cannot be made within the plan's scope, stop and explain why instead of working around it.
