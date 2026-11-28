Review round 1 requested changes on your implementation of /Users/cboyfly/Documents/repos/agentic-coding/work/night-queue/plan.md. You are resuming in the same worktree on branch wt/night-queue.

Fix every item below and stay inside the plan's footprint. Re-run `harness gate` until it passes, then print an updated summary. If an item cannot be fixed within the plan's scope, stop and explain why instead of working around it.

HIGH 1: the `pushurl` override in config.yaml's `night.command` breaks the gate inside night sessions.
- The cause: `GIT_CONFIG_KEY_0=remote.origin.pushurl GIT_CONFIG_VALUE_0=/nonexistent/no-push` applies to the whole process tree, and the test suite's fixtures push to their own local `origin`. With those variables set, `harness gate` reports 151 failures.
- Replace it with an override that only rewrites pushes to the real GitHub remote: `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=url./nonexistent/no-push.pushInsteadOf GIT_CONFIG_VALUE_0=git@github.com:`. Fixture pushes to local paths are untouched by it.
- Then verify the gate passes from the repo root under the exact env prefix of the final `night.command`: `env BASH_DEFAULT_TIMEOUT_MS=... GIT_CONFIG_COUNT=... GH_TOKEN=invalid harness gate`, with the full set of variables. Report the result.
- Also show in your summary that `git push --dry-run origin HEAD` from this worktree, whose origin is `git@github.com:...`, fails under that env, and that `git fetch` still works.

HIGH 2: night-prompt.md tells the session to stop as soon as the review verdicts are recorded.
- That skips `/3-review` step 7, the ARCHI freshness check and heal, so a unit with a stale ARCHI.md could be classified `ready for /4-release`.
- Reword the prompt: complete `/3-review` through step 7 and stop at step 8. The release handoff is not performed.
- Make it mechanical as well: in night.sh, classify `ready for /4-release` only when `harness state` reports `review: approve` AND `bash "$HERE/archi-fresh.sh" "wt/<slug>"` exits 0.
- An approved unit whose ARCHI is stale gets `needs attention (archi stale)`.
- Add a hermetic case for that, and mutation-check it.

LOW items, all cheap, to fix in the same pass:
- `harness/scripts/night.sh` is committed as 100644. Make it 100755 like the other scripts.
- If `resolve_project` fails, the script exits 2 without a `refused:` line on stdout. Make every exit-2 path print `refused: <reason>` to stdout.
- The README night-queue example uses `2>&1 | curl`, which sends git chatter and duplicate `refused:` lines to the notifier. Use `2>/dev/null | curl` and say that diagnostics go to stderr.
- Pin "dry run doesn't fetch": the existing `night dry` case still passes if the dry-run exit is moved after the fetch/pull. Make the test fail in that case, for example by making `git pull` fail in the fixture and asserting the dry run still exits 0.
- The `night run` completion path doesn't assert the outcome counts or the `digest:` line. Add those assertions.
- Duplicate slugs (`harness night a a`) are accepted. Refuse them with exit 2, and add a case.
- `comm -13` on `git tag -l` output can misbehave under a non-C collation locale on GNU. Use `LC_ALL=C` for the sort/comm comparison.
- `awk -v path=...` interprets backslash escapes. Pass the slug and path through `ENVIRON` instead of `-v`.

After the code changes, update ARCHI.md's description of night.sh so that it matches, including the archi-fresh gate on `ready`. The ARCHI commit must be the last change that touches harness/.
