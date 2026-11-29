# Gating and releasing from Windows (WSL)

Cited when the Orchestrator runs this repo's loop on a Windows PC. Not hot context.

Written after `release-friction-fixes` (v2026.11.12) re-derived all of this.

## Why not Git Bash

`harness gate` under Git Bash fails about 199 self-test cases even on unchanged `main`. Most of them are
symlink- and process-dependent fixtures. Exporting `MSYS=winsymlinks:nativestrict` does not change the count. The Codex
implementer's sandbox may start neither Git Bash (`CreateFileMapping … Win32 error 5`) nor WSL
(`E_ACCESSDENIED`), so it cannot run the gate at all. The Orchestrator runs it.

## Gate and mutations: a WSL clone of the branch

From Git Bash, `MSYS_NO_PATHCONV=1` keeps `/tmp/...` arguments from being rewritten to `C:/Program Files/Git/...`:

    MSYS_NO_PATHCONV=1 wsl.exe -e bash -c 'rm -rf /tmp/g && git clone -q --branch wt/<slug> /mnt/c/Dev/repos/agentic-coding /tmp/g && cd /tmp/g && bash harness/scripts/gate.sh'

- Clone from the primary repo, not from the worktree: a worktree's `.git` file holds a Windows path that WSL git can't follow.
- For mutation runs, use `TEST_FILTER=<ERE> bash harness/tests/test-scripts.sh` in the clone, then `git checkout` the file back.
- For a longer script, write it to the scratchpad and run `wsl.exe -e bash -c 'cp "$(wslpath -u "$1")" /tmp/x.sh && bash /tmp/x.sh' _ "$(cygpath -w <file>)"`.

## Release: `release.sh` in a WSL clone

`harness release` runs the same gate, so run it in WSL too:

1. `git clone -q /mnt/c/Dev/repos/agentic-coding /tmp/acrel`. The clone's `origin/main` is the Windows repo's `main`, so first check that it equals GitHub's `origin/main`. Copy `user.name` and `user.email` from the Windows repo.
2. Run `git fetch -q origin wt/<slug>:wt/<slug>`, then `git worktree add /tmp/acrel-wt wt/<slug>`. The clone's primary checkout stays on `main`.
3. `bash harness/scripts/release.sh <slug> --confirm-delta none` from `/tmp/acrel`.
4. Carry the commit back: `git -C /tmp/acrel-wt push /mnt/c/Dev/repos/agentic-coding HEAD:refs/heads/tmp-release-<slug>`. Then, in the Windows worktree, run `git merge --ff-only tmp-release-<slug>` and delete the temporary branch. A direct push to `wt/<slug>` is refused, because it is checked out in a worktree.
5. Push, open the PR, and run `tag-after-merge` from Windows as usual. `tag-after-merge` doesn't run the gate.
