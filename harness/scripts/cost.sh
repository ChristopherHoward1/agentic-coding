#!/usr/bin/env bash
# Print a read-only token ledger from Claude and Codex transcripts.
# shellcheck disable=SC2016
set -uo pipefail

slug=${1:-}
if [[ $# -ne 1 || ! "$slug" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
  echo 'usage: harness cost <slug>' >&2; exit 2
fi
if ! command -v jq >/dev/null 2>&1; then echo 'harness cost requires jq' >&2; exit 2; fi
HERE=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/dev/null
source "$HERE/lib/project.sh"
resolve_project
if [[ "$PROJECT_MODE" == repo ]]; then STATE_DIR=$PRIMARY_ROOT; fi
config="$STATE_DIR/config.yaml"
[[ -f "$config" ]] || config=/dev/null
WT_DIR=${WORKTREES_DIR:-$(awk '/^worktrees:/{f=1;next} f&&/dir:/{print $2; exit}' "$config")}
WT_DIR=${WT_DIR:-../$(basename "$PRIMARY_ROOT")-worktrees}
case "$WT_DIR" in /*) ;; *) WT_DIR="$PRIMARY_ROOT/$WT_DIR" ;; esac
# Resolve existing components physically and missing components lexically.
IFS=/ read -r -a parts <<< "$WT_DIR"
WT_DIR=/
for part in "${parts[@]}"; do
  case "$part" in
    ''|.) continue ;;
    ..) WT_DIR=${WT_DIR%/*}; WT_DIR=${WT_DIR:-/} ;;
    *) WT_DIR="${WT_DIR%/}/$part"; if [[ -d "$WT_DIR" ]]; then WT_DIR=$(cd -P "$WT_DIR" && pwd); fi ;;
  esac
done
root="$PRIMARY_ROOT${PROJECT_SUBDIR:+/$PROJECT_SUBDIR}"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/harness-cost.XXXXXX") || exit 2
trap 'rm -rf "$tmp"' EXIT
records="$tmp/records"
: >"$records"

claude_program='
  def blocks: [.message.content? | if type == "array" then .[] else empty end | select(.type == "tool_use")];
  def plan: [blocks[] | select(.name == "Write" or .name == "Edit") | .input.file_path? | strings | (capture("/work/(?<unit>[^/]+)/plan\\.md$")? | .unit)][0] // null;
  def command:
    if .type == "user" and (.message.content | type) == "string" and (.message.content | test("^\\s*<command-(message|name)>")) then
      (.message.content | capture("<command-name>/(?<stage>(1-plan|2-implement|3-review|4-release|5-retro))</command-name>.*<command-args>(?<args>[^<]*)</command-args>"; "m")? // empty)
    else blocks[] | select(.name == "Skill" and (.input.skill | test("^(1-plan|2-implement|3-review|4-release|5-retro)$"))) | {stage:.input.skill,args:(.input.args // "")} end;
  def token: (split("\n") | join(" ") | split("\t") | join(" ") | split(" ") | map(select(length > 0)) | .[0] // "" | sub(":$"; ""));
  def inroot($p): (.cwd // "") as $c | $c == $p or ($c | startswith($p + "/"));
  def inwt: (.cwd // "") as $c | ($c | startswith($wt + "/")) and (($c | ltrimstr($wt + "/") | split("/")[0]) | test("^" + $slug + "(-fan-[0-9]+)?$"));
  def usage($stage;$actor): select(.type == "assistant" and .message.id != null and .message.model != null and .message.model != "<synthetic>" and .message.usage != null) | {id:.message.id,stage:$stage,actor:$actor,model:.message.model, input:(.message.usage.input_tokens // 0), write:(.message.usage.cache_creation_input_tokens // 0), read:(.message.usage.cache_read_input_tokens // 0), output:(.message.usage.output_tokens // 0)};
  # Reverse pass finds the next plan write, bounded by a command marker.
  reduce reverse[] as $e ({next:null, entries:[]};
    ($e | [command][0] // null) as $cmd | ($e | plan) as $plan |
    .entries += [{entry:$e, command:$cmd, plan:$plan, next:.next}] |
    .next = (if $cmd != null then null elif $plan != null then $plan else .next end)) |
  reduce (.entries | reverse[]) as $item ({unit:null,seen:{},rows:[],agents:[]};
    $item.entry as $e | $item.command as $cmd |
    .unit = (if $cmd != null then (if $cmd.stage == "1-plan" then ($item.next // ($cmd.args | token)) else ($cmd.args | token) end) elif $item.plan != null then $item.plan else .unit end) |
    if ($e | inwt) then
      ([$e | usage("implement";"implementer")][0] // null) as $u | if $u != null and (.seen[$u.id] // false | not) then .seen[$u.id]=true | .rows += [$u] else . end
    elif .unit == $slug and ($e | inroot($root)) then
      .agents += [$e | blocks[] | select(.name == "Agent") | .id] |
      ([$e | usage("all";"orchestrator")][0] // null) as $u | if $u != null and (.seen[$u.id] // false | not) then .seen[$u.id]=true | .rows += [$u] else . end
    else . end) | .rows[], (.agents[] | {agent:.})
'
sub_program='
  reduce .[] as $e ({seen:{},rows:[]};
    if $e.type == "assistant" and $e.message.id != null and $e.message.model != null and $e.message.model != "<synthetic>" and $e.message.usage != null and (.seen[$e.message.id] // false | not) then
      .seen[$e.message.id]=true | .rows += [{stage:$stage,actor:$actor,model:$e.message.model,input:($e.message.usage.input_tokens // 0),write:($e.message.usage.cache_creation_input_tokens // 0),read:($e.message.usage.cache_read_input_tokens // 0),output:($e.message.usage.output_tokens // 0)}]
    else . end) | .rows[]
'
for file in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/*.jsonl; do
  [[ -f "$file" ]] || continue
  grep -l -F -- "$slug" "$file" >/dev/null 2>&1 || continue
  jq -R 'fromjson? // empty' "$file" | jq -sc --arg slug "$slug" --arg root "$root" --arg wt "$WT_DIR" "$claude_program" >"$tmp/main" || exit 2
  jq -c 'select(.agent == null)' "$tmp/main" >>"$records"
  for sub in "${file%.jsonl}"/subagents/agent-*.jsonl; do
    [[ -f "$sub" ]] || continue
    meta="${sub%.jsonl}.meta.json"
    [[ -f "$meta" ]] || continue
    id=$(jq -r '.toolUseId // empty' "$meta") || exit 2
    [[ -n "$id" ]] || continue
    jq -e --arg id "$id" 'select(.agent == $id)' "$tmp/main" >/dev/null || continue
    actor=$(jq -r '.agentType // ""' "$meta") || exit 2
    [[ -n "$actor" ]] || continue
    case "$actor" in plan-reviewer) stage=plan ;; code-reviewer) stage=review ;; fan-selector) stage=implement ;; *) stage=all ;; esac
    jq -R 'fromjson? // empty' "$sub" | jq -sc --arg stage "$stage" --arg actor "$actor" "$sub_program" >>"$records" || exit 2
  done
done
for file in "${CODEX_HOME:-$HOME/.codex}"/sessions/*/*/*/*.jsonl; do
  [[ -f "$file" ]] || continue
  grep -l -F -- "$slug" "$file" >/dev/null 2>&1 || continue
  jq -R 'fromjson? // empty' "$file" | jq -sc --arg slug "$slug" --arg root "$root" --arg wt "$WT_DIR" '
    reduce .[] as $e ({cwd:"",model:null,usage:null,review:false};
      if $e.type == "session_meta" then .cwd = ($e.payload.cwd // "")
      elif $e.type == "turn_context" then .model = $e.payload.model
      elif $e.type == "event_msg" and $e.payload.type == "token_count" and $e.payload.info != null then .usage = $e.payload.info.total_token_usage
      elif $e.type == "response_item" and $e.payload.role == "user" then .review = (.review or ([$e.payload.content[]? | select(.type == "input_text") | .text | strings | split("\n")[] | select(test("^--- DIFF \\(.* excluding work/" + $slug + "\\) ---$"))] | length > 0))
      else . end) |
    . as $s | (if ($s.cwd | startswith($wt + "/")) then ($s.cwd | ltrimstr($wt + "/") | split("/")[0] | test("^" + $slug + "(-fan-[0-9]+)?$")) else false end) as $implement |
    if .usage != null and .model != null and $implement then {stage:"implement",actor:"implementer"}
    elif .usage != null and .model != null and .review and (.cwd == $root or (.cwd | startswith($root + "/"))) then {stage:"review",actor:"codex-reviewer"}
    else empty end | . + {model:$s.model,input:(($s.usage.input_tokens // 0)-($s.usage.cached_input_tokens // 0)),write:($s.usage.cache_write_input_tokens // 0),read:($s.usage.cached_input_tokens // 0),output:($s.usage.output_tokens // 0)}
  ' >>"$records" || exit 2
done
if [[ ! -s "$records" ]]; then echo "No usage found for $slug" >&2; exit 1; fi
jq -sr '
  def sumrows: {input:(map(.input)|add),write:(map(.write)|add),read:(map(.read)|add),output:(map(.output)|add)};
  def line: "| " + ([.stage,.actor,.model,(.input|tostring),(.write|tostring),(.read|tostring),(.output|tostring)] | join(" | ")) + " |";
  (group_by([.stage,.actor,.model]) | map(.[0] as $first | sumrows + {stage:$first.stage,actor:$first.actor,model:$first.model}) | sort_by(({plan:0,implement:1,review:2,all:3}[.stage]),.actor,.model)) as $rows |
  (group_by(.model) | map(.[0].model as $model | sumrows + {stage:"total",actor:"",model:$model})) as $totals |
  "| Stage | Actor | Model | Input | Cache write | Cache read | Output |", "|---|---|---|---|---|---|---|", (($rows + $totals)[] | line)
' "$records"
