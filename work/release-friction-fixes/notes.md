Implemented the release-friction fixes within the five-file footprint:

- `gate.sh` prepends the checkout’s `src/` to `PYTHONPATH`, including Windows-safe conversion.
- `install.sh` requests native MSYS symlinks and fails if `ln` fails or produces a copy.
- `/4-release` now waits for checks and uses rebase merges; `/5-retro` follows the same strategy.
- Added gate, install, and release-text acceptance tests.
- Updated `ARCHI.md`.

Validation:

- `git diff --check`: passed.
- Static release-text checks: all passed, including no forbidden merge/squash command.
- Changed files: exactly the five authorized paths.
- Mutation checks: all three mutations were applied, confirmed, and restored. The release mutation removed all five positive strings.
- `bash harness/tests/test-scripts.sh`: exit `256`; Git Bash failed before tests ran with `CreateFileMapping … Win32 error 5`. No pass/fail/skip counts were produced.
- `harness gate`: exit `256`, same Git Bash startup failure.
- `harness archi-fresh`: exit `256`, same startup failure.

Therefore the runtime acceptance criteria remain locally unverified; Linux/WSL gate execution is still required. No out-of-scope files were changed.


## Orchestrator verification (2026-11-29)

Authoritative gate in a WSL (Ubuntu) clone of wt/release-friction-fixes @7874062: self-tests passed 443, failed 0; publish 6/0; GATE: PASS, rc=0.

Mutation checks (WSL, TEST_FILTER on the 16 new checks; baseline 16/0):
- M1 gate prepend deleted: 6 PYTHONPATH checks FAIL (a x4, b, d); (c) stays ok.
- M2 install -L check deleted: 'install rejects a copy returned by ln' FAILS.
- M3 SKILL.md reverted to main: 5 positive 4-release checks FAIL; the negative check stays ok.

## Demonstration (Windows, branch)

```
All checks passed!
1 passed in 0.01s
GATE: PASS
GATE-SRC OK
Note: add /tmp/tmp.74dFztwNe3/home/.local/bin to PATH
INSTALL OK
```

## Review round 1 followups (2026-11-29)

Followup 1 (codex HIGH: remove the copy left by ln; code-reviewer LOW: canonical gate root in expected values; inline CI-failure rule). Followup 2 (Orchestrator mutation found the copyln/failln message grep vacuous after followup 1: added `|| exit 1`).

WSL gate @c400b4e: 443/0, publish 6/0, GATE: PASS rc=0. Mutations: gate prepend deleted → 6 FAIL; -L block deleted → copyln FAIL; rm deleted → copyln FAIL; message changed → copyln + failln FAIL; SKILL.md reverted → 5 FAIL.

Windows demo on branch: rc=0, GATE: PASS, GATE-SRC OK, INSTALL OK.
