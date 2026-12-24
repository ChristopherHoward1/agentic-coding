# Deferrals

- **`extract_release_note` reads fenced `Release note:` lines** (plan-reviewer round 1). It runs `sed` over the whole plan, so a fenced or earlier `Release note:` example wins, in both modes. Deferred: fixing it changes repo-mode behavior and many tests. Lands with the next `release.sh` change.
