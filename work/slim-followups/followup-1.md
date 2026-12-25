The review of your implementation of /Users/cboyfly/Documents/repos/agentic-coding/work/slim-followups/plan.md raised a blocking finding. You are resuming in the same worktree on branch wt/slim-followups.

Failure output:
```
HIGH — Indented Markdown fences still allow example titles to be selected. In harness/scripts/release.sh (the title filter after plan_section "Release"), the opening-fence match requires the fence to begin in column 1. Markdown also permits fences indented by up to three spaces. A Release section containing "  ```", then "PR title: Fenced", then "  ```", then the real title, still selects "Fenced". Recognize valid indentation in both the section parser and the title filter, and cover it with a release test.

LOW (code-reviewer) — the title filter copies plan_section's fence rule instead of sharing it, so the two can drift.
LOW (code-reviewer) — no test covers a ~~~ fence in the title read.
```

Fix it this way, inside the footprint (harness/scripts/release.sh, harness/tests/test-scripts.sh, ARCHI.md):
- In release.sh, define the fence rule once and use it in both plan_section and the title filter: an opening fence is 0–3 spaces then a run of 3+ ``` or ~~~; it closes on a line of 0–3 spaces, then the same character at least as long as the opening run, then only whitespace. Keep plan_section's output unchanged otherwise (fenced lines are still printed in its output; the title filter still drops them). A shared awk fragment held in a shell variable, or one awk program with a mode flag, are both fine; pick the leaner.
- Update plan_section's comment: it no longer claims to match demo.sh exactly; say it follows CommonMark's 0–3 space fence indentation. Do not touch demo.sh.
- Add registry_release_case scenarios: `indented-fenced-title` (a fence indented by 2 spaces containing `PR title: Fenced`, placed before the real `PR title: Improve demo`; release exits 0 and pr.md line 1 is `Title: Improve demo`) and `tilde-fenced-title` (same with a ~~~ fence at column 1). Keep the existing fenced-title and fenced-only-title cases.
- Mutation evidence: show each new case failing with the indentation (resp. tilde) handling removed, then passing restored, using TEST_FILTER. Report commands and outputs.
- If ARCHI.md's release.sh/plan_section wording mentions the demo.sh fence match, adjust it in a targeted edit.

Re-run harness gate until it passes and run `harness demo slim-followups`, then print an updated summary. If this cannot be fixed within scope, stop and explain why.
