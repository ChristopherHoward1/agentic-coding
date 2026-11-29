#!/usr/bin/env bash
# The gate. Exit 0 = pass. Non-zero = fail, and everything printed is the
# feedback the implementer gets. Agents do not overrule this script.
#
# Auto-detects the stacks present and runs every applicable check.
# Profile- or project-specific checks go in scripts/gate.d/*.sh (run last).
set -uo pipefail

case "${BASH_SOURCE[0]}" in
  */*) HERE=${BASH_SOURCE[0]%/*} ;;
  *) HERE=. ;;
esac
HERE=$(cd -P "$HERE" && pwd)
cd "$(git rev-parse --show-toplevel)" || exit 1
# shellcheck source=/dev/null
source "$HERE/lib/project.sh"
resolve_project
cd "$PROJECT_ROOT" || exit 2

# Make the checkout under test importable regardless of where a global editable
# install points. A new src/<pkg> module added in a worktree is otherwise invisible
# (`import <pkg>` resolves to whichever checkout last ran `pip install -e`, usually the
# primary), so the gate fails to import it even though the file exists. Prepend, don't
# replace, so an inherited PYTHONPATH survives; guarded on src/ so non-src repos are unaffected.
if [[ -d "$PROJECT_ROOT/src" ]]; then
  if command -v cygpath >/dev/null; then
    # Windows: hand native Python a Windows-form ';' list. MSYS skips its automatic POSIX→Windows conversion for
    # values it cannot parse (e.g. a path containing an apostrophe), which silently drops the entry.
    src_entry=$(cygpath -w "$PROJECT_ROOT/src")
    inherited=${PYTHONPATH:-}
    if [[ -n "$inherited" && "$inherited" != *";"* && ! "$inherited" =~ ^[A-Za-z]: ]]; then
      # POSIX ':' list → Windows ';' list. Known edge: a POSIX list starting with a 1-letter dir ("a:b") reads as a drive.
      inherited=$(cygpath -wp "$inherited")
    fi
    export PYTHONPATH="${src_entry}${inherited:+;$inherited}"
  else
    export PYTHONPATH="$PROJECT_ROOT/src${PYTHONPATH:+:$PYTHONPATH}"
  fi
fi

gate_branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) || gate_branch=
gate_sha=$(git rev-parse --verify HEAD 2>/dev/null) || gate_sha=
gate_common=$(git rev-parse --git-common-dir 2>/dev/null) || gate_common=
gate_dirty=$(git --no-optional-locks status --porcelain -- ':/' ':(exclude,top)work' 2>/dev/null)
gate_clean=clean
[[ -n "$gate_dirty" ]] && gate_clean=dirty
record_gate() {
  [[ -n "$gate_branch" && -n "$gate_sha" && -n "$gate_common" ]] || return 0
  (printf '%s %s %s\n' "$1" "$gate_sha" "$gate_clean" >"$gate_common/harness-gate-${gate_branch//\//_}") 2>/dev/null || :
}

fail=0
fail_message() {
  echo "GATE: FAIL — fix everything marked ✗ above."
}

run() {
  echo "▶ $*"
  if ! "$@"; then
    fail=1
    echo "✗ FAILED: $*"
  fi
}

required_tools=
if [[ ${GATE_REQUIRED_TOOLS+set} ]]; then
  required_tools=$GATE_REQUIRED_TOOLS
elif [[ -f "$STATE_DIR/config.yaml" ]]; then
  required_tools=$(awk '
    /^[^[:space:]#][^:]*:/ {
      f = ($0 ~ /^gate:[[:space:]]*($|#)/)
      next
    }
    f && /^[[:space:]]*required_tools:/ {
      sub(/^[[:space:]]*required_tools:[[:space:]]*/, "")
      sub(/[[:space:]]+#.*$/, "")
      gsub(/^[[:space:]]+|[[:space:]]+$/, "")
      if (($0 ~ /^".*"$/) || ($0 ~ /^'\''.*'\''$/)) {
        sub(/^["'\'']/, "")
        sub(/["'\'']$/, "")
      }
      print
      exit
    }
  ' "$STATE_DIR/config.yaml")
fi

missing_required=()
if [[ -n "$required_tools" ]]; then
  IFS=: read -r -a required_tool_list <<<"$required_tools"
  for tool in "${required_tool_list[@]}"; do
    [[ -z "$tool" ]] && continue
    if ! command -v "$tool" >/dev/null; then
      missing_required+=("$tool")
    fi
  done
fi

if [[ ${#missing_required[@]} -gt 0 ]]; then
  for tool in "${missing_required[@]}"; do
    echo "✗ missing required tool: $tool"
  done
  fail_message
  record_gate FAIL
  exit 1
fi

skip() {
  echo "⊘ skipped: $1 (not installed)"
}

# --- Node ---------------------------------------------------------------
if [[ -f package.json ]]; then
  if command -v node >/dev/null; then
    typecheck_script=0
    for s in lint typecheck test; do
      if node -e "process.exit(require('./package.json').scripts?.['$s'] ? 0 : 1)" 2>/dev/null; then
        run npm run --silent "$s"
        [[ "$s" == typecheck ]] && typecheck_script=1
      fi
    done
    # No typecheck script but a TypeScript project: let the compiler judge.
    if [[ $typecheck_script -eq 0 && -f tsconfig.json ]]; then
      if npx --no-install tsc --version >/dev/null 2>&1; then
        run npx --no-install tsc --noEmit
      else
        skip tsc
      fi
    fi
  else
    skip node
  fi
fi

# --- Python -------------------------------------------------------------
if [[ -f pyproject.toml || -f setup.py || -f requirements.txt ]]; then
  if command -v ruff >/dev/null; then
    run ruff check .
  else
    skip ruff
  fi
  if compgen -G "tests/*" >/dev/null; then
    if command -v pytest >/dev/null; then
      run pytest -q
    else
      skip pytest
    fi
  fi
fi

# --- Shell --------------------------------------------------------------
shell_files=()
while IFS= read -r f; do [[ -f "$f" ]] && shell_files+=("$f"); done \
  < <(git ls-files --cached --others --exclude-standard '*.sh' 2>/dev/null)
if [[ ${#shell_files[@]} -gt 0 ]]; then
  if command -v shellcheck >/dev/null; then
    run shellcheck "${shell_files[@]}"
  else
    skip shellcheck
  fi
fi

# --- Rust / Go ----------------------------------------------------------
if [[ -f Cargo.toml ]]; then
  if command -v cargo >/dev/null; then
    run cargo clippy -q -- -D warnings
    run cargo test -q
  else
    skip cargo
  fi
fi
if [[ -f go.mod ]]; then
  if command -v go >/dev/null; then
    run go vet ./...
    run go test ./...
  else
    skip go
  fi
fi

# --- Profile / project extensions ---------------------------------------
hook_dir=scripts/gate.d
if [[ "$PROJECT_MODE" == registry ]]; then hook_dir="$STATE_DIR/scripts/gate.d"; fi
for hook in "$hook_dir"/*.sh; do
  [[ -f "$hook" ]] && run bash "$hook"
done

if [[ $fail -eq 0 ]]; then
  echo "GATE: PASS"
else
  fail_message
fi
if [[ $fail -eq 0 ]]; then record_gate PASS; else record_gate FAIL; fi
exit $fail
