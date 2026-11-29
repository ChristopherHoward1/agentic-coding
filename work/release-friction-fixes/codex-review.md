- HIGH — [install.sh](C:/Dev/repos/agentic-coding-worktrees/release-friction-fixes/harness/scripts/install.sh:45) detects a copied target but exits without removing it. In the new `copyln` scenario, this leaves a broken `~/.local/bin/harness`; subsequent installs refuse it as a non-symlink. This violates “It never leaves a copy.” The test checks only the exit code and message, so it misses the leftover target.

Codex verdict: REQUEST CHANGES
