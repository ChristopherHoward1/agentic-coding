#!/usr/bin/env bash
set -euo pipefail
usage() { echo 'Usage: harness register [--name <name>] [--subdir <path>]'; }
die() { echo "register: $*" >&2; exit 1; }
name='' subdir='' name_given=false subdir_given=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --name|--subdir)
      [[ $# -ge 2 ]] || die "$1 requires a value"
      if [[ "$1" == --name ]]; then name=$2; name_given=true; else subdir=$2; subdir_given=true; fi
      shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 1 ;;
  esac
done
HERE=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/dev/null
source "$HERE/lib/project.sh"
resolve_project
cd "$GIT_ROOT"
[[ "$(git rev-parse --git-dir)" == "$(git rev-parse --git-common-dir)" ]] || die 'must run from the primary checkout'
if [[ "$PROJECT_MODE" == registry ]]; then
  if ! "$name_given"; then name=${STATE_DIR##*/}; fi
  if ! "$subdir_given"; then subdir=$PROJECT_SUBDIR; fi
fi
if "$subdir_given"; then
  while [[ "$subdir" == ./* ]]; do subdir=${subdir#./}; done
  while [[ "$subdir" == *//* ]]; do subdir=${subdir//\/\//\/}; done
  subdir=${subdir%/}
  case "/$subdir/" in
    //|/./|/../|/*/./*|/*/../*) die 'subdir must be nonempty and contain no . or .. components' ;;
  esac
  [[ "$subdir" != /* ]] || die 'subdir must be relative'
fi
[[ -d "$GIT_ROOT${subdir:+/$subdir}" ]] || die 'subdir must be an existing directory'
if ! "$name_given" && [[ "$PROJECT_MODE" != registry ]]; then name=${PRIMARY_ROOT##*/}${subdir:+-${subdir//\//-}}; fi
[[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die 'invalid name; use --name'
state="$HARNESS_HOME/projects/$name"
local_md="$GIT_ROOT${subdir:+/$subdir}/CLAUDE.local.md"
expected="@$state/CLAUDE.md"
if [[ "$PROJECT_MODE" == registry && ( "$STATE_DIR" != "$state" || "$PROJECT_SUBDIR" != "$subdir" ) ]]; then
  die 'remove the existing entry, its CLAUDE.local.md and exclude line by hand first'
fi
[[ ! -e "$state" || "$STATE_DIR" == "$state" ]] || die 'name already used by another root; use --name'
[[ -z "$(git ls-files -- ":(literal)${subdir:+$subdir/}CLAUDE.local.md")" ]] || die 'CLAUDE.local.md is tracked'
if [[ -e "$local_md" ]]; then
  [[ "$(cat "$local_md")" == "$expected" && "$(wc -l <"$local_md")" -eq 1 ]] || die 'foreign CLAUDE.local.md'
fi
harness_root=$(cd -P "$HERE/.." && pwd)
profile=''
if [[ -f "$state/config.yaml" ]]; then
  profile=$(awk '/^profile:/ { sub(/^[^:]*:/, ""); sub(/#.*/, ""); gsub(/^[[:space:]]+|[[:space:]]+$/, ""); print; exit }' "$state/config.yaml")
  case "$profile" in
    \"*\") profile=${profile#\"}; profile=${profile%\"} ;;
    \'*\') profile=${profile#\'}; profile=${profile%\'} ;;
  esac
fi
if [[ -n "$profile" ]]; then
  [[ "$profile" =~ ^[A-Za-z0-9_-]+$ && -f "$harness_root/profiles/$profile.md" ]] || die "unknown profile '$profile'"
fi
mkdir -p "$state/work" "$state/knowledge"
printf 'root=%s\nsubdir=%s\n' "$PRIMARY_ROOT" "$subdir" >"$state/project"
{
  printf '@%s/CONSTITUTION.md\n' "$harness_root"
  if [[ -n "$profile" ]]; then printf '@%s/profiles/%s.md\n' "$harness_root" "$profile"; fi
  printf '@%s/ARCHI.md\n@%s/PLAN.md\n\nThis project runs in registry mode. Its harness files live in %s; nothing harness-related is committed to the repository.\n' "$state" "$state" "$state"
} >"$state/CLAUDE.md"
printf '%s\n' "$expected" >"$local_md"
exclude=$(git rev-parse --git-path info/exclude)
mkdir -p "${exclude%/*}"
line=$(printf '/%sCLAUDE.local.md' "${subdir:+$subdir/}" | sed 's/[][\\*?]/\\&/g')
if [[ ! -f "$exclude" ]] || ! grep -qxF "$line" "$exclude"; then printf '\n%s\n' "$line" >>"$exclude"; fi
echo "$state"
echo "Owner: run /add-dir $state or add it to permissions.additionalDirectories" >&2
