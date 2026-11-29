# Unattended sessions: blocking pushes and probing a headless `claude -p`

Cited when planning or reviewing anything that runs a Claude session without the Owner present (`harness night`, a cron or CI session). Not hot context.

Written after `night-queue` (v2026.11.9). It took two plan rounds and two code-review rounds to arrive at the push block and the remote snapshot below.

## Blocking pushes through env and config

`night.command`'s env applies to **every** git call in the session, including the test suite's fixture repos. Requirements for a push block:

| Approach | Problem |
|---|---|
| `GIT_CONFIG_*` setting `remote.origin.pushurl` | Breaks every fixture that pushes to a local bare `origin`. 151 tests failed. |
| `url.<bogus>.pushInsteadOf` | Used here for `git@github.com:`, `ssh://git@github.com/`, and `https://github.com/`; fixtures still work. |
| …but `pushInsteadOf` | Each URL form needs its own value; this repo's `night.command` lists all three GitHub forms. It doesn't apply to a remote with an explicit `pushurl`. Layer it with the `Bash(git push:*)` deny rule and `GH_TOKEN=invalid`. |

## Detecting a push after the fact

`git ls-remote <remote>` reads the **fetch** URL. A remote with a different `pushurl` can receive a push while the fetch-side snapshot stays the same. Snapshot every distinct URL from `git remote get-url --all` and `git remote get-url --push --all`.

## Probing a headless session from inside Claude Code

- Claude Code's Bash tool blocks a long foreground `sleep`, so a `sleep 660` survival probe can't run. Only a real night with a long codex dispatch shows whether a long foreground command survives under `BASH_*_TIMEOUT_MS`.
- A probe session may decline a destructive-looking command, such as `git -C … push`, instead of showing which layer blocks it. Check each block directly against the configured env instead.
