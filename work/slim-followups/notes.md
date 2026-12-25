# Implementer summary

Implemented the scoped release-title fix and documentation updates. Registry release now ignores fenced PR title examples while preserving fences in the Goal and Acceptance criteria copied to the draft. The Owner handoff, release instructions, architecture notes, and PLAN Now line were updated.

- `harness gate`: **PASS**.
- `harness demo slim-followups`: matched the expected missing-title refusal, followed by `Title: Print more output from ok.sh`.
- `harness archi-fresh wt/slim-followups`: **not yet met**. It checks committed history and reports the branch’s committed `ARCHI.md` as stale; the orchestrator must rerun it after committing the edits.

Mutation evidence, using `TEST_FILTER='registry release fenced' bash harness/tests/test-scripts.sh`:

```text
Filter removed:
FAIL: registry release fenced-title
FAIL: registry release fenced-only-title
passed: 0, failed: 2

Filter restored:
ok: registry release fenced-title
ok: registry release fenced-only-title
passed: 2, failed: 0
```

Out of scope: `extract_release_note` still reads fenced release-note lines, as identified in the plan.


## Demo

```
release: /private/var/folders/y6/cqq_kqw13z58pgr6c9f3fzdm0000gn/T/tmp.nSUfblKgVS/home/projects/repo/work/demo/plan.md is missing a PR title: line; add PR title: <title> to the Release section and re-run
refused exit=1
no pr.md
Title: Print more output from ok.sh
```

# Followup 1 summary

Fixed the release parser to share one fence rule between section extraction and title filtering. It recognizes backtick and tilde fences indented by up to three spaces while preserving fenced content in extracted sections. Added both requested release scenarios; `ARCHI.md` needed no change.

Mutation evidence:

- With indentation handling removed, `TEST_FILTER='^registry release indented-fenced-title$' bash harness/tests/test-scripts.sh` reported `FAIL: registry release indented-fenced-title` and `passed: 0, failed: 1`.
- With tilde handling removed, `TEST_FILTER='^registry release tilde-fenced-title$' bash harness/tests/test-scripts.sh` reported `FAIL: registry release tilde-fenced-title` and `passed: 0, failed: 1`.
- With the rule restored, `TEST_FILTER='^registry release (indented-fenced-title|tilde-fenced-title)$' bash harness/tests/test-scripts.sh` reported both cases `ok` and `passed: 2, failed: 0`.

`harness gate` passed, and `harness demo slim-followups` produced the expected refusal followed by `Title: Print more output from ok.sh`. No requested criteria remain partial; no out-of-scope changes were made.
