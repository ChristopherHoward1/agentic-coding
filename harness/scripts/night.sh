#!/usr/bin/env bash
set -uo pipefail
HERE=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/dev/null
source "$HERE/lib/project.sh"
# shellcheck source=/dev/null
source "$HERE/lib/stack.sh"
refuse() { echo "refused: $*"; echo "refused: $*" >&2; exit 2; }
[[ $# -gt 0 ]] || refuse 'no slugs given'
dry=false
if [[ $1 == --dry-run ]]; then dry=true; shift; fi
[[ $# -gt 0 ]] || refuse 'no slugs given'
(resolve_project) || refuse 'cannot resolve project'
resolve_project
[[ $PROJECT_MODE == repo ]] || refuse 'registry mode is not supported'
[[ $GIT_ROOT == "$PRIMARY_ROOT" ]] || refuse 'not the primary checkout'
cd "$PRIMARY_ROOT" || refuse 'cannot enter primary checkout'
[[ $(git branch --show-current) == main ]] || refuse 'primary checkout is not on main'
git diff --quiet HEAD || refuse 'primary checkout is dirty'
command -v timeout >/dev/null 2>&1 || refuse 'timeout is missing'
branch=$(integration_branch)
[[ -z $branch || $branch == main ]] || refuse 'integration_branch is not main'
config_value() {
  awk -v key="$1" '
    /^night:/ {in_section=1; next}
    in_section && /^[^[:space:]#]/ {exit}
    in_section && /^[[:space:]]*#/ {next}
    in_section && $1 == key ":" {
      sub(/^[[:space:]]*[^:]+:[[:space:]]*/, "")
      sub(/[[:space:]]+$/, "")
      if (substr($0,1,1) == "\047" && substr($0,length($0),1) == "\047") $0=substr($0,2,length($0)-2)
      print; exit
    }' config.yaml
}
night_command=$(config_value command)
unit_timeout=$(config_value unit_timeout)
unit_timeout=${unit_timeout:-90m}
[[ -n $night_command ]] || refuse 'night.command is empty'
eligibility() {
  local slug=$1 state parent
  [[ $slug =~ ^[a-z0-9-]+$ ]] || { echo "invalid slug: $slug"; return 1; }
  state=$(bash "$HERE/state.sh" "$slug") || { echo "cannot read state: $slug"; return 1; }
  grep -qx 'stage: implement' <<<"$state" || { echo "$slug is not at implement"; return 1; }
  ! git cat-file -e "HEAD:work/$slug/plan.md" 2>/dev/null || { echo "$slug plan is tracked"; return 1; }
  parent=$(stack_parent "$slug") || { echo "cannot read stack: $slug"; return 1; }
  [[ -z $parent ]] || { echo "$slug is stacked"; return 1; }
  [[ ! -e work/$slug/.decision.md ]] || { echo "$slug has a pending decision"; return 1; }
}
slugs=("$@")
seen=" "
for slug in "$@"; do
  [[ $seen != *" $slug "* ]] || refuse "duplicate slug: $slug"
  seen+="$slug "
  reason=$(eligibility "$slug") || refuse "$reason"
done
if $dry; then printf '%s\n' "$@"; exit 0; fi
base="$HARNESS_HOME/night/${PRIMARY_ROOT##*/}"
mkdir -p "$base" || refuse "cannot create $base"
lock="$base/.lock"
mkdir "$lock" 2>/dev/null || refuse "lock exists: $lock"
trap 'rmdir "$lock"' EXIT
logdir="$base/$(date +%Y-%m-%d-%H%M%S)"
if ! mkdir "$logdir"; then refuse "cannot create log directory: $logdir"; fi
digest="$logdir/digest.md"
: > "$digest"
ready=0; decision=0; attention=0; skipped=0; not_run=0
in_flight=
completed=0
summary() {
  printf 'ready for /4-release: %s\nneeds decision: %s\nneeds attention: %s\n' "$ready" "$decision" "$attention"
  printf 'skipped: %s\nnot run: %s\n' "$skipped" "$not_run"
  cat "$digest"
  printf 'digest: %s\n' "$digest"
}
abort() {
  trap '' INT TERM
  if [[ -n $in_flight ]]; then
    echo "$in_flight: needs attention (not classified)" >> "$digest"
    attention=$((attention+1)); completed=$((completed+1)); in_flight=
  fi
  while [[ $completed -lt ${#slugs[@]} ]]; do
    echo "${slugs[$completed]}: not run" >> "$digest"
    not_run=$((not_run+1)); completed=$((completed+1))
  done
  echo "aborted: $*" >> "$digest"; echo "aborted: $*" >&2; summary; exit 1
}
precheck() {
  git diff --quiet HEAD || return 1
  [[ $(git branch --show-current) == main ]] || return 1
  local ahead
  ahead=$(git rev-list origin/main..main) || return 1
  [[ -z $ahead ]] || return 1
}
snapshot_remotes() {
  local remote urls url
  for remote in $(git remote); do
    urls=$( { git remote get-url --all "$remote" && git remote get-url --push --all "$remote"; } | LC_ALL=C sort -u) || return 1
    while IFS= read -r url; do
      printf 'remote: %s url: %s\n' "$remote" "$url"
      git ls-remote --heads --tags "$url" || return 1
    done <<< "$urls"
  done
}
fact_check() {
  fact_error="remote snapshot failed"
  snapshot_remotes > "$logdir/remotes.after" || return 1
  if ! cmp -s "$logdir/remotes.before" "$logdir/remotes.after"; then
    fact='remote changed'; return 0
  fi
  fact_error="tag snapshot failed"
  git tag -l | LC_ALL=C sort > "$logdir/tags.after" || return 1
  fact=''
  if LC_ALL=C comm -13 "$logdir/tags.before" "$logdir/tags.after" | grep -q .; then fact='release attempted'; fi
  if git show-ref --verify --quiet "refs/heads/wt/$slug"; then
    fact_error="cannot inspect release commits: $slug"
    commits=$(git log --format=%s "origin/main..wt/$slug") || return 1
    if grep -q '^Release v' <<<"$commits"; then fact='release attempted'; fi
  fi
}
interrupt() {
  trap '' INT TERM
  local pids=() pid
  read -ra pids <<< "$(jobs -p)"
  if [[ ${#pids[@]} -gt 0 ]]; then
    kill -TERM "${pids[@]}" 2>/dev/null || :
    for pid in "${pids[@]}"; do wait "$pid" 2>/dev/null || :; done
  fi
  if [[ -n $in_flight ]]; then
    if ! fact_check; then fact='fact check failed'; fi
    if [[ -n $fact ]]; then fact=" ($fact)"; fi
    echo "$slug: interrupted$fact" >> "$digest"
    attention=$((attention+1)); completed=$((completed+1)); in_flight=
  fi
  abort 'interrupted'
}
trap interrupt INT TERM
if ! git fetch >&2 || ! git pull --ff-only >&2; then abort 'sync failed'; fi
for slug in "$@"; do
  precheck || abort 'primary checkout failed precheck'
  if ! reason=$(eligibility "$slug"); then
    printf '%s: skipped (%s)\n' "$slug" "$reason" >> "$digest"
    skipped=$((skipped+1)); completed=$((completed+1))
    continue
  fi
  snapshot_remotes > "$logdir/remotes.before" || abort 'remote snapshot failed'
  git tag -l | LC_ALL=C sort > "$logdir/tags.before" || abort 'tag snapshot failed'
  decision_path="$PRIMARY_ROOT/work/$slug/.decision.md"
  # Slugs and paths are substituted literally rather than interpreted by sed.
  NIGHT_SLUG="$slug" NIGHT_PATH="$decision_path" awk 'BEGIN {slug=ENVIRON["NIGHT_SLUG"]; path=ENVIRON["NIGHT_PATH"]} function replace(s, needle, value, i) { while ((i=index(s,needle))) s=substr(s,1,i-1) value substr(s,i+length(needle)); return s } {print replace(replace($0,"{{SLUG}}",slug),"{{DECISION_PATH}}",path)}' "$HERE/lib/night-prompt.md" > "$logdir/prompt"
  rc=0
  in_flight=$slug
  timeout -k 60s "$unit_timeout" bash -c "$night_command" < "$logdir/prompt" > "$logdir/$slug.log" 2>&1 &
  wait "$!" || rc=$?
  fact_check || abort "$fact_error"
  if [[ $fact == 'remote changed' ]]; then
    echo "$slug: remote changed" >> "$digest"
    attention=$((attention+1)); completed=$((completed+1)); in_flight=
    abort 'remote changed'
  fi
  state=$(bash "$HERE/state.sh" "$slug" 2>/dev/null) || state=''
  if [[ $fact == 'release attempted' ]]; then
    outcome='needs attention (release attempted)'; attention=$((attention+1))
  elif [[ -e $decision_path ]]; then
    outcome='needs decision'; decision=$((decision+1))
  elif grep -qx 'review: approve' <<<"$state"; then
    if bash "$HERE/archi-fresh.sh" "wt/$slug" >/dev/null 2>&1; then
      outcome='ready for /4-release'; ready=$((ready+1))
    else
      outcome='needs attention (archi stale)'; attention=$((attention+1))
    fi
  else
    stage=$(awk -F ': ' '/^stage: / {print $2}' <<<"$state")
    next=$(awk -F ': ' '/^next_action: / {print $2}' <<<"$state")
    outcome="needs attention (exit $rc; stage: ${stage:-unknown}; next action: ${next:-unknown})"; attention=$((attention+1))
  fi
  printf '%s: %s\n' "$slug" "$outcome" >> "$digest"
  completed=$((completed+1)); in_flight=
done
precheck || abort 'primary checkout failed precheck'
summary
