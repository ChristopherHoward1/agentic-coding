# Transcript formats `harness cost` relies on

These were re-derived from raw files by the orchestrator and by fresh plan reviewers in every one of `cost-ledger`'s six plan rounds. Load this doc for any change to `harness/scripts/cost.sh`.

## Claude Code: `${CLAUDE_CONFIG_DIR:-~/.claude}/projects/<mangled-cwd>/`

- **Main session:** `<session-id>.jsonl`. Each entry carries `type`, `cwd`, `timestamp` and `message`.
- **Assistant usage repeats.** One API message is written as one line per content block, and every line carries the same full `message.usage`. Deduplicate by `message.id`. No message id appears in more than one file.
- **Usage fields:** `input_tokens` is uncached input. The others are `cache_creation_input_tokens`, `cache_read_input_tokens` and `output_tokens`. Entries with model `<synthetic>` have zero usage.
- **Typed slash command:** a `type=="user"` entry whose `.message.content` is a *string* starting `<command-message>` and containing `<command-name>/x</command-name>` and `<command-args>…</command-args>`.
- **Model-invoked skill:** an assistant `tool_use` named `Skill`, with input `{skill, args}`.
- **Text that only looks like a marker:**
  - Background-agent results come back as user *strings* starting `<task-notification>`, and they can quote marker text.
  - Tool results are content *arrays*.
- **Subagents:** `<session-id>/subagents/agent-<id>.jsonl` plus `.meta.json`, holding `agentType`, `toolUseId` (the parent's Agent tool_use id) and `model`. A meta file can exist without its `.jsonl`.
- **Retention:** transcripts are deleted after `cleanupPeriodDays` (30 by default).

## Codex: `${CODEX_HOME:-~/.codex}/sessions/YYYY/MM/DD/rollout-*.jsonl`

- `session_meta.payload.cwd` is where `codex exec` ran.
  - The implementer runs in the worktree. Fan samples run in `<slug>-fan-<k>`.
  - The reviewer (`codex-review.sh`) runs from the caller's cwd.
- **The review prompt is not the first user message.** The first user `response_item` is `<environment_context>`. The review prompt comes later and contains the line `--- DIFF (… excluding work/<slug>) ---`.
- **Token counts:** `event_msg` with `payload.type=="token_count"`. `info.total_token_usage` is **cumulative**, so take the last event and never sum. `info` can be `null`.
  - `input_tokens` **includes** `cached_input_tokens`, so uncached input is the difference.
  - `rate_limits` holds subscription usage percentages, which `harness cost` doesn't read.
- **Model:** `turn_context.payload.model`.
