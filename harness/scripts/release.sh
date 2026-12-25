#!/usr/bin/env bash
# Release driver. Exit 0 = release staged locally. Non-zero = stop and report.
set -euo pipefail

HERE=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)

cd "$(git rev-parse --show-toplevel)"

usage() {
  cat <<'EOF'
Usage:
  harness release <slug> [--confirm-delta <text>]
  harness release tag-after-merge <slug>
  harness release check-version <new-version> [current-version]
  harness release next-version [current-version]

The release path never pushes, never tags, and never touches main. It commits
the version bump on the release branch for PR review.

After the PR merges, tag-after-merge verifies origin/main is the release commit
and creates the local version tag. The tag push is a separate confirmed step.
EOF
}

die() {
  echo "release: $*" >&2
  exit 1
}

valid_version() {
  [[ "$1" =~ ^([1-9][0-9]{3})\.([1-9]|1[0-2])\.(0|[1-9][0-9]*)$ ]]
}

version_gt() {
  local new="$1"
  local old="$2"
  local new_year new_month new_micro old_year old_month old_micro

  valid_version "$new" || die "invalid new version '$new' (expected YYYY.M.MICRO)"
  valid_version "$old" || die "invalid current version '$old' (expected YYYY.M.MICRO)"

  IFS=. read -r new_year new_month new_micro <<<"$new"
  IFS=. read -r old_year old_month old_micro <<<"$old"

  if (( new_year > old_year )); then return 0; fi
  if (( new_year < old_year )); then return 1; fi
  if (( new_month > old_month )); then return 0; fi
  if (( new_month < old_month )); then return 1; fi
  (( new_micro > old_micro ))
}

next_version() {
  local current="$1"
  local today year month current_year current_month current_micro

  valid_version "$current" || die "invalid current version '$current' (expected YYYY.M.MICRO)"
  today=$(date +%Y.%-m)
  IFS=. read -r year month <<<"$today"
  IFS=. read -r current_year current_month current_micro <<<"$current"

  if (( year == current_year && month == current_month )); then
    printf '%s.%s.%s\n' "$current_year" "$current_month" "$((current_micro + 1))"
  else
    printf '%s.%s.0\n' "$year" "$month"
  fi
}

# Shared by section extraction and title filtering. Return true for fence lines
# and their contents, including the closing fence.
fence_rule='
  function fenced(line, opening, rest) {
    if (fence != "") {
      rest = line
      sub(/^ ? ? ?/, "", rest)
      if (index(rest, fence) == 1 && substr(rest, length(fence) + 1) ~ ("^[" substr(fence, 1, 1) "]*[[:space:]]*$")) fence = ""
      return 1
    }
    if (match(line, /^ ? ? ?(```+|~~~+)/)) {
      opening = substr(line, 1, RLENGTH)
      sub(/^ */, "", opening)
      fence = opening
      return 1
    }
    return 0
  }
'

# Prints the body of a plan's "## <title>" section. Headings inside fences
# don't count; fences follow CommonMark's 0–3 space indentation.
plan_section() {
  awk -v title="$1" "$fence_rule"'
    fenced($0) { if (on) print; next }
    !on && $0 ~ ("^## " title "[[:space:]]*$") { on = 1; next }
    on && /^## / { exit }
    on { print }
  ' "$2"
}

extract_release_note() {
  local plan_path="$1"
  local note

  # Release notes are intentionally one line so changelog assembly stays deterministic.
  note=$(
    sed -n -E 's/^\**Release note:\**[[:space:]]*//p' "$plan_path" | head -n 1
  )
  [[ -n "$note" ]] || die "$plan_path is missing a Release note: line"
  printf '%s\n' "$note"
}

prepend_changelog() {
  local version="$1"
  local release_note="$2"
  local confirm_delta="$3"
  local date_stamp
  local tmp

  date_stamp=$(date +%F)
  tmp=$(mktemp)

  {
    if [[ -f CHANGELOG.md ]]; then
      sed -n '1,/^## /{ /^## /q; p; }' CHANGELOG.md
    else
      printf '# Changelog\n\n'
      printf 'All notable changes to this project are documented in this file.\n\n'
    fi
    printf '## [%s] - %s\n\n' "$version" "$date_stamp"
    printf '%s\n' "- $release_note"
    printf '%s\n\n' "- Confirm-delta: $confirm_delta"
    if [[ -f CHANGELOG.md ]]; then
      sed -n '/^## /,$p' CHANGELOG.md
    fi
  } >"$tmp"

  mv "$tmp" CHANGELOG.md
}

check_verdict() {
  local plan_path="$1"
  grep -qx 'Code-review verdict: APPROVE' "$plan_path" \
    || die "$plan_path must contain exact line: Code-review verdict: APPROVE"
  grep -qx 'Codex-review verdict: APPROVE' "$plan_path" \
    || die "$plan_path must contain exact line: Codex-review verdict: APPROVE"
}

check_gate() {
  bash "$HERE/gate.sh" || die "harness gate failed"
}

check_archi_fresh() {
  "$HERE/archi-fresh.sh" || die "ARCHI.md is stale; refresh it on the branch"
}

check_version_exceeds() {
  local new_version="$1"
  local current_version="$2"

  version_gt "$new_version" "$current_version" \
    || die "new version $new_version must exceed VERSION $current_version"
}

worktree_for_branch() {
  local branch="$1"

  git worktree list --porcelain | awk -v branch="refs/heads/$branch" '
    $1 == "worktree" {
      path = substr($0, 10)
      next
    }
    $1 == "branch" && $2 == branch {
      print path
      found = 1
      exit
    }
    END {
      if (!found) exit 1
    }
  '
}

check_clean_worktree() {
  local checkout="$1"
  local label="$2"

  git -C "$checkout" diff --quiet || die "$label has unstaged changes"
  git -C "$checkout" diff --cached --quiet || die "$label has staged changes"
  [[ -z "$(git -C "$checkout" ls-files --others --exclude-standard)" ]] \
    || die "$label has untracked files"
}

check_stack_landed() {
  local slug="$1" parent base fork wt
  parent=$(stack_parent "$slug") || die "cannot read stack parent"
  [[ -n "$parent" ]] || return 0
  git fetch origin main || die "cannot fetch origin/main"
  if ! git cat-file -e "origin/main:work/$parent/plan.md" 2>/dev/null; then
    die "stacked on $parent, which has not landed on origin/main; release $parent first"
  fi
  base=$(review_base "$slug") || die "cannot select review base"
  [[ "$base" != origin/main ]] || return 0
  fork=$(stack_fork "$slug" "$parent") || die "cannot find stack fork"
  wt=$(worktree_for_branch "wt/$slug") || die "missing wt/$slug worktree"
  die "stacked on $parent, which has landed; run: harness worktree restack $slug, or restack first: git -C $(printf '%q' "$wt") rebase --onto origin/main $fork"
}

check_origin_main_ancestor() {
  local release_branch="$1"

  git fetch origin main
  git rev-parse --verify --quiet origin/main >/dev/null \
    || die "missing origin/main after fetch"
  git merge-base --is-ancestor origin/main "$release_branch" \
    || die "$release_branch is stale; rebase/sync your branch onto origin/main"
}

check_previous_retro() {
  local marker="work/.last-released"
  local previous_slug
  local previous_retro

  if git show origin/main:"$marker" >/dev/null 2>&1; then
    [[ ! -L "$marker" ]] || die "previous release marker is a symlink"
    [[ -f "$marker" ]] || die "previous release marker deleted; restore $marker from origin/main"
    git show origin/main:"$marker" | cmp -s - "$marker" \
      || die "previous release marker differs from origin/main; if this branch already carries its release commit, merge its PR instead of re-running release"
  else
    [[ ! -L "$marker" ]] || die "previous release marker is a symlink"
    if [[ -f "$marker" ]]; then
      [[ -s "$marker" ]] || die "previous release marker malformed"
      [[ "$(awk 'END { print NR }' "$marker")" -eq 1 ]] \
        || die "previous release marker malformed"
    fi
  fi

  [[ -f "$marker" ]] || return 0

  previous_slug=$(<"$marker")
  previous_retro="work/$previous_slug/retro.md"
  [[ -s "$previous_retro" ]] \
    || die "$previous_slug has no retro.md; run /5-retro for $previous_slug, or sync onto origin/main"
}

rollback_release() {
  local status=$?
  local pre_release_head="$1"

  trap - ERR
  set +e
  git reset --hard "$pre_release_head" >/dev/null 2>&1
  git clean -f work/.last-released >/dev/null 2>&1
  echo "release: irreversible step failed; release commit was rolled back" >&2
  exit "$status"
}

release() {
  [[ -z "$(integration_branch)" || "$(integration_branch)" == main ]] || die "release does not support integration_branch $(integration_branch)"
  local slug="$1"
  local confirm_delta="$2"
  local plan_path="work/$slug/plan.md"
  local release_branch="wt/$slug"
  local release_checkout
  local current_version
  local new_version
  local release_note
  local pre_release_head

  worktree_for_branch main >/dev/null \
    || die "main must be checked out in the primary worktree"
  release_checkout=$(worktree_for_branch "$release_branch") \
    || die "$release_branch must be checked out in a linked worktree"

  [[ -f "$release_checkout/$plan_path" ]] || die "missing work unit plan: $plan_path"
  [[ -f "$release_checkout/VERSION" ]] || die "missing VERSION"

  cd "$release_checkout"
  current_version=$(<VERSION)
  new_version=$(next_version "$current_version")

  check_verdict "$plan_path"
  check_clean_worktree "$release_checkout" "$release_branch"
  check_stack_landed "$slug"
  check_origin_main_ancestor "$release_branch"
  check_previous_retro
  check_gate
  check_clean_worktree "$release_checkout" "$release_branch"
  check_archi_fresh
  check_version_exceeds "$new_version" "$current_version"
  check_origin_main_ancestor "$release_branch"

  release_note=$(extract_release_note "$plan_path")
  pre_release_head=$(git rev-parse HEAD)
  trap 'rollback_release "$pre_release_head"' ERR

  printf '%s\n' "$new_version" >VERSION
  prepend_changelog "$new_version" "$release_note" "$confirm_delta"
  printf '%s\n' "$slug" >work/.last-released

  git add VERSION CHANGELOG.md work/.last-released
  git commit -m "Release v$new_version"
  trap - ERR

  cat <<EOF
release: prepared v$new_version on $release_branch
release: no tag created; local main untouched
release: push $release_branch, open a PR, and merge it after review
EOF
}

tag_after_merge() {
  local slug="$1"
  local release_branch="wt/$slug"
  local release_checkout
  local version
  local origin_version
  local origin_subject

  release_checkout=$(worktree_for_branch "$release_branch") \
    || die "$release_branch must be checked out in a linked worktree"
  [[ -f "$release_checkout/VERSION" ]] || die "missing VERSION in $release_branch"

  git fetch origin main
  git rev-parse --verify --quiet origin/main >/dev/null \
    || die "missing origin/main after fetch"

  version=$(<"$release_checkout/VERSION")
  origin_version=$(git show origin/main:VERSION) \
    || die "origin/main does not contain VERSION"
  origin_subject=$(git log -1 --format=%s origin/main)

  [[ "$origin_version" == "$version" && "$origin_subject" == "Release v$version" ]] \
    || die "origin/main is not Release v$version (VERSION is $origin_version; subject is '$origin_subject')"

  git rev-parse --verify --quiet "refs/tags/v$version" >/dev/null \
    && die "tag v$version already exists"

  git tag "v$version" origin/main
  printf 'release: created local tag v%s on origin/main\n' "$version"
}

if [[ $# -eq 0 ]]; then
  usage
  exit 2
fi

# shellcheck source=/dev/null
source "$HERE/lib/project.sh"
registry_release() {
  local slug="$1" plan="$STATE_DIR/work/$1/plan.md" branch="wt/$1"
  local reviewed parent base status wt note title tmp target
  [[ -f "$plan" ]] || die "missing work unit plan: $plan"
  grep -qx 'Plan verdict: APPROVE' "$plan" || die "missing Plan verdict: APPROVE"
  grep -qx 'Code-review verdict: APPROVE' "$plan" || die "missing Code-review verdict: APPROVE"
  reviewed=$(awk '/^Reviewed-SHA:/ { count++; line=$0; if (prev != "Code-review verdict: APPROVE") bad=1 } { prev=$0 } END { if (count == 1 && !bad && line ~ /^Reviewed-SHA: [0-9a-f]+$/ && length(line) == 54) print substr(line,15) }' "$plan")
  [[ -n "$reviewed" ]] || die "expected exactly one Reviewed-SHA line after the code-review verdict"
  if base=$(integration_ref); then :; else status=$?; [[ $status -eq 1 ]] || exit "$status"; base=origin/main; fi
  parent=$(stack_parent "$slug") || die "cannot read stack parent"
  [[ -z "$parent" ]] || die "stacked on $parent; land $parent, rebase onto $base, delete the Stacked on: line, then re-run /3-review (harness worktree restack $slug does the rebase)"
  wt=$(worktree_for_branch "$branch") || die "$branch must be checked out in a linked worktree"
  [[ "$wt" != "$PRIMARY_ROOT" ]] || die "$branch must be checked out in a linked worktree"
  check_clean_worktree "$wt" "$branch"
  [[ $(git -C "$wt" rev-parse HEAD) == "$reviewed" ]] || die "$branch moved after review; re-run /3-review"
  note=$(extract_release_note "$plan")
  title=$(plan_section "Release" "$plan" | awk "$fence_rule"'
    !fenced($0) { print }
  ' | sed -n -E 's/^\**PR title:\**[[:space:]]*//p' | head -n 1)
  [[ -n "$title" && "$title" =~ [^[:space:]] && "$title" != \{\{* ]] || die "$plan is missing a PR title: line; add PR title: <title> to the Release section and re-run"
  git fetch origin "${base#origin/}" || die "cannot fetch $base"
  git merge-base --is-ancestor "$base" "$branch" || die "$branch is not based on $base; rebase onto $base, then re-run /3-review"
  (cd "$wt" && bash "$HERE/gate.sh") || die "harness gate failed"
  check_clean_worktree "$wt" "$branch"
  [[ $(git -C "$wt" rev-parse HEAD) == "$reviewed" ]] || die "$branch moved after review; re-run /3-review"
  "$HERE/archi-fresh.sh" "$branch" || die "ARCHI.md is stale"
  target="$STATE_DIR/work/$slug/pr.md"
  tmp=$(mktemp "$STATE_DIR/work/$slug/.pr.XXXXXX")
  {
    printf 'Title: %s\n\n## What\n%s\n\n## Why\n' "$title" "$note"
    plan_section "Goal" "$plan"
    printf '\n## How verified\n- harness gate: PASS at %s\n- Code review: APPROVE by a fresh code-reviewer at %s\n\nAcceptance criteria the reviewer checked against at %s:\n' "$reviewed" "$reviewed" "$reviewed"
    plan_section "Acceptance criteria" "$plan"
    printf '\n## Out of scope\n_Fill in before opening the PR._\n\nReviewed-SHA: %s\n' "$reviewed"
  } >"$tmp"
  mv "$tmp" "$target"
  printf '%s\nrelease: nothing pushed; push %s and open a PR to %s with this description\n' "$target" "$branch" "${base#origin/}"
}

registry_release_guard() {
  resolve_project
  # shellcheck source=/dev/null
  source "$HERE/lib/stack.sh"
  if [[ "$PROJECT_MODE" == registry ]]; then
    die "registry mode has no tags; the merged PR is the record"
  fi
}
case "$1" in
  tag-after-merge)
    [[ $# -eq 2 ]] || { usage; exit 2; }
    registry_release_guard
    tag_after_merge "$2"
    ;;
  check-version)
    [[ $# -eq 2 || $# -eq 3 ]] || { usage; exit 2; }
    current=${3:-$(<VERSION)}
    check_version_exceeds "$2" "$current"
    ;;
  next-version)
    [[ $# -le 2 ]] || { usage; exit 2; }
    next_version "${2:-$(<VERSION)}"
    ;;
  -h|--help|help)
    usage
    ;;
  *)
    slug="$1"
    confirm_delta="none"
    confirm_supplied=false
    shift
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --confirm-delta)
          [[ $# -ge 2 ]] || die "--confirm-delta requires a value"
          confirm_supplied=true
          confirm_delta="$2"
          shift 2
          ;;
        *)
          usage
          exit 2
          ;;
      esac
    done
    resolve_project
    # shellcheck source=/dev/null
    source "$HERE/lib/stack.sh"
    if [[ "$PROJECT_MODE" == registry ]]; then
      [[ "$confirm_supplied" == false ]] || die "--confirm-delta is repo-mode only"
      registry_release "$slug"
    else
      release "$slug" "$confirm_delta"
    fi
    ;;
esac
