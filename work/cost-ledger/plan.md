# Cost ledger per unit

**Slug:** cost-ledger · **Date:** 2026-11-29 · **Status:** implemented

## Goal

There's no record of what a unit costs, so the codex-heavy split (Claude orchestrates and reviews, codex implements) has never been measured. `harness cost <slug>` reads the transcripts Claude Code and codex already write, and prints a per-stage, per-actor token table for one unit. `/5-retro` pastes the table into `retro.md` under `## Cost`. When this is done, every retro carries a ledger. It shows the unit's orchestrator tokens as one row, and each reviewer, implementer and codex-reviewer row under the stage it belongs to.

## Approach

The script is read-only. `harness cost` requires `jq` and exits 2 without it. `jq` stays optional for the harness as a whole and is not added to the gate's required tools. The unit of measure is tokens. Dollars are out of scope: both vendors run on subscriptions here, and a price table would put vendor prices into the harness. Columns are normalised so the two vendors compare: **Input** (uncached), **Cache write**, **Cache read**, **Output**.

Sources (overridable for tests): `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/*/` and `${CODEX_HOME:-$HOME/.codex}/sessions/`. The `grep -l -F <slug>` pre-filter applies to Claude main sessions and codex sessions only. Every subagent of an included main session is then considered, because a subagent's unit comes from its parent, not from its own text.

Attribution, all from structured transcript fields (never a raw-line or `tostring` match):

1. **Claude main sessions: unit segments (one orchestrator row per unit).** An entry counts when its `cwd` is the primary root or a path under it (prefix plus `/`), in either mode. In registry mode the root is `PRIMARY_ROOT/<subdir>`. Rule 3's worktree match is checked first, so a `worktrees.dir` inside the repo still routes to the implementer. A *marker* is one of:
   - a `type=="user"` entry whose `.message.content` is a **string** that *starts* (after leading whitespace) with `<command-message>` or `<command-name>`, as real slash-command entries do, and contains `<command-name>/N-stage</command-name>` with `<command-args>`. A string starting `<task-notification>` (a background agent's result, which may quote marker text) never counts.
   - an assistant `tool_use` block named `Skill` with input `{skill: "N-stage", args}`
   - an assistant `tool_use` block named `Write` or `Edit` whose `file_path` matches `/work/([^/]+)/plan.md$`. This marks unit `<x>`. The Owner often starts a unit in conversation without a slash command (`integration-branch`, `notebook-gate`, `stacked-units-followups`), and the plan write is the one fact those units always leave. A write to the current unit's own plan just continues its segment.

   N-stage is `1-plan`…`5-retro`. Marker text inside tool_result arrays never counts. A marker's unit is the first whitespace token of its args, with any trailing `:` removed. A `1-plan` marker is the exception. Its unit is the `<x>` of the first plan.md write after it (before any later command-name or `Skill` marker) whose path matches `/work/([^/]+)/plan.md$`. Writes to other files are ignored, and the first token is used only when no such write exists. Prose args often begin with a word that looks like a slug (`cost ledger per unit.` → `cost`), so the args are never classified as prose. The unit's segment runs from a marker for the slug until the next marker for a different unit in the same file. Assistant usage inside it goes to `(all, orchestrator, model)`. Usage outside any segment for the slug is excluded. Assistant entries are **deduplicated by `message.id`**, because Claude Code writes one line per content block and repeats the full usage on each. Entries with model `<synthetic>` are skipped. Field mapping: `input_tokens` → Input, `cache_creation_input_tokens` → Cache write, `cache_read_input_tokens` → Cache read, `output_tokens` → Output. The orchestrator is not split by stage (Owner call, 2026-11-29). Real sessions usually run implement through retro as plain `harness` Bash calls after a single `/1-plan` marker, so a per-stage split would need a command parser. The other actors already imply their stage.
2. **Claude subagents.** For each `<session>/subagents/agent-*.jsonl` of an included main session, the sibling `.meta.json` `toolUseId` names the parent's Agent tool_use. A subagent counts when that tool_use lies inside the slug's segment. Its actor is the `agentType`, and its stage follows from the actor: `plan-reviewer` → plan, `code-reviewer` → review, `fan-selector` → implement, anything else → `all`. Usage is deduplicated by message id and `<synthetic>` entries are skipped. An orphan meta, or a `toolUseId` absent from the parent, is skipped silently.
3. **Implementer sessions (codex or Claude).** A session counts as `(implement, implementer, model)` when its cwd is `<worktrees-dir>/<name>` or a path under it, with `<name>` matching `^<slug>(-fan-[0-9]+)?$`. Fan samples run in `<slug>-fan-<k>` (`fan-exec.sh:83`). For codex the cwd is `session_meta.payload.cwd`. For a Claude implementer (`claude -p`) it is each entry's `cwd`, and usage is deduplicated by `message.id` as in rule 1. `<worktrees-dir>` resolves like `worktree.sh`: `WORKTREES_DIR`, then `worktrees.dir` from **`$STATE_DIR/config.yaml`**, then `../<basename>-worktrees`, relative to `PRIMARY_ROOT`. `$STATE_DIR` comes from `lib/project.sh` as in `worktree.sh:50-55`: the primary checkout in repo mode, the registry entry in registry mode. So a branch-local config can't move the match. `retro-<slug>` and other slugs' worktrees don't match.
4. **Codex reviewer sessions.** A codex session counts as `(review, codex-reviewer, model)` when both hold:
   - its `session_meta.payload.cwd` satisfies rule 1's cwd predicate (the root or a path under it)
   - some `response_item` with `payload.role=="user"` has `input_text` containing a whole line matching `^--- DIFF \(.* excluding work/<slug>\) ---$`, the header `codex-review.sh:108` writes. In practice the first user item is `<environment_context>`, so this cannot simply check the first user message.
5. **Codex numbers** come from the `total_token_usage` of the session's **last** `token_count` event with non-null `info`. Some first events carry `info: null`. That figure is cumulative, so it is never summed across events. Input = `input_tokens − cached_input_tokens`, Cache read = `cached_input_tokens`, Cache write = `cache_write_input_tokens`, Output = `output_tokens`. The model comes from the last `turn_context` event's `payload.model`.

Output is a markdown table with the header `| Stage | Actor | Model | Input | Cache write | Cache read | Output |`, then `|---|---|---|---|---|---|---|`. It has one row per `(stage, actor, model)`, ordered by stage (plan, implement, review, all), then by actor and then by model. Numbers are plain integers with no separators. Every row is ` | `-delimited, with a leading `| ` and a trailing ` |`. After those rows comes one `| total |  | <model> | … |` row per model, sorted by model and with an empty Actor cell. Exit codes: 0 when the ledger prints, 1 when nothing is attributable to the slug (`No usage found for <slug>` on stderr), 2 for usage or tooling errors (missing `jq`, or a slug not matching `^[a-z0-9][a-z0-9-]*$`).

Alternatives considered: having `agent-exec.sh` and `codex-review.sh` append to a ledger file when they dispatch. That misses every Claude-side token, which is half the comparison, so it was rejected.

Transcript retention: Claude Code deletes transcripts after `cleanupPeriodDays` (30 by default). Retros run within days of a release, so this doesn't matter in practice. It is not handled.

Known limits, accepted because fixing them would need the command parser the Owner rejected:
- Work a conversational unit does before its first plan.md write goes to the previous unit.
- A stacked child's plan written while its parent is still in review captures the parent's later review usage until a marker switches back.
- The `grep -l -F` pre-filter removes little, since hot-tier context mentions most slugs in most sessions. Each run scans all of `~/.claude/projects/*`.

## Footprint

Files to modify:
- `harness/scripts/cost.sh` (new)
- `harness/tests/test-scripts.sh` (hermetic cases; handoff cites `knowledge/test-helper-contract.md`)
- `harness/skills/5-retro/SKILL.md` (step 4: add `## Cost` with `harness cost <slug>` output, or `No usage found.` on exit 1; the orchestrator row is partial because the ledger is taken mid-retro)
- `README.md` (scripts list line for `cost.sh`; `jq` stays optional; the line notes that `harness cost` requires it)
- `ARCHI.md` (targeted edit: `cost.sh` in Layout/Entry points, per Decision 2026-09-01)
- `PLAN.md` (orchestrator: this unit's Now line)

Files NOT to touch:
- `harness/scripts/agent-exec.sh`, `harness/scripts/codex-review.sh`: attribution reads their existing traces and changes neither.

## Acceptance criteria

- [ ] `harness cost <slug>` is run on a hermetic fixture via `CLAUDE_CONFIG_DIR`, `CODEX_HOME` and `WORKTREES_DIR`, and prints an exact expected table. Fixture `cwd` strings must be physical paths, from `cd -P` (on macOS, `/private/var/…`). The fixture covers:
  - a main session with a `/1-plan` command-name marker whose args are prose and begin with a slug-shaped word (`<word> ledger per unit.` resolving to `<slug>`). A Write to another file comes first, then a Write to `…/work/<slug>/plan.md`, then plain Bash `harness …` calls with usage. All of it lands in one `all · orchestrator` row.
  - a `Skill` `1-plan <slug>` marker with no plan.md write, which resolves through the first-token fallback
  - a unit with no slash or Skill marker, started by a Write to `…/work/<new-slug>/plan.md` after the slug's `Skill` `5-retro <slug>` marker. Its plan-reviewer lands under `<new-slug>`, and the slug's ledger loses that usage.
  - a `type=="user"` string starting `<task-notification>` whose result quotes a `/1-plan` marker for the slug. It creates no segment.
  - entries in that segment whose `cwd` is `<primary>/work/<slug>`, which are included
  - a later `Skill` tool_use `1-plan <other-slug>`, whose following usage is excluded. A subsequent `Skill` `3-review <slug>` resumes the slug's segment.
  - usage before any marker, which is excluded
  - one message id repeated across three lines, counted once, and a `<synthetic>` entry, which produces no row
  - a tool_result whose text contains `<command-name>/1-plan</command-name>` with `<command-args><slug></command-args>`. It creates no segment, and its session's usage is excluded.
  - a main session in another project's `cwd` with a `/1-plan <slug>` marker, which is excluded
  - subagents:
    - a plan-reviewer inside the segment, shown as `plan · plan-reviewer`
    - a code-reviewer inside the segment, issued from a `<primary>/work/<slug>` cwd, shown as `review · code-reviewer`
    - a plan-reviewer whose `toolUseId` is in the other unit's segment, which is excluded
    - an orphan `.meta.json` with no `.jsonl`, skipped without error
  - a codex session with `cwd` = `<wt>/<slug>` and two `token_count` events. Only the last is used, and input = input − cached.
  - a codex session in the primary-root `cwd` whose first user item is `<environment_context>` and whose second carries the `--- DIFF (… excluding work/<slug>) ---` line, shown as `review · codex-reviewer`. The same header in a non-primary `cwd` is excluded.
  - codex sessions in `<wt>/<slug>-other` and `<wt>/retro-<slug>`, both excluded, and one in `<wt>/<slug>-fan-2`, included as the implementer
  - a Claude implementer session file whose entries' `cwd` is `<wt>/<slug>`, shown as `implement · implementer`
- [ ] Exit 1 with `No usage found for <slug>` when the fixture holds nothing for the slug. Exit 2 under a bin folder of links that omits `jq` (per `knowledge/test-helper-contract.md`, "An optional tool must not become a gate requirement"), and exit 2 for slug `../x`. Cost cases that need `jq` print `skip:` when it is unavailable.
- [ ] The script writes nothing. The test asserts the fixture tree and the repo's `git status --porcelain` are unchanged.
- [ ] `harness/skills/5-retro/SKILL.md` step 4 names `harness cost <slug>` and the `## Cost` section. `README.md` and `ARCHI.md` list `cost.sh`. `harness archi-fresh` passes on the branch.
- [ ] `harness gate` passes (shellcheck + suite).

## Release

Release note: `harness cost <slug>` prints a unit's per-stage Claude and codex token ledger from existing transcripts, and `/5-retro` records it in `retro.md`.

## Demonstration

This runs on the Owner's real transcripts for the last released unit (`statusline`). It only reads them.

```sh
rc=0; out=$(bash harness/scripts/cost.sh statusline) || rc=$?
printf '%s\n' "$out"
[ "$rc" -eq 0 ]
# orchestrator: 5028c210 from the `/1-plan statusline` marker to EOF, deduplicated by message.id, recomputed with jq
printf '%s\n' "$out" | grep -E '^\| all \| orchestrator \|.*\| 170 \| 98038 \| 16537957 \| 55714 \|$'
# codex rows must equal the values recomputed from the four statusline rollouts (input, cache read, output)
printf '%s\n' "$out" | grep -E '^\| implement \| implementer \|.*\| 107970 \| 0 \| 6080128 \| 16811 \|$'
printf '%s\n' "$out" | grep -E '^\| review \| codex-reviewer \|.*\| 51300 \| 0 \| 328192 \| 1768 \|$'
# Claude subagent rows, recomputed with jq from 5028c210's subagents (deduplicated by message.id); exact values also prove night-queue-followups' reviewers are excluded
printf '%s\n' "$out" | grep -E '^\| plan \| plan-reviewer \|.*\| 84 \| 261293 \| 1144235 \| 63922 \|$'
printf '%s\n' "$out" | grep -E '^\| review \| code-reviewer \|.*\| 64 \| 109342 \| 1280826 \| 23369 \|$'
printf '%s\n' "$out" | grep -E '^\| total \|'
# a unit started conversationally (no slash marker, only a plan.md Write at 60bf8f8d:4435): its three plan-reviewers, recomputed with jq
rc=0; ng=$(bash harness/scripts/cost.sh notebook-gate) || rc=$?
[ "$rc" -eq 0 ]
printf '%s\n' "$ng" | grep -E '^\| plan \| plan-reviewer \|.*\| 42 \| 134969 \| 600354 \| 39920 \|$'
rc=0; bash harness/scripts/cost.sh no-such-unit-zz >/dev/null 2>&1 || rc=$?; echo "missing exit=$rc"; [ "$rc" -eq 1 ]
```
Expected: a `statusline` ledger with the orchestrator row `170 | 98038 | 16537957 | 55714`, the codex implementer row `107970 | 0 | 6080128 | 16811` and codex-reviewer row `51300 | 0 | 328192 | 1768`, the plan-reviewer row `84 | 261293 | 1144235 | 63922` and the code-reviewer row `64 | 109342 | 1280826 | 23369`, per-model totals, then `notebook-gate`'s plan-reviewer row `42 | 134969 | 600354 | 39920`, then `missing exit=1`.

## Review

Round 1 (plan-reviewer): REVISE, 2 critical/high-class attribution findings plus 4 others. All applied:
1. Real sessions rarely carry markers after `/1-plan`. Harness Bash commands and reviewer Agent calls now count as stage transitions (option a, kept over option b because the backlog asks for cost *by stage*).
2. The demo now requires every stage row, plus exact codex numbers recomputed independently from the rollouts. The orchestrator verified these with jq.
3. Markers are structural (string user content or a Skill tool_use only), with a negative tool_result fixture.
4. Main and codex-reviewer sessions are restricted by `cwd` to this project, with a cross-project fixture.
5. The codex reviewer is matched by a whole-line DIFF header in any user `response_item`.
6. Covered: orphan meta, the pre-filter applying to main sessions only, the Claude field mapping, and the partial retro row.

Round 2 (plan-reviewer): REVISE, 2 HIGH and 5 MEDIUM findings plus 2 LOW. All applied:
1. The Agent-prompt unit is taken from the first `/work/X/plan.md` in the prompt, with a follow-up fixture.
2. The prose `/1-plan` slug comes from the first *plan.md* Write, not the first Write.
3. The command-position match rule is defined, with fixtures for the real command forms and a negative grep.
4. The demo pins the Claude subagent numbers. The orchestrator recomputed them with jq.
5. Fan samples (`<slug>-fan-<k>`) count as the implementer.
6. The output format is specified.
7. jq handling follows `test-helper-contract.md`: tests use a linked bin folder and print `skip:`.
8. A Claude implementer fixture was added.
9. Worktree dir and registry root resolve from `PRIMARY_ROOT`.

Round 3 (plan-reviewer): REVISE. One HIGH (subdirectory `cwd`s dropped) and five LOWs, plus a note that most edge cases live in the per-stage orchestrator parser. The Owner chose a single orchestrator row (2026-11-29). That removed the Bash-command and Agent-prompt transition rules, and with them findings 2, 3 and the Agent half of 5. Applied:
- `cwd` prefix matching in both modes, with the worktree match checked first, plus a fixture.
- `<synthetic>` entries skipped.
- Model added as the third sort key.
- Physical fixture paths noted.
- The demo pins the orchestrator total. The orchestrator recomputed it with jq.

Round 4 (plan-reviewer): REVISE, 2 HIGH and 3 LOW. All five pinned demo rows recomputed exactly. Applied:
- `1-plan` markers always take their unit from the first plan.md write. The first-token fallback applies only when there is no such write, with a fixture that has a slug-shaped first word.
- A string marker must start with the command envelope, and `<task-notification>` strings are rejected, with a fixture.
- Footprint wording fixed.
- The dead `release` and `retro` stages dropped from the sort order.
- The codex model is taken from the last `turn_context`.

Round 5 (plan-reviewer): REVISE, 1 HIGH, 1 MEDIUM and 2 LOW. All applied:
- A plan.md Write or Edit is a marker, so units started in conversation are attributed. Covered by a fixture and by a `notebook-gate` demo pin, which the orchestrator recomputed with jq and confirmed that no other session has a `notebook-gate` marker.
- `worktrees.dir` is read from `$STATE_DIR/config.yaml`.
- The codex-reviewer cwd reuses rule 1's predicate.
- `token_count` events with null `info` are skipped.

Round 6 (plan-reviewer): APPROVE, with 3 LOW findings. All three were wording fixes and are applied: the known limits are documented, the round-5 note is corrected, and the `1-plan` search bound is clarified. The optional extra `notebook-gate` code-reviewer pin was not added.
Plan verdict: APPROVE

Code review round 1: code-reviewer APPROVE; codex REQUEST CHANGES (CRITICAL: a removed worktrees dir silently dropped implementer rows, which the code-reviewer rated LOW). Fixed by followup together with the code-reviewer's MEDIUM (the `/1-plan` marker and look-ahead were unpinned) and two LOWs (a trailing null `token_count`, invalid JSONL lines).
Code review round 2: both APPROVE. The two MEDIUMs are deferred to `deferrals.md`. LOWs recorded, not fixed:
- the Claude invalid-line skip and the last-`turn_context` model are unpinned
- `<command-args>` containing `<` drops the marker
- the `/5-retro` "Nothing learned" wording was edited outside the plan
Code-review verdict: APPROVE
Codex-review verdict: APPROVE
