# Changelog

All notable changes to this project are documented in this file.
## [2026.12.2] - 2026-12-24

- Registry `harness release` ignores fenced `PR title:` examples; `work-slim` handoffs remind the Owner to compare the PR's source commit with the draft's SHA; `/4-release` step 5 drops the manual tag check, which `publish.sh` already enforces; ships #119 (`/docs` follows the profile's PR rules and never merges in `work-slim`).
- Confirm-delta: none

## [2026.12.1] - 2026-12-17

- Registry mode has no release stage: `/3-review` ends by writing the PR draft and `/5-retro` follows; `pr.md` opens with a `Title:` line taken from the plan's new `PR title:` line, and `harness release` refuses without it; `work-slim` runs every code PR through plan, implement, review and retro, uses `dev` as its integration branch, and leaves Bitbucket PR creation and merging to the Owner.
- Confirm-delta: none

## [2026.12.0] - 2026-12-02

- A registered project's generated `CLAUDE.md` now imports its active profile, so lane rules survive `/clear` (every registered project's hot tier grows by its profile). `harness register` with no arguments re-registers an existing entry; run it once in each registered project to pick up the import. `/1-plan`, `/2-implement` and `/4-release` stop outside a profile's Loop lane.
- Confirm-delta: none

## [2026.11.13] - 2026-11-29

- `harness cost <slug>` prints a unit's per-stage Claude and codex token ledger from existing transcripts, and `/5-retro` records it in `retro.md`.
- Confirm-delta: none

## [2026.11.12] - 2026-11-29

- `harness gate` puts a Python project's own `src/` first on `PYTHONPATH` (Windows-safe). `harness install`
- Confirm-delta: none

## [2026.11.11] - 2026-11-29

- `harness statusline` prints the in-flight unit, its stage and next action, the last gate result on its branch, and the session cost for Claude Code's `statusLine`. `harness gate` now records its result in the git common dir.
- Confirm-delta: none

## [2026.11.10] - 2026-11-29

- `harness night` now gives every requested unit a line when a run aborts (`not run`, or `needs attention (not classified)` for a unit whose session ran). An interrupted unit gets the remote and tag checks, and the summary counts skipped and not-run units. The interrupt test now pins the kill and the wait, and `night.command` blocks pushes to the three standard GitHub URL forms (scp, `ssh://git@`, `https://`).
- Confirm-delta: none

## [2026.11.9] - 2026-11-28

- `harness night <slug>...` runs approved units through `/2-implement` and `/3-review` unattended. It stops before release, records the questions it needs answered in `.decision.md`, checks that nothing was pushed or tagged, and prints a summary to pipe to a notifier.
- Confirm-delta: none

## [2026.11.8] - 2026-11-27

- Ships three small fixes that close the open MEDIUM notebook-gate and pr-release deferrals. `data-contract.sh` fails a CSV row with more fields than its header, whatever `extra_columns` says and however far past the `DATA_CONTRACT_SCAN_ROWS` type-check limit it sits; only the first such row is reported. `harness release` builds `pr.md` from the plan's Goal and Acceptance criteria without stopping at a `## ` line inside a fenced block. `/3-review` re-captures the reviewed SHA every round, and a new test pins `nb-exec`'s `TMPDIR` trailing-slash handling.
- Confirm-delta: none

## [2026.11.7] - 2026-11-26

- Two opt-in example gate hooks for data-science repos. `nb-exec.sh` runs listed notebooks through papermill in smoke mode (`-p data_dir <primary checkout> -p smoke 1`) with outputs kept out of the repo. `data-contract.sh` checks committed JSON contracts (columns, dtypes, row range) against the real CSV or Parquet data in the primary checkout. The `machine-learning`, `work-slim` and `work` profiles gain `NOTEBOOK_EXEC` and `DATA_CONTRACTS` declarations. This release also carries two small fixes from `main`: `TEST_FILTER=<ERE>` lets the code-reviewer run each mutation against matching cases (the gate always runs the whole suite), and the registry `/3-review` diff gets a `':/'` root pathspec.
- Confirm-delta: none

## [2026.11.6] - 2026-11-26

- `harness worktree restack <slug>` moves a stacked unit onto its parent in one command, whatever the parent's state: rewritten, grown, or landed by rebase or merge commit. It never leaves a rebase in progress, and the existing printed commands now name it. `harness worktree base` warns when an unmerged parent has no fork point, and a near-miss `Stacked on:` line warns instead of being ignored.
- Confirm-delta: none

## [2026.11.5] - 2026-11-26

- In registry mode `harness release <slug>` now prepares the PR instead of refusing. It checks the verdicts and the `Reviewed-SHA:` that `/3-review` now records, and refuses if `wt/<slug>` moved after review or isn't based on the integration branch. It then gates that SHA and writes `work/<slug>/pr.md`. Nothing is pushed and no forge is called. `harness state` reports a registry unit done once its reviewed SHA is in the integration branch.
- Confirm-delta: none

## [2026.11.4] - 2026-11-25

- in registry mode, `harness state` takes the code-reviewer's verdict as the whole review, as Decision 2026-10-18 intended. An approved registry unit now reaches `stage: release` instead of sitting in `review`, and a review in progress points at `/3-review`. The `reviewer-set` placeholder is gone from `codex-review`, `/3-review` and `ARCHI.md`.
- Confirm-delta: none

## [2026.11.3] - 2026-11-25

- `harness register --subdir` treats `[`, `*`, `?` and `\` in the subdir literally: the exclude line is escaped and the tracked check uses a literal pathspec (closes the `harness-registry` deferral). The codex reviewer now runs at `model_reasoning_effort=high`, in this repo's config and the skeleton.
- Confirm-delta: none

## [2026.11.2] - 2026-11-23

- Ships three small fixes. The README describes the current loop, shared-repo use and a shorter rationale. `/docs` has the orchestrator write prose directly, with no codex dispatch. `plan.tpl`'s footprint lists the `PLAN.md` Now line by default. `/docs` opens its PR to the integration branch when one is set.
- Confirm-delta: none

## [2026.11.1] - 2026-11-23

- Projects can set `integration_branch` (for example `dev`), so unit worktrees and review diffs base on it. `work-slim` declares it at `/init` and lands units and ad hoc work there through self-merged PRs, and a Promote lane opens the single PR to `main`.
- Confirm-delta: none

## [2026.11.0] - 2026-11-23

- Agent-written notebooks (`machine-learning`, `work-slim`) keep headings, core findings and two or three lines of descriptive analysis per question, and end each question with an empty `**Owner:**` cell the agent never touches.
- Confirm-delta: none

## [2026.10.10] - 2026-10-20

- `harness demo` runs the Demonstration block under `bash -e`, so a command that fails mid-block now fails the demo. On Bash 3.2, mid-block `[[ ]]` checks still need `|| exit 1`.
- Confirm-delta: none

## [2026.10.9] - 2026-10-20

- A plan can declare `Stacked on: <parent>`. `harness worktree add` then branches from the unmerged parent. `harness worktree base` gives both reviews the exact fork point as their diff base until the parent lands, even if the parent was rewritten. Release refuses a unit that still carries its parent's commits and prints the restack command.
- Confirm-delta: none

## [2026.10.8] - 2026-10-19

- `harness agent-exec` commits whatever a successful dispatch leaves uncommitted, and `/2-implement` runs the demo itself. Implementers never touch git, the gate lints the working tree (untracked scripts in, deleted ones out), and the handoff authorizes every edit the plan names.
- Confirm-delta: none

## [2026.10.7] - 2026-10-19

- The public template now publishes only `harness/`, README and LICENSE. `scripts/publish.sh` replaces the template export, the skeletons move to `harness/skeleton/`, and `/init` copies them into a project.
- Confirm-delta: none

## [2026.10.6] - 2026-10-19

- `harness register` gives a work repo a home-directory state dir (`~/.harness/projects/<name>/`), and every script, skill and the constitution load from it, so a registered repo carries no harness files and its project can live in a subfolder.
- Confirm-delta: none

## [2026.10.5] - 2026-10-18

- `harness install` links the harness into the home directory; the implementer contract now travels with every handoff, ARCHI sources come from `config.yaml`, and the bootstrap forwarders, repo `.claude/` symlinks and Bitbucket CI file are gone.
- Confirm-delta: none

## [2026.10.4] - 2026-10-18

- The framework moves under `harness/`, and skills and agents reach its scripts through the `harness` command.
- Confirm-delta: none

## [2026.10.3] - 2026-10-09

- `scripts/sync-template.sh` keeps the GitHub template repo in step with the export. Each release opens a sync PR, which merges once its CI is green.
- Confirm-delta: none

## [2026.10.2] - 2026-10-09

- `scripts/export-template.sh <dest>` generates a clean, capabilities-only template from this repo. It has full TRIP, no work history, skeleton `PLAN.md`/`ARCHI.md`, and no framework smoke suite in the consumer gate. The generic `PLAN.md` decisions now live as rules in the skills and agents that apply them.
- Confirm-delta: none

## [2026.10.1] - 2026-10-09

- `scripts/demo.sh` runs each plan's `## Demonstration` block. The implementer runs it before finishing, and the code-reviewer re-runs it cold, so a change is shown working on real inputs, not just matched against its plan.
- Confirm-delta: none

## [2026.10.0] - 2026-10-09

- Add `/docs` stage — codex/GPT authors and rewrites documentation via the existing dispatch point; ships via the small-fix path.
- Confirm-delta: none

## [2026.9.4] - 2026-09-08

- `/3-review` and `codex-review.sh` now base the review diff on a freshly-fetched `origin/main`, so a stale local `main` can no longer pollute what reviewers see.
- Confirm-delta: none

## [2026.9.3] - 2026-09-08

- `/3-review` now validates ARCHI.md freshness and heals it on the branch, so `/4-release` no longer surprises with a stale-ARCHI block; freshness check extracted to `scripts/archi-fresh.sh`.
- Confirm-delta: none

## [2026.9.2] - 2026-09-04

- Implementer contract now carries a lazy/YAGNI build ladder (borrowed from ponytail) so codex writes the leanest working diff within scope, with explicit boundaries protecting validation/security/error-handling.
- Confirm-delta: none

## [2026.9.1] - 2026-09-03

- Review verdict now converges — MEDIUM findings are reported and orchestrator-routed but never gate the reviewer verdict or force extra rounds; only CRITICAL/HIGH block. Fixes both reviewers and resolves the codex-review.sh self-contradiction.
- Confirm-delta: none

## [2026.9.0] - 2026-09-01

- `scripts/state.sh <slug>` derives per-work-unit execution state (stage, review, next legal action) from observable repo facts — a cold session can learn where a unit stands and what comes next without the prior conversation.
- Confirm-delta: none

## [2026.8.11] - 2026-08-28

- `worktree.sh sync-artifacts <slug>` records a unit's handoff, notes, followups, and codex review onto its branch, so a released unit's artifacts reach main with it instead of needing a manual catch-up commit.
- Confirm-delta: none

## [2026.8.10] - 2026-08-27

- Gate reports skipped checks and hard-fails on declared missing tools (`gate.required_tools`), so a green gate no longer hides checks that never ran.
- Confirm-delta: none

## [2026.8.9] - 2026-08-27

- Added an opt-in `ds-hygiene.sh` gate hook flagging committed data/model
- Confirm-delta: none

## [2026.8.8] - 2026-08-27

- Enforcement hardening — retro marker must match origin/main byte-for-
- Confirm-delta: none

## [2026.8.7] - 2026-08-26

- New `/5-retro` stage — release.sh now refuses to release a unit until the previous unit's retro exists and is non-empty; lessons route into gate hooks, knowledge/ docs, or PLAN.md decisions.
- Confirm-delta: none

## [2026.8.6] - 2026-08-26

- Release now requires a second, read-only codex review — cross-vendor approval enforced by `release.sh`, not prose. (Binds from the next unit onward.)
- Confirm-delta: none

## [2026.8.5] - 2026-08-25

- /2-implement starts implementation branches from origin/main and seeds the plan onto the single-agent worktree — no manual rebase or plan-commit before release.
- Confirm-delta: none

## [2026.8.4] - 2026-08-25

- machine-learning profile ships a concrete notebook-collision policy (strip-outputs gate hook + ownership convention) for multi-author ML repos.
- Confirm-delta: none

## [2026.8.3] - 2026-08-25

- Add opt-in best-of-N implement mode (`implementer.fan`) — N Claude samples in isolated worktrees, gate-filtered, winner picked by a fresh selector; default N=1 unchanged.
- Confirm-delta: none

## [2026.8.2] - 2026-08-25

- Collapse to a single PR-merge release topology under protected `main` — `release.sh` never touches `main`, `/4-release` pushes the branch for a PR and tags after it merges; the `self` direct-push mode and `review.human_pr_review` knob are removed.
- Confirm-delta: none

## [2026.8.1] - 2026-08-24

- Add `work` profile with a config-selected release topology (self vs platform-team), Bitbucket Pipelines CI, and a Claude implementer runtime for Atlassian workplaces.
- Confirm-delta: none

