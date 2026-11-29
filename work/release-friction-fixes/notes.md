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

