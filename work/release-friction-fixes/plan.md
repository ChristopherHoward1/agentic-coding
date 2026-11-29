# Release friction fixes from ai_feature_discovery

**Slug:** release-friction-fixes · **Date:** 2026-11-29 · **Status:** implemented

## Goal

Real use asks for this. The `ai_feature_discovery` work repo runs this harness on Windows (Git Bash), and three
harness defects keep costing it time:

1. **`harness gate` / `harness release` test the wrong code in a Python `src/` repo.** In a worktree, `pytest`
   imports the package from wherever the editable install points (the primary checkout), not from the worktree's
   `src/`. The gate then fails a correct branch, or passes a broken one. This happened in v2026.11.0, vaers-genai-port
   (8 false failures) and v2026.11.7 (11 false failures). Each time it needed a hand-set `PYTHONPATH`. The work repo's
   own `scripts/gate.sh` already fixes this with a Windows-safe prepend. The harness gate does not have it.
2. **`harness install` silently copies instead of linking on Windows.** With `MSYS` unset, Git Bash's `ln -s` makes a
   copy and still exits 0. Checked on this PC at /1-plan: a plain `ln -s` gave `-L` false, and
   `MSYS=winsymlinks:nativestrict ln -s` gave `-L` true. Developer Mode is on, so real links work. On 2026-11-25
   `harness install` replaced `~/.local/bin/harness` with a copy this way, which broke `harness`. Since then the work
   repo skips the `/4-release` step-5 `harness install`.
3. **`/4-release` does not say how to merge the PR.** v2026.11.2 was merged with `--merge`, which breaks
   `tag-after-merge` (it needs `Release v<version>` at `origin/main`'s tip; see Risks) and needed a direct-tag
   recovery. v2026.11.7 was merged with `--rebase` while its CI check was still pending.

Done means:
- `harness gate` (and so `harness release`) makes the checkout's own `src/` importable.
- `harness install` makes real symlinks on Windows, or fails loudly naming the target. It never leaves a copy.
- `/4-release` waits for the PR's checks and then merges with `gh pr merge --rebase`.

## Approach

- **Gate (`harness/scripts/gate.sh`).** Right after `cd "$PROJECT_ROOT"`, before any stack check or hook, port the
  work repo's prepend block (`ai_feature_discovery/scripts/gate.sh` lines 12–31, shipped there as v2026.11.5
  `gate-pythonpath-apostrophe`). Use `$PROJECT_ROOT` in place of `$gate_root`. Keep the rest unchanged:
  - Guarded on `[[ -d "$PROJECT_ROOT/src" ]]`, so repos without `src/` (including this one) are untouched.
  - With `cygpath` present, export a Windows-form `;` list: `cygpath -w` for the src entry, and `cygpath -wp` for an
    inherited POSIX list. An inherited list that already contains `;` or starts with a drive letter is kept as is.
  - Without `cygpath`, export `"$PROJECT_ROOT/src${PYTHONPATH:+:$PYTHONPATH}"`.
  - Prepend, never replace.

  `release.sh` calls `bash "$HERE/gate.sh"`, so the release gate gets the fix too.
- **Install (`harness/scripts/install.sh`).** Before the link loop, `export MSYS="${MSYS:+$MSYS }winsymlinks:nativestrict"`.
  Other platforms ignore it. Under MSYS it makes `ln -s` create a native symlink, or fail instead of copying. After
  each `ln -sfn`, check `[[ -L "$target" ]]`. If `ln` fails, or the target is not a symlink, print
  `Error: could not create symlink: <target> (on Windows, enable Developer Mode)` to stderr and exit 1. The existing
  non-symlink preflight is unchanged.
- **`/4-release` skill (`harness/skills/4-release/SKILL.md`), repo-mode step 4.** After opening the PR:
  - Wait for checks. If the repo has any file under `.github/workflows/`, CI is expected:
    - Run `gh pr checks <n> --watch`.
    - If it prints `no checks reported`, the checks may not be registered yet. Retry `gh pr checks <n> --watch`
      every 15 seconds, for up to 2 minutes. If checks still have not appeared, stop and report it; never merge
      unchecked.
    - If a check fails, report it and stop; the 2026-10-09 CI-failure Decision says what comes next.

    Only when `.github/workflows/` is absent or empty may `no checks reported` mean "proceed".
  - Merge with `gh pr merge <n> --rebase`. The rule against other strategies goes on its own line, without the
    `gh pr merge` prefix: "Use only the rebase strategy, never a merge commit or squash: `tag-after-merge` needs the
    `Release v<version>` commit at `origin/main`'s tip."
  - The `/5-retro` PR is merged the same way.

  Prose only; `release.sh` is unchanged.

Not in scope (Owner, 2026-11-29): an Owner-override form for review verdicts in `release.sh`. Also not in scope: the
work repo's own stale tracked `skills/` copies, which is a small fix in that repo.

Alternatives considered:
- Make `harness gate` run the project's `config.yaml` `gate.command`. Rejected: `release.sh` and `gate.d` hook
  discovery assume the harness gate, and delegating changes the gate contract for every project. The src prepend
  is generic for Python `src/` layouts.
- Make `install.sh` fall back to `cmd //c mklink`. Rejected: `nativestrict` already uses native links when allowed.

## Footprint

Files to modify:
- `harness/scripts/gate.sh` — the src-on-PYTHONPATH prepend.
- `harness/scripts/install.sh` — `MSYS` nativestrict export and the per-target symlink check.
- `harness/skills/4-release/SKILL.md` — repo-mode step 4: wait for checks, merge with `--rebase`; `/5-retro`
  PR merged the same way.
- `harness/tests/test-scripts.sh` — add cases (criteria 1–3). Add only; no existing check changes.
- `ARCHI.md` — the `gate.sh` and `install.sh` descriptions in the `harness/scripts/` bullet (archi-fresh covers
  `harness/`), plus the `/4-release` line (currently line 45, which says only the sync PR merges with `--rebase`):
  the release PR now waits for checks and merges with `--rebase` too.
- `PLAN.md` (orchestrator: this unit's Now line)

Files NOT to touch:
- `harness/scripts/release.sh`: it already calls `gate.sh`, so no change is needed.

## Acceptance criteria

1. [ ] **Gate PYTHONPATH.** Port the work repo's four fixtures (`ai_feature_discovery/tests/test-scripts.sh`
   1020–1083) into `harness/tests/test-scripts.sh`, using `setup_gate_fixture`. Each uses a `gate.d` hook that
   asserts the exported `PYTHONPATH`:
   - (a) A fake `cygpath` prints `CYGPATH_<flag>_<last-arg>`. With it on `PATH`, `PYTHONPATH` equals exactly:
     - `CYGPATH_-w_<repo>/src;CYGPATH_-wp_/preset/posix/path` for a preset POSIX list;
     - `CYGPATH_-w_<repo>/src;C:\preset;D:\other` for a preset Windows list;
     - `CYGPATH_-w_<repo>/src;C:\preset` for a preset drive-letter value;
     - `CYGPATH_-w_<repo>/src` with `PYTHONPATH` unset (no trailing `;`).
   - (b) Without `cygpath`, a repo with `src/` gets `<repo>/src` as a `:`-delimited entry.
   - (c) A repo without `src/` gets no `<repo>/src` entry.
   - (d) New: a preset POSIX `PYTHONPATH=/keep/me` without `cygpath` gives exactly `<repo>/src:/keep/me`.
   - Mutation check (Decision 2026-08-28): with the prepend block deleted, (a), (b) and (d) fail. The implementer
     shows the failure and reports it.
2. [ ] **Install never copies.** New `test_install` modes, each in a disposable `HOME`:
   - (a) `copyln`: a fake `ln` on `PATH` copies (`cp -R` source to target) and exits 0. `harness install` then exits 1,
     stderr contains `could not create symlink:` and the first target path, and the real-`ln` modes still pass.
   - (b) `failln`: a fake `ln` exits 1. `harness install` exits 1 with the same message.
   - (c) `msys`: a fake `ln` records `$MSYS` and then runs the real `ln`. The recorded value ends with
     `winsymlinks:nativestrict`. With a preset `MSYS=noglob`, it is exactly `noglob winsymlinks:nativestrict`.
   - Fake-`ln` mechanics:
     - Each fake is a script in a fixture-only bin directory. That directory is put first on `PATH` only for the
       `harness install` call (`PATH="$fakebin:$PATH" … install`), never for the test's own setup.
     - Each fake accepts the `ln -sfn <source> <target>` shape: source is `${@: -2:1}`, target is `${!#}`.
     - The `msys` fake runs the real `ln` by the absolute path resolved before `PATH` is changed
       (`real_ln=$(command -v ln)`), so it cannot recurse.
   - The existing fresh/rerun/replace/conflict/override/arguments modes pass unchanged.
   - Mutation check: with the `-L` check deleted, (a) fails.
3. [ ] **`/4-release` text.** New `check` lines grep `harness/skills/4-release/SKILL.md` for strings unique to the
   new step-4 text. (The existing sync-PR line already contains a bare `gh pr merge --rebase`, so a check on that
   string would pass on `main`.) Each string is matched with `grep -F`:
   - `gh pr merge <n> --rebase`;
   - `gh pr checks <n> --watch`;
   - `.github/workflows/`;
   - `never merge unchecked`;
   - `Use only the rebase strategy`.

   A further check asserts that no line matches `gh pr merge.*--(merge|squash)` (`grep -E`).
   Mutation check: with the new step-4 text deleted, every positive check above fails. The implementer shows this.
4. [ ] `harness archi-fresh` on the branch exits 0. The `ARCHI.md` `gate.sh` and `install.sh` descriptions name the
   src prepend and the symlink check.
5. [ ] `git diff --name-only origin/main...HEAD` lists only Footprint paths plus `work/release-friction-fixes/*`.
6. [ ] `harness gate` exits 0 in the worktree. CI on the PR (Linux) passes and is the authority for the self-tests.
   The implementer also runs `bash harness/tests/test-scripts.sh` locally and reports its exact pass/fail/skip
   counts. Any check that fails only on Windows is reported with its output, never papered over. There are two known
   possibilities. First, fixture (a) may compare an MSYS `$GATE_REPO` against a `C:/…` `PROJECT_ROOT`. Second, the
   existing `test_install` setup's plain `ln -s` copies on Windows; that one predates this unit, so don't "fix" it here.
   In `install.sh`, write the link as `if ! ln -sfn …; then <error>; fi`, because under `set -e` a bare failing `ln`
   exits before the message prints.
7. [ ] Orchestrator check: the Demonstration prints `GATE-SRC OK` and `INSTALL OK` on the branch, and the gate part
   fails on `main`.

## Release

Release note: `harness gate` puts a Python project's own `src/` first on `PYTHONPATH` (Windows-safe). `harness install`
fails loudly instead of silently copying when it cannot symlink. `/4-release` waits for PR checks and merges with
`--rebase`.

## Demonstration

This runs on this Windows PC with the real environment. The work repo's `afd` package is pip-installed editable,
pointing at `ai_feature_discovery`'s primary checkout. A throwaway Python repo under `mktemp -d` has its own `afd`
package with a module the installed one lacks. Run from the main checkout, the gate imports the installed `afd`, and
the probe test fails to import. Run from the branch, the gate imports the repo's own `src/afd`. The
install half runs the branch's `harness install` into a throwaway `HOME` and checks that every target is a real
symlink. On this PC, today's `install.sh` leaves copies.

```sh
wt=$PWD
tmp=$(mktemp -d)
repo="$tmp/repo"; mkdir -p "$repo/src/afd" "$repo/tests"
cd "$repo" && git init -q -b main && git config user.email d@example.com && git config user.name Demo
printf '' > src/afd/__init__.py
printf 'VALUE = 7\n' > src/afd/demo_probe_branch_only.py
printf 'from afd import demo_probe_branch_only\n\n\ndef test_probe():\n    assert demo_probe_branch_only.VALUE == 7\n' > tests/test_probe.py
printf '[project]\nname = "demo"\nversion = "0"\n' > pyproject.toml
git add -A && git commit -qm init
rc=0; out=$(bash "$wt/harness/scripts/gate.sh" 2>&1) || rc=$?
printf '%s\n' "$out" | grep -E "passed|failed|GATE:" | tail -3
[ "$rc" -eq 0 ] || exit 1
echo "GATE-SRC OK"
cd "$tmp"
HOME="$tmp/home" CLAUDE_CONFIG_DIR= bash "$wt/harness/bin/harness" install > /dev/null
for t in "$tmp/home/.local/bin/harness" "$tmp/home/.claude/skills/1-plan" "$tmp/home/.claude/agents/code-reviewer.md"; do
  [ -L "$t" ] || { echo "not a symlink: $t"; exit 1; }
done
echo "INSTALL OK"
```
Expected: `1 passed`, `GATE: PASS`, `GATE-SRC OK`, then `INSTALL OK`. Seen at /1-plan from main's `harness/scripts/gate.sh`: `ImportError: cannot import name
'demo_probe_branch_only' from 'afd' (C:\Dev\repos\ai_feature_discovery\src\afd\__init__.py)`, `1 error`,
`GATE: FAIL`, and the block stops. With the gate check skipped, main's install printed
`not a symlink: <tmp>/home/.local/bin/harness`.

## Review

plan-reviewer round 1 (2026-11-29): **REVISE**. 3 MEDIUM, 4 LOW; all applied except part of 7.
1. MEDIUM: the `--rebase` grep already passes on main, because the sync-PR line has `gh pr merge --rebase`. Fixed:
   criterion 3 now anchors on strings unique to the new text, with a mutation check.
2. MEDIUM: the negative grep could match the "never" sentence. Fixed: the prohibition is on its own line, without
   the `gh pr merge` prefix.
3. MEDIUM: `no checks reported` can be a registration race right after `gh pr create`. Fixed: with
   `.github/workflows/` present, retry for up to 2 minutes, then stop, never merge unchecked. "Proceed" only applies
   with no workflows.
4. LOW: criterion 6 was vague. Fixed: exact local self-test counts; Linux CI is the authority.
5. LOW: the fake-`ln` mechanics were unspecified. Fixed: a fixture-only PATH, the argument shape, and the real `ln`
   by absolute path.
6. LOW: the branch-side demo result is unobserved. Kept as criterion 7 (Orchestrator check).
7. LOW: docs. The ARCHI.md `/4-release` line is now in the Footprint. Not applied: the suggested PLAN.md Decision
   line pointing at the new merge rule. A Decision is a retro routing, so it goes to `/5-retro` (closing the merge
   Risk there) rather than into the implementer's footprint.

plan-reviewer round 2 (2026-11-29, fresh thread): **APPROVE**. 4 LOW: (1) a possible Windows-only fixture (a) path-form
mismatch; (2) under `set -e` the `ln` failure needs `if ! ln …`; (3) the pre-existing Windows copy in `test_install`
setup; (4) check the branch demo output for an unrelated `ruff` failure. Items 1–3 were added to criterion 6. Item 4
is noted for the Orchestrator's demo check.
Plan verdict: APPROVE

### Code review

Round 1 (2026-11-29): code-reviewer APPROVE (4 LOW); codex REQUEST CHANGES, 1 HIGH: `install.sh` left the copy that
`ln` made. Followup 1 fixed the HIGH (remove the non-symlink, test asserts it is gone) plus code-reviewer LOWs 1–2
(canonical gate root in the expected values; CI-failure rule inlined in `/4-release`). The Orchestrator's mutation
run then found the copyln/failln message grep vacuous (not the subshell's last command); followup 2 added `|| exit 1`.
LOWs 3–4 deferred (`deferrals.md`).

Round 2 (2026-11-29, fresh reviewers): both APPROVE. Code-reviewer MEDIUM: ARCHI stale after the followups (step-7
heal, and the `install.sh` description now says it removes the copy). LOWs (partial install on a mid-loop failure;
the `rm` relies on the preflight) deferred.

Code-review verdict: APPROVE
Codex-review verdict: APPROVE
