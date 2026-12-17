# Deferrals

- **`/docs` contradicts `work-slim` on merging** (code-reviewer round 1, MEDIUM, from #116). `harness/skills/docs/SKILL.md` step 4 has Claude open and merge the PR; `work-slim` says only the Owner does. Deferred: the file is outside this unit's footprint and the conflict predates it. Lands in a small fix after this release.
- **A fenced `PR title:` example inside the Release section is read as the title** (codex round 4, MEDIUM). `plan_section` prints fenced lines. Deferred: needs an example title in that one section, and the wrong title is visible when the draft is rewritten. Lands with the next `release.sh` change.
- **`/docs` line "never goes through `/3-review` → `/4-release`" isn't scoped to repo mode** (code-reviewer rounds 3 and 4, LOW). Lands in the same small fix as the first entry.
- **The pre-merge SHA check has no trigger once the session is gone** (code-reviewer round 4, LOW, from #116). Add a line to the `work-slim` handoff asking the Owner to compare the PR's source commit with the draft's SHA. Lands in the same small fix.
