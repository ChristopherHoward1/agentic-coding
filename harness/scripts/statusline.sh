#!/usr/bin/env bash
set -uo pipefail
exec 2>/dev/null
HERE=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
input=
if [[ ! -t 0 ]]; then input=$(cat); fi
dir=$PWD
cost=
if command -v jq >/dev/null && jq -e . >/dev/null <<<"$input"; then
  value=$(jq -r '.workspace.current_dir // empty | strings' <<<"$input")
  [[ -n "$value" ]] && dir=$value
  value=$(jq -r '.cost.total_cost_usd // empty | numbers' <<<"$input")
  [[ -n "$value" ]] && cost=$(LC_ALL=C printf '$%.2f' "$value")
fi
unit=$(
  # shellcheck source=/dev/null
  source "$HERE/lib/project.sh"
  resolve_project "$dir"
  [[ "$PROJECT_MODE" == repo && "$GIT_ROOT" == "$PRIMARY_ROOT" ]] || exit 0
  cd "$GIT_ROOT" || exit 0
  [[ -d work ]] || { [[ -f config.yaml ]] && grep -q '^profile:' config.yaml; } || exit 0
  units=()
  for plan in work/*/plan.md; do
    [[ -f "$plan" ]] || continue
    git cat-file -e "HEAD:$plan" 2>/dev/null && continue
    slug=${plan#work/}; slug=${slug%/plan.md}
    units+=("$slug")
  done
  if [[ ${#units[@]} -eq 0 ]]; then printf 'no unit in flight'; exit 0; fi
  result=
  for slug in "${units[@]}"; do
    if state=$(bash "$HERE/state.sh" "$slug"); then
      stage=$(awk -F ': ' '$1 == "stage" {print $2}' <<<"$state")
      next=$(awk -F ': ' '$1 == "next_action" {print $2}' <<<"$state")
    else
      stage='state unknown'; next=
    fi
    if [[ ${#units[@]} -gt 1 ]]; then
      result="${result}${result:+, }$slug $stage"
      continue
    fi
    if [[ "$stage" == 'state unknown' ]]; then printf '%s · state unknown' "$slug"; exit 0; fi
    common=$(git rev-parse --git-common-dir)
    record="$common/harness-gate-wt_${slug//\//_}"
    gate='gate none'
    if [[ -f "$record" ]]; then
      read -r verdict sha clean <"$record" || :
      gate='gate stale'
      if [[ "${clean:-}" == clean && ( "${verdict:-}" == PASS || "${verdict:-}" == FAIL ) ]] && git diff --quiet "${sha:-}" "wt/$slug" -- ':/' ':(exclude,top)work'; then
        if [[ "$verdict" == PASS ]]; then gate='gate pass'; else gate='gate fail'; fi
      fi
    fi
    result="$slug · $stage"
    if [[ "$next" != 'run harness gate' || "$gate" != 'gate pass' ]]; then result="$result · next: $next"; fi
    result="$result · $gate"
  done
  printf '%s' "$result"
)
printf '%s%s%s\n' "$unit" "${unit:+${cost:+ · }}" "$cost"
exit 0
