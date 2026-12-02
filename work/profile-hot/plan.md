# Profile hot: registered projects always load their active profile

**Slug:** profile-hot · **Date:** 2026-12-02 · **Status:** implemented

## Goal

The Owner has seen this many times: in a `work-slim` project, after `/clear` or a session reload, the orchestrator runs `/2-implement` or `/4-release` for work that belongs in the Ship lane. The cause is the context tiers. A registered project's generated `CLAUDE.md` imports only `CONSTITUTION.md`, `ARCHI.md` and `PLAN.md`. `CONSTITUTION.md` presents the five-stage loop as *the* process ("Full TRIP autonomy: the `/4-release` push…"), and the profile, whose Lanes section narrows that loop, is classed as warm and read only on invocation. A fresh session never sees the lanes.

Done means that a registered project with a profile in `config.yaml` loads that profile on every session start. The constitution would say that a profile's lanes narrow the loop, and the loop skills would refuse to run outside the Loop lane.

## Approach

- **`harness/scripts/register.sh`:**
  - **Argument-free re-register.** In registry mode, each omitted flag defaults on its own to the existing entry's value: `--name` to `${STATE_DIR##*/}`, `--subdir` to `PROJECT_SUBDIR` (both already resolved by `resolve_project`). A plain `harness register` from the project then refreshes the generated `CLAUDE.md` without anyone remembering the original arguments. Explicit arguments that differ still die as today.
  - This deliberately inverts the `registry_register` assertion at `harness/tests/test-scripts.sh:2555`: `register --name repo-app` after `register --subdir app` now exits 0 and keeps `subdir=app` in `$S/project`. Line 2553 (`--name other --subdir app` dies) stays as the "differing explicit argument" case.
  - **Profile read.** Before writing anything, read `$state/config.yaml` if it exists and take the value of its top-level `profile:` line, dropping a trailing `# comment`, whitespace and one pair of surrounding `"` or `'` quotes. The read must not fail under `set -euo pipefail` when there's no such line (for example, use `awk`, not a `grep | sed` pipeline).
  - An empty value (a bare `profile:`) counts as no line.
  - If the line is present, the value must match `^[A-Za-z0-9_-]+$` and `$harness_root/profiles/<profile>.md` must exist. Otherwise the script dies with `register: unknown profile '<profile>'` before creating the state dir, writing `CLAUDE.md` or touching `CLAUDE.local.md`/exclude, so an existing generated `CLAUDE.md` stays as it was.
  - If the line is present and valid, the generated `CLAUDE.md` gets `@$harness_root/profiles/<profile>.md` directly after the `CONSTITUTION.md` import (four `@` lines).
  - If there's no `config.yaml` or no `profile:` line, the output is unchanged (three `@` lines), as on a first register before `/init` copies the skeleton.
- **`harness/skills/init/SKILL.md` step 2:** in registry mode, after setting `profile:`, run `harness register` (no arguments) so the import appears.
- **`harness/CONSTITUTION.md`:**
  - Add one line under The Loop: "If the active profile defines lanes, they narrow this loop: pick the lane first and run a stage only when that lane calls for it."
  - Keep the file at or under 50 lines (it starts at 47): edit the existing Hot line and the existing Config paragraph in place rather than adding lines for them.
  - Context tiers: the active profile becomes hot in registry mode (imported by the generated `CLAUDE.md`). It stays warm in repo mode, where no current profile defines lanes.
  - Config section, where the profile is read every session: "In registry mode, if the generated `CLAUDE.md` does not import the profile named by `config.yaml`'s `profile:` (including when it imports none), run `harness register`, then read that profile now." This covers profile changes made by editing `config.yaml` after `/init`, and projects registered before this change.
- **`README.md`:** update the context-tiers line (line 96) to say the profile is hot in registry mode, and the per-project state line (line 140) to say `register` imports the active profile.
- **Lane guard**, as one line at the top of the Steps in `/1-plan`, `/2-implement` and `/4-release` (`harness/skills/{1-plan,2-implement,4-release}/SKILL.md`): "Lane check: read `profile:` from `$(harness project)/config.yaml`; if `$(harness root)/profiles/<profile>.md` has a `## Lanes` section, continue only for a Loop-lane unit, otherwise stop and name the lane that applies." It says how to check, so it works in sessions where the profile isn't in context, such as projects registered before this change.
- **Test:** extend `registry_register` in `harness/tests/test-scripts.sh`.
- **Alternative considered:** a symlink `$state/profile.md` imported unconditionally. Rejected: it needs its own refresh step anyway, and a dangling import is a silent failure.
- **Side effect:** the skeleton `config.yaml` ships `profile: software`, so after `/init` every registered project's hot tier grows by its profile's size (15–66 lines), not only work-slim projects. That is within the ~300-line budget.
- **Not doing:** changing `/compact`'s hot-tier count (`harness/skills/compact/SKILL.md:16`); the profile adds at most 66 lines, within budget.
- **Also not doing:** importing the profile in repo mode (the committed root `CLAUDE.md` would carry a profile path, and no repo-mode profile has lanes). Also not importing `work.md` sections referenced by `work-slim.md`; they are about S3, Snowflake and the gate, not about lanes.

## Footprint

Files to modify:
- `harness/scripts/register.sh`
- `harness/tests/test-scripts.sh`
- `harness/CONSTITUTION.md`
- `harness/skills/init/SKILL.md`
- `harness/skills/1-plan/SKILL.md`
- `harness/skills/2-implement/SKILL.md`
- `harness/skills/4-release/SKILL.md`
- `README.md`
- `ARCHI.md` (targeted edit: the `lib/project.sh`/`register.sh` paragraph gains the profile import and argument defaulting; the hot tier names the registry-mode profile)
- `PLAN.md` (orchestrator: this unit's Now line)

Files NOT to touch:
- `harness/profiles/*.md`: lane text is already correct; the problem is that it isn't loaded.

## Acceptance criteria

- [ ] `registry_register` asserts that with no `config.yaml`, the generated `CLAUDE.md` has exactly 3 `@` lines (existing assertion still passes).
- [ ] After writing `profile: work-slim   # comment` to `$S/config.yaml` and re-running `register --subdir app`, `CLAUDE.md` has exactly 4 `@` lines. Line 2 is exactly `@<harness root>/profiles/work-slim.md`.
- [ ] Changing it to `profile: software` and re-registering replaces that line with `.../profiles/software.md` (still 4 `@` lines).
- [ ] With `$S/config.yaml` containing only `worktrees:`, `register --subdir app` exits 0 and writes exactly 3 `@` lines.
- [ ] After `register --subdir app`, a plain `register` (no arguments) exits 0 and refreshes the profile import. `profile: "work-slim"` (quoted) yields the same `work-slim.md` line.
- [ ] After `register --subdir app`, `register --name repo-app` exits 0 and `$S/project` still has `subdir=app` (inverted line-2555 assertion). `register --subdir other` (the test creates `$REG/repo/other`) without `--name` still exits non-zero, `$S/project` still has `subdir=app`, and no `$REG/repo/other/CLAUDE.local.md` appears.
- [ ] A bare `profile:` and `profile:   # x` each make `register --subdir app` exit 0 with exactly 3 `@` lines. `profile: 'work-slim'` (single-quoted) yields the `work-slim.md` line.
- [ ] `profile: ../x` exits non-zero with `unknown profile` on stderr and leaves `CLAUDE.md` byte-identical.
- [ ] `profile: nope` makes `register` exit non-zero with `unknown profile` on stderr, and `CLAUDE.md` is byte-identical to before the call.
- [ ] `harness gate` passes.
- [ ] `CONSTITUTION.md` contains the lanes-narrow-the-loop line, names the profile as hot in registry mode in its tiers, and has the Config-section refresh rule. The file stays at or under 50 lines.
- [ ] `/1-plan`, `/2-implement` and `/4-release` each carry the lane guard line before step 1, and it names `config.yaml`'s `profile:` and the profile's `## Lanes` section. `/init` step 2 tells registry mode to run `harness register` after setting the profile.
- [ ] `README.md`'s context-tiers line names the profile as hot in registry mode, and its per-project state line says `register` imports the active profile.

## Release

Release note: A registered project's generated `CLAUDE.md` now imports its active profile, so lane rules survive `/clear` (every registered project's hot tier grows by its profile). `harness register` with no arguments re-registers an existing entry; run it once in each registered project to pick up the import. `/1-plan`, `/2-implement` and `/4-release` stop outside a profile's Loop lane.

## Demonstration

This registers a real temp repo under a temp `HARNESS_HOME` and shows the generated imports before and after a profile is set. It writes only under `mktemp -d`.

```sh
h="$PWD/harness/bin/harness"; d=$(cd -P "$(mktemp -d)" && pwd); export HARNESS_HOME="$d/hh"
r="$d/repo"; git init -q -b main "$r"; mkdir "$r/app"
git -C "$r" -c user.name=d -c user.email=d@d commit -q --allow-empty -m init
s=$(cd "$r" && "$h" register --subdir app 2>/dev/null)
echo "before=$(grep -c '^@' "$s/CLAUDE.md")"
printf 'profile: work-slim   # slim\n' >"$s/config.yaml"
(cd "$r" && "$h" register >/dev/null 2>&1) && echo rereg_exit=0 || echo "rereg_exit=$?"
grep '^subdir=' "$s/project"
echo "after=$(grep -c '^@' "$s/CLAUDE.md") line2=$(sed -n 2p "$s/CLAUDE.md" | sed 's|.*/harness/||')"
cp "$s/CLAUDE.md" "$d/before.md"
printf 'profile: nope\n' >"$s/config.yaml"
(cd "$r" && "$h" register >/dev/null 2>"$d/err") || echo "bad_exit=$? err=$(cat "$d/err")"
cmp -s "$d/before.md" "$s/CLAUDE.md" && echo unchanged
```
Expected: `before=3`, `rereg_exit=0`, `subdir=app`, `after=4 line2=profiles/work-slim.md`, `bad_exit=1 err=register: unknown profile 'nope'`, `unchanged`.

## Review

Round 1 (plan-reviewer, opus): REVISE. All five findings were applied:
1. Argument-free re-register, plus a Config-section refresh rule for profile changes after `/init`.
2. The lane guard now says how to check: `config.yaml` → the profile's `## Lanes` section.
3. `README.md` was added to the footprint (tiers and per-project state lines).
4. New criterion for a `config.yaml` without a `profile:` line; the read must survive `set -euo pipefail`.
5. The profile value is validated against `^[A-Za-z0-9_-]+$`, with surrounding quotes stripped.

The reviewer's simpler alternative (guard plus constitution line only) was declined: the Goal needs lane awareness before any skill runs, and finding 1's fix makes the import cheap to keep current.

Round 2 (fresh plan-reviewer, opus): REVISE. All three findings were applied:
1. Each omitted flag defaults on its own. The test line 2555 inversion is named, with a criterion that `--subdir other` still dies.
2. The demo registers with `--subdir app`, re-registers with no arguments in a form that survives `bash -e`, and shows `subdir=app` was kept.
3. The hot-tier growth for every registered project is recorded under Approach and in the Release note.

Round 3 (fresh plan-reviewer, opus): REVISE. All four findings were applied:
1. The Config rule also fires when no profile is imported, and the Release note says to re-register existing projects once.
2. `ARCHI.md` was added to the footprint as a targeted edit.
3. A README per-project state criterion was added.
4. An empty `profile:` value counts as no line.

Round 4 (fresh plan-reviewer, opus): APPROVE. Non-blocking findings 1–4 were applied: the Config rule also reads the profile in the current session, there are criteria for an empty or single-quoted `profile:`, a stronger `--subdir other` assertion, and a note on the CONSTITUTION line budget. Finding 5 (`/compact` count) was declined as within budget.
Plan verdict: APPROVE

Code review round 1: code-reviewer (opus) APPROVE, with LOW findings only. Codex REQUEST CHANGES:
- HIGH (linked-worktree sessions load no profile): disputed as pre-existing. Registry worktrees never loaded any harness context, and this unit doesn't change that; the code reviewer didn't raise it. Escalated to the Owner, who scoped it to a separate unit; see `deferrals.md`.
- MEDIUM (clearing `profile:` leaves a stale import): accepted and sent to the implementer with the code reviewer's LOW findings 1 and 2 (test pins).

Code review round 2: the code-reviewer (opus) returned APPROVE. Two LOW findings were noted: ARCHI freshness, healed by step 7, and a quoted value containing `#` is truncated, which fails loudly because the regex rejects the result. Codex returned APPROVE; it treats the linked-worktree gap as covered by the deferral.
Code-review verdict: APPROVE
Codex-review verdict: APPROVE
