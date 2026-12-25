#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2030,SC2031
# Smoke tests for the deterministic layer. Run from repo root: bash harness/tests/test-scripts.sh
# TEST_FILTER=<ERE> runs only the cases whose description matches (for mutation
# runs). The gate always runs the whole suite: its hook clears TEST_FILTER.
set -uo pipefail

pass=0; fail=0; skipped=0
filtered_out() {
  [[ -n "${TEST_FILTER:-}" && ! "$1" =~ $TEST_FILTER ]] || return 1
  skipped=$((skipped+1))
}
check() {
  local desc="$1"; shift
  filtered_out "$desc" && return 0
  if "$@" >/dev/null 2>&1; then
    echo "ok: $desc"; pass=$((pass+1))
  else
    echo "FAIL: $desc"; fail=$((fail+1))
  fi
}
check_fails() {
  local desc="$1"; shift
  filtered_out "$desc" && return 0
  if "$@" >/dev/null 2>&1; then
    echo "FAIL: $desc (expected non-zero exit)"; fail=$((fail+1))
  else
    echo "ok: $desc"; pass=$((pass+1))
  fi
}
check_exit() {
  local desc="$1"
  local expected="$2"
  local stderr_substring="$3"
  shift 3
  filtered_out "$desc" && return 0
  local err
  local status

  err=$(mktemp)
  if "$@" >/dev/null 2>"$err"; then
    status=0
  else
    status=$?
  fi

  if [[ "$status" -eq "$expected" ]] \
    && { [[ -z "$stderr_substring" ]] || grep -Fq -- "$stderr_substring" "$err"; }; then
    echo "ok: $desc"; pass=$((pass+1))
  else
    echo "FAIL: $desc (exit $status, expected $expected; stderr: $(tr '\n' ' ' <"$err"))"
    fail=$((fail+1))
  fi
  rm -f "$err"
}

ROOT=$(git rev-parse --show-toplevel)
cd "$ROOT" || exit 1

# This suite runs nested inside harness gate (via the gate.d/ hook), so an inherited
# value would reach every fixture gate and abort it. Keep this here, not beside the gate
# cases — a guard that works only because of where it sits is lost by the next case
# added above it. See knowledge/test-helper-contract.md.
HARNESS_HOME=$(mktemp -d)
export HARNESS_HOME
unset GATE_REQUIRED_TOOLS

commit_fixture() {
  local repo="$1"
  local stamp="$2"
  local msg="$3"

  (
    cd "$repo" || exit 1
    git add -A
    GIT_AUTHOR_DATE="$stamp" GIT_COMMITTER_DATE="$stamp" git commit -qm "$msg"
  )
}

write_release_fixture_date() {
  local bin_dir="$1"
  local ym="$2"
  local ymd="$3"

  mkdir -p "$bin_dir"
  cat >"$bin_dir/date" <<EOF
#!/usr/bin/env bash
case "\${1:-}" in
  +%Y.%-m) printf '%s\n' "$ym" ;;
  +%F) printf '%s\n' "$ymd" ;;
  *) /bin/date "\$@" ;;
esac
EOF
  chmod +x "$bin_dir/date"
}

setup_release_fixture() {
  local name="$1"
  local version="$2"
  local verdict_line="$3"
  local gate_mode="$4"
  local archi_mode="$5"
  local codex_verdict_line="${6-Codex-review verdict: APPROVE}"
  local marker_slug="${7-}"
  local retro_content="${8-__missing__}"
  local tmp_root="$TMP/$name"

  REL_PRIMARY="$tmp_root/primary"
  REL_WORKTREE="$tmp_root/demo-wt"
  REL_REMOTE="$tmp_root/remote.git"
  REL_FAKEBIN="$tmp_root/bin"

  mkdir -p "$tmp_root"
  git init -q -b main "$REL_PRIMARY"
  git init -q --bare "$REL_REMOTE"
  (
    cd "$REL_PRIMARY" || exit 1
    git config user.email tester@example.com
    git config user.name Tester
    git remote add origin "$REL_REMOTE"

    mkdir -p scripts skills/3-review skills/1-plan/prompts work/demo
    mkdir -p scripts/lib
    cp -R "$ROOT/harness/scripts/lib/." scripts/lib
    cp "$ROOT/harness/scripts/release.sh" scripts/release.sh
    cp "$ROOT/harness/scripts/archi-fresh.sh" scripts/archi-fresh.sh
    cat >scripts/gate.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
if [[ -f GATE_FAIL ]]; then
  echo "GATE: FAIL"
  exit 1
fi
if compgen -G "scripts/gate.d/*.sh" >/dev/null; then
  for hook in scripts/gate.d/*.sh; do
    bash "$hook"
  done
fi
echo "GATE: PASS"
EOF
    chmod +x scripts/release.sh scripts/archi-fresh.sh scripts/gate.sh
    printf 'name: fixture\n' >config.yaml
    printf 'merge rules\n' >CLAUDE.md
    printf '%s\n' "$version" >VERSION
    printf '# Changelog\n\nAll notable changes to this project are documented in this file.\n\n' >CHANGELOG.md
    {
      printf '# Demo\n\n'
      printf '## Release\n\n'
      printf 'Release note: Demo release note.\n\n'
      printf '## Review\n\n'
      printf '%s\n' "$verdict_line"
      if [[ -n "$codex_verdict_line" ]]; then
        printf '%s\n' "$codex_verdict_line"
      fi
    } >work/demo/plan.md
    [[ "$gate_mode" == fail ]] && printf 'fail\n' >GATE_FAIL
    if [[ -n "$marker_slug" ]]; then
      printf '%s\n' "$marker_slug" >work/.last-released
      if [[ "$retro_content" != __missing__ ]]; then
        mkdir -p "work/$marker_slug"
        printf '%s' "$retro_content" >"work/$marker_slug/retro.md"
      fi
    fi
  )
  commit_fixture "$REL_PRIMARY" "2026-08-16T10:00:00Z" source
  printf 'architecture\n' >"$REL_PRIMARY/ARCHI.md"
  commit_fixture "$REL_PRIMARY" "2026-08-16T10:01:00Z" archi
  if [[ "$archi_mode" == stale ]]; then
    printf 'merge rules updated\n' >>"$REL_PRIMARY/CLAUDE.md"
    commit_fixture "$REL_PRIMARY" "2026-08-16T10:02:00Z" stale-source
  fi
  (
    cd "$REL_PRIMARY" || exit 1
    git push -q -u origin main
    git branch wt/demo
    git worktree add -q "$REL_WORKTREE" wt/demo
    git -C "$REL_WORKTREE" config user.email tester@example.com
    git -C "$REL_WORKTREE" config user.name Tester
  )
  write_release_fixture_date "$REL_FAKEBIN" "2026.8" "2026-08-16"
}

setup_archi_fresh_fixture() {
  local name="$1"
  local mode="$2"
  local tmp_root="$TMP/$name"

  ARCHI_REPO="$tmp_root/repo"

  mkdir -p "$ARCHI_REPO"
  git init -q -b main "$ARCHI_REPO"
  (
    cd "$ARCHI_REPO" || exit 1
    git config user.email tester@example.com
    git config user.name Tester
    mkdir -p scripts harness/skills profiles
    mkdir -p scripts/lib
    cp -R "$ROOT/harness/scripts/lib/." scripts/lib
    cp "$ROOT/harness/scripts/archi-fresh.sh" scripts/archi-fresh.sh
    chmod +x scripts/archi-fresh.sh
    printf 'name: fixture\n' >config.yaml
    printf 'merge rules\n' >CLAUDE.md
    printf 'profile\n' >profiles/default.md
    printf 'skill\n' >harness/skills/fixture.md
    git add -A
    GIT_AUTHOR_DATE="2026-08-16T10:00:00Z" GIT_COMMITTER_DATE="2026-08-16T10:00:00Z" git commit -qm source

    if [[ "$mode" == missing-archi ]]; then
      return 0
    fi

    printf 'architecture\n' >ARCHI.md
    if [[ "$mode" == equal ]]; then
      printf 'merge rules updated\n' >>CLAUDE.md
    fi
    git add -A
    GIT_AUTHOR_DATE="2026-08-16T10:01:00Z" GIT_COMMITTER_DATE="2026-08-16T10:01:00Z" git commit -qm archi

    case "$mode" in
      stale)
        printf 'skill updated\n' >>harness/skills/fixture.md
        git add harness/skills/fixture.md
        GIT_AUTHOR_DATE="2026-08-16T10:02:00Z" GIT_COMMITTER_DATE="2026-08-16T10:02:00Z" git commit -qm stale-source
        ;;
      branch-ref)
        git branch wt/demo
        printf 'branch-only skill update\n' >>harness/skills/fixture.md
        git add harness/skills/fixture.md
        GIT_AUTHOR_DATE="2026-08-16T10:02:00Z" GIT_COMMITTER_DATE="2026-08-16T10:02:00Z" git commit -qm branch-source
        git branch -f wt/demo HEAD
        git reset -q --hard HEAD~1
        ;;
    esac
  )
}

setup_codex_review_fixture() {
  local name="$1"
  local command_mode="$2"
  local tmp_root="$TMP/$name"

  COD_PRIMARY="$tmp_root/primary"
  COD_WORKTREE="$tmp_root/demo-wt"
  COD_REVIEWER="$tmp_root/canned-reviewer.sh"
  COD_MARKER="$tmp_root/reviewer-invoked"

  mkdir -p "$tmp_root"
  git init -q -b main "$COD_PRIMARY"
  (
    cd "$COD_PRIMARY" || exit 1
    git config user.email tester@example.com
    git config user.name Tester
    mkdir -p scripts work/demo
    mkdir -p scripts/lib
    cp -R "$ROOT/harness/scripts/lib/." scripts/lib
    cp "$ROOT/harness/scripts/codex-review.sh" scripts/codex-review.sh
    chmod +x scripts/codex-review.sh
    printf 'base\n' >base.txt
    printf '# Primary plan\n' >work/demo/plan.md
    case "$command_mode" in
      normal|branch-override)
        cat >config.yaml <<EOF
reviewer:
  command: '$COD_REVIEWER approve'
EOF
        ;;
      indented)
        cat >config.yaml <<EOF
reviewer:
  command: '$COD_REVIEWER indented-approve'
EOF
        ;;
      request)
        cat >config.yaml <<EOF
reviewer:
  command: '$COD_REVIEWER request'
EOF
        ;;
      missing-verdict)
        cat >config.yaml <<EOF
reviewer:
  command: '$COD_REVIEWER missing'
EOF
        ;;
      absent)
        printf 'name: fixture\n' >config.yaml
        ;;
      later-command)
        cat >config.yaml <<'EOF'
reviewer:
  note: none
gate:
  command: scripts/gate.sh
EOF
        ;;
      commented)
        cat >config.yaml <<EOF
reviewer:
  # command: '$COD_REVIEWER request'
  command: '$COD_REVIEWER approve'
EOF
        ;;
      missing-plan)
        cat >config.yaml <<EOF
reviewer:
  command: 'COD_REVIEWER_MARKER=$COD_MARKER $COD_REVIEWER approve'
EOF
        ;;
      reviewer-fails)
        cat >config.yaml <<EOF
reviewer:
  command: '$COD_REVIEWER approve-then-fail'
EOF
        ;;
      capture-prompt|origin-main-ahead)
        cat >config.yaml <<EOF
reviewer:
  command: '$COD_REVIEWER capture-prompt $tmp_root/prompt.txt'
EOF
        ;;
    esac
    git add -A
    git commit -qm main
    case "$command_mode" in
      origin-main-ahead)
        git init -q --bare "$tmp_root/origin.git"
        git remote add origin "$tmp_root/origin.git"
        git push -q -u origin main
        local_main=$(git rev-parse HEAD)
        printf 'remote-only\n' >remote-only.txt
        git add remote-only.txt
        git commit -qm remote-only
        git push -q origin main
        git reset -q --hard "$local_main"
        git fetch origin --quiet
        git branch wt/demo origin/main
        ;;
      *)
        git branch wt/demo
        ;;
    esac
    git worktree add -q "$COD_WORKTREE" wt/demo
    git -C "$COD_WORKTREE" config user.email tester@example.com
    git -C "$COD_WORKTREE" config user.name Tester
  )

  cat >"$COD_REVIEWER" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
if [[ -n "${COD_REVIEWER_MARKER:-}" ]]; then
  printf 'invoked\n' >>"$COD_REVIEWER_MARKER"
fi
if [[ "${1:-approve}" == capture-prompt ]]; then
  cat >"$2"
  printf 'looks fine\n'
  printf 'Codex verdict: APPROVE\n'
  exit 0
fi
cat >/dev/null
case "${1:-approve}" in
  approve)
    printf 'looks fine\n'
    printf 'Codex verdict: APPROVE\n'
    ;;
  indented-approve)
    printf 'looks fine\n'
    printf '  Codex verdict: APPROVE\n'
    ;;
  request)
    printf 'needs work\n'
    printf 'Codex verdict: REQUEST CHANGES\n'
    ;;
  missing)
    printf 'no machine verdict here\n'
    ;;
  approve-then-fail)
    printf 'looks fine\n'
    printf 'Codex verdict: APPROVE\n'
    exit 42
    ;;
esac
EOF
  chmod +x "$COD_REVIEWER"

  (
    cd "$COD_WORKTREE" || exit 1
    mkdir -p work/demo
    printf '# Demo\n\n## Goal\n\nReview me.\n' >work/demo/plan.md
    printf 'feature\n' >feature.txt
    case "$command_mode" in
      branch-override)
        cat >config.yaml <<EOF
reviewer:
  command: '$COD_REVIEWER request'
EOF
        ;;
      missing-plan)
        git rm -q -f work/demo/plan.md
        ;;
    esac
    git add -A
    git commit -qm "fixture $command_mode"
  )
}

setup_agent_exec_fixture() {
  local name="$1"
  local mode="$2"
  local tmp_root="$TMP/$name"

  AGENT_PRIMARY="$tmp_root/primary"
  AGENT_WORKTREE="$tmp_root/wts/demo-wt"
  AGENT_IMPL="$tmp_root/canned-implementer.sh"
  AGENT_HANDOFF="$tmp_root/handoff.md"

  mkdir -p "$tmp_root"
  git init -q -b main "$AGENT_PRIMARY"
  (
    cd "$AGENT_PRIMARY" || exit 1
    git config user.email tester@example.com
    git config user.name Tester
    mkdir -p scripts
    mkdir -p scripts/lib
    cp -R "$ROOT/harness/scripts/lib/." scripts/lib
    cp "$ROOT/harness/scripts/agent-exec.sh" scripts/agent-exec.sh
    printf "fixture contract\n" >AGENTS.md
    chmod +x scripts/agent-exec.sh
    cat >"$AGENT_IMPL" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
cat >/dev/null
git config user.email tester@example.com
git config user.name Tester
case "${AGENT_MODE:-nothing}" in
  commit)
    printf 'committed\n' >agent-result.txt
    git add agent-result.txt
    git commit -qm 'agent result'
    ;;
  cd-elsewhere-commit)
    cd /tmp || exit 1
    printf 'committed after cd\n' >"$AGENT_WORKTREE_PATH/agent-result.txt"
    git -C "$AGENT_WORKTREE_PATH" add agent-result.txt
    git -C "$AGENT_WORKTREE_PATH" commit -qm 'agent result after cd'
    ;;
  dirty)
    printf 'dirty\n' >agent-result.txt
    ;;
  all-changes)
    printf 'modified\n' >base.txt
    rm old.txt
    printf 'new\n' >new.txt
    ;;
  work-code|work-only|registry-work)
    mkdir -p work/other
    printf 'artifact\n' >work/other/file.txt
    [[ "$AGENT_MODE" != work-code ]] || printf 'code\n' >base.txt
    ;;
  failing)
    printf 'failed\n' >agent-result.txt
    exit 7
    ;;
  predirty-clean)
    rm -f preexisting-dirty.txt
    ;;
  nothing)
    ;;
esac
EOF
    chmod +x "$AGENT_IMPL"
    cat >config.yaml <<EOF
implementer:
  command: 'AGENT_MODE=$mode AGENT_WORKTREE_PATH=$AGENT_WORKTREE $AGENT_IMPL'
EOF
    printf 'base\n' >base.txt
    printf 'old\n' >old.txt
    git add -A
    git commit -qm init
    mkdir -p "$tmp_root/wts"
    git branch wt/demo
    git worktree add -q "$AGENT_WORKTREE" wt/demo
    git -C "$AGENT_WORKTREE" config user.email tester@example.com
    git -C "$AGENT_WORKTREE" config user.name Tester
    if [[ "$mode" == predirty-clean ]]; then
      printf 'preexisting dirty state\n' >"$AGENT_WORKTREE/preexisting-dirty.txt"
    fi
  )
  printf 'handoff\n' >"$AGENT_HANDOFF"
}

setup_worktree_sync_fixture() {
  local name="$1"
  local tmp_root="$TMP/$name"

  SYNC_PRIMARY="$tmp_root/primary"
  SYNC_WORKTREE="$tmp_root/wts/demo"

  mkdir -p "$tmp_root"
  git init -q -b main "$SYNC_PRIMARY"
  (
    cd "$SYNC_PRIMARY" || exit 1
    git config user.email tester@example.com
    git config user.name Tester
    mkdir -p scripts work/demo
    mkdir -p scripts/lib
    cp -R "$ROOT/harness/scripts/lib/." scripts/lib
    cp "$ROOT/harness/scripts/worktree.sh" scripts/worktree.sh
    chmod +x scripts/worktree.sh
    printf 'worktrees:\n  dir: ../wts\n' >config.yaml
    printf '.DS_Store\nwork/*/scratch.bin\n' >.gitignore
    printf '# Primary plan\n' >work/demo/plan.md
    git add -A
    git commit -qm init
    git branch wt/demo
    git worktree add -q "$SYNC_WORKTREE" wt/demo
    git -C "$SYNC_WORKTREE" config user.email tester@example.com
    git -C "$SYNC_WORKTREE" config user.name Tester
    printf '# Worktree plan\nCode-review verdict: APPROVE\n' >"$SYNC_WORKTREE/work/demo/plan.md"
    git -C "$SYNC_WORKTREE" add work/demo/plan.md
    git -C "$SYNC_WORKTREE" commit -qm "record review sentinel"
    printf 'handoff\n' >work/demo/handoff.md
    printf 'notes v1\n' >work/demo/notes.md
    printf 'followup\n' >work/demo/followup-1.md
    printf 'codex\n' >work/demo/codex-review.md
    printf 'accented\n' >work/demo/résumé.md
    printf 'ignored primary stray\n' >work/demo/scratch.bin
    printf 'temp\n' >work/demo/.codex-review.tmpAB
    printf 'external secret\n' >"$tmp_root/external-secret.txt"
    ln -s "$tmp_root/external-secret.txt" work/demo/leak.md
    mkdir -p work/demo/sub
    printf 'nested\n' >work/demo/sub/x.md
    printf 'finder\n' >"$SYNC_WORKTREE/work/demo/.DS_Store"
  )
}

setup_fan_fixture() {
  local name="$1"
  local pass_mode="${2:-some}"
  local commit_mode="${3:-commit}"
  local gate_dirty="${4:-clean}"
  local tmp_root="$TMP/$name"

  FAN_PRIMARY="$tmp_root/primary"
  FAN_REMOTE="$tmp_root/origin.git"
  FAN_WTS="$tmp_root/wts"
  FAN_IMPL="$tmp_root/canned-implementer.sh"
  FAN_HANDOFF="$FAN_PRIMARY/work/demo/handoff.md"

  mkdir -p "$tmp_root"
  git init -q -b main "$FAN_PRIMARY"
  git init -q --bare "$FAN_REMOTE"
  (
    cd "$FAN_PRIMARY" || exit 1
    git config user.email tester@example.com
    git config user.name Tester
    git remote add origin "$FAN_REMOTE"

    mkdir -p scripts work/demo
    mkdir -p scripts/lib
    cp -R "$ROOT/harness/scripts/lib/." scripts/lib
    cp "$ROOT/harness/scripts/worktree.sh" scripts/worktree.sh
    cp "$ROOT/harness/scripts/agent-exec.sh" scripts/agent-exec.sh
    printf "fixture contract\n" >AGENTS.md
    cp "$ROOT/harness/scripts/fan-exec.sh" scripts/fan-exec.sh
    cat >scripts/gate.sh <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
tracked_result=$(git show HEAD:result.txt 2>/dev/null) || exit 1
[[ "$tracked_result" == pass ]] || exit 1
EOF
    if [[ "$gate_dirty" == dirty ]]; then
      cat >>scripts/gate.sh <<'EOF'
mkdir -p .pytest_cache
: >.pytest_cache/x
EOF
    fi
    chmod +x scripts/*.sh

    cat >"$FAN_IMPL" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
cat >/dev/null
branch=$(git branch --show-current)
git config user.email tester@example.com
git config user.name Tester
if [[ ! -f work/demo/plan.md ]]; then
  printf 'missing-seed\n' >result.txt
elif [[ "${FAN_PASS_MODE:-some}" == all-fail ]]; then
  printf 'fail\n' >result.txt
elif [[ "$branch" == wt/demo-fan-2 || "$branch" == wt/demo-fan-3 ]]; then
  printf 'pass\n' >result.txt
else
  printf 'fail\n' >result.txt
fi
printf '%s\n' "$branch" >branch.txt
if [[ "${FAN_COMMIT_MODE:-commit}" == commit ]]; then
  git add result.txt branch.txt
  git commit -qm "implement $branch"
fi
EOF
    chmod +x "$FAN_IMPL"

    cat >config.yaml <<EOF
implementer:
  command: 'FAN_PASS_MODE=$pass_mode FAN_COMMIT_MODE=$commit_mode $FAN_IMPL'
worktrees:
  dir: $FAN_WTS
EOF
    git add config.yaml scripts AGENTS.md
    git commit -qm init
    git push -q -u origin main
    printf '# Demo plan\n' >work/demo/plan.md
    printf 'handoff\n' >work/demo/handoff.md
  )
}

setup_gate_fixture() {
  local name="$1"
  local tmp_root="$TMP/$name"

  GATE_REPO="$tmp_root/repo"
  GATE_BIN="$tmp_root/bin"
  mkdir -p "$GATE_REPO/scripts" "$GATE_BIN"
  git init -q -b main "$GATE_REPO"
  (
    cd "$GATE_REPO" || exit 1
    git config user.email tester@example.com
    git config user.name Tester
    mkdir -p scripts/lib
    cp -R "$ROOT/harness/scripts/lib/." scripts/lib
    cp "$ROOT/harness/scripts/gate.sh" scripts/gate.sh
    git add -A
    git commit -qm init
  )
  ln -sf "$(command -v bash)" "$GATE_BIN/bash"
  ln -sf "$(command -v git)" "$GATE_BIN/git"
  ln -sf "$(command -v awk)" "$GATE_BIN/awk"
}

setup_state_fixture() {
  local name="$1"
  local mode="$2"
  local tmp_root="$TMP/$name"

  STATE_REPO="$tmp_root/repo"
  mkdir -p "$STATE_REPO/scripts" "$STATE_REPO/work/demo"
  git init -q -b main "$STATE_REPO"
  (
    cd "$STATE_REPO" || exit 1
    git config user.email tester@example.com
    git config user.name Tester
    mkdir -p scripts/lib
    cp -R "$ROOT/harness/scripts/lib/." scripts/lib
    cp "$ROOT/harness/scripts/state.sh" scripts/state.sh
    chmod +x scripts/state.sh

    case "$mode" in
      missing-plan)
        ;;
      plan)
        printf '# Demo\n\n' >work/demo/plan.md
        ;;
      implement)
        printf '# Demo\n\nPlan verdict: APPROVE\n' >work/demo/plan.md
        ;;
      review-gate)
        printf '# Demo\n\nPlan verdict: APPROVE\n' >work/demo/plan.md
        printf 'handoff\n' >work/demo/handoff.md
        ;;
      review-round)
        printf '# Demo\n\nPlan verdict: APPROVE\n' >work/demo/plan.md
        printf 'handoff\n' >work/demo/handoff.md
        printf '1\n' >work/demo/review-round
        ;;
      review-single-sentinel)
        {
          printf '# Demo\n\n'
          printf 'Plan verdict: APPROVE\n'
          printf 'Code-review verdict: APPROVE\n'
        } >work/demo/plan.md
        printf 'handoff\n' >work/demo/handoff.md
        printf 'codex review\n' >work/demo/codex-review.md
        ;;
      release)
        {
          printf '# Demo\n\n'
          printf 'Plan verdict: APPROVE\n'
          printf 'Code-review verdict: APPROVE\n'
          printf 'Codex-review verdict: APPROVE\n'
        } >work/demo/plan.md
        printf 'handoff\n' >work/demo/handoff.md
        printf 'codex review\n' >work/demo/codex-review.md
        ;;
      retro)
        {
          printf '# Demo\n\n'
          printf 'Plan verdict: APPROVE\n'
          printf 'Code-review verdict: APPROVE\n'
          printf 'Codex-review verdict: APPROVE\n'
        } >work/demo/plan.md
        printf 'handoff\n' >work/demo/handoff.md
        printf 'codex review\n' >work/demo/codex-review.md
        printf ' demo \n' >work/.last-released
        ;;
      done)
        {
          printf '# Demo\n\n'
          printf 'Plan verdict: APPROVE\n'
          printf 'Code-review verdict: APPROVE\n'
          printf 'Codex-review verdict: APPROVE\n'
        } >work/demo/plan.md
        printf 'handoff\n' >work/demo/handoff.md
        printf 'codex review\n' >work/demo/codex-review.md
        printf 'demo\n' >work/.last-released
        printf 'learned\n' >work/demo/retro.md
        ;;
      branch-approve)
        {
          printf '# Demo\n\n'
          printf 'Plan verdict: APPROVE\n'
          printf 'Code-review verdict: APPROVE\n'
          printf 'Codex-review verdict: APPROVE\n'
        } >work/demo/plan.md
        printf 'handoff\n' >work/demo/handoff.md
        printf 'codex review\n' >work/demo/codex-review.md
        git add -A
        git commit -qm branch-plan
        git branch wt/demo
        printf '# Demo\n\nPlan verdict: APPROVE\n' >work/demo/plan.md
        ;;
      *)
        echo "unknown state fixture mode: $mode" >&2
        exit 1
        ;;
    esac

    if [[ "$mode" != branch-approve ]]; then
      git add -A
      git commit -qm "$mode"
    else
      git add work/demo/plan.md
      git commit -qm primary-plan
    fi
  )
}

write_fake_tool() {
  local path="$1"
  mkdir -p "$(dirname "$path")"
  cat >"$path" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$path"
}
# A node stand-in that honors the gate's `node -e "... scripts?.['x'] ..."`
# probe by checking package.json, so the typecheck-fallback path is testable
# without a real node toolchain. Any other invocation exits 0.
write_fake_node() {
  local path="$1"
  mkdir -p "$(dirname "$path")"
  # Pure-bash: the restricted test PATH has no grep/tr/cat.
  cat >"$path" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "-e" ]]; then
  key=${2#*\[\'}     # strip up to the opening ['
  key=${key%%\'\]*}  # strip from '] onward -> the script name
  pkg=$(<package.json)
  [[ "$pkg" == *"\"$key\""* ]] && exit 0 || exit 1
fi
exit 0
EOF
  chmod +x "$path"
}

# --- command references must invoke the dispatcher, not the harness directory
check_exit "command references avoid bash harness directory invocation" 1 "" grep -rnE 'bash harness( |$)' \
  "$ROOT/harness/skills" "$ROOT/harness/agents" "$ROOT/harness/profiles" \
  "$ROOT/harness/CONSTITUTION.md" "$ROOT/ARCHI.md" "$ROOT/README.md"

# --- shellcheck the scripts themselves (gate.sh covers this too; belt+braces)
if command -v shellcheck >/dev/null; then
  check "shellcheck scripts" shellcheck harness/scripts/*.sh harness/tests/*.sh harness/bin/harness
fi

# shellcheck disable=SC2016 # Child bash expands positional arguments.
# --- dispatcher outside a repo, through absolute and relative symlinks
check "dispatcher (a): symlink chain resolves root and demo help outside repo" bash -c '
  d=$(mktemp -d) || exit 1
  trap "rm -rf \"$d\"" EXIT
  mkdir "$d/bin"
  ln -s "$1/harness/bin/harness" "$d/bin/link1"
  ln -s link1 "$d/bin/harness"
  cd "$d" || exit 1
  root=$("$d/bin/harness" root) && [[ "$root" == "$1/harness" ]] &&
    out=$("$d/bin/harness" demo --help) && [[ "$out" == "Usage: harness demo <slug> [<dir>]"* ]]
' _ "$ROOT"
check_exit "dispatcher (b): no arguments" 2 "Usage: harness" bash "$ROOT/harness/bin/harness"
check_exit "dispatcher (b): unknown name" 2 "Usage: harness" bash "$ROOT/harness/bin/harness" unknown
# shellcheck disable=SC2317,SC2329 # Invoked indirectly by check_exit.
dispatcher_traversal() {
  local d status
  d=$(mktemp -d) || return 1
  mkdir -p "$d/bin" "$d/scripts"
  cp "$ROOT/harness/bin/harness" "$d/bin/harness"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$d/x.sh"
  bash "$d/bin/harness" ../x
  status=$?
  rm -rf "$d"
  return "$status"
}
check_exit "dispatcher (b): traversal name" 2 "Usage: harness" dispatcher_traversal

# --- worktree.sh lifecycle in a throwaway repo
TMP=$(mktemp -d)
trap 'rm -rf "$TMP" "$HARNESS_HOME"' EXIT

# --- worktree-dir default without a worktrees config block
FALLBACK_REPO="$TMP/fallback"
mkdir -p "$FALLBACK_REPO/scripts"
mkdir -p "$FALLBACK_REPO/scripts/lib"
cp -R "$ROOT/harness/scripts/lib/." "$FALLBACK_REPO/scripts/lib"
cp "$ROOT/harness/scripts/worktree.sh" "$FALLBACK_REPO/scripts/"
printf 'profile: software\n' >"$FALLBACK_REPO/config.yaml"
git init -q -b main "$FALLBACK_REPO"
git -C "$FALLBACK_REPO" add -A
git -C "$FALLBACK_REPO" -c user.email=t@t -c user.name=t commit -qm init
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check "worktree add defaults to checkout basename without worktrees config" bash -c '
  unset WORKTREES_DIR
  cd "$1" && bash scripts/worktree.sh add x &&
  [[ -d "$1/../fallback-worktrees/x" ]] &&
  [[ $(git -C "$1/../fallback-worktrees/x" branch --show-current) == wt/x ]]
' _ "$FALLBACK_REPO"

# --- demo.sh section scoping and exit contract in a hermetic git repo
DEMO_REPO="$TMP/demo"
mkdir -p "$DEMO_REPO/work/x"
git init -q "$DEMO_REPO"
cat >"$DEMO_REPO/work/x/plan.md" <<'EOF'
## Earlier
```sh
echo earlier > earlier-ran
```
## Demonstration
```sh
pwd
## This is a shell comment, not a section boundary
echo demo-complete
```
```sh
echo second > second-ran
```
EOF
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check "demo runs the full first block in the requested cwd" bash -c '
  out=$("$1/harness/scripts/demo.sh" x "$2") &&
  [[ "$out" == "$2"$'"'"'\n'"'"'demo-complete ]]
' _ "$ROOT" "$DEMO_REPO"
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check "demo never runs earlier or second blocks" bash -c '[[ ! -e "$1/earlier-ran" && ! -e "$1/second-ran" ]]' _ "$DEMO_REPO"
cat >"$DEMO_REPO/work/x/plan.md" <<'EOF'
## Demonstration
```sh
echo before
false
echo after
```
EOF
check_exit "demo stops at an intermediate failure and names its code" 1 "code 1" "$ROOT/harness/scripts/demo.sh" x "$DEMO_REPO"
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check "demo prints only output before an intermediate failure" bash -c '
  out=$("$1/harness/scripts/demo.sh" x "$2") || true
  [[ "$out" == *before* && "$out" != *after* ]]
' _ "$ROOT" "$DEMO_REPO"
cat >"$DEMO_REPO/work/x/plan.md" <<'EOF'
## Demonstration
```sh
[ 1 -eq 2 ]
echo after
```
EOF
check_exit "demo stops at a failing test command" 1 "code 1" "$ROOT/harness/scripts/demo.sh" x "$DEMO_REPO"
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check "demo skips output after a failing test command" bash -c '
  out=$("$1/harness/scripts/demo.sh" x "$2") || true
  [[ "$out" != *after* ]]
' _ "$ROOT" "$DEMO_REPO"
cat >"$DEMO_REPO/work/x/plan.md" <<'EOF'
## Demonstration

## Review
```sh
echo later > later-ran
```
EOF
check_exit "demo refuses an empty section before a later shell block" 2 "no shell block" "$ROOT/harness/scripts/demo.sh" x "$DEMO_REPO"
check "demo never runs a later section block" test ! -e "$DEMO_REPO/later-ran"
cat >"$DEMO_REPO/work/x/plan.md" <<'EOF'
## Demonstration
```bash
echo bash-ran
```
EOF
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check "demo accepts bash fences and defaults cwd to dot" bash -c '
  cd "$2" && [[ $("$1/harness/scripts/demo.sh" x) == bash-ran ]]
' _ "$ROOT" "$DEMO_REPO"
cat >"$DEMO_REPO/work/x/plan.md" <<'EOF'
## Demonstration
```sh
exit 7
```
EOF
check_exit "demo maps a failing block to 1 and names its real code" 1 "code 7" "$ROOT/harness/scripts/demo.sh" x "$DEMO_REPO"
cat >"$DEMO_REPO/work/x/plan.md" <<'EOF'
## Demonstration
```sh
touch untracked
```
EOF
check_exit "demo refuses an untracked worktree write" 1 "demo dirtied the worktree" "$ROOT/harness/scripts/demo.sh" x "$DEMO_REPO"
mkdir -p "$DEMO_REPO/scratch" && touch "$DEMO_REPO/scratch/existing"
cat >"$DEMO_REPO/work/x/plan.md" <<'EOF'
## Demonstration
```sh
touch scratch/new
```
EOF
check_exit "demo refuses a write inside an already-untracked directory" 1 "demo dirtied the worktree" "$ROOT/harness/scripts/demo.sh" x "$DEMO_REPO"
rm -rf "$DEMO_REPO/scratch"
printf '## Demonstration\n\nNone: documentation only\n' >"$DEMO_REPO/work/x/plan.md"
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check "demo None prints the reason and passes" bash -c '
  out=$("$1/harness/scripts/demo.sh" x "$2") && [[ "$out" == "demo: none — documentation only" ]]
' _ "$ROOT" "$DEMO_REPO"
check_exit "demo missing plan is a tooling error" 2 "no plan" "$ROOT/harness/scripts/demo.sh" missing "$DEMO_REPO"
printf '## Goal\nNo demo\n' >"$DEMO_REPO/work/x/plan.md"
check_exit "demo missing section is a tooling error" 2 "no ## Demonstration" "$ROOT/harness/scripts/demo.sh" x "$DEMO_REPO"
printf '## Demonstration\n' >"$DEMO_REPO/work/x/plan.md"
check_exit "demo empty section is a tooling error" 2 "no shell block" "$ROOT/harness/scripts/demo.sh" x "$DEMO_REPO"
mkdir -p "$TMP/demo-not-git"
check_exit "demo non-git directory is a tooling error" 2 "not a git work tree" "$ROOT/harness/scripts/demo.sh" x "$TMP/demo-not-git"
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check "demo help documents its arguments" bash -c '
  out=$("$1/harness/scripts/demo.sh" --help) && [[ "$out" == *"Usage: harness demo <slug> [<dir>]"* && "$out" == *"bash -e"* ]]
' _ "$ROOT"
check_exit "demo refuses missing arguments" 2 "Usage:" "$ROOT/harness/scripts/demo.sh"

# --- archi-fresh.sh freshness checks in hermetic git repos
setup_archi_fresh_fixture archi-fresh fresh
check_exit "archi-fresh passes when ARCHI is newer than source paths" 0 "" bash -c "cd '$ARCHI_REPO' && bash scripts/archi-fresh.sh"

setup_archi_fresh_fixture archi-stale stale
check_exit "archi-fresh reports stale source paths" 1 "harness/" bash -c "cd '$ARCHI_REPO' && bash scripts/archi-fresh.sh"
check_exit "archi-fresh stale message says to refresh branch ARCHI" 1 "refresh ARCHI on the branch" bash -c "cd '$ARCHI_REPO' && bash scripts/archi-fresh.sh"

setup_archi_fresh_fixture archi-equal equal
check_exit "archi-fresh treats equal epochs as fresh" 0 "" bash -c "cd '$ARCHI_REPO' && bash scripts/archi-fresh.sh"

setup_archi_fresh_fixture archi-ref branch-ref
check_exit "archi-fresh default ref checks current branch history" 0 "" bash -c "cd '$ARCHI_REPO' && bash scripts/archi-fresh.sh"
check_exit "archi-fresh explicit ref selects branch history" 1 "harness/" bash -c "cd '$ARCHI_REPO' && bash scripts/archi-fresh.sh wt/demo"

setup_archi_fresh_fixture archi-missing missing-archi
check_exit "archi-fresh exits 2 when one side has no history" 2 "ARCHI.md has no git history" bash -c "cd '$ARCHI_REPO' && bash scripts/archi-fresh.sh"

setup_archi_fresh_fixture archi-missing-source fresh
printf 'archi:\n  sources: absent/\n' >"$ARCHI_REPO/config.yaml"
commit_fixture "$ARCHI_REPO" 2026-08-16T10:02:00Z absent-source
check_exit "archi-fresh exits 2 when source paths have no history" 2 "source paths have no git history" bash -c "cd '$ARCHI_REPO' && bash scripts/archi-fresh.sh"

check "archi-fresh help documents optional ref" bash -c "
  out=\$(bash harness/scripts/archi-fresh.sh --help) &&
  grep -Fq 'Usage: harness archi-fresh [<ref>]' <<<\"\$out\" &&
  grep -Fq 'Defaults to HEAD' <<<\"\$out\"
"

# --- state.sh derives cold-session work-unit state without writes
setup_state_fixture state-missing missing-plan
check_exit "state missing plan exits non-zero" 1 "not a work unit" bash -c "cd '$STATE_REPO' && bash scripts/state.sh demo"

setup_state_fixture state-plan plan
check "state derives plan stage" bash -c "
  cd '$STATE_REPO' &&
  out=\$(bash scripts/state.sh demo) &&
  grep -qx 'stage: plan' <<<\"\$out\" &&
  grep -qx 'next_action: finish /1-plan' <<<\"\$out\"
"

setup_state_fixture state-implement implement
check "state derives implement stage" bash -c "
  cd '$STATE_REPO' &&
  out=\$(bash scripts/state.sh demo) &&
  grep -qx 'stage: implement' <<<\"\$out\" &&
  grep -qx 'next_action: /2-implement' <<<\"\$out\"
"

setup_state_fixture state-review-gate review-gate
check "state derives review stage before codex review" bash -c "
  cd '$STATE_REPO' &&
  out=\$(bash scripts/state.sh demo) &&
  grep -qx 'stage: review' <<<\"\$out\" &&
  grep -qx 'review: pending' <<<\"\$out\" &&
  grep -qx 'next_action: run harness gate' <<<\"\$out\"
"

setup_state_fixture state-review-round review-round
check "state resumes review from round counter" bash -c "
  cd '$STATE_REPO' &&
  out=\$(bash scripts/state.sh demo) &&
  grep -qx 'stage: review' <<<\"\$out\" &&
  grep -qx 'next_action: /3-review' <<<\"\$out\"
"

setup_state_fixture state-release release
check "state derives release stage before marker" bash -c "
  cd '$STATE_REPO' &&
  out=\$(bash scripts/state.sh demo) &&
  grep -qx 'stage: release' <<<\"\$out\" &&
  grep -qx 'review: approve' <<<\"\$out\" &&
  grep -qx 'next_action: /4-release' <<<\"\$out\"
"

setup_state_fixture state-retro retro
check "state derives release stage for retro" bash -c "
  cd '$STATE_REPO' &&
  out=\$(bash scripts/state.sh demo) &&
  grep -qx 'stage: release' <<<\"\$out\" &&
  grep -qx 'next_action: /5-retro' <<<\"\$out\"
"

setup_state_fixture state-done "done"
check "state derives done stage" bash -c "
  cd '$STATE_REPO' &&
  out=\$(bash scripts/state.sh demo) &&
  grep -qx 'stage: done' <<<\"\$out\" &&
  grep -qx 'next_action: none' <<<\"\$out\"
"

setup_state_fixture state-branch-approve branch-approve
check "state reads review sentinels from wt branch when it exists" bash -c "
  cd '$STATE_REPO' &&
  out=\$(bash scripts/state.sh demo) &&
  grep -qx 'review: approve' <<<\"\$out\" &&
  ! grep -qx 'Code-review verdict: APPROVE' work/demo/plan.md
"

setup_state_fixture state-read-only release
check "state run is read-only" bash -c "
  cd '$STATE_REPO' &&
  before=\$(find . -path ./.git -prune -o -type f -print | sort) &&
  out=\$(bash scripts/state.sh demo) &&
  after=\$(find . -path ./.git -prune -o -type f -print | sort) &&
  grep -qx 'slug: demo' <<<\"\$out\" &&
  [ \"\$before\" = \"\$after\" ] &&
  [ \"\$(git status --porcelain)\" = '' ]
"

# Mutation pin: if state.sh treats either review sentinel as approval, this fixture
# moves from review/pending to release/approve and the check fails.
setup_state_fixture state-review-and-pin review-single-sentinel
check "state requires both review approval sentinels" bash -c "
  cd '$STATE_REPO' &&
  out=\$(bash scripts/state.sh demo) &&
  grep -qx 'stage: review' <<<\"\$out\" &&
  grep -qx 'review: pending' <<<\"\$out\" &&
  grep -qx 'next_action: /3-review' <<<\"\$out\"
"

# --- codex-review.sh pure-reader contract with a canned reviewer
check "codex-review reads plan body from branch" grep -F "git show \"\$branch:\$plan_path\"" harness/scripts/codex-review.sh
check "codex-review reads config from main" grep -F "git show \"main:config.yaml\"" harness/scripts/codex-review.sh
check "codex-review prompt names exact verdict format" grep -F 'Codex verdict: REQUEST CHANGES' harness/scripts/codex-review.sh
check "codex-review emits verdict instruction after diff" awk '/--- DIFF/ {d=1} d && /Your final line must/ {found=1} END {exit !found}' harness/scripts/codex-review.sh
check "codex-review reads deferrals from branch" grep -F "git show \"\$branch:\$deferrals_path\"" harness/scripts/codex-review.sh
check "codex-review emits deferrals before the diff" awk '/--- ACCEPTED DEFERRALS/ {f=1} /--- DIFF/ {exit !f}' harness/scripts/codex-review.sh
check "3-review skill routes deferrals to the ledger" grep -F 'work/<slug>/deferrals.md' harness/skills/3-review/SKILL.md
check "code-reviewer agent is told deferrals are settled scope" grep -F 'work/<slug>/deferrals.md' harness/agents/code-reviewer.md
check "code-reviewer agent defines severity taxonomy" grep -F "CRITICAL" harness/agents/code-reviewer.md
check "code-reviewer agent has calibration section" grep -F "Calibration" harness/agents/code-reviewer.md
check "code-reviewer agent requires concrete failure for blocking" grep -F "finding without a concrete failure scenario is LOW" harness/agents/code-reviewer.md
check "codex-review prompt includes severity taxonomy" grep -F "CRITICAL" harness/scripts/codex-review.sh
check "codex-review prompt includes calibration guidance" grep -F "Calibration" harness/scripts/codex-review.sh
check "codex-review prompt passes round number" grep -F "REVIEW_ROUND" harness/scripts/codex-review.sh
check "3-review skill tracks round counter" grep -F "work/<slug>/review-round" harness/skills/3-review/SKILL.md
check "3-review skill routes by severity" grep -F "CRITICAL/HIGH" harness/skills/3-review/SKILL.md
check "3-review skill caps at round 3 mechanically" grep -F "counter reaches 3" harness/skills/3-review/SKILL.md
# shellcheck disable=SC2016
check "3-review skill keeps codex-review work artifacts out of diff" grep -F "git diff \"\$base...wt/<slug>\" -- ':/' \":(exclude,top)work/<slug>\"" harness/skills/3-review/SKILL.md
check "4-release waits for PR checks" grep -F 'gh pr checks <n> --watch' harness/skills/4-release/SKILL.md
check "4-release detects configured workflows" grep -F '.github/workflows/' harness/skills/4-release/SKILL.md
check "4-release never merges unchecked" grep -F 'never merge unchecked' harness/skills/4-release/SKILL.md
check "4-release merges the numbered PR with rebase" grep -F 'gh pr merge <n> --rebase' harness/skills/4-release/SKILL.md
check "4-release prohibits other merge strategies" grep -F 'Use only the rebase strategy' harness/skills/4-release/SKILL.md
check_fails "4-release names no merge or squash command" grep -E 'gh pr merge.*--(merge|squash)' harness/skills/4-release/SKILL.md

setup_codex_review_fixture codex-approve normal
check_exit "codex-review approve exits 0" 0 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"
check "codex-review writes stdout artifact" grep -Fx 'Codex verdict: APPROVE' "$COD_PRIMARY/work/demo/codex-review.md"

setup_codex_review_fixture codex-indented indented
check_exit "codex-review accepts indented approve verdict" 0 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"

setup_codex_review_fixture codex-request request
check_exit "codex-review request-changes exits 1" 1 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"

setup_codex_review_fixture codex-branch-override branch-override
check_exit "codex-review ignores branch reviewer.command override" 0 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"

setup_codex_review_fixture codex-missing-verdict missing-verdict
check_exit "codex-review missing verdict exits 2" 2 "no verdict" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"

setup_codex_review_fixture codex-command-absent absent
check_exit "codex-review missing reviewer.command exits 2" 2 "reviewer.command" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"

setup_codex_review_fixture codex-later-command later-command
check_exit "codex-review parser stops before later command" 2 "reviewer.command" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"

setup_codex_review_fixture codex-commented-command commented
check_exit "codex-review ignores commented command and uses real one" 0 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"

setup_codex_review_fixture codex-missing-plan missing-plan
check_exit "codex-review missing branch plan exits 2 before reviewer" 2 "cannot read plan" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"
check "codex-review does not invoke reviewer when branch plan is missing" test ! -e "$COD_MARKER"

setup_codex_review_fixture codex-reviewer-fails reviewer-fails
printf 'previous artifact\nCodex verdict: REQUEST CHANGES\n' >"$COD_PRIMARY/work/demo/codex-review.md"
check_exit "codex-review reviewer failure exits 2 before verdict parsing" 2 "reviewer command failed (exit 42)" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"
check "codex-review reviewer failure preserves previous artifact" bash -c "
  diff -u <(printf 'previous artifact\nCodex verdict: REQUEST CHANGES\n') '$COD_PRIMARY/work/demo/codex-review.md'
"

setup_codex_review_fixture codex-from-worktree normal
check_exit "codex-review refuses wt checkout as root" 2 "primary checkout" bash -c "cd '$COD_WORKTREE' && bash '$COD_PRIMARY/scripts/codex-review.sh' demo"

setup_codex_review_fixture codex-artifact-only normal
check_exit "codex-review artifact-only run exits 0" 0 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"
check "codex-review only dirties primary artifact" bash -c "
  cd '$COD_PRIMARY' &&
  diff -u <(printf '?? work/demo/codex-review.md\n') <(git status --porcelain)
"
check "codex-review leaves worktree branch clean" bash -c "[ \"\$(git -C '$COD_WORKTREE' status --porcelain)\" = '' ]"

setup_codex_review_fixture codex-excludes-work-artifacts capture-prompt
printf 'do-not-leak-review-artifact\n' >"$COD_WORKTREE/work/demo/notes.md"
git -C "$COD_WORKTREE" add work/demo/notes.md
git -C "$COD_WORKTREE" commit -qm "record synced artifact"
check_exit "codex-review with branch artifacts exits 0" 0 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"
check "codex-review excludes work unit artifacts from reviewer diff" bash -c "
  ! grep -Fq 'do-not-leak-review-artifact' '$TMP/codex-excludes-work-artifacts/prompt.txt'
"
mkdir -p "$COD_PRIMARY/subdir"
check_exit "codex-review from subdirectory exits 0" 0 "" bash -c "cd '$COD_PRIMARY/subdir' && bash ../scripts/codex-review.sh demo"
check "codex-review from subdirectory includes top-level branch diff" grep -F '+feature' "$TMP/codex-excludes-work-artifacts/prompt.txt"
check "codex-review from subdirectory excludes work unit artifacts" bash -c "
  ! grep -Fq 'do-not-leak-review-artifact' '$TMP/codex-excludes-work-artifacts/prompt.txt'
"
check "codex-review marks an absent deferral ledger explicitly" bash -c "
  grep -Fq '(none recorded)' '$TMP/codex-excludes-work-artifacts/prompt.txt'
"

setup_codex_review_fixture codex-deferrals capture-prompt
printf '# Deferrals\n\n- version bump on NEEDS_REFINEMENT -> deferred to work/version-bump\n' \
  >"$COD_WORKTREE/work/demo/deferrals.md"
git -C "$COD_WORKTREE" add work/demo/deferrals.md
git -C "$COD_WORKTREE" commit -qm "record accepted deferral"
check_exit "codex-review with a deferral ledger exits 0" 0 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"
check "codex-review injects the deferral ledger into the prompt" bash -c "
  grep -Fq 'version bump on NEEDS_REFINEMENT' '$TMP/codex-deferrals/prompt.txt'
"
check "codex-review deferral ledger is not treated as absent" bash -c "
  ! grep -Fq '(none recorded)' '$TMP/codex-deferrals/prompt.txt'
"

check "codex-review prompt includes round number from REVIEW_ROUND" bash -c "
  grep -Fq 'review round' '$TMP/codex-deferrals/prompt.txt'
"

setup_codex_review_fixture codex-round-env capture-prompt
check_exit "codex-review passes custom round number" 0 "" bash -c "cd '$COD_PRIMARY' && REVIEW_ROUND=3 bash scripts/codex-review.sh demo"
check "codex-review prompt contains round 3" bash -c "
  grep -Fq 'round 3' '$TMP/codex-round-env/prompt.txt'
"

setup_codex_review_fixture codex-origin-main-ahead origin-main-ahead
check_exit "codex-review excludes origin-main-only changes" 0 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"
check "codex-review bases diff on origin/main when local main is stale" bash -c "
  grep -Fq -- '--- DIFF (origin/main...wt/demo excluding work/demo) ---' '$TMP/codex-origin-main-ahead/prompt.txt' &&
  grep -Fq '+feature' '$TMP/codex-origin-main-ahead/prompt.txt' &&
  ! grep -Fq 'remote-only' '$TMP/codex-origin-main-ahead/prompt.txt'
"

setup_codex_review_fixture codex-no-origin-fallback capture-prompt
check_exit "codex-review falls back to local main without origin/main" 0 "" bash -c "cd '$COD_PRIMARY' && bash scripts/codex-review.sh demo"
check "codex-review fallback prompt uses local main base" bash -c "
  grep -Fq -- '--- DIFF (main...wt/demo excluding work/demo) ---' '$TMP/codex-no-origin-fallback/prompt.txt' &&
  grep -Fq '+feature' '$TMP/codex-no-origin-fallback/prompt.txt'
"

(
  cd "$TMP"
  git init -q -b main sandbox && cd sandbox
  git commit -q --allow-empty -m init
  mkdir -p lib
  cp -R "$ROOT/harness/scripts/lib/." lib
  cp "$ROOT/harness/scripts/worktree.sh" wt.sh
  printf 'worktrees:\n  dir: ../wts\n' > config.yaml
  git add -A && git commit -qm files
) || { echo "FAIL: sandbox setup"; exit 1; }

SB="$TMP/sandbox"
WT_PATH=$(cd "$SB" && bash wt.sh add demo 2>/dev/null)
check "worktree add creates directory" test -d "$WT_PATH"
check "worktree branch checked out" bash -c "cd '$WT_PATH' && [ \"\$(git branch --show-current)\" = wt/demo ]"
check "worktree.sh works FROM INSIDE a worktree (.git-as-file)" bash -c "cd '$WT_PATH' && bash wt.sh list"
check "worktree remove" bash -c "cd '$SB' && bash wt.sh remove demo"
check_fails "worktree add without slug fails" bash -c "cd '$SB' && bash wt.sh add"

BASE_FEATURE="$TMP/base-feature"
BASE_FEATURE_REMOTE="$TMP/base-feature.git"
git init -q -b main "$BASE_FEATURE"
git init -q --bare "$BASE_FEATURE_REMOTE"
(
  cd "$BASE_FEATURE" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  git remote add origin "$BASE_FEATURE_REMOTE"
  mkdir -p scripts
  mkdir -p scripts/lib
  cp -R "$ROOT/harness/scripts/lib/." scripts/lib
  cp "$ROOT/harness/scripts/worktree.sh" scripts/worktree.sh
  printf 'worktrees:\n  dir: ../base-feature-wts\n' >config.yaml
  printf 'main\n' >main.txt
  git add -A
  git commit -qm main
  git push -q -u origin main
  git switch -q -c feature
  printf 'feature\n' >feature.txt
  git add feature.txt
  git commit -qm feature
)
BASE_FEATURE_WT=$(cd "$BASE_FEATURE" && bash scripts/worktree.sh add clean-base 2>/dev/null)
check "worktree add bases new branch on origin/main from feature branch" bash -c "
  cd '$BASE_FEATURE' &&
  [ \"\$(git merge-base wt/clean-base origin/main)\" = \"\$(git rev-parse origin/main)\" ] &&
  ! git -C '$BASE_FEATURE_WT' rev-parse --verify --quiet HEAD:feature.txt
"

NO_ORIGIN="$TMP/no-origin-main"
git init -q -b main "$NO_ORIGIN"
(
  cd "$NO_ORIGIN" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts
  mkdir -p scripts/lib
  cp -R "$ROOT/harness/scripts/lib/." scripts/lib
  cp "$ROOT/harness/scripts/worktree.sh" scripts/worktree.sh
  printf 'worktrees:\n  dir: ../no-origin-wts\n' >config.yaml
  git add -A
  git commit -qm init
)
NO_ORIGIN_HEAD=$(git -C "$NO_ORIGIN" rev-parse HEAD)
NO_ORIGIN_WT=$(cd "$NO_ORIGIN" && bash scripts/worktree.sh add no-origin 2>/dev/null)
check "worktree add falls back to HEAD without origin/main" bash -c "
  [ -d '$NO_ORIGIN_WT' ] &&
  [ \"\$(git -C '$NO_ORIGIN' rev-parse wt/no-origin)\" = '$NO_ORIGIN_HEAD' ]
"

STALE_REPO="$TMP/stale-origin-main"
STALE_REMOTE="$TMP/stale-origin-main.git"
git init -q -b main "$STALE_REPO"
git init -q --bare "$STALE_REMOTE"
(
  cd "$STALE_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  git remote add origin "$STALE_REMOTE"
  mkdir -p scripts
  mkdir -p scripts/lib
  cp -R "$ROOT/harness/scripts/lib/." scripts/lib
  cp "$ROOT/harness/scripts/worktree.sh" scripts/worktree.sh
  printf 'worktrees:\n  dir: ../stale-wts\n' >config.yaml
  printf 'base\n' >base.txt
  git add -A
  git commit -qm base
  git push -q -u origin main
  printf 'head only\n' >head-only.txt
  git add head-only.txt
  git commit -qm head-only
  git remote set-url origin "$TMP/missing-remote.git"
)
STALE_WT=$(cd "$STALE_REPO" && bash scripts/worktree.sh add stale-base 2>/dev/null)
check "worktree add uses stale origin/main when fetch fails" bash -c "
  cd '$STALE_REPO' &&
  [ \"\$(git rev-parse wt/stale-base)\" = \"\$(git rev-parse origin/main)\" ] &&
  ! git -C '$STALE_WT' rev-parse --verify --quiet HEAD:head-only.txt
"

SEED_REPO="$TMP/seed-plan"
SEED_REMOTE="$TMP/seed-plan.git"
git init -q -b main "$SEED_REPO"
git init -q --bare "$SEED_REMOTE"
(
  cd "$SEED_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  git remote add origin "$SEED_REMOTE"
  mkdir -p scripts work/seeded
  mkdir -p scripts/lib
  cp -R "$ROOT/harness/scripts/lib/." scripts/lib
  cp "$ROOT/harness/scripts/worktree.sh" scripts/worktree.sh
  printf 'worktrees:\n  dir: ../seed-wts\n' >config.yaml
  git add config.yaml scripts
  git commit -qm init
  git push -q -u origin main
  printf '# Seeded plan\n' >work/seeded/plan.md
)
SEED_WT=$(cd "$SEED_REPO" && bash scripts/worktree.sh add seeded 2>/dev/null)
check "worktree add commits plan.md and leaves worktree clean" bash -c "
  cd '$SEED_REPO' &&
  [ -n \"\$(git ls-tree -r --name-only wt/seeded -- work/seeded/plan.md)\" ] &&
  [ \"\$(git -C '$SEED_WT' status --porcelain)\" = '' ]
"
SEED_PLAN_COMMITS_BEFORE=$(git -C "$SEED_REPO" log --format=%s wt/seeded | grep -c '^Record plan for seeded$')
git -C "$SEED_REPO" worktree remove "$SEED_WT" >/dev/null
SEED_WT_RESUME=$(cd "$SEED_REPO" && bash scripts/worktree.sh add seeded 2>/dev/null)
SEED_PLAN_COMMITS_AFTER=$(git -C "$SEED_REPO" log --format=%s wt/seeded | grep -c '^Record plan for seeded$')
check "worktree add resume path does not duplicate plan commit" bash -c "
  [ -d '$SEED_WT_RESUME' ] &&
  [ '$SEED_PLAN_COMMITS_BEFORE' = 1 ] &&
  [ '$SEED_PLAN_COMMITS_AFTER' = 1 ]
"

setup_worktree_sync_fixture sync-artifacts
check_exit "worktree sync-artifacts without slug fails" 1 "usage: harness worktree sync-artifacts <slug>" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts"
mkdir -p "$SYNC_PRIMARY/work/no-wt"
check_exit "worktree sync-artifacts refuses missing worktree" 1 "no worktree for no-wt" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts no-wt"
(
  cd "$SYNC_PRIMARY" || exit 1
  git branch wt/no-primary
  git worktree add -q ../wts/no-primary wt/no-primary
)
check_exit "worktree sync-artifacts refuses missing primary work dir" 1 "primary checkout has no work/no-primary directory" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts no-primary"
check_exit "worktree sync-artifacts refuses invocation from unit worktree" 1 "sync-artifacts must run from the primary checkout" bash -c "cd '$SYNC_WORKTREE' && bash scripts/worktree.sh sync-artifacts demo"

mkdir -p "$SYNC_WORKTREE/work/demo/sub"
printf 'worktree-side\n' >"$SYNC_WORKTREE/work/demo/sub/worktree-side.md"
check_exit "worktree sync-artifacts copies primary artifacts" 0 "" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts demo"
sync_tree="$TMP/sync-artifacts-tree.out"
git -C "$SYNC_PRIMARY" -c core.quotePath=false ls-tree -r --name-only wt/demo -- work/demo >"$sync_tree"
check "worktree sync-artifacts records handoff notes followup and codex review" bash -c "
  grep -Fx work/demo/handoff.md '$sync_tree' &&
  grep -Fx work/demo/notes.md '$sync_tree' &&
  grep -Fx work/demo/followup-1.md '$sync_tree' &&
  grep -Fx work/demo/codex-review.md '$sync_tree'
"
check "worktree sync-artifacts commits non-ASCII artifact filename" grep -Fx "work/demo/résumé.md" "$sync_tree"
check "worktree sync-artifacts preserves worktree plan sentinels" grep -Fx "Code-review verdict: APPROVE" "$SYNC_WORKTREE/work/demo/plan.md"
check "worktree sync-artifacts excludes dotfiles and subdirectories" bash -c "
  ! grep -Fx work/demo/.codex-review.tmpAB '$sync_tree' &&
  ! grep -Fx work/demo/sub/x.md '$sync_tree' &&
  ! grep -Fx work/demo/.DS_Store '$sync_tree'
"
check "worktree sync-artifacts keeps ignored primary stray absent after successful sync" bash -c "
  ! grep -Fx work/demo/scratch.bin '$sync_tree'
"
check "worktree sync-artifacts deliberately commits existing worktree-side unit files" grep -Fx work/demo/sub/worktree-side.md "$sync_tree"
check "worktree sync-artifacts does not materialize symlink targets" bash -c "
  ! grep -Fx work/demo/leak.md '$sync_tree' &&
  ! git -C '$SYNC_PRIMARY' grep -q 'external secret' wt/demo -- work/demo
"
check "worktree sync-artifacts leaves worktree clean" bash -c "[ \"\$(git -C '$SYNC_WORKTREE' status --porcelain)\" = '' ]"
sync_commits_before=$(git -C "$SYNC_PRIMARY" log --format=%s wt/demo | grep -c '^Record artifacts for demo$')
check_exit "worktree sync-artifacts idempotent no-op exits zero" 0 "" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts demo"
sync_commits_after=$(git -C "$SYNC_PRIMARY" log --format=%s wt/demo | grep -c '^Record artifacts for demo$')
check "worktree sync-artifacts no-op makes no extra commit" bash -c "[ '$sync_commits_before' = 1 ] && [ '$sync_commits_after' = 1 ]"
printf 'notes v2\n' >"$SYNC_PRIMARY/work/demo/notes.md"
check_exit "worktree sync-artifacts refreshes changed artifact" 0 "" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts demo"
check "worktree sync-artifacts copied refreshed notes" bash -c "[ \"\$(cat '$SYNC_WORKTREE/work/demo/notes.md')\" = 'notes v2' ]"

setup_worktree_sync_fixture sync-plan-pending
printf 'Codex-review verdict: APPROVE\n' >>"$SYNC_WORKTREE/work/demo/plan.md"
check_exit "worktree sync-artifacts leaves pending worktree plan edit uncommitted" 0 "" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts demo"
check "worktree sync-artifacts keeps pending plan edit in worktree" grep -Fx "Codex-review verdict: APPROVE" "$SYNC_WORKTREE/work/demo/plan.md"
check "worktree sync-artifacts artifact commit excludes pending plan edit" bash -c "
  ! git -C '$SYNC_PRIMARY' show wt/demo:work/demo/plan.md | grep -Fx 'Codex-review verdict: APPROVE' &&
  git -C '$SYNC_WORKTREE' status --porcelain | grep -Fx ' M work/demo/plan.md'
"

setup_worktree_sync_fixture sync-unrelated-staged
printf 'staged unrelated\n' >"$SYNC_WORKTREE/AGENTS.md"
git -C "$SYNC_WORKTREE" add AGENTS.md
check_exit "worktree sync-artifacts ignores unrelated staged files" 0 "" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts demo"
check "worktree sync-artifacts commit excludes unrelated staged file" bash -c "
  ! git -C '$SYNC_PRIMARY' ls-tree -r --name-only wt/demo -- AGENTS.md | grep -q . &&
  git -C '$SYNC_WORKTREE' status --porcelain | grep -Fx 'A  AGENTS.md'
"

# Pins the scoped `git add -- work/<slug>`: `git add -A` would stage this edit as a
# side effect of a bookkeeping command, changing what a later worktree commit picks up.
setup_worktree_sync_fixture sync-unrelated-unstaged
printf '# unstaged unrelated edit\n' >>"$SYNC_WORKTREE/config.yaml"
check_exit "worktree sync-artifacts leaves unrelated unstaged edit alone" 0 "" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts demo"
check "worktree sync-artifacts does not stage unrelated worktree edit" bash -c "
  git -C '$SYNC_WORKTREE' status --porcelain | grep -Fx ' M config.yaml'
"

# Pins the commit guard against `|| true`: a real commit failure must propagate, not be
# swallowed. Hooks live in the common dir, so this fires for the linked worktree too.
setup_worktree_sync_fixture sync-commit-failure
cat >"$SYNC_PRIMARY/.git/hooks/pre-commit" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod +x "$SYNC_PRIMARY/.git/hooks/pre-commit"
check_fails "worktree sync-artifacts propagates a failed artifact commit" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts demo"
rm -f "$SYNC_PRIMARY/.git/hooks/pre-commit"

setup_worktree_sync_fixture sync-primary-non-main
git -C "$SYNC_PRIMARY" checkout -q -b owner-fix
check_exit "worktree sync-artifacts accepts primary checkout on non-main branch" 0 "" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts demo"
check "worktree sync-artifacts synced from non-main primary checkout" bash -c "
  git -C '$SYNC_PRIMARY' ls-tree -r --name-only wt/demo -- work/demo/handoff.md | grep -Fx work/demo/handoff.md
"

setup_worktree_sync_fixture sync-wrong-branch
(
  cd "$SYNC_PRIMARY" || exit 1
  git worktree remove "$SYNC_WORKTREE" >/dev/null
  git branch wt/other
  git worktree add -q "$SYNC_WORKTREE" wt/other
  git -C "$SYNC_WORKTREE" config user.email tester@example.com
  git -C "$SYNC_WORKTREE" config user.name Tester
) || { echo "FAIL: sync wrong-branch setup"; exit 1; }
check_exit "worktree sync-artifacts refuses expected path on wrong branch" 1 "no worktree for demo" bash -c "cd '$SYNC_PRIMARY' && bash scripts/worktree.sh sync-artifacts demo"
check "worktree sync-artifacts wrong branch receives no artifact commit" bash -c "
  [ -z \"\$(git -C '$SYNC_PRIMARY' log --format=%s wt/other | grep '^Record artifacts for demo$')\" ] &&
  ! git -C '$SYNC_PRIMARY' ls-tree -r --name-only wt/other -- work/demo/handoff.md | grep -q .
"

# --- gate.sh tool visibility and required-tool preflight
setup_gate_fixture gate-pythonpath-cygpath
(
  cd "$GATE_REPO" || exit 1
  mkdir -p src scripts/gate.d
  printf 'placeholder\n' >src/.keep
  cat >"$GATE_BIN/cygpath" <<'EOF'
#!/usr/bin/env bash
printf 'CYGPATH_%s_%s\n' "$1" "${!#}"
EOF
  chmod +x "$GATE_BIN/cygpath"
  cat >scripts/gate.d/check-pythonpath.sh <<'EOF'
#!/usr/bin/env bash
[[ "${PYTHONPATH:-}" == "$EXPECTED_PYTHONPATH" ]] || {
  echo "unexpected PYTHONPATH: ${PYTHONPATH:-}" >&2
  exit 1
}
EOF
  git add -A
  git commit -qm pythonpath-cygpath
)
GATE_EXPECTED_ROOT=$(git -C "$GATE_REPO" rev-parse --show-toplevel)
check "gate converts a preset POSIX PYTHONPATH to a Windows list" bash -c "cd '$GATE_REPO' && EXPECTED_PYTHONPATH='CYGPATH_-w_$GATE_EXPECTED_ROOT/src;CYGPATH_-wp_/preset/posix/path' PYTHONPATH=/preset/posix/path PATH='$GATE_BIN' bash scripts/gate.sh"
check "gate preserves a preset Windows PYTHONPATH list" bash -c "cd '$GATE_REPO' && EXPECTED_PYTHONPATH='CYGPATH_-w_$GATE_EXPECTED_ROOT/src;C:\preset;D:\other' PYTHONPATH='C:\preset;D:\other' PATH='$GATE_BIN' bash scripts/gate.sh"
check "gate preserves a preset Windows drive-letter PYTHONPATH" bash -c "cd '$GATE_REPO' && EXPECTED_PYTHONPATH='CYGPATH_-w_$GATE_EXPECTED_ROOT/src;C:\preset' PYTHONPATH='C:\preset' PATH='$GATE_BIN' bash scripts/gate.sh"
check "gate omits the PYTHONPATH delimiter without a preset" bash -c "cd '$GATE_REPO' && unset PYTHONPATH && EXPECTED_PYTHONPATH='CYGPATH_-w_$GATE_EXPECTED_ROOT/src' PATH='$GATE_BIN' bash scripts/gate.sh"

setup_gate_fixture gate-pythonpath-src
(
  cd "$GATE_REPO" || exit 1
  mkdir -p src scripts/gate.d
  printf 'placeholder\n' >src/.keep
  cat >scripts/gate.d/check-pythonpath.sh <<'EOF'
#!/usr/bin/env bash
root=$(git rev-parse --show-toplevel)
if [[ -n "${EXPECTED_PYTHONPATH:-}" && "${PYTHONPATH:-}" != "$EXPECTED_PYTHONPATH" ]]; then
  echo "unexpected PYTHONPATH: ${PYTHONPATH:-}" >&2
  exit 1
fi
case ":${PYTHONPATH:-}:" in
  *":$root/src:"*) exit 0 ;;
  *) echo "PYTHONPATH missing repo src: ${PYTHONPATH:-}" >&2; exit 1 ;;
esac
EOF
  git add -A
  git commit -qm pythonpath-src
)
GATE_EXPECTED_ROOT=$(git -C "$GATE_REPO" rev-parse --show-toplevel)
check "gate exports repo src on PYTHONPATH for hooks when src exists" bash -c "cd '$GATE_REPO' && PATH='$GATE_BIN' bash scripts/gate.sh"
check "gate prepends repo src to a preset POSIX PYTHONPATH" bash -c "cd '$GATE_REPO' && EXPECTED_PYTHONPATH='$GATE_EXPECTED_ROOT/src:/keep/me' PYTHONPATH=/keep/me PATH='$GATE_BIN' bash scripts/gate.sh"

setup_gate_fixture gate-pythonpath-nosrc
(
  cd "$GATE_REPO" || exit 1
  mkdir -p scripts/gate.d
  cat >scripts/gate.d/check-nopythonpath.sh <<'EOF'
#!/usr/bin/env bash
root=$(git rev-parse --show-toplevel)
case ":${PYTHONPATH:-}:" in
  *":$root/src:"*) echo "unexpected src on PYTHONPATH: ${PYTHONPATH:-}" >&2; exit 1 ;;
  *) exit 0 ;;
esac
EOF
  git add -A
  git commit -qm no-src
)
check "gate leaves PYTHONPATH untouched without src" bash -c "cd '$GATE_REPO' && PATH='$GATE_BIN' bash scripts/gate.sh"

setup_gate_fixture gate-node-missing
(
  cd "$GATE_REPO" || exit 1
  printf '{"scripts":{"lint":"true"}}\n' >package.json
  git add package.json
  git commit -qm node-marker
)
check "gate reports skipped node when package.json exists and node is missing" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); grep -Fq '⊘ skipped: node (not installed)' <<<\"\$out\""

setup_gate_fixture gate-all-skips
(
  cd "$GATE_REPO" || exit 1
  mkdir -p tests
  printf '{"scripts":{"lint":"true"}}\n' >package.json
  printf '[project]\nname = "fixture"\n' >pyproject.toml
  printf 'fn main() {}\n' >Cargo.toml
  printf 'module example.com/fixture\n' >go.mod
  printf 'def test_fixture():\n    assert True\n' >tests/test_fixture.py
  printf '#!/usr/bin/env bash\ntrue\n' >script.sh
  git add -A
  git commit -qm all-markers
)
check "gate reports skipped lines for every missing guarded tool" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); for tool in node ruff pytest shellcheck cargo go; do grep -Fq \"⊘ skipped: \$tool (not installed)\" <<<\"\$out\" || exit 1; done"

setup_gate_fixture gate-shell-only
(
  cd "$GATE_REPO" || exit 1
  printf '#!/usr/bin/env bash\ntrue\n' >script.sh
  git add script.sh
  git commit -qm shell-only
)
check "gate does not report absent cargo go or node in shell-only repo" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); ! grep -Eq 'skipped: (cargo|go|node)' <<<\"\$out\""

setup_gate_fixture gate-python-no-tests
(
  cd "$GATE_REPO" || exit 1
  printf '[project]\nname = "fixture"\n' >pyproject.toml
  git add pyproject.toml
  git commit -qm python-no-tests
)
check "gate does not report skipped pytest when no tests match" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); grep -Fq '⊘ skipped: ruff (not installed)' <<<\"\$out\" && ! grep -Fq 'skipped: pytest' <<<\"\$out\""

setup_gate_fixture gate-node-runs
write_fake_tool "$GATE_BIN/node"
write_fake_tool "$GATE_BIN/npm"
(
  cd "$GATE_REPO" || exit 1
  printf '{"scripts":{"lint":"true"}}\n' >package.json
  git add package.json
  git commit -qm node-runs
)
check "gate does not report skipped node when node check runs" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); grep -Fq '▶ npm run --silent lint' <<<\"\$out\" && ! grep -Fq 'skipped: node' <<<\"\$out\""

setup_gate_fixture gate-tsc-fallback
write_fake_node "$GATE_BIN/node"
write_fake_tool "$GATE_BIN/npm"
write_fake_tool "$GATE_BIN/npx"
(
  cd "$GATE_REPO" || exit 1
  printf '{"scripts":{"lint":"true"}}\n' >package.json
  printf '{}\n' >tsconfig.json
  git add package.json tsconfig.json
  git commit -qm tsc-fallback
)
check "gate runs tsc --noEmit when TS project has no typecheck script" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); grep -Fq '▶ npx --no-install tsc --noEmit' <<<\"\$out\" && ! grep -Fq 'skipped: tsc' <<<\"\$out\""

setup_gate_fixture gate-tsc-has-script
write_fake_node "$GATE_BIN/node"
write_fake_tool "$GATE_BIN/npm"
write_fake_tool "$GATE_BIN/npx"
(
  cd "$GATE_REPO" || exit 1
  printf '{"scripts":{"typecheck":"tsc --noEmit"}}\n' >package.json
  printf '{}\n' >tsconfig.json
  git add package.json tsconfig.json
  git commit -qm tsc-has-script
)
check "gate does not add tsc fallback when a typecheck script exists" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); grep -Fq '▶ npm run --silent typecheck' <<<\"\$out\" && ! grep -Fq 'tsc --noEmit' <<<\"\$out\" && ! grep -Fq 'skipped: tsc' <<<\"\$out\""

setup_gate_fixture gate-tsc-missing
write_fake_node "$GATE_BIN/node"
write_fake_tool "$GATE_BIN/npm"
(
  cd "$GATE_REPO" || exit 1
  printf '{"scripts":{"lint":"true"}}\n' >package.json
  printf '{}\n' >tsconfig.json
  git add package.json tsconfig.json
  git commit -qm tsc-missing
)
check "gate reports skipped tsc when TS project has no typecheck script and tsc is absent" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); grep -Fq '⊘ skipped: tsc (not installed)' <<<\"\$out\""

setup_gate_fixture gate-required-present
write_fake_tool "$GATE_BIN/fixturetool"
check "gate required tool passes when fake executable is on PATH" bash -c "cd '$GATE_REPO' && GATE_REQUIRED_TOOLS=fixturetool PATH='$GATE_BIN' bash scripts/gate.sh"

setup_gate_fixture gate-required-missing
check "gate required tool fails and names missing executable" bash -c "cd '$GATE_REPO' && out=\$(GATE_REQUIRED_TOOLS=fixturetool PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); status=\$?; [[ \"\$status\" -ne 0 ]] && grep -Fq 'fixturetool' <<<\"\$out\""

setup_gate_fixture gate-required-two-missing
check "gate required tool preflight reports every missing executable" bash -c "cd '$GATE_REPO' && out=\$(GATE_REQUIRED_TOOLS=one:two PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); status=\$?; [[ \"\$status\" -ne 0 ]] && grep -Fq 'one' <<<\"\$out\" && grep -Fq 'two' <<<\"\$out\""

setup_gate_fixture gate-required-no-run-lines
write_fake_tool "$GATE_BIN/node"
write_fake_tool "$GATE_BIN/npm"
(
  cd "$GATE_REPO" || exit 1
  printf '{"scripts":{"lint":"true"}}\n' >package.json
  git add package.json
  git commit -qm node-marker
)
check "gate required tool preflight aborts before stack checks" bash -c "cd '$GATE_REPO' && out=\$(GATE_REQUIRED_TOOLS=missingtool PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); status=\$?; [[ \"\$status\" -ne 0 ]] && ! grep -Fq '▶' <<<\"\$out\""

setup_gate_fixture gate-no-config
check "gate runs without config.yaml or GATE_REQUIRED_TOOLS" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); status=\$?; [[ \"\$status\" -eq 0 ]] && ! grep -Fq 'config.yaml' <<<\"\$out\""

setup_gate_fixture gate-env-overrides-config
write_fake_tool "$GATE_BIN/presenttool"
(
  cd "$GATE_REPO" || exit 1
  printf 'gate:\n  required_tools: missing_from_config\n' >config.yaml
  git add config.yaml
  git commit -qm config
)
check "gate uses GATE_REQUIRED_TOOLS instead of config required_tools" bash -c "cd '$GATE_REPO' && GATE_REQUIRED_TOOLS=presenttool PATH='$GATE_BIN' bash scripts/gate.sh"

setup_gate_fixture gate-config-required
(
  cd "$GATE_REPO" || exit 1
  printf 'gate:\n  required_tools: configtool\n' >config.yaml
  git add config.yaml
  git commit -qm config
)
check "gate reads required_tools from config.yaml" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); status=\$?; [[ \"\$status\" -ne 0 ]] && grep -Fq 'configtool' <<<\"\$out\""

setup_gate_fixture gate-commented-required
(
  cd "$GATE_REPO" || exit 1
  printf 'gate:\n  command: scripts/gate.sh\n  # required_tools: shellcheck\n' >config.yaml
  git add config.yaml
  git commit -qm config
)
check "gate ignores commented-out required_tools" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); status=\$?; [[ \"\$status\" -eq 0 ]] && ! grep -Fq 'missing required tool' <<<\"\$out\""

setup_gate_fixture gate-unrelated-required
(
  cd "$GATE_REPO" || exit 1
  printf 'gate:\n  command: scripts/gate.sh\nother:\n  required_tools: should_not_apply\n' >config.yaml
  git add config.yaml
  git commit -qm config
)
check "gate ignores required_tools outside gate section" bash -c "cd '$GATE_REPO' && out=\$(PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); status=\$?; [[ \"\$status\" -eq 0 ]] && ! grep -Fq 'should_not_apply' <<<\"\$out\""

setup_gate_fixture gate-empty-env-overrides-config
(
  cd "$GATE_REPO" || exit 1
  printf 'gate:\n  required_tools: shellcheck\n' >config.yaml
  git add config.yaml
  git commit -qm config
)
check "gate treats empty GATE_REQUIRED_TOOLS as no required tools" bash -c "cd '$GATE_REPO' && out=\$(GATE_REQUIRED_TOOLS= PATH='$GATE_BIN' bash scripts/gate.sh 2>&1); status=\$?; [[ \"\$status\" -eq 0 ]] && ! grep -Fq 'missing required tool' <<<\"\$out\""

# shellcheck disable=SC2317,SC2329 # Invoked indirectly by check in a child bash.
agent_leftovers_case() {
  setup_agent_exec_fixture "leftovers-$1" "$1"
  local before status=0
  before=$(git -C "$AGENT_WORKTREE" rev-parse HEAD)
  if [[ "$1" == registry-work ]]; then
    mkdir -p "$HARNESS_HOME/projects/leftovers"
    printf 'root=%s\nsubdir=\n' "$AGENT_PRIMARY" >"$HARNESS_HOME/projects/leftovers/project"
    cp "$AGENT_PRIMARY/config.yaml" "$HARNESS_HOME/projects/leftovers/config.yaml"
  fi
  (cd "$AGENT_PRIMARY" && bash scripts/agent-exec.sh "$AGENT_WORKTREE" "$AGENT_HANDOFF") || status=$?
  case "$1" in
    failing)
      [[ $status == 7 && $(git -C "$AGENT_WORKTREE" rev-parse HEAD) == "$before" && -f "$AGENT_WORKTREE/agent-result.txt" ]] ;;
    work-only)
      [[ $status == 0 && $(git -C "$AGENT_WORKTREE" rev-parse HEAD) == "$before" && $(git -C "$AGENT_WORKTREE" status --porcelain) == '?? work/' ]] ;;
    *)
      [[ $status == 0 && $(git -C "$AGENT_WORKTREE" rev-list --count "$before..HEAD") == 1 ]] || return 1
      [[ $(git -C "$AGENT_WORKTREE" log -1 --format=%s) == 'Implementer changes for wt/demo' ]] || return 1
      case "$1" in
        all-changes)
          [[ -z $(git -C "$AGENT_WORKTREE" status --porcelain) ]] || return 1
          git -C "$AGENT_WORKTREE" show --no-renames --name-status --format= HEAD >"$TMP/changes"
          grep -qx $'A\tnew.txt' "$TMP/changes" && grep -qx $'D\told.txt' "$TMP/changes" && grep -qx $'M\tbase.txt' "$TMP/changes" ;;
        work-code)
          [[ $(git -C "$AGENT_WORKTREE" status --porcelain) == '?? work/' && -z $(git -C "$AGENT_WORKTREE" ls-tree -r --name-only HEAD -- work) && $(git -C "$AGENT_WORKTREE" show HEAD:base.txt) == code ]] ;;
        registry-work)
          [[ -z $(git -C "$AGENT_WORKTREE" status --porcelain) && $(git -C "$AGENT_WORKTREE" show HEAD:work/other/file.txt) == artifact ]] ;;
      esac ;;
  esac
}
export -f setup_agent_exec_fixture agent_leftovers_case
export ROOT TMP
check 'agent-exec auto-commits additions modifications and deletions' bash -e -c 'agent_leftovers_case all-changes'
check 'agent-exec repo mode excludes work artifacts' bash -e -c 'agent_leftovers_case work-code'
check 'agent-exec work-only dispatch makes no commit' bash -e -c 'agent_leftovers_case work-only'
check 'agent-exec registry mode commits project work files' bash -e -c 'agent_leftovers_case registry-work'
check 'agent-exec failed dispatch commits nothing' bash -e -c 'agent_leftovers_case failing'

# shellcheck disable=SC2317,SC2329,SC2016 # Child bash invokes the case; fixture expands positional arguments later.
gate_working_tree_case() {
  setup_gate_fixture "lint-$1"
  ln -s "$(command -v shellcheck)" "$GATE_BIN/shellcheck"
  printf '#!/usr/bin/env bash\necho old\n' >"$GATE_REPO/old.sh"
  git -C "$GATE_REPO" add old.sh
  git -C "$GATE_REPO" commit -qm old
  case "$1" in
    deleted) rm "$GATE_REPO/old.sh" ;;
    untracked) printf '#!/usr/bin/env bash\nrm $1\n' >"$GATE_REPO/bad.sh" ;;
    ignored)
      printf 'bad.sh\n' >"$GATE_REPO/.gitignore"
      printf '#!/usr/bin/env bash\nrm $1\n' >"$GATE_REPO/bad.sh" ;;
  esac
  local out status=0
  out=$(cd "$GATE_REPO" && PATH="$GATE_BIN" bash scripts/gate.sh 2>&1) || status=$?
  if [[ "$1" == untracked ]]; then
    [[ $status == 1 && "$out" == *bad.sh* ]]
  else
    [[ $status == 0 && "$out" != *bad.sh* ]]
  fi
}
export -f setup_gate_fixture gate_working_tree_case
check 'gate skips deleted tracked scripts' bash -e -c 'gate_working_tree_case deleted'
check 'gate checks untracked scripts' bash -e -c 'gate_working_tree_case untracked'
check 'gate skips ignored scripts' bash -e -c 'gate_working_tree_case ignored'

# --- agent-exec.sh argument validation
check_fails "agent-exec rejects missing handoff" bash harness/scripts/agent-exec.sh /tmp nonexistent-handoff.md

setup_agent_exec_fixture agent-commit commit
agent_commit_before=$(git -C "$AGENT_WORKTREE" rev-parse HEAD)
check_exit "agent-exec exits 0 when implementer commits" 0 "" bash -c "cd '$AGENT_PRIMARY' && bash scripts/agent-exec.sh '$AGENT_WORKTREE' '$AGENT_HANDOFF'"

check "agent-exec adds no extra implementer commit" test "$(git -C "$AGENT_WORKTREE" rev-list --count "$agent_commit_before..HEAD")" = 1

setup_agent_exec_fixture agent-relative-worktree commit
check_exit "agent-exec exits 0 with relative worktree path when implementer commits" 0 "" bash -c "cd '$AGENT_PRIMARY' && bash scripts/agent-exec.sh '../wts/demo-wt' '$AGENT_HANDOFF'"

setup_agent_exec_fixture agent-cd-elsewhere-commit cd-elsewhere-commit
check_exit "agent-exec exits 0 when implementer cd's elsewhere then commits" 0 "" bash -c "cd '$AGENT_PRIMARY' && bash scripts/agent-exec.sh '$AGENT_WORKTREE' '$AGENT_HANDOFF'"

setup_agent_exec_fixture agent-dirty dirty
check_exit "agent-exec exits 0 when implementer leaves uncommitted changes" 0 "" bash -c "cd '$AGENT_PRIMARY' && bash scripts/agent-exec.sh '$AGENT_WORKTREE' '$AGENT_HANDOFF'"

setup_agent_exec_fixture agent-predirty-clean predirty-clean
check_exit "agent-exec exits 0 when dirty redispatch cleans tree without commit" 0 "" bash -c "cd '$AGENT_PRIMARY' && bash scripts/agent-exec.sh '$AGENT_WORKTREE' '$AGENT_HANDOFF'"

setup_agent_exec_fixture agent-nothing nothing
check_exit "agent-exec exits non-zero when implementer produces nothing" 1 "no new commit" bash -c "cd '$AGENT_PRIMARY' && bash scripts/agent-exec.sh '$AGENT_WORKTREE' '$AGENT_HANDOFF'"
agent_noop_before=$(git -C "$AGENT_WORKTREE" rev-parse HEAD)
check_exit "agent-exec --allow-noop accepts a followup that changes nothing" 0 "made no changes" bash -c "cd '$AGENT_PRIMARY' && bash scripts/agent-exec.sh '$AGENT_WORKTREE' '$AGENT_HANDOFF' --allow-noop"
check "agent-exec allow-noop makes no commit" test "$(git -C "$AGENT_WORKTREE" rev-parse HEAD)" = "$agent_noop_before"
check_exit "agent-exec rejects an unknown third argument" 1 "usage: harness agent-exec" bash -c "cd '$AGENT_PRIMARY' && bash scripts/agent-exec.sh '$AGENT_WORKTREE' '$AGENT_HANDOFF' --bogus"

# --- opt-in notebook cleanliness hook
NB_REPO="$TMP/notebook-clean"
git init -q -b main "$NB_REPO"
(
  cd "$NB_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts/gate.d notebooks/cb
  cp "$ROOT/harness/examples/gate.d/nb-clean.sh" scripts/gate.d/nb-clean.sh
  cat >notebooks/cb/dirty.ipynb <<'EOF'
{
 "cells": [
  {
   "cell_type": "code",
   "execution_count": 7,
   "metadata": {},
   "outputs": [
    {
     "name": "stdout",
     "output_type": "stream",
     "text": ["trained\n"]
    }
   ],
   "source": ["print('trained')\n"]
  }
 ],
 "metadata": {},
 "nbformat": 4,
 "nbformat_minor": 5
}
EOF
  cat >notebooks/cb/clean.ipynb <<'EOF'
{
 "cells": [
  {
   "cell_type": "code",
   "execution_count": null,
   "metadata": {},
   "outputs": [],
   "source": ["print('clean')\n"]
  }
 ],
 "metadata": {},
 "nbformat": 4,
 "nbformat_minor": 5
}
EOF
  git add -A
  git commit -qm notebooks
)
check_fails "notebook hook flags dirty tracked notebook" bash -c "cd '$NB_REPO' && bash scripts/gate.d/nb-clean.sh"
cp "$NB_REPO/notebooks/cb/clean.ipynb" "$NB_REPO/notebooks/cb/dirty.ipynb"
check "notebook hook passes cleaned tracked notebook" bash -c "cd '$NB_REPO' && bash scripts/gate.d/nb-clean.sh"

# --- opt-in data-science hygiene hook
DS_REPO="$TMP/ds-hygiene"
git init -q -b main "$DS_REPO"
(
  cd "$DS_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts/gate.d data src tests/fixtures
  cp "$ROOT/harness/examples/gate.d/ds-hygiene.sh" scripts/gate.d/ds-hygiene.sh
  printf '01234567890123456789\n' >data/too-big.parquet
  printf '01234567890123456789\n' >tests/fixtures/allowed.csv
  printf 'DATA_ROOT = "/Users/someone/data"\n' >src/user_path.py
  printf "DATA_ROOT = 'C:\\\\data'\n" >src/windows_path.py
  git add -A
  git commit -qm ds-hygiene
)
check_exit "ds hygiene hook flags oversized tracked artifact" 1 "data/too-big.parquet" bash -c "cd '$DS_REPO' && DS_DATA_MAX_BYTES=10 bash scripts/gate.d/ds-hygiene.sh"
check "ds hygiene hook exempts default allowed directory" bash -c "cd '$DS_REPO' && out=\$(DS_DATA_MAX_BYTES=10 bash scripts/gate.d/ds-hygiene.sh 2>&1); ! grep -q allowed.csv <<<\"\$out\""
check_exit "ds hygiene hook treats empty allow dirs as no allowed dirs" 1 "tests/fixtures/allowed.csv" bash -c "cd '$DS_REPO' && DS_DATA_MAX_BYTES=10 DS_DATA_ALLOW_DIRS='' bash scripts/gate.d/ds-hygiene.sh"
check_exit "ds hygiene hook flags Unix local path in Python" 1 "src/user_path.py" bash -c "cd '$DS_REPO' && DS_DATA_MAX_BYTES=1000 bash scripts/gate.d/ds-hygiene.sh"
check_exit "ds hygiene hook flags Windows local path in Python" 1 "src/windows_path.py" bash -c "cd '$DS_REPO' && DS_DATA_MAX_BYTES=1000 bash scripts/gate.d/ds-hygiene.sh"
check_exit "ds hygiene hook still flags artifact when path scan is disabled" 1 "data/too-big.parquet" bash -c "cd '$DS_REPO' && DS_DATA_MAX_BYTES=10 DS_PATH_SCAN='' bash scripts/gate.d/ds-hygiene.sh"
check_exit "ds hygiene hook still flags local path when artifact scan is disabled" 1 "src/user_path.py" bash -c "cd '$DS_REPO' && DS_DATA_MAX_BYTES='' bash scripts/gate.d/ds-hygiene.sh"

DS_ARTIFACT_ONLY_REPO="$TMP/ds-hygiene-artifact-only"
git init -q -b main "$DS_ARTIFACT_ONLY_REPO"
(
  cd "$DS_ARTIFACT_ONLY_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts/gate.d data src
  cp "$ROOT/harness/examples/gate.d/ds-hygiene.sh" scripts/gate.d/ds-hygiene.sh
  printf '01234567890123456789\n' >data/too-big.parquet
  printf 'DATA_ROOT = "relative/data"\n' >src/clean.py
  git add -A
  git commit -qm ds-hygiene-artifact-only
)
check "ds hygiene hook disables artifact scan independently" bash -c "cd '$DS_ARTIFACT_ONLY_REPO' && out=\$(DS_DATA_MAX_BYTES='' bash scripts/gate.d/ds-hygiene.sh 2>&1); status=\$?; [[ \"\$status\" -eq 0 ]] && [[ -z \"\$out\" ]]"

DS_BOTH_FAIL_REPO="$TMP/ds-hygiene-both-fail"
git init -q -b main "$DS_BOTH_FAIL_REPO"
(
  cd "$DS_BOTH_FAIL_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts/gate.d data src
  cp "$ROOT/harness/examples/gate.d/ds-hygiene.sh" scripts/gate.d/ds-hygiene.sh
  printf '01234567890123456789\n' >data/both.parquet
  printf 'DATA_ROOT = "/Users/someone/data"\n' >src/both_path.py
  git add -A
  git commit -qm ds-hygiene-both-fail
)
check "ds hygiene hook reports artifact and local path together" bash -c "cd '$DS_BOTH_FAIL_REPO' && out=\$(DS_DATA_MAX_BYTES=10 bash scripts/gate.d/ds-hygiene.sh 2>&1 >/dev/null); status=\$?; [[ \"\$status\" -eq 1 ]] && grep -Fq data/both.parquet <<<\"\$out\" && grep -Fq src/both_path.py <<<\"\$out\""

DS_CLEAN_REPO="$TMP/ds-hygiene-clean"
git init -q -b main "$DS_CLEAN_REPO"
(
  cd "$DS_CLEAN_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts/gate.d data src tests/fixtures
  cp "$ROOT/harness/examples/gate.d/ds-hygiene.sh" scripts/gate.d/ds-hygiene.sh
  printf 'small\n' >tests/fixtures/small.csv
  printf '0123456789' >data/exact.npy
  printf 'DATA_ROOT = "relative/data"\n' >src/clean.py
  git add -A
  git commit -qm ds-hygiene-clean
)
check "ds hygiene hook passes clean fixture" bash -c "cd '$DS_CLEAN_REPO' && DS_DATA_MAX_BYTES=10 bash scripts/gate.d/ds-hygiene.sh"

DS_PATH_ONLY_REPO="$TMP/ds-hygiene-path-only"
git init -q -b main "$DS_PATH_ONLY_REPO"
(
  cd "$DS_PATH_ONLY_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts/gate.d src
  cp "$ROOT/harness/examples/gate.d/ds-hygiene.sh" scripts/gate.d/ds-hygiene.sh
  printf 'DATA_ROOT = "/home/someone/data"\n' >src/path.py
  git add -A
  git commit -qm ds-hygiene-path-only
)
check "ds hygiene hook disables path scan independently" bash -c "cd '$DS_PATH_ONLY_REPO' && DS_PATH_SCAN='' bash scripts/gate.d/ds-hygiene.sh"

DS_DELETED_REPO="$TMP/ds-hygiene-deleted"
git init -q -b main "$DS_DELETED_REPO"
(
  cd "$DS_DELETED_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts/gate.d data
  cp "$ROOT/harness/examples/gate.d/ds-hygiene.sh" scripts/gate.d/ds-hygiene.sh
  printf '01234567890123456789\n' >data/deleted.parquet
  git add -A
  git commit -qm ds-hygiene-deleted
  rm data/deleted.parquet
)
check "ds hygiene hook skips deleted tracked artifact without stderr" bash -c "cd '$DS_DELETED_REPO' && out=\$(DS_DATA_MAX_BYTES=10 bash scripts/gate.d/ds-hygiene.sh 2>&1 >/dev/null); status=\$?; [[ \"\$status\" -eq 0 ]] && [[ -z \"\$out\" ]]"

DS_ALLOW_LIST_REPO="$TMP/ds-hygiene-allow-list"
git init -q -b main "$DS_ALLOW_LIST_REPO"
(
  cd "$DS_ALLOW_LIST_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts/gate.d tests/fixtures data/samples
  cp "$ROOT/harness/examples/gate.d/ds-hygiene.sh" scripts/gate.d/ds-hygiene.sh
  printf '01234567890123456789\n' >tests/fixtures/allowed.csv
  printf '01234567890123456789\n' >data/samples/allowed.csv
  git add -A
  git commit -qm ds-hygiene-allow-list
)
check "ds hygiene hook honours colon-separated allow dirs" bash -c "cd '$DS_ALLOW_LIST_REPO' && DS_DATA_MAX_BYTES=10 DS_DATA_ALLOW_DIRS=tests/fixtures:data/samples bash scripts/gate.d/ds-hygiene.sh"

DS_EMPTY_PREFIX_REPO="$TMP/ds-hygiene-empty-prefix"
git init -q -b main "$DS_EMPTY_PREFIX_REPO"
(
  cd "$DS_EMPTY_PREFIX_REPO" || exit 1
  git config user.email tester@example.com
  git config user.name Tester
  mkdir -p scripts/gate.d data/samples data/raw
  cp "$ROOT/harness/examples/gate.d/ds-hygiene.sh" scripts/gate.d/ds-hygiene.sh
  printf 'small\n' >data/samples/allowed.csv
  printf '01234567890123456789\n' >data/raw/outside.csv
  git add -A
  git commit -qm ds-hygiene-empty-prefix
)
check_exit "ds hygiene hook ignores empty allow-dir prefix" 1 "data/raw/outside.csv" bash -c "cd '$DS_EMPTY_PREFIX_REPO' && DS_DATA_MAX_BYTES=10 DS_DATA_ALLOW_DIRS=':data/samples' bash scripts/gate.d/ds-hygiene.sh"

# --- fan-exec.sh dispatch/adopt in a hermetic repo with a canned implementer
setup_fan_fixture fan-basic
fan_manifest="$TMP/fan-manifest.out"
check "fan dispatch manifest lists only gate passers" bash -c "
  cd '$FAN_PRIMARY' &&
  bash scripts/fan-exec.sh dispatch demo '$FAN_HANDOFF' 3 >'$fan_manifest' &&
  diff -u <(printf 'wt/demo-fan-2\nwt/demo-fan-3\n') '$fan_manifest'
"
check "fan adopt repoints canonical branch and cleans samples" bash -c "
  cd '$FAN_PRIMARY' &&
  bash scripts/fan-exec.sh adopt demo wt/demo-fan-3 &&
  [ \"\$(git rev-parse wt/demo)\" = \"\$(git -C '$FAN_WTS/demo' rev-parse HEAD)\" ] &&
  [ \"\$(cat '$FAN_WTS/demo/branch.txt')\" = 'wt/demo-fan-3' ] &&
  ! git show-ref --verify --quiet refs/heads/wt/demo-fan-1 &&
  ! git show-ref --verify --quiet refs/heads/wt/demo-fan-2 &&
  ! git show-ref --verify --quiet refs/heads/wt/demo-fan-3 &&
  [ ! -e '$FAN_WTS/demo-fan-1' ] &&
  [ ! -e '$FAN_WTS/demo-fan-2' ] &&
  [ ! -e '$FAN_WTS/demo-fan-3' ]
"
setup_fan_fixture fan-no-commit some no-commit
fan_no_commit_manifest="$TMP/fan-no-commit-manifest.out"
check "fan dispatch auto-commits non-committing sample work" bash -c "
  cd '$FAN_PRIMARY' &&
  bash scripts/fan-exec.sh dispatch demo '$FAN_HANDOFF' 3 >'$fan_no_commit_manifest' &&
  diff -u <(printf 'wt/demo-fan-2\nwt/demo-fan-3\n') '$fan_no_commit_manifest' &&
  [ \"\$(git show wt/demo-fan-2:result.txt)\" = pass ] &&
  [ \"\$(git show wt/demo-fan-2:branch.txt)\" = wt/demo-fan-2 ] &&
  [ -z \"\$(git ls-tree -r --name-only wt/demo-fan-2 -- work/demo)\" ] &&
  [ -f '$FAN_WTS/demo-fan-2/work/demo/plan.md' ] &&
  [ \"\$(git log -1 --format=%s wt/demo-fan-2)\" = 'Implementer changes for wt/demo-fan-2' ]
"
fan_no_commit_diff="$TMP/fan-no-commit-diff.out"
check "fan adopt preserves auto-committed sample work and cleans samples" bash -c "
  cd '$FAN_PRIMARY' &&
  bash scripts/fan-exec.sh adopt demo wt/demo-fan-2 &&
  [ \"\$(git rev-parse wt/demo)\" = \"\$(git -C '$FAN_WTS/demo' rev-parse HEAD)\" ] &&
  [ \"\$(cat '$FAN_WTS/demo/result.txt')\" = pass ] &&
  [ \"\$(cat '$FAN_WTS/demo/branch.txt')\" = 'wt/demo-fan-2' ] &&
  [ \"\$(git -C '$FAN_WTS/demo' status --porcelain)\" = '' ] &&
  git diff --name-only main...wt/demo >'$fan_no_commit_diff' &&
  grep -Fx result.txt '$fan_no_commit_diff' &&
  grep -Fx branch.txt '$fan_no_commit_diff' &&
  grep -Fx work/demo/plan.md '$fan_no_commit_diff' &&
  diff -u <(printf 'work/demo/plan.md\n') <(grep -E '^work/demo/' '$fan_no_commit_diff') &&
  ! git show-ref --verify --quiet refs/heads/wt/demo-fan-1 &&
  ! git show-ref --verify --quiet refs/heads/wt/demo-fan-2 &&
  ! git show-ref --verify --quiet refs/heads/wt/demo-fan-3 &&
  [ ! -e '$FAN_WTS/demo-fan-1' ] &&
  [ ! -e '$FAN_WTS/demo-fan-2' ] &&
  [ ! -e '$FAN_WTS/demo-fan-3' ]
"
setup_fan_fixture fan-dirty-gate some no-commit dirty
fan_dirty_gate_manifest="$TMP/fan-dirty-gate-manifest.out"
check "fan adopt force-cleans dirty sample worktrees and branches" bash -c "
  cd '$FAN_PRIMARY' &&
  bash scripts/fan-exec.sh dispatch demo '$FAN_HANDOFF' 3 >'$fan_dirty_gate_manifest' &&
  diff -u <(printf 'wt/demo-fan-2\nwt/demo-fan-3\n') '$fan_dirty_gate_manifest' &&
  [ -f '$FAN_WTS/demo-fan-2/.pytest_cache/x' ] &&
  bash scripts/fan-exec.sh adopt demo wt/demo-fan-3 &&
  ! git show-ref --verify --quiet refs/heads/wt/demo-fan-1 &&
  ! git show-ref --verify --quiet refs/heads/wt/demo-fan-2 &&
  ! git show-ref --verify --quiet refs/heads/wt/demo-fan-3 &&
  [ ! -e '$FAN_WTS/demo-fan-1' ] &&
  [ ! -e '$FAN_WTS/demo-fan-2' ] &&
  [ ! -e '$FAN_WTS/demo-fan-3' ]
"
setup_fan_fixture fan-all-fail all-fail
fan_empty_manifest="$TMP/fan-empty-manifest.out"
check "fan dispatch emits empty manifest and exits 0 with no survivors" bash -c "
  cd '$FAN_PRIMARY' &&
  bash scripts/fan-exec.sh dispatch demo '$FAN_HANDOFF' 3 >'$fan_empty_manifest' &&
  [ ! -s '$fan_empty_manifest' ]
"

# --- release.sh version comparison
check "release version compare accepts .10 over .9" bash harness/scripts/release.sh check-version 2026.8.10 2026.8.9
check_fails "release version compare rejects .9 after .10" bash harness/scripts/release.sh check-version 2026.8.9 2026.8.10

# --- release.sh refusals and happy path in the mandated worktree topology
setup_release_fixture release-no-verdict 2026.8.9 "Plan verdict: APPROVE" pass fresh
check_fails "release refuses without code-review approval" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-no-codex-verdict 2026.8.9 "Code-review verdict: APPROVE" pass fresh ""
check_exit "release refuses without codex-review approval" 1 "Codex-review verdict: APPROVE" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-gate-fails 2026.8.9 "Code-review verdict: APPROVE" fail fresh
check_fails "release refuses when gate fails" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-archi-stale 2026.8.9 "Code-review verdict: APPROVE" pass stale
check_fails "release refuses when ARCHI.md is stale" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-version-regresses 2026.9.0 "Code-review verdict: APPROVE" pass fresh
check_fails "release refuses when computed version does not exceed VERSION" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-happy-primary 2026.8.9 "Code-review verdict: APPROVE" pass fresh
main_before=$(git -C "$REL_PRIMARY" rev-parse main)
check "release can be invoked from primary checkout" bash -c "
  cd '$REL_PRIMARY' &&
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo &&
  [ \"\$(git -C '$REL_PRIMARY' rev-parse main)\" = '$main_before' ] &&
  [ \"\$(cat '$REL_PRIMARY/VERSION')\" = 2026.8.9 ] &&
  [ \"\$(cat '$REL_WORKTREE/VERSION')\" = 2026.8.10 ] &&
  ! git -C '$REL_WORKTREE' rev-parse --verify --quiet refs/tags/v2026.8.10
"

setup_release_fixture release-single 2026.8.9 "Code-review verdict: APPROVE" pass fresh
origin_before=$(git -C "$REL_PRIMARY" rev-parse origin/main)
main_before=$(git -C "$REL_PRIMARY" rev-parse main)
check "release commits bump on branch without touching main, origin/main, or tagging" bash -c "
  cd '$REL_WORKTREE' &&
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo &&
  [ \"\$(git -C '$REL_PRIMARY' rev-parse main)\" = '$main_before' ] &&
  [ \"\$(git -C '$REL_PRIMARY' rev-parse origin/main)\" = '$origin_before' ] &&
  [ \"\$(cat VERSION)\" = 2026.8.10 ] &&
  [ \"\$(git log -1 --format=%s)\" = 'Release v2026.8.10' ] &&
  ! git rev-parse --verify --quiet refs/tags/v2026.8.10
"

setup_release_fixture release-marker-written 2026.8.9 "Code-review verdict: APPROVE" pass fresh
check "release writes last-released marker into release commit" bash -c "
  cd '$REL_WORKTREE' &&
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo &&
  [ \"\$(cat work/.last-released)\" = demo ] &&
  [ \"\$(git show HEAD:work/.last-released)\" = demo ]
"

setup_release_fixture release-marker-rollback 2026.8.9 "Code-review verdict: APPROVE" pass fresh
cat >"$REL_PRIMARY/.git/hooks/pre-commit" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
chmod +x "$REL_PRIMARY/.git/hooks/pre-commit"
check "release rollback removes first-time last-released marker" bash -c "
  cd '$REL_WORKTREE'
  rollback_out='$TMP/release-marker-rollback.out'
  if PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo >\"\$rollback_out\" 2>&1; then
    exit 1
  fi
  grep -q 'rolled back' \"\$rollback_out\" &&
  [ ! -e work/.last-released ] &&
  [ \"\$(git status --porcelain)\" = '' ]
"

setup_release_fixture release-prev-no-retro 2026.8.9 "Code-review verdict: APPROVE" pass fresh "Codex-review verdict: APPROVE" previous
check_exit "release refuses marker with missing retro" 1 "has no retro.md" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-prev-empty-retro 2026.8.9 "Code-review verdict: APPROVE" pass fresh "Codex-review verdict: APPROVE" previous ""
check_exit "release refuses marker with empty retro" 1 "has no retro.md" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-prev-retro 2026.8.9 "Code-review verdict: APPROVE" pass fresh "Codex-review verdict: APPROVE" previous "learned"
check "release proceeds when previous retro is non-empty" bash -c "
  cd '$REL_WORKTREE' &&
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo &&
  [ \"\$(cat work/.last-released)\" = demo ]
"

setup_release_fixture release-marker-deleted 2026.8.9 "Code-review verdict: APPROVE" pass fresh "Codex-review verdict: APPROVE" previous "learned"
(
  cd "$REL_WORKTREE" || exit 1
  git rm -q work/.last-released
  GIT_AUTHOR_DATE="2026-08-16T10:00:30Z" GIT_COMMITTER_DATE="2026-08-16T10:00:30Z" git commit -qm "delete marker"
)
check_exit "release refuses deleted last-released marker" 1 "marker deleted" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-marker-mutated 2026.8.9 "Code-review verdict: APPROVE" pass fresh "Codex-review verdict: APPROVE" previous "learned"
(
  cd "$REL_WORKTREE" || exit 1
  mkdir -p work/other
  printf 'other\n' >work/.last-released
  printf 'learned\n' >work/other/retro.md
  git add work/.last-released work/other/retro.md
  GIT_AUTHOR_DATE="2026-08-16T10:00:30Z" GIT_COMMITTER_DATE="2026-08-16T10:00:30Z" git commit -qm "mutate marker"
)
check_exit "release refuses mutated last-released marker" 1 "marker differs" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-marker-symlink 2026.8.9 "Code-review verdict: APPROVE" pass fresh "Codex-review verdict: APPROVE" previous "learned"
(
  cd "$REL_WORKTREE" || exit 1
  git show origin/main:work/.last-released >"$TMP/release-marker-symlink-target"
  ln -sf "$TMP/release-marker-symlink-target" work/.last-released
  git add work/.last-released
  GIT_AUTHOR_DATE="2026-08-16T10:00:30Z" GIT_COMMITTER_DATE="2026-08-16T10:00:30Z" git commit -qm "symlink marker"
)
check_exit "release refuses symlinked last-released marker" 1 "marker is a symlink" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-marker-extra-newline 2026.8.9 "Code-review verdict: APPROVE" pass fresh "Codex-review verdict: APPROVE" previous "learned"
(
  cd "$REL_WORKTREE" || exit 1
  printf 'previous\n\n' >work/.last-released
  git add work/.last-released
  GIT_AUTHOR_DATE="2026-08-16T10:00:30Z" GIT_COMMITTER_DATE="2026-08-16T10:00:30Z" git commit -qm "add marker newline"
)
check_exit "release refuses last-released marker with extra trailing newline" 1 "marker differs" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-rerun-release-commit 2026.8.9 "Code-review verdict: APPROVE" pass fresh "Codex-review verdict: APPROVE" previous "learned"
check_exit "release re-run on release branch names merge guidance" 1 "merge its PR instead of re-running release" bash -c "
  cd '$REL_WORKTREE' &&
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo &&
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo
"

setup_release_fixture release-bootstrap-empty-marker 2026.8.9 "Code-review verdict: APPROVE" pass fresh
(
  cd "$REL_WORKTREE" || exit 1
  : >work/.last-released
  git add work/.last-released
  GIT_AUTHOR_DATE="2026-08-16T10:00:30Z" GIT_COMMITTER_DATE="2026-08-16T10:00:30Z" git commit -qm "empty bootstrap marker"
)
check_exit "release refuses empty bootstrap last-released marker" 1 "malformed" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-bootstrap-multiline-marker 2026.8.9 "Code-review verdict: APPROVE" pass fresh
(
  cd "$REL_WORKTREE" || exit 1
  printf 'previous\nother\n' >work/.last-released
  git add work/.last-released
  GIT_AUTHOR_DATE="2026-08-16T10:00:30Z" GIT_COMMITTER_DATE="2026-08-16T10:00:30Z" git commit -qm "multiline bootstrap marker"
)
check_exit "release refuses multi-line bootstrap last-released marker" 1 "malformed" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-bootstrap-symlink-marker 2026.8.9 "Code-review verdict: APPROVE" pass fresh
(
  cd "$REL_WORKTREE" || exit 1
  printf 'previous\n' >"$TMP/release-bootstrap-symlink-target"
  ln -sf "$TMP/release-bootstrap-symlink-target" work/.last-released
  git add work/.last-released
  GIT_AUTHOR_DATE="2026-08-16T10:00:30Z" GIT_COMMITTER_DATE="2026-08-16T10:00:30Z" git commit -qm "symlink bootstrap marker"
)
check_exit "release refuses symlinked bootstrap last-released marker" 1 "marker is a symlink" bash -c "cd '$REL_WORKTREE' && PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo"

setup_release_fixture release-no-marker 2026.8.9 "Code-review verdict: APPROVE" pass fresh
check "release proceeds without last-released marker" bash -c "
  cd '$REL_WORKTREE' &&
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo &&
  [ \"\$(cat work/.last-released)\" = demo ]
"

setup_release_fixture release-stale-before-retro 2026.8.9 "Code-review verdict: APPROVE" pass fresh "Codex-review verdict: APPROVE" previous
(
  cd "$REL_PRIMARY" || exit 1
  printf 'remote change\n' >remote-change.txt
  git add remote-change.txt
  GIT_AUTHOR_DATE="2026-08-16T10:03:00Z" GIT_COMMITTER_DATE="2026-08-16T10:03:00Z" git commit -qm "advance main"
  git push -q origin main
)
check "release reports stale branch before missing retro" bash -c "
  cd '$REL_WORKTREE'
  stale_retro_out='$TMP/release-stale-before-retro.out'
  if PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo >\"\$stale_retro_out\" 2>&1; then
    exit 1
  fi
  grep -q 'is stale' \"\$stale_retro_out\" &&
  ! grep -q 'has no retro.md' \"\$stale_retro_out\"
"

setup_release_fixture release-sequential 2026.8.9 "Code-review verdict: APPROVE" pass fresh
check "release refuses stale branch, then computes next micro after sync" bash -c "
  set -e
  cd '$REL_WORKTREE'
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo
  git push -q origin wt/demo:main
  rel_b='$TMP/release-sequential/b-wt'
  git -C '$REL_PRIMARY' branch wt/b main
  git -C '$REL_PRIMARY' worktree add -q \"\$rel_b\" wt/b
  git -C \"\$rel_b\" config user.email tester@example.com
  git -C \"\$rel_b\" config user.name Tester
  mkdir -p \"\$rel_b/work/b\"
  sed 's/# Demo/# B/' '$REL_WORKTREE/work/demo/plan.md' > \"\$rel_b/work/b/plan.md\"
  git -C \"\$rel_b\" add work/b/plan.md
  GIT_AUTHOR_DATE='2026-08-16T10:00:30Z' GIT_COMMITTER_DATE='2026-08-16T10:00:30Z' git -C \"\$rel_b\" commit -qm 'add b plan'
  stale_out='$TMP/release-stale.out'
  if PATH='$REL_FAKEBIN':\$PATH bash \"\$rel_b/scripts/release.sh\" b >\"\$stale_out\" 2>&1; then
    exit 1
  fi
  grep -q 'rebase/sync your branch onto origin/main' \"\$stale_out\"
  git -C '$REL_PRIMARY' fetch -q origin main
  git -C '$REL_PRIMARY' reset -q --hard origin/main
  mkdir -p '$REL_PRIMARY/work/demo'
  printf 'learned\n' > '$REL_PRIMARY/work/demo/retro.md'
  git -C '$REL_PRIMARY' add work/demo/retro.md
  GIT_AUTHOR_DATE='2026-08-16T10:01:30Z' GIT_COMMITTER_DATE='2026-08-16T10:01:30Z' git -C '$REL_PRIMARY' commit -qm 'Retro demo'
  git -C '$REL_PRIMARY' push -q origin main
  git -C \"\$rel_b\" fetch -q origin main
  git -C \"\$rel_b\" rebase -q origin/main
  cd \"\$rel_b\"
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh b
  [ \"\$(cat VERSION)\" = 2026.8.11 ] &&
  [ \"\$(git log -1 --format=%s)\" = 'Release v2026.8.11' ] &&
  ! git rev-parse --verify --quiet refs/tags/v2026.8.11
"

setup_release_fixture release-mid-gate 2026.8.9 "Code-review verdict: APPROVE" pass fresh
mkdir -p "$REL_WORKTREE/scripts/gate.d"
cat >"$REL_WORKTREE/scripts/gate.d/move-origin-main.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
repo='$REL_PRIMARY'
printf 'merge during gate\n' >> "\$repo/remote-change.txt"
git -C "\$repo" add remote-change.txt
GIT_AUTHOR_DATE='2026-08-16T10:02:00Z' GIT_COMMITTER_DATE='2026-08-16T10:02:00Z' git -C "\$repo" commit -qm 'merge during gate'
git -C "\$repo" push -q origin main
EOF
chmod +x "$REL_WORKTREE/scripts/gate.d/move-origin-main.sh"
(
  cd "$REL_WORKTREE" || exit 1
  git add scripts/gate.d/move-origin-main.sh
  GIT_AUTHOR_DATE="2026-08-16T10:00:30Z" GIT_COMMITTER_DATE="2026-08-16T10:00:30Z" git commit -qm "add mid-gate hook"
)
check "release catches origin/main moving during gate" bash -c "
  cd '$REL_WORKTREE'
  mid_gate_out='$TMP/release-mid-gate.out'
  if PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo >\"\$mid_gate_out\" 2>&1; then
    exit 1
  fi
  grep -q 'rebase/sync your branch onto origin/main' \"\$mid_gate_out\"
"

setup_release_fixture release-tag-after-merge-happy 2026.8.9 "Code-review verdict: APPROVE" pass fresh
real_git=$(command -v git)
push_log="$TMP/tag-after-merge-push.log"
tag_guard_bin="$TMP/tag-after-merge-bin"
mkdir -p "$tag_guard_bin"
cat >"$tag_guard_bin/git" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == push ]]; then
  printf 'unexpected push\n' >> "$push_log"
  exit 99
fi
"$real_git" "\$@"
EOF
chmod +x "$tag_guard_bin/git"
check "tag-after-merge creates local tag on origin/main and pushes nothing" bash -c "
  cd '$REL_WORKTREE' &&
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo &&
  git push -q origin wt/demo:main &&
  PATH='$tag_guard_bin:$REL_FAKEBIN':\$PATH bash scripts/release.sh tag-after-merge demo &&
  [ \"\$(git rev-parse refs/tags/v2026.8.10)\" = \"\$(git rev-parse origin/main)\" ] &&
  [ ! -s '$push_log' ]
"

setup_release_fixture release-tag-after-merge-wrong-commit 2026.8.9 "Code-review verdict: APPROVE" pass fresh
check "tag-after-merge refuses when origin/main advanced past the release" bash -c "
  set -e
  cd '$REL_WORKTREE'
  PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh demo
  git push -q origin wt/demo:main
  git -C '$REL_PRIMARY' fetch -q origin main
  git -C '$REL_PRIMARY' reset -q --hard origin/main
  printf 'next change\n' > '$REL_PRIMARY/after-release.txt'
  git -C '$REL_PRIMARY' add after-release.txt
  GIT_AUTHOR_DATE='2026-08-16T10:03:00Z' GIT_COMMITTER_DATE='2026-08-16T10:03:00Z' git -C '$REL_PRIMARY' commit -qm 'Next change'
  git -C '$REL_PRIMARY' push -q origin main
  wrong_out='$TMP/tag-after-merge-wrong.out'
  if PATH='$REL_FAKEBIN':\$PATH bash scripts/release.sh tag-after-merge demo >\"\$wrong_out\" 2>&1; then
    exit 1
  fi
  grep -q 'origin/main is not Release v2026.8.10' \"\$wrong_out\" &&
  ! git rev-parse --verify --quiet refs/tags/v2026.8.10
"

# --- install.sh uses only disposable home directories, never the real Claude config.
# shellcheck disable=SC2317,SC2329 # Invoked indirectly by check.
test_install() (
  local mode="$1" home_dir cfg entry target before valid=1 original_root=$ROOT
  local install_root fakebin real_ln
  HOME=$(mktemp -d)
  export HOME
  home_dir=$HOME
  trap 'rm -rf "$home_dir"' EXIT
  install_root="$HOME/clone"
  mkdir -p "$install_root"
  install_root=$(cd -P "$install_root" && pwd)
  cp -R "$original_root/harness" "$install_root/harness"
  case "$mode" in
    fresh|rerun)
      env -u CLAUDE_CONFIG_DIR "$install_root/harness/bin/harness" install || exit 1
      for entry in "$install_root"/harness/skills/*/ "$install_root"/harness/agents/*.md; do
        entry=${entry%/}
        if [[ -d "$entry" ]]; then
          target="$HOME/.claude/skills/${entry##*/}"
          [[ $(cd -P "$target" && pwd) == "$entry" ]] || exit 1
        else
          target="$HOME/.claude/agents/${entry##*/}"
        fi
        [[ -L "$target" && $(readlink "$target") == "$entry" ]] || exit 1
      done
      [[ $(find "$HOME" -type l | wc -l) -eq $(find "$install_root/harness/skills" -mindepth 1 -maxdepth 1 -type d | wc -l)+$(find "$install_root/harness/agents" -name '*.md' | wc -l)+1 ]] || exit 1
      [[ $("$HOME/.local/bin/harness" root) == "$install_root/harness" ]] || exit 1
      if [[ "$mode" == rerun ]]; then
        before=$(find "$HOME" -type l -exec readlink {} \;)
        env -u CLAUDE_CONFIG_DIR "$install_root/harness/bin/harness" install || exit 1
        [[ $(find "$HOME" -type l -exec readlink {} \;) == "$before" ]] || exit 1
      fi
      ;;
    replace)
      mkdir -p "$HOME/other" "$HOME/.claude/skills"
      ln -s "$HOME/other" "$HOME/.claude/skills/1-plan"
      env -u CLAUDE_CONFIG_DIR "$install_root/harness/bin/harness" install || exit 1
      [[ -z $(ls -A "$HOME/other") && $(readlink "$HOME/.claude/skills/1-plan") == "$install_root/harness/skills/1-plan" ]]
      ;;
    conflict)
      mkdir -p "$HOME/.claude/agents"
      printf 'mine\n' >"$HOME/.claude/agents/plan-reviewer.md"
      printf 'also mine\n' >"$HOME/.claude/agents/code-reviewer.md"
      env -u CLAUDE_CONFIG_DIR "$install_root/harness/bin/harness" install 2>"$HOME/err"
      [[ $? -eq 1 ]] || valid=0
      for target in plan-reviewer.md code-reviewer.md; do
        grep -Fq "$HOME/.claude/agents/$target" "$HOME/err" || valid=0
      done
      [[ -z $(find "$HOME" -type l -print) && $valid -eq 1 ]]
      ;;
    override)
      cfg="$HOME/cfg"
      CLAUDE_CONFIG_DIR="$cfg" "$install_root/harness/bin/harness" install || exit 1
      [[ ! -e "$HOME/.claude" ]] || exit 1
      for entry in "$install_root"/harness/skills/*/ "$install_root"/harness/agents/*.md; do
        entry=${entry%/}
        if [[ -d "$entry" ]]; then target="$cfg/skills/${entry##*/}"; else target="$cfg/agents/${entry##*/}"; fi
        [[ -L "$target" && $(readlink "$target") == "$entry" ]] || exit 1
      done
      ;;
    arguments)
      env -u CLAUDE_CONFIG_DIR "$install_root/harness/bin/harness" install extra 2>"$HOME/err"
      [[ $? -eq 2 ]] && grep -Fq 'Usage:' "$HOME/err" || exit 1
      env -u CLAUDE_CONFIG_DIR "$install_root/harness/bin/harness" install --help >"$HOME/help" || exit 1
      grep -Fq 'Usage:' "$HOME/help" || exit 1
      env -u CLAUDE_CONFIG_DIR "$install_root/harness/bin/harness" install -h
      ;;
    copyln|failln|msys)
      fakebin="$HOME/fakebin"
      mkdir -p "$fakebin"
      real_ln=$(command -v ln)
      if [[ "$mode" == copyln ]]; then
        cat >"$fakebin/ln" <<'EOF'
#!/usr/bin/env bash
source=${@: -2:1}
target=${!#}
cp -R "$source" "$target"
EOF
      elif [[ "$mode" == failln ]]; then
        printf '#!/usr/bin/env bash\nexit 1\n' >"$fakebin/ln"
      else
        cat >"$fakebin/ln" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$MSYS" >'$HOME/msys'
'$real_ln' "\$@"
EOF
      fi
      chmod +x "$fakebin/ln"
      if [[ "$mode" == msys ]]; then
        PATH="$fakebin:$PATH" env -u CLAUDE_CONFIG_DIR -u MSYS "$install_root/harness/bin/harness" install || exit 1
        [[ $(cat "$HOME/msys") == *winsymlinks:nativestrict ]] || exit 1
        MSYS=noglob PATH="$fakebin:$PATH" env -u CLAUDE_CONFIG_DIR "$install_root/harness/bin/harness" install || exit 1
        [[ $(cat "$HOME/msys") == 'noglob winsymlinks:nativestrict' ]]
      else
        PATH="$fakebin:$PATH" env -u CLAUDE_CONFIG_DIR "$install_root/harness/bin/harness" install 2>"$HOME/err"
        [[ $? -eq 1 ]] || exit 1
        grep -Fq "could not create symlink: $HOME/.local/bin/harness" "$HOME/err" || exit 1
        if [[ "$mode" == copyln ]]; then
          [[ ! -e "$HOME/.local/bin/harness" && ! -L "$HOME/.local/bin/harness" ]] || exit 1
        fi
      fi
      ;;
  esac
)
check "install fresh links resolve every skill, agent and dispatcher" test_install fresh
check "install rerun preserves identical targets" test_install rerun
check "install replaces directory symlink without writing into old directory" test_install replace
check "install conflicts name every path and create no links" test_install conflict
check "install respects CLAUDE_CONFIG_DIR without creating default config" test_install override
check "install help and extra arguments have documented exit codes" test_install arguments
check "install rejects a copy returned by ln" test_install copyln
check "install reports a failing ln" test_install failln
check "install requests strict native MSYS symlinks" test_install msys

# A successful dispatch proves the missing-contract marker assertion can fail.
setup_agent_exec_fixture agent-contract dirty
printf '#!/usr/bin/env bash\ncat >received.txt\ntouch invoked\n' >"$AGENT_IMPL"
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check "agent-exec prepends contract then separator then handoff" bash -c '
  cd "$1" && bash scripts/agent-exec.sh "$2" "$3" &&
  { cat AGENTS.md; printf "%s\n" ---; cat "$3"; } >"$4" &&
  diff -u "$4" "$2/received.txt" && test -f "$2/invoked"
' _ "$AGENT_PRIMARY" "$AGENT_WORKTREE" "$AGENT_HANDOFF" "$TMP/expected-contract"
rm "$AGENT_PRIMARY/AGENTS.md" "$AGENT_WORKTREE/invoked" "$AGENT_WORKTREE/received.txt"
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check_exit "agent-exec missing contract names AGENTS.md" 1 AGENTS.md bash -c 'cd "$1" && bash scripts/agent-exec.sh "$2" "$3"' _ "$AGENT_PRIMARY" "$AGENT_WORKTREE" "$AGENT_HANDOFF"
check "agent-exec missing contract never invokes implementer" test ! -e "$AGENT_WORKTREE/invoked"
: >"$AGENT_PRIMARY/AGENTS.md"
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check_exit "agent-exec empty contract names AGENTS.md" 1 AGENTS.md bash -c 'cd "$1" && bash scripts/agent-exec.sh "$2" "$3"' _ "$AGENT_PRIMARY" "$AGENT_WORKTREE" "$AGENT_HANDOFF"
check "agent-exec empty contract never invokes implementer" test ! -e "$AGENT_WORKTREE/invoked"

setup_archi_fresh_fixture archi-config fresh
mkdir -p "$ARCHI_REPO/src"
printf 'source\n' >"$ARCHI_REPO/src/x"
printf 'archi:\n  sources: "src/" # relevant paths\n' >"$ARCHI_REPO/config.yaml"
commit_fixture "$ARCHI_REPO" 2026-08-16T10:02:00Z configured-source
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check_exit "archi.sources reports newer configured src" 1 src/ bash -c 'cd "$1" && bash scripts/archi-fresh.sh' _ "$ARCHI_REPO"
printf 'fresh architecture\n' >>"$ARCHI_REPO/ARCHI.md"
commit_fixture "$ARCHI_REPO" 2026-08-16T10:03:00Z refreshed
printf 'new skill\n' >>"$ARCHI_REPO/harness/skills/fixture.md"
commit_fixture "$ARCHI_REPO" 2026-08-16T10:04:00Z irrelevant-source
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check_exit "archi.sources ignores newer harness alone" 0 '' bash -c 'cd "$1" && bash scripts/archi-fresh.sh' _ "$ARCHI_REPO"
for config_mode in commented other empty missing; do
  case "$config_mode" in
    commented) printf 'archi:\n  # sources: src/\n' >"$ARCHI_REPO/config.yaml" ;;
    other) printf 'archi:\n  note: ignored\nother:\n  sources: src/\n' >"$ARCHI_REPO/config.yaml" ;;
    empty) printf 'archi:\n  sources: ""\n' >"$ARCHI_REPO/config.yaml" ;;
    missing) rm "$ARCHI_REPO/config.yaml" ;;
  esac
  commit_fixture "$ARCHI_REPO" 2026-08-16T10:05:00Z "$config_mode-config"
  # shellcheck disable=SC2016 # Positional arguments expand in the child bash.
  check_exit "archi.sources $config_mode config falls back" 1 harness/ bash -c 'cd "$1" && bash scripts/archi-fresh.sh' _ "$ARCHI_REPO"
done
# HEAD retains the fallback, while the named ref ignores the newer harness commit.
git -C "$ARCHI_REPO" checkout -qb wt/demo
printf "archi:\n  sources: 'src/'\n" >"$ARCHI_REPO/config.yaml"
commit_fixture "$ARCHI_REPO" 2026-08-16T10:06:00Z branch-config
git -C "$ARCHI_REPO" checkout -q main
# shellcheck disable=SC2016 # Positional arguments expand in the child bash.
check_exit "archi.sources reads named ref config rather than HEAD" 0 '' bash -c 'cd "$1" && bash scripts/archi-fresh.sh wt/demo' _ "$ARCHI_REPO"

# --- Registry state stays outside the work repo.
# shellcheck disable=SC2317,SC2329,SC2016 # SC2317 on shellcheck <0.10, SC2329 on >=0.10; Exported functions run in bash -e; fixture scripts expand later.
registry_fixture() {
  REG="$(cd -P "$TMP" && pwd)/registry-$1"
  mkdir -p "$REG/repo/app" "$REG/hh"
  git -C "$REG/repo" init -qb main
  printf '#!/usr/bin/env bash\necho ok\n' >"$REG/repo/app/ok.sh"
  printf '#!/usr/bin/env bash\necho $UNQUOTED\n' >"$REG/repo/bad.sh"
  git -C "$REG/repo" add -A
  git -C "$REG/repo" -c user.name=t -c user.email=t@t commit -qm init
  git init -q --bare "$REG/origin.git"
  git -C "$REG/repo" remote add origin "$REG/origin.git"
  git -C "$REG/repo" push -q origin main
  export HARNESS_HOME="$REG/hh"
  H="$ROOT/harness/bin/harness"
}
# shellcheck disable=SC2317,SC2329,SC2016 # SC2317 on shellcheck <0.10, SC2329 on >=0.10; Exported case runs in a child bash; scripts expand there.
registry_run() { (cd "$REG/repo" && bash "$H" "$@"); }
# shellcheck disable=SC2317,SC2329,SC2016 # SC2317 on shellcheck <0.10, SC2329 on >=0.10; Exported case runs in a child bash; scripts expand there.
registry_lookup() {
  set -e
  registry_fixture lookup
  mkdir -p "$HARNESS_HOME/projects/foreign" "$HARNESS_HOME/projects/stale" "$HARNESS_HOME/projects/malformed"
  printf 'root=%s\n' "$TMP" >"$HARNESS_HOME/projects/foreign/project"
  printf 'root=%s/gone\n' "$REG" >"$HARNESS_HOME/projects/stale/project"
  echo 'subdir=app' >"$HARNESS_HOME/projects/malformed/project"
  [[ $(registry_run project mode) == repo ]] || return 1
  [[ $(registry_run project) == "$REG/repo" && $(registry_run project root) == "$REG/repo" ]] || return 1
  echo 'worktrees:' >"$REG/repo/config.yaml"
  git -C "$REG/repo" add config.yaml
  git -C "$REG/repo" -c user.name=t -c user.email=t@t commit -qm config
  registry_run worktree list
  registry_run register --subdir app
  [[ $(registry_run project mode) == registry ]] || return 1
  [[ $(cd "$REG/repo/app" && bash "$H" project root) == "$REG/repo/app" ]] || return 1
  WT=$(registry_run worktree add lookup)
  [[ $(cd "$WT" && bash "$H" project mode) == registry ]] || return 1
  mkdir -p "$HARNESS_HOME/projects/duplicate"
  cp "$HARNESS_HOME/projects/repo-app/project" "$HARNESS_HOME/projects/duplicate/project"
  registry_run project mode && exit 1
  [[ $? == 2 ]] || return 1
}
# shellcheck disable=SC2317,SC2329,SC2016 # SC2317 on shellcheck <0.10, SC2329 on >=0.10; Exported case runs in a child bash; scripts expand there.
registry_register() {
  set -e
  registry_fixture register
  registry_run register --name .. 2>"$REG/error" && exit 1
  grep -q -- --name "$REG/error"
  [[ ! -e "$HARNESS_HOME/projects" ]] || return 1
  git -C "$REG/repo" worktree add -qb linked "$REG/linked"
  (cd "$REG/linked" && bash "$H" register) && exit 1
  [[ ! -e "$HARNESS_HOME/projects" && ! -e "$REG/linked/CLAUDE.local.md" ]] || return 1
  echo tracked >"$REG/repo/CLAUDE.local.md"
  git -C "$REG/repo" add CLAUDE.local.md
  registry_run register && exit 1
  [[ $(cat "$REG/repo/CLAUDE.local.md") == tracked && ! -e "$HARNESS_HOME/projects" ]] || return 1
  git -C "$REG/repo" reset -q -- CLAUDE.local.md
  rm "$REG/repo/CLAUDE.local.md"
  mkdir "$REG/bad name"
  git -C "$REG/bad name" init -qb main
  (cd "$REG/bad name" && bash "$H" register) 2>"$REG/error" && exit 1
  grep -q -- --name "$REG/error"
  [[ ! -e "$HARNESS_HOME/projects" ]] || return 1
  echo foreign >"$REG/repo/app/CLAUDE.local.md"
  registry_run register --subdir app && exit 1
  [[ $(cat "$REG/repo/app/CLAUDE.local.md") == foreign && ! -e "$HARNESS_HOME/projects" ]] || return 1
  rm "$REG/repo/app/CLAUDE.local.md"
  rm -rf "$REG/repo/.git/info"
  S=$(registry_run register --subdir app)
  [[ -d "$S/work" && -d "$S/knowledge" && -f "$S/project" ]] || return 1
  [[ $(grep -c '^@' "$S/CLAUDE.md") == 3 ]] || return 1
  grep -qxF "@$S/ARCHI.md" "$S/CLAUDE.md"
  grep -qxF "@$S/PLAN.md" "$S/CLAUDE.md"
  grep -q '/CONSTITUTION.md$' "$S/CLAUDE.md"
  [[ -z $(git -C "$REG/repo" status --porcelain) ]] || return 1
  registry_run register --subdir app
  [[ $(grep -cx '/app/CLAUDE.local.md' "$REG/repo/.git/info/exclude") == 1 ]] || return 1
  registry_run register --name other --subdir app && exit 1
  [[ ! -e "$HARNESS_HOME/projects/other" ]] || return 1
  registry_run register --name repo-app
  grep -qxF 'subdir=app' "$S/project"
  mkdir "$REG/repo/other"
  registry_run register --subdir other && exit 1
  grep -qxF 'subdir=app' "$S/project"
  [[ ! -e "$REG/repo/other/CLAUDE.local.md" ]] || return 1
  printf 'profile: work-slim   # comment\n' >"$S/config.yaml"
  registry_run register --subdir app
  [[ $(grep -c '^@' "$S/CLAUDE.md") == 4 && $(sed -n '2p' "$S/CLAUDE.md") == "@$ROOT/harness/profiles/work-slim.md" ]] || return 1
  printf 'profile: software\n' >"$S/config.yaml"
  registry_run register --subdir app
  [[ $(grep -c '^@' "$S/CLAUDE.md") == 4 && $(sed -n '2p' "$S/CLAUDE.md") == "@$ROOT/harness/profiles/software.md" ]] || return 1
  printf 'worktrees:\n' >"$S/config.yaml"
  registry_run register --subdir app
  [[ $(grep -c '^@' "$S/CLAUDE.md") == 3 ]] || return 1
  printf 'profile: "work-slim"\n' >"$S/config.yaml"
  registry_run register
  [[ $(sed -n '2p' "$S/CLAUDE.md") == "@$ROOT/harness/profiles/work-slim.md" ]] || return 1
  for value in 'profile:' 'profile:   # x'; do
    printf '%s\n' "$value" >"$S/config.yaml"
    registry_run register --subdir app
    [[ $(grep -c '^@' "$S/CLAUDE.md") == 3 ]] || return 1
  done
  printf "profile: 'work-slim'\n" >"$S/config.yaml"
  registry_run register --subdir app
  [[ $(sed -n '2p' "$S/CLAUDE.md") == "@$ROOT/harness/profiles/work-slim.md" ]] || return 1
  cp "$S/CLAUDE.md" "$REG/before.md"
  for value in '../x' '../CONSTITUTION' nope; do
    printf 'profile: %s\n' "$value" >"$S/config.yaml"
    registry_run register 2>"$REG/error" && exit 1
    grep -q 'unknown profile' "$REG/error"
    cmp -s "$REG/before.md" "$S/CLAUDE.md" || return 1
  done
  [[ $(registry_run project root) == "$REG/repo/app" ]] || return 1
  registry_fixture custom-name
  S=$(registry_run register --name custom --subdir app)
  [[ "$S" == "$HARNESS_HOME/projects/custom" ]] || return 1
  [[ $(registry_run register) == "$S" && $(registry_run project) == "$S" ]] || return 1
}
# shellcheck disable=SC2317,SC2329,SC2016 # SC2317 on shellcheck <0.10, SC2329 on >=0.10; Exported case runs in a child bash; scripts expand there.
registry_subdir() {
  set -e
  local value code before
  for value in ./app app//; do
    registry_fixture "subdir-${value//\//-}"
    S=$(registry_run register --subdir "$value")
    [[ "$S" == "$HARNESS_HOME/projects/repo-app" ]] || return 1
    grep -qxF '/app/CLAUDE.local.md' "$REG/repo/.git/info/exclude"
    [[ -z $(git -C "$REG/repo" status --porcelain) ]] || return 1
  done
  for value in '' . app/./x app/../x; do
    registry_fixture "invalid-${value//\//-}"
    mkdir -p "$REG/repo/app/x"
    before=$(cat "$REG/repo/.git/info/exclude")
    code=0
    registry_run register --subdir "$value" || code=$?
    [[ "$code" == 1 && ! -e "$HARNESS_HOME/projects" ]] || return 1
    [[ -z $(find "$REG/repo" -name CLAUDE.local.md) ]] || return 1
    [[ $(cat "$REG/repo/.git/info/exclude") == "$before" ]] || return 1
  done
}
# shellcheck disable=SC2317,SC2329,SC2016 # SC2317 on shellcheck <0.10, SC2329 on >=0.10; Exported case runs in a child bash; scripts expand there.
registry_literal() {
  set -e
  local value sibling fixture
  registry_fixture literal-bracket
  mkdir -p "$REG/repo/app[1]" "$REG/repo/app1"
  echo tracked >"$REG/repo/app1/CLAUDE.local.md"
  git -C "$REG/repo" add app1/CLAUDE.local.md
  git -C "$REG/repo" -c user.name=t -c user.email=t@t commit -qm tracked
  registry_run register --name x --subdir 'app[1]'
  grep -qxF '/app\[1\]/CLAUDE.local.md' "$REG/repo/.git/info/exclude"
  [[ -z $(git -C "$REG/repo" status --porcelain) ]] || return 1
  registry_run register --name x --subdir 'app[1]'
  [[ $(grep -cxF '/app\[1\]/CLAUDE.local.md' "$REG/repo/.git/info/exclude") == 1 ]] || return 1
  for fixture in star question backslash; do
    case "$fixture" in
      star) value='a*b'; sibling=axb ;;
      question) value='q?'; sibling=qx ;;
      backslash) value='a\b'; sibling=ab ;;
    esac
    registry_fixture "literal-$fixture"
    mkdir -p "$REG/repo/$value" "$REG/repo/$sibling"
    echo sibling >"$REG/repo/$sibling/CLAUDE.local.md"
    if [[ "$fixture" == star ]]; then
      git -C "$REG/repo" add "$sibling/CLAUDE.local.md"
      git -C "$REG/repo" -c user.name=t -c user.email=t@t commit -qm tracked
    fi
    registry_run register --name x --subdir "$value"
    if [[ "$fixture" == star ]]; then
      git -C "$REG/repo" reset -q HEAD^ -- "$sibling/CLAUDE.local.md"
    fi
    git -C "$REG/repo" check-ignore -q "$value/CLAUDE.local.md"
    if git -C "$REG/repo" check-ignore -q "$sibling/CLAUDE.local.md"; then return 1; fi
  done
  registry_fixture literal-tracked
  mkdir -p "$REG/repo/app[1]"
  echo tracked >"$REG/repo/app[1]/CLAUDE.local.md"
  git -C "$REG/repo" add 'app[[]1]/CLAUDE.local.md'
  if registry_run register --name x --subdir 'app[1]' 2>"$REG/error"; then return 1; fi
  grep -qF 'CLAUDE.local.md is tracked' "$REG/error"
}
# shellcheck disable=SC2317,SC2329,SC2016 # SC2317 on shellcheck <0.10, SC2329 on >=0.10; Exported case runs in a child bash; scripts expand there.
registry_flow() {
  set -e
  registry_fixture flow
  S=$(registry_run register --subdir app)
  printf 'worktrees:\n  dir: %s/wts\nimplementer:\n  command: '\''pwd > "%s/pwd"; touch changed'\''\n' "$REG" "$REG" >"$S/config.yaml"
  mkdir -p "$S/work/demo" "$REG/repo/work/demo" "$S/scripts/gate.d"
  printf '# Demo\n\n## Demonstration\n\n```sh\nbasename "$PWD"\n```\n' >"$S/work/demo/plan.md"
  echo decoy >"$REG/repo/work/demo/plan.md"
  WT=$(registry_run worktree add demo)
  [[ -z $(git -C "$WT" ls-files work) ]] || return 1
  [[ $(registry_run worktree sync-artifacts demo) == 'registry mode:'* ]] || return 1
  printf 'printf "%%s\\n" "$PWD" > "%s/gate-pwd"\n' "$REG" >"$S/scripts/gate.d/cwd.sh"
  (cd "$WT" && bash "$H" gate)
  [[ -f "$REG/gate-pwd" && $(cat "$REG/gate-pwd") == "$WT/app" ]] || return 1
  cp "$WT/bad.sh" "$WT/app/bad.sh"
  git -C "$WT" add app/bad.sh
  (cd "$WT" && bash "$H" gate) && exit 1
  git -C "$WT" reset -q -- app/bad.sh
  rm "$WT/app/bad.sh"
  [[ $(registry_run demo demo "$WT") == app ]] || return 1
  echo handoff >"$REG/handoff"
  registry_run agent-exec "$WT" "$REG/handoff"
  [[ $(cat "$REG/pwd") == "$WT/app" ]] || return 1
  registry_run state demo | grep -x 'stage: plan' || return 1
  echo 'Plan verdict: APPROVE' >>"$S/work/demo/plan.md"
  registry_run state demo | grep -x 'stage: implement' || return 1
  # No branch is needed for registry state transitions.
  mkdir -p "$S/work/new"
  echo 'Plan verdict: APPROVE' >"$S/work/new/plan.md"
  registry_run state new | grep -x 'stage: implement' || return 1
  echo handoff >"$S/work/new/handoff.md"
  registry_run state new | grep -x 'stage: review' || return 1
  registry_run state new | grep -x 'next_action: run harness gate' || return 1
  echo 1 >"$S/work/new/review-round"
  registry_run state new | grep -x 'next_action: /3-review' || return 1
  echo 'Code-review verdict: APPROVE' >>"$S/work/new/plan.md"
  mkdir -p "$REG/repo/work/new"
  echo new >"$REG/repo/work/.last-released"
  echo learned >"$REG/repo/work/new/retro.md"
  registry_run state new | grep -x 'review: approve' || return 1
  registry_run state new | grep -x 'stage: pr' || return 1
  registry_run state new | grep -x 'next_action: write the PR draft (/3-review step 8)' || return 1
  registry_run codex-review demo 2>"$REG/error" && exit 1
  [[ $? == 2 ]] || return 1
  grep -q "registry mode has no codex reviewer; /3-review uses the code-reviewer only" "$REG/error" || return 1
  registry_run release demo 2>"$REG/error" && exit 1
  [[ $? == 1 ]] || return 1
  grep -q "Code-review verdict: APPROVE" "$REG/error" || return 1
  registry_run fan-exec dispatch demo "$REG/handoff" 1 2>"$REG/error" && exit 1
  [[ $? == 1 ]] || return 1
  grep -q 'repo-mode only' "$REG/error" || return 1
  registry_run archi-fresh 2>"$REG/error" && exit 1
  [[ $? == 2 ]] || return 1
  touch -t 200001010000 "$S/ARCHI.md"
  registry_run archi-fresh && exit 1
  [[ $? == 1 ]] || return 1
  touch "$S/ARCHI.md"
  registry_run archi-fresh
}
# shellcheck disable=SC2317,SC2329,SC2016 # Exported case runs in a child bash.
registry_release_flow() {
  local S WT sha before repo_head wt_head
  registry_state() {
    local out
    out=$(registry_run state demo) || return 1
    [[ $out != *'/4-release'* ]] || return 1
    printf '%s\n' "$out"
  }
  registry_fixture release-flow
  S=$(registry_run register --subdir app)
  mkdir -p "$S/work/demo"
  printf 'worktrees:\n  dir: %s/wts\n' "$REG" >"$S/config.yaml"
  WT=$(registry_run worktree add demo)
  echo change >"$WT/app/change"
  git -C "$WT" add app/change
  git -C "$WT" -c user.name=t -c user.email=t@t commit -qm change
  sha=$(git -C "$WT" rev-parse HEAD)
  printf '## Goal\n\nGoal text.\nPR title: Decoy\n\n```md\n## Fenced goal\n```\n\nGoal tail.\n\n## Acceptance criteria\n\n- works\n\n~~~~\n## Fenced criterion\n~~~\n## Still fenced\n~~~~\n\n- criteria tail\n\n## Release\n\nRelease note: demo.\nPR title: Improve demo\n\nPlan verdict: APPROVE\nCode-review verdict: APPROVE\nReviewed-SHA: %s\n' "$sha" >"$S/work/demo/plan.md"
  touch "$S/ARCHI.md" "$S/work/demo/handoff.md"
  before=$(git -C "$REG/origin.git" for-each-ref)
  repo_head=$(git -C "$REG/repo" rev-parse HEAD)
  wt_head=$(git -C "$WT" rev-parse HEAD)
  registry_state | grep -qx 'next_action: write the PR draft (/3-review step 8)' || return 1
  registry_state | grep -qx 'stage: pr' || return 1
  registry_run release demo
  [[ $(head -n 1 "$S/work/demo/pr.md") == 'Title: Improve demo' ]] || return 1
  [[ -z $(sed -n '2p' "$S/work/demo/pr.md") ]] || return 1
  [[ $(tail -n 1 "$S/work/demo/pr.md") == "Reviewed-SHA: $sha" ]] || return 1
  [[ $(grep -c "^Reviewed-SHA:" "$S/work/demo/pr.md") == 1 ]] || return 1
  grep -A1 "^## What$" "$S/work/demo/pr.md" | grep -qx "demo." || return 1
  awk '/^## Why$/ {on=1; next} /^## / && on {exit} on {print}' "$S/work/demo/pr.md" | grep -Fxq "Goal text." || return 1
  grep -q "harness gate: PASS at $sha" "$S/work/demo/pr.md" || return 1
  awk '/^## How verified$/ {exit} {print}' "$S/work/demo/pr.md" | grep -Fxq "Goal tail." || return 1
  awk '/^## How verified$/ {on=1} /^## Out of scope$/ {exit} on {print}' "$S/work/demo/pr.md" | grep -Fxq -- "- criteria tail" || return 1
  ! grep -q '^Plan verdict' "$S/work/demo/pr.md" || return 1
  [[ $(git -C "$REG/repo" rev-parse HEAD) == "$repo_head" && -z $(git -C "$REG/repo" status --porcelain) ]] || return 1
  [[ $(git -C "$WT" rev-parse HEAD) == "$wt_head" ]] || return 1
  [[ ! -e "$REG/repo/VERSION" && ! -e "$REG/repo/CHANGELOG.md" && ! -e "$REG/repo/work/.last-released" ]] || return 1
  [[ "$before" == "$(git -C "$REG/origin.git" for-each-ref)" ]] || return 1
  registry_state | grep -qx 'stage: pr' || return 1
  registry_state | grep -qx 'next_action: write the PR draft (/3-review step 8)' || return 1
  sed -i.bak 's/^_Fill in before opening the PR\._$/Nothing else./' "$S/work/demo/pr.md"
  registry_state | grep -qx 'stage: retro' || return 1
  registry_state | grep -qx 'next_action: /5-retro' || return 1
  touch "$S/work/demo/retro.md"
  registry_state | grep -qx 'next_action: /5-retro' || return 1
  echo learned >"$S/work/demo/retro.md"
  registry_state | grep -qx 'stage: pr' || return 1
  registry_state | grep -qx 'next_action: merge the PR (work/demo/pr.md)' || return 1
  printf "Reviewed-SHA: different\n" >>"$S/work/demo/pr.md"
  registry_state | grep -qx 'next_action: write the PR draft (/3-review step 8)' || return 1
  sed -i.bak '$d' "$S/work/demo/pr.md"
  git clone -q "$REG/origin.git" "$REG/other"
  git -C "$REG/other" fetch -q "$WT" HEAD
  git -C "$REG/other" push -q origin "$sha":main
  registry_state | grep -qx 'next_action: merge the PR (work/demo/pr.md)' || return 1
  git -C "$REG/repo" fetch -q origin
  registry_state | grep -qx 'stage: done' || return 1
  registry_state | grep -qx 'next_action: none' || return 1
  echo more >>"$WT/app/change"
  git -C "$WT" -c user.name=t -c user.email=t@t commit -qam more
  if registry_run release demo 2>"$REG/error"; then return 1; fi
  grep -q 'moved after review' "$REG/error" || return 1
}
# shellcheck disable=SC2317,SC2329,SC2016 # These helpers run in child shells.
registry_release_case() {
  set -e
  local scenario=$1 expected=$2 S WT sha status=0
  registry_fixture "release-$scenario"
  S=$(registry_run register --subdir app)
  mkdir -p "$S/work/demo" "$S/scripts/gate.d"
  printf 'worktrees:\n  dir: %s/wts\n' "$REG" >"$S/config.yaml"
  WT=$(registry_run worktree add demo)
  echo change >"$WT/app/change"
  git -C "$WT" add app/change
  git -C "$WT" -c user.name=t -c user.email=t@t commit -qm change
  sha=$(git -C "$WT" rev-parse HEAD)
  printf '## Goal\n\nGoal text.\n\n## Acceptance criteria\n\n- works\n\n## Release\n\nRelease note: demo.\nPR title: Improve demo\n\nPlan verdict: APPROVE\nCode-review verdict: APPROVE\nReviewed-SHA: %s\n' "$sha" >"$S/work/demo/plan.md"
  touch "$S/ARCHI.md" "$S/work/demo/handoff.md"
  printf 'touch "%s/marker"\n' "$REG" >"$S/scripts/gate.d/marker.sh"
  case "$scenario" in
    no-plan) rm "$S/work/demo/plan.md" ;;
    no-worktree) git -C "$REG/repo" worktree remove "$WT" ;;
    no-plan-verdict) sed -i.bak '/^Plan verdict:/d' "$S/work/demo/plan.md" ;;
    no-review-verdict) sed -i.bak '/^Code-review verdict:/d' "$S/work/demo/plan.md" ;;
    no-sha) sed -i.bak '/^Reviewed-SHA:/d' "$S/work/demo/plan.md" ;;
    malformed-sha) sed -i.bak 's/^Reviewed-SHA:.*/Reviewed-SHA: <sha>/' "$S/work/demo/plan.md" ;;
    duplicate-sha) printf 'Reviewed-SHA: %s\n' "$sha" >>"$S/work/demo/plan.md" ;;
    goal-sha) sed -i.bak "s/^Goal text./Reviewed-SHA: $sha/" "$S/work/demo/plan.md" ;;
    misplaced-sha) sed -i.bak '/^Code-review verdict:/a\
intervening text
' "$S/work/demo/plan.md" ;;
    moved) git -C "$WT" -c user.name=t -c user.email=t@t commit --allow-empty -qm moved ;;
    dirty) echo dirty >>"$WT/app/change" ;;
    base|dev-pass)
      git -C "$REG/repo" checkout -qb dev
      git -C "$REG/repo" -c user.name=t -c user.email=t@t commit --allow-empty -qm dev
      git -C "$REG/repo" push -q origin dev
      printf 'integration_branch: dev\n' >>"$S/config.yaml"
      if [[ $scenario == dev-pass ]]; then
        git -C "$WT" rebase -q origin/dev
        sha=$(git -C "$WT" rev-parse HEAD)
        sed -i.bak "s/^Reviewed-SHA:.*/Reviewed-SHA: $sha/" "$S/work/demo/plan.md"
        touch "$S/ARCHI.md"
      fi ;;
    stacked) sed -i.bak '1i\
Stacked on: parent
' "$S/work/demo/plan.md" ;;
    no-title) sed -i.bak '/^PR title:/d' "$S/work/demo/plan.md" ;;
    empty-title) sed -i.bak 's/^PR title:.*/PR title: /' "$S/work/demo/plan.md" ;;
    template-title) sed -i.bak 's/^PR title:.*/PR title: {{title}}/' "$S/work/demo/plan.md" ;;
    fenced-title|fenced-only-title)
      if [[ $scenario == fenced-only-title ]]; then sed -i.bak '/^PR title:/d' "$S/work/demo/plan.md"; fi
      sed -i.bak '/^Release note:/a\
```\
PR title: Fenced\
```
' "$S/work/demo/plan.md" ;;
    indented-fenced-title) sed -i.bak '/^Release note:/a\
  ```\
PR title: Fenced\
  ```
' "$S/work/demo/plan.md" ;;
    tilde-fenced-title) sed -i.bak '/^Release note:/a\
~~~\
PR title: Fenced\
~~~
' "$S/work/demo/plan.md" ;;
    bold-title) sed -i.bak 's/^PR title: Improve demo/**PR title:** Improve demo/' "$S/work/demo/plan.md" ;;
    no-note) sed -i.bak '/^Release note:/d' "$S/work/demo/plan.md" ;;
    missing-dev) printf 'integration_branch: dev\n' >>"$S/config.yaml" ;;
    confirm) : ;;
    gate-fail) echo 'exit 1' >>"$S/scripts/gate.d/marker.sh" ;;
    stale-archi) touch -t 200001010000 "$S/ARCHI.md" ;;
    missing-archi) rm "$S/ARCHI.md" ;;
    gate-commit) printf 'git -c user.name=t -c user.email=t@t commit --allow-empty -qm gate\n' >>"$S/scripts/gate.d/marker.sh" ;;
    gate-untracked) echo 'touch gate-untracked' >>"$S/scripts/gate.d/marker.sh" ;;
  esac
  if [[ $scenario == bold-title || $scenario == fenced-title || $scenario == indented-fenced-title || $scenario == tilde-fenced-title ]]; then
    registry_run release demo >"$REG/out" 2>&1 || return 1
    [[ $(head -n 1 "$S/work/demo/pr.md") == "Title: Improve demo" ]] || return 1
    return
  fi
  if [[ $scenario == dev-pass ]]; then
    registry_run release demo >"$REG/out" 2>&1
    grep -F 'release: nothing pushed' "$REG/out" | grep -Fq 'PR to dev' || return 1
    return
  fi
  # Exercise preservation of an existing PR as well as the absent-file case.
  if [[ $scenario == gate-fail ]]; then printf 'existing PR\n' >"$S/work/demo/pr.md"; cp "$S/work/demo/pr.md" "$REG/pr-before"; fi
  if [[ $scenario == confirm ]]; then registry_run release demo --confirm-delta reason >"$REG/out" 2>&1 || status=$?
  else registry_run release demo >"$REG/out" 2>&1 || status=$?; fi
  [[ $status -ne 0 ]] || return 1
  grep -Fq -- "$expected" "$REG/out" || return 1
  if [[ $scenario == stacked ]]; then grep -Fq 'land parent, rebase onto origin/main, delete the Stacked on: line, then re-run /3-review' "$REG/out" || return 1; fi
  if [[ $scenario == gate-fail ]]; then cmp -s "$REG/pr-before" "$S/work/demo/pr.md" || return 1; else [[ ! -e "$S/work/demo/pr.md" ]] || return 1; fi
  case "$scenario" in gate-fail|stale-archi|missing-archi|gate-commit|gate-untracked) [[ -e "$REG/marker" ]] || return 1 ;; *) [[ ! -e "$REG/marker" ]] || return 1 ;; esac
}
export -f registry_release_case registry_fixture registry_run
export ROOT TMP
for spec in \
  'no-plan|missing work unit plan' 'no-worktree|must be checked out' \
  'no-plan-verdict|Plan verdict: APPROVE' 'no-review-verdict|Code-review verdict: APPROVE' \
  'no-sha|exactly one Reviewed-SHA line after the code-review verdict' \
  'malformed-sha|exactly one Reviewed-SHA line after the code-review verdict' \
  'duplicate-sha|exactly one Reviewed-SHA line after the code-review verdict' \
  'goal-sha|exactly one Reviewed-SHA line after the code-review verdict' \
  'misplaced-sha|exactly one Reviewed-SHA line after the code-review verdict' \
  'moved|moved after review; re-run /3-review' 'dirty|has unstaged changes' \
  'base|is not based on origin/dev' 'stacked|stacked on' \
  'no-title|missing a PR title: line' 'empty-title|missing a PR title: line' 'template-title|missing a PR title: line' 'bold-title|unused' 'fenced-title|unused' 'indented-fenced-title|unused' 'tilde-fenced-title|unused' 'fenced-only-title|missing a PR title: line' \
  'no-note|missing a Release note: line' 'missing-dev|integration_branch dev has no origin/dev ref' \
  'confirm|--confirm-delta is repo-mode only' 'gate-fail|harness gate failed' \
  'stale-archi|ARCHI.md is stale' 'missing-archi|ARCHI.md is stale' \
  'gate-commit|moved after review' 'gate-untracked|has untracked files' 'dev-pass|unused'; do
  check "registry release ${spec%%|*}" bash -e -c 'registry_release_case "$@"' _ "${spec%%|*}" "${spec#*|}"
done
# shellcheck disable=SC2016 # Child shell expands the fixture variables.
check 'registry tag after merge refuses' bash -e -c 'registry_fixture no-tags; S=$(registry_run register --subdir app); status=0; registry_run release tag-after-merge demo >"$REG/out" 2>&1 || status=$?; [[ $status == 1 ]] || exit 1; grep -Fq "the merged PR is the record" "$REG/out" || exit 1'
export -f registry_release_flow registry_subdir registry_fixture registry_run registry_lookup registry_register registry_literal registry_flow
export ROOT TMP
check "registry release and state flow" bash -e -c registry_release_flow
check "registry subdir normalization and validation" bash -e -c registry_subdir
check 'registry lookup skips unrelated stale and malformed entries under set -e' bash -e -c registry_lookup
check 'registry register preflight and idempotent excluded imports' bash -e -c registry_register
check 'registry subdir metacharacters are literal' bash -e -c registry_literal
check 'registry project subdir gate worktree agent demo state and refusal flow' bash -e -c registry_flow

# --- Stacked units: each case owns a non-bare clone and local bare origin.
# shellcheck disable=SC2317,SC2329
stack_fixture() {
  t=$(mktemp -d "$TMP/stack.XXXXXX")
  export GIT_AUTHOR_NAME=Tester GIT_AUTHOR_EMAIL=test@example.com
  export GIT_COMMITTER_NAME=Tester GIT_COMMITTER_EMAIL=test@example.com
  export HARNESS_HOME="$t/home" WORKTREES_DIR="$t/work trees"
  git init -q --bare -b main "$t/origin.git"
  git clone -q "$t/origin.git" "$t/r" 2>/dev/null
  cd "$t/r"
  git config core.logAllRefUpdates true
  mkdir -p scripts/lib
  cp -R "$ROOT/harness/scripts/lib/." scripts/lib/
  cp "$ROOT/harness/scripts/worktree.sh" "$ROOT/harness/scripts/release.sh" \
    "$ROOT/harness/scripts/codex-review.sh" "$ROOT/harness/scripts/fan-exec.sh" scripts/
  printf '2026.1.0\n' >VERSION
  printf 'base\n' >base.txt
  printf 'reviewer:\n  command: cat >"%s/prompt"; echo "Codex verdict: APPROVE"\n' "$t" >config.yaml
  git add -A && git commit -qm init && git push -q origin main
  git clone -q "$t/origin.git" "$t/land"
  local plan_root="$PWD"
  if [[ "${1:-}" == registry ]]; then
    plan_root="$HARNESS_HOME/projects/x"
    mkdir -p "$plan_root"
    printf 'root=%s\n' "$PWD" >"$plan_root/project"
  fi
  mkdir -p "$plan_root/work/p" "$plan_root/work/c"
  printf '# Parent\n' >"$plan_root/work/p/plan.md"
  printf '# Child\nStacked on: p\n## Review\nCode-review verdict: APPROVE\nCodex-review verdict: APPROVE\n' >"$plan_root/work/c/plan.md"
  p=$(bash scripts/worktree.sh add p)
  echo parent >"$p/parent.txt"
  git -C "$p" add -A && git -C "$p" commit -qm parent
  parent_base=$(git merge-base origin/main wt/p)
  c=$(bash scripts/worktree.sh add c)
  fork=$(git rev-parse wt/p)
  echo child >"$c/child.txt"
  git -C "$c" add -A && git -C "$c" commit -qm child
  git merge-base --is-ancestor wt/p wt/c
}
# shellcheck disable=SC2317,SC2329
stack_diff() {
  [[ "$(git diff --name-only "$1...wt/c" -- ':/' ':(exclude,top)work/c')" == child.txt ]] || return 1
}
# shellcheck disable=SC2317,SC2329
stack_land() {
  git -C "$p" push -qf origin wt/p
  git -C "$t/land" fetch -q origin
  if [[ "$1" == merge ]]; then
    git -C "$t/land" merge -q --no-ff -m landed origin/wt/p
  else
    echo unrelated >"$t/land/unrelated.txt"
    git -C "$t/land" add -A && git -C "$t/land" commit -qm unrelated
    git -C "$t/land" push -q origin main
    git rev-list --reverse "$parent_base..wt/p" | while read -r rev; do
      git -C "$t/land" cherry-pick "$rev" || exit 1
    done
  fi
  git -C "$t/land" push -q origin main
  git fetch -q origin
  if [[ "$1" == rebase ]]; then
    if git merge-base --is-ancestor wt/p origin/main; then return 1; fi
  fi
}
# shellcheck disable=SC2317,SC2329
stack_base_case() {
  stack_fixture
  case "$1" in
    unmerged)
      [[ "$(bash scripts/worktree.sh base c)" == wt/p ]] || return 1
      stack_diff wt/p
      echo more >"$p/more.txt"; git -C "$p" add -A; git -C "$p" commit -qm more
      [[ "$(bash scripts/worktree.sh base c)" == wt/p ]] || return 1
      stack_diff wt/p ;;
    merge|rebase)
      stack_land "$1"
      local expected=wt/p
      [[ "$1" != merge ]] || expected=origin/main
      [[ "$(bash scripts/worktree.sh base c)" == "$expected" ]] || return 1
      stack_diff "$expected" ;;
  esac
}
# shellcheck disable=SC2317,SC2329
stack_rewrite() {
  case "$1" in
    amend|again) echo amended >"$p/parent.txt"; git -C "$p" commit -qam amended --amend ;;
    squash) git -C "$p" reset --soft "$parent_base"; echo rewritten >>"$p/work/p/plan.md"; echo changed >"$p/parent.txt"; git -C "$p" add -A; git -C "$p" commit -qm squashed ;;
    partial) git -C "$p" reset --soft HEAD~1; git -C "$p" commit -qm partial ;;
    drop) git -C "$p" reset --hard HEAD~1 ;;
    rebase)
      echo upstream >"$t/land/upstream.txt"; git -C "$t/land" add -A; git -C "$t/land" commit -qm upstream
      git -C "$t/land" push -q origin main; git fetch -q origin
      git -C "$p" rebase origin/main ;;
  esac
}
# shellcheck disable=SC2317,SC2329
stack_rewrite_case() {
  stack_fixture
  stack_rewrite "$1"
  if [[ "$1" == again ]]; then
    git -C "$c" rebase --onto wt/p "$fork"
    fork=$(git rev-parse wt/p)
    echo twice >"$p/parent.txt"; git -C "$p" commit -qam twice --amend
  fi
  local base command main_before
  base=$(bash scripts/worktree.sh base c 2>"$t/note")
  [[ "$base" == "$fork" && "$base" != wt/p && "$base" != origin/main ]] || return 1
  stack_diff "$base"
  grep -q 'rebase --onto wt/p' "$t/note"
  command=$(sed 's/^.*to pick it up: //' "$t/note")
  if [[ "$1" == amend ]]; then
    git worktree remove "$c"
    [[ "$(bash scripts/worktree.sh base c 2>"$t/no-worktree-note")" == "$base" ]] || return 1
    if grep -q rebase "$t/no-worktree-note"; then return 1; fi
    grep -q 'harness worktree add c' "$t/no-worktree-note"
    c=$(bash scripts/worktree.sh add c)
    [[ "$(bash scripts/worktree.sh base c 2>"$t/note")" == "$base" ]] || return 1
    command=$(sed 's/^.*to pick it up: //' "$t/note")
    [[ "$command" == "git -C $(printf '%q' "$c") rebase --onto wt/p $fork" ]] || return 1
  fi
  main_before=$(git rev-parse main)
  bash -c "$command"
  [[ "$(git rev-parse main)" == "$main_before" ]] || return 1
  [[ "$(bash scripts/worktree.sh base c)" == wt/p ]] || return 1
  stack_diff wt/p
}
# shellcheck disable=SC2317,SC2329
stack_release_case() {
  stack_fixture
  case "$1" in
    advanced) echo unrelated >"$t/land/unrelated.txt"; git -C "$t/land" add -A; git -C "$t/land" commit -qm unrelated; git -C "$t/land" push -q origin main ;;
    rewritten|amended-landed) stack_rewrite amend ;;
    expired) git reflog expire --expire=now --expire-unreachable=now refs/heads/wt/p ;;
  esac
  case "$1" in landed|amended-landed) stack_land rebase ;; esac
  local status=0 command
  bash scripts/release.sh c >"$t/out" 2>"$t/err" || status=$?
  [[ "$status" -ne 0 && "$(cat "$c/VERSION")" == 2026.1.0 ]] || return 1
  case "$1" in
    landed|amended-landed)
      grep -q "restack first: git -C .* rebase --onto origin/main $fork" "$t/err"
      command=$(sed -n 's/^.*restack first: //p' "$t/err")
      bash -c "$command"
      [[ "$(bash scripts/worktree.sh base c)" == origin/main ]] || return 1
      stack_diff origin/main
      status=0
      bash scripts/release.sh c >"$t/out" 2>"$t/err" || status=$?
      [[ "$status" -ne 0 ]] || return 1
      if grep -q 'stacked on' "$t/err"; then return 1; fi
      [[ "$(cat "$c/VERSION")" == 2026.1.0 ]] || return 1 ;;
    *) grep -q 'has not landed' "$t/err"; ! grep -q 'is stale' "$t/err" ;;
  esac
}
# shellcheck disable=SC2317,SC2329
stack_edge_case() {
  if [[ "$1" == registry ]]; then stack_fixture registry; else stack_fixture; fi
  case "$1" in
    missing-parent)
      git worktree remove --force "$p"; git branch -D wt/p
      local status=0
      bash scripts/worktree.sh base c >"$t/out" 2>"$t/err" || status=$?
      [[ "$status" == 2 ]] || return 1
      grep -q 'delete the Stacked on: line from wt/c:work/c/plan.md' "$t/err"
      status=0; bash scripts/codex-review.sh c >"$t/out" 2>"$t/err" || status=$?
      [[ "$status" == 2 && ! -e work/c/codex-review.md ]] || return 1 ;;
    missing-child)
      git worktree remove --force "$c"; git branch -D wt/c
      local status=0
      bash scripts/worktree.sh base c >"$t/out" 2>"$t/err" || status=$?
      [[ "$status" == 2 ]] || return 1
      grep -q 'wt/c missing' "$t/err" ;;
    fallback)
      git -C "$c" rm work/c/plan.md; git -C "$c" commit -qm remove-plan
      [[ "$(cd "$c"; bash "$t/r/scripts/worktree.sh" base c)" == wt/p ]] || return 1 ;;
    header)
      mkdir -p work/header; printf '# Header\n## Approach\nStacked on: p\n' >work/header/plan.md
      local h
      h=$(bash scripts/worktree.sh add header)
      if git merge-base --is-ancestor wt/p wt/header; then return 1; fi
      mkdir -p work/missing; printf '# Missing\nStacked on: absent\n' >work/missing/plan.md
      local status=0
      bash scripts/worktree.sh add missing >"$t/out" 2>"$t/err" || status=$?
      [[ "$status" == 1 ]] || return 1
      grep -q 'wt/absent' "$t/err"
      if git show-ref --verify --quiet refs/heads/wt/missing; then return 1; fi
      [[ -d "$h" ]] || return 1 ;;
    review)
      bash scripts/codex-review.sh c
      grep -q -- '--- DIFF (wt/p...wt/c' "$t/prompt"
      if grep -q 'diff --git a/parent.txt' "$t/prompt"; then return 1; fi
      grep -q 'diff --git a/child.txt' "$t/prompt" ;;
    fan)
      echo handoff >"$t/handoff"
      local status=0
      bash scripts/fan-exec.sh dispatch c "$t/handoff" 2 >"$t/out" 2>"$t/err" || status=$?
      [[ "$status" == 2 ]] || return 1
      grep -q 'fan mode does not support stacked units' "$t/err"
      [[ "$(git worktree list --porcelain | grep -c '^worktree ')" == 3 ]] || return 1 ;;
    errors)
      # shellcheck source=/dev/null
      source scripts/lib/project.sh
      resolve_project
      # shellcheck source=/dev/null
      source scripts/lib/stack.sh
      local failure status
      for failure in --fork-point --is-ancestor; do
        git() {
          if [[ "${1:-}" == merge-base && "${2:-}" == "$failure" ]]; then
            echo 'injected git error' >&2
            return 128
          fi
          command git "$@"
        }
        status=0
        review_base c >"$t/out" 2>"$t/err" || status=$?
        [[ "$status" == 2 && ! -s "$t/out" ]] || return 1
        grep -q 'injected git error' "$t/err"
        unset -f git
      done ;;
    registry)
      [[ ! -e work/p/plan.md && ! -e work/c/plan.md ]] || return 1
      [[ ! -e "$p/work/p/plan.md" && ! -e "$c/work/c/plan.md" ]] || return 1
      [[ -f "$HARNESS_HOME/projects/x/work/c/plan.md" ]] || return 1
      [[ "$(bash scripts/worktree.sh base c)" == wt/p ]] || return 1
      stack_land merge
      [[ "$(bash scripts/worktree.sh base c)" == origin/main ]] || return 1 ;;
  esac
}
# shellcheck disable=SC2317,SC2329
stack_followup_case() {
  local scenario="$1" status=0 before target=wt/p out base
  case "$scenario" in registry-*) stack_fixture registry ;; *) stack_fixture ;; esac
  case "$scenario" in
    gained) echo more >"$p/more"; git -C "$p" add more; git -C "$p" commit -qm more ;;
    amended|registry-amended|hint) stack_rewrite amend ;;
    landed|second|release-hint) stack_land rebase; target=origin/main ;;
    rewritten-landed) stack_rewrite amend; stack_land rebase; target=origin/main ;;
    merge|registry-merge) stack_land merge; target=origin/main ;;
    missing) git worktree remove --force "$p"; git branch -D wt/p ;;
    no-worktree|primary) git worktree remove "$c"; if [[ "$scenario" == primary ]]; then rm -rf work/p work/c; git checkout -q wt/c || return 1; fi ;;
    dirty) echo dirty >"$c/dirty" ;;
    no-fork|warning|warning-merged|warning-no-worktree) stack_rewrite amend; if [[ "$scenario" == warning-merged ]]; then stack_land merge; fi; git reflog expire --expire=now --expire-unreachable=now refs/heads/wt/p; if [[ "$scenario" == warning-no-worktree ]]; then git worktree remove "$c"; fi ;;
    conflict) echo child >"$c/parent.txt"; git -C "$c" commit -qam conflict; stack_rewrite amend ;;
    unstacked) mkdir -p work/u; echo '# U' >work/u/plan.md ;;
  esac
  before=$(git rev-parse wt/c) || return 1
  case "$scenario" in
    warning|warning-merged|warning-no-worktree)
      status=0; git merge-base --fork-point wt/p wt/c >/dev/null || status=$?
      [[ "$status" == 1 ]] || return 1
      status=0; bash scripts/worktree.sh base c >"$t/out" 2>"$t/err" || status=$?
      [[ "$status" == 0 && "$(cat "$t/out")" == origin/main ]] || return 1
      grep -q 'warning: no fork point' "$t/err" || return 1
      if [[ "$scenario" == warning-no-worktree ]]; then
        ! grep -q 'git -C' "$t/err" || return 1
        grep -q 'harness worktree add c' "$t/err" || return 1
        grep -q 'harness worktree base c' "$t/err" || return 1
      fi
      return 0 ;;
    release-hint)
      status=0; bash scripts/release.sh c >"$t/out" 2>"$t/err" || status=$?
      [[ "$status" != 0 ]] || return 1
      grep -q 'run: harness worktree restack c, or restack first:' "$t/err" || return 1 ;;
    registry-release)
      printf '# Child\nStacked on: p\nPlan verdict: APPROVE\nCode-review verdict: APPROVE\nReviewed-SHA: %s\n' "$(git rev-parse wt/c)" >"$HARNESS_HOME/projects/x/work/c/plan.md"
      status=0; bash scripts/release.sh c >"$t/out" 2>"$t/err" || status=$?
      [[ "$status" != 0 ]] || return 1
      grep -q 'stacked on p.*harness worktree restack c does the rebase)' "$t/err" || return 1
      return 0 ;;
    hint)
      bash scripts/worktree.sh base c >"$t/out" 2>"$t/err" || return 1
      grep -q 'run: harness worktree restack c, or to pick it up:' "$t/err" || return 1 ;;
  esac
  if [[ "$scenario" == unstacked ]]; then slug=u; else slug=c; fi
  status=0; bash scripts/worktree.sh restack "$slug" >"$t/out" 2>"$t/err" || status=$?
  case "$scenario" in
    missing|no-worktree|primary|dirty|no-fork|conflict|unstacked)
      [[ "$status" == 1 && "$(git rev-parse wt/c)" == "$before" ]] || return 1
      case "$scenario" in missing) out='wt/p is gone'; grep -q 'rebase -i' "$t/err" || return 1 ;; no-worktree|primary) out='no worktree for' ;; dirty) out='has uncommitted changes' ;; no-fork) out='no fork point' ;; conflict) out='restack conflicted; aborted'; [[ ! -d "$(git -C "$c" rev-parse --git-path rebase-merge)" ]] || return 1 ;; unstacked) out='not stacked' ;; esac
      grep -q "$out" "$t/err" || return 1
      if [[ "$scenario" == missing ]]; then status=0; bash scripts/worktree.sh base c >"$t/out" 2>"$t/err" || status=$?; [[ "$status" == 2 ]] || return 1; grep -q 'delete the Stacked on: line' "$t/err" || return 1; grep -q 'rebase -i' "$t/err" || return 1; fi
      return 0 ;;
    untouched|registry-untouched)
      [[ "$status" == 0 && "$(git rev-parse wt/c)" == "$before" ]] || return 1
      grep -q 'already on wt/p' "$t/out" || return 1
      if [[ "$scenario" == registry-untouched ]]; then grep -q 'rebase -i' "$t/err" || return 1; fi
      return 0 ;;
  esac
  [[ "$status" == 0 ]] || return 1
  grep -q "restacked wt/c onto $target" "$t/out" || return 1
  git merge-base --is-ancestor "$target" wt/c || return 1
  [[ "$(git log --format=%s "$target..wt/c" | sort)" == "$(printf 'Record plan for c\nchild\n' | sort)" || "$scenario" == registry-* && "$(git log --format=%s "$target..wt/c")" == child ]] || return 1
  base=$(bash scripts/worktree.sh base c) || return 1
  stack_diff "$base" || return 1
  [[ "$(git log --format=%s "$base...wt/c" | sort)" == "$(git log --format=%s "$target..wt/c" | sort)" ]] || return 1
  if [[ "$scenario" == second ]]; then
    echo changed >"$t/land/parent.txt"; git -C "$t/land" commit -qam later; git -C "$t/land" push -q origin main
    bash scripts/worktree.sh restack c >"$t/out" 2>"$t/err" || return 1
    [[ "$(git log --format=%s origin/main..wt/c | sort)" == "$(printf 'Record plan for c\nchild\n' | sort)" ]] || return 1
    base=$(bash scripts/worktree.sh base c) || return 1; stack_diff "$base" || return 1
    [[ "$(git log --format=%s "$base...wt/c" | sort)" == "$(printf 'Record plan for c\nchild\n' | sort)" ]] || return 1
  fi
  if [[ "$target" == origin/main && "$scenario" != registry-* ]]; then
    status=0; bash scripts/release.sh c >"$t/out" 2>"$t/err" || status=$?
    [[ "$status" != 0 ]] || return 1
    ! grep -q 'stacked on\|is stale' "$t/err" || return 1
  fi
}
# shellcheck disable=SC2317,SC2329
stack_near_case() {
  local line="$1" expected="$2" status=0
  stack_fixture
  mkdir -p work/n
  printf '# N\n%b\n' "$line" >work/n/plan.md
  bash scripts/worktree.sh add n >"$t/out" 2>"$t/err" || return 1
  if [[ "$expected" == warn ]]; then
    grep -q 'warning: ignoring near-miss stack line' "$t/err" || return 1
    git merge-base --is-ancestor wt/p wt/n && return 1
  else
    ! grep -q 'warning: ignoring near-miss stack line' "$t/err" || return 1
  fi
  return "$status"
}
export -f stack_fixture stack_diff stack_land stack_rewrite stack_followup_case stack_near_case
for scenario in untouched gained amended landed rewritten-landed merge second missing no-worktree primary dirty no-fork conflict unstacked warning warning-merged warning-no-worktree hint release-hint registry-release registry-untouched registry-amended registry-merge; do
  # shellcheck disable=SC2016
  check "stack followup $scenario" bash -e -c 'stack_followup_case "$1"' _ "$scenario"
done
for line in 'stacked on: p' 'Stacked on p' '**Stacked on:** p' 'Stacked on: P'; do
  # shellcheck disable=SC2016
  check "stack near miss $line" bash -e -c 'stack_near_case "$1" warn' _ "$line"
done
for line in 'Stacked on: p' 'ordinary' '## Approach\nStacked on: p' '## Approach\nstacked on: p' 'Stacked onboarding flow' 'prefix stacked on: p'; do
  # shellcheck disable=SC2016
  check "stack silent $line" bash -e -c 'stack_near_case "$1" silent' _ "$line"
done
export -f stack_fixture stack_diff stack_land stack_base_case stack_rewrite stack_rewrite_case stack_release_case stack_edge_case
for scenario in unmerged merge rebase; do
  # shellcheck disable=SC2016
  check "stack base $scenario" bash -e -c 'stack_base_case "$1"' _ "$scenario"
done
for scenario in amend squash rebase partial drop again; do
  # shellcheck disable=SC2016
  check "stack rewrite $scenario" bash -e -c 'stack_rewrite_case "$1"' _ "$scenario"
done
for scenario in unmerged advanced rewritten expired landed amended-landed; do
  # shellcheck disable=SC2016
  check "stack release $scenario" bash -e -c 'stack_release_case "$1"' _ "$scenario"
done
for scenario in missing-parent missing-child fallback header review fan errors registry; do
  # shellcheck disable=SC2016
  check "stack edge $scenario" bash -e -c 'stack_edge_case "$1"' _ "$scenario"
done


# Integration branch fixtures use a separate registry and real remote refs.
# shellcheck disable=SC2317,SC2329
integration_case() {
  local scenario="$1" t repo state wt rc
  t=$(mktemp -d "${TMPDIR:-/tmp}/integration.XXXXXX")
  export HARNESS_HOME="$t/home" WORKTREES_DIR="$t/wts"
  [[ "$scenario" != no-config ]] || unset WORKTREES_DIR
  export GIT_AUTHOR_NAME=Tester GIT_AUTHOR_EMAIL=test@example.com
  export GIT_COMMITTER_NAME=Tester GIT_COMMITTER_EMAIL=test@example.com
  mkdir -p "$HARNESS_HOME"
  git init -q --bare -b main "$t/origin.git"
  git clone -q "$t/origin.git" "$t/repo" 2>/dev/null
  repo="$t/repo"; cd "$repo" || return 1
  git commit -q --allow-empty -m main && git push -q origin main
  git checkout -qb dev && git commit -q --allow-empty -m dev && git push -q origin dev && git checkout -q main
  state="$repo"
  case "$scenario" in
    registry|registry-base) state="$HARNESS_HOME/projects/x"; mkdir -p "$state"; printf 'root=%s\nsubdir=\n' "$repo" >"$state/project" ;;
  esac
  case "$scenario" in
    dev|dev-base|registry|registry-base|release) echo 'integration_branch: dev' >"$state/config.yaml" ;;
    quoted) echo 'integration_branch: "dev"' >"$state/config.yaml" ;;
    missing|missing-base) echo 'integration_branch: nope' >"$state/config.yaml" ;;
    invalid) echo "integration_branch: 'bad..name'" >"$state/config.yaml" ;;
    main) echo 'integration_branch: main' >"$state/config.yaml" ;;
    unset) : >"$state/config.yaml" ;;
  esac
  case "$scenario" in
    release) rc=0; bash "$ROOT/harness/scripts/release.sh" x >"$t/out" 2>"$t/err" || rc=$?; [[ $rc -ne 0 ]] || return 1; grep -q integration_branch "$t/err" ;;
    missing|invalid) rc=0; bash "$ROOT/harness/scripts/worktree.sh" add x >"$t/out" 2>"$t/err" || rc=$?; [[ $rc -ne 0 ]] || return 1; ! git show-ref --verify --quiet refs/heads/wt/x || return 1; grep -q integration_branch "$t/err" || return 1; if [[ "$scenario" == missing ]]; then grep -q nope "$t/err"; else grep -q "invalid integration_branch" "$t/err"; fi ;;
    dev-base) git branch wt/x main; [[ "$(bash "$ROOT/harness/scripts/worktree.sh" base x)" == origin/dev ]] ;;
    missing-base) git branch wt/x main; rc=0; bash "$ROOT/harness/scripts/worktree.sh" base x >"$t/out" 2>"$t/err" || rc=$?; [[ $rc -ne 0 ]] || return 1; grep -q nope "$t/err" ;;
    *) wt=$(bash "$ROOT/harness/scripts/worktree.sh" add x) || return 1
       case "$scenario" in dev|quoted|registry|registry-base) [[ "$(git -C "$wt" log -1 --format=%s)" == dev ]] || return 1; [[ "$(bash "$ROOT/harness/scripts/worktree.sh" base x)" == origin/dev ]] || return 1 ;;
       *) [[ "$(git -C "$wt" log -1 --format=%s)" == main ]] || return 1; [[ "$(bash "$ROOT/harness/scripts/worktree.sh" base x)" == origin/main ]] || return 1 ;; esac ;;
  esac
}
export -f integration_case
for scenario in dev dev-base quoted unset main no-config registry registry-base missing missing-base invalid release; do
  # shellcheck disable=SC2016
  check "integration branch $scenario" bash -e -c 'integration_case "$1"' _ "$scenario"
done

# Linked-worktree fixtures keep real data only in the primary checkout.
# shellcheck disable=SC2317,SC2329
notebook_fixture() {
  local t
  t=$(mktemp -d "$TMP/notebook.XXXXXX") || return 1
  t=$(cd -P "$t" && pwd) || return 1
  export NBT="$t" TMPDIR="$TMP/nbtmp"
  mkdir -p "$TMPDIR" || return 1
  TMPDIR=$(cd -P "$TMPDIR" && pwd) || return 1
  export TMPDIR
  mkdir -p "$TMPDIR" "$t/repo/sub/contracts" "$t/repo/sub/nb" "$t/bin" || return 1
  git init -q "$t/repo" || return 1
  printf 'data/\n' >"$t/repo/.gitignore"
  printf '{"cells":[{"metadata":{"tags":["parameters"]}}]}\n' >"$t/repo/sub/nb/a.ipynb"
  cp "$t/repo/sub/nb/a.ipynb" "$t/repo/sub/nb/b.ipynb" || return 1
  printf '{"path":"data/a.csv","columns":{"id":"int","value":"float","flag":"bool","date":"any"},"rows":[2,2]}\n' >"$t/repo/sub/contracts/a.json"
  git -C "$t/repo" add . || return 1
  git -C "$t/repo" -c user.name=T -c user.email=t@t commit -qm init || return 1
  git -C "$t/repo" worktree add -qb fixture "$t/wt" || return 1
  mkdir -p "$t/repo/sub/data" || return 1
  printf '\357\273\277id,value,flag,date\n1,2.5,true,anything\n2,3.0,0,other\n' >"$t/repo/sub/data/a.csv"
  cat >"$t/bin/papermill" <<'STUB'
#!/usr/bin/env bash
notebook=$1
printf '%s\n' "$@" >>"$NBT/argv"
printf 'output\n' >"$2"
while [[ $# -gt 0 ]]; do
  if [[ $1 == -p && ${2:-} == out_dir ]]; then printf 'side effect\n' >"$3/side-effect"; break; fi
  shift
done
if grep -q RAISE "$notebook"; then echo boom >&2; exit 1; fi
STUB
  chmod +x "$t/bin/papermill" || return 1
  export PATH="$t/bin:$PATH"
  cd "$t/wt/sub" || return 1
}
# shellcheck disable=SC2317,SC2329
nb_case() (
  local scenario="$1" out rc=0 kept
  notebook_fixture || return 1
  case "$scenario" in
    idle-subdir) mkdir -p "$NBT/wt/new"; cd "$NBT/wt/new" || return 1; out=$(bash "$ROOT/harness/examples/gate.d/nb-exec.sh") || return 1; [[ "$out" == *'no notebooks listed'* ]] || return 1 ;;
    idle) out=$(bash "$ROOT/harness/examples/gate.d/nb-exec.sh") || return 1; [[ "$out" == *'no notebooks listed'* ]] || return 1 ;;
    missing) NB_EXEC_NOTEBOOKS=absent bash "$ROOT/harness/examples/gate.d/nb-exec.sh" ;;
    no-parameters) printf '{"cells":[],"metadata":{"papermill":{"parameters":{}}}}' >nb/a.ipynb; NB_EXEC_NOTEBOOKS=nb/a.ipynb bash "$ROOT/harness/examples/gate.d/nb-exec.sh"; rc=$?; [[ ! -s "$NBT/argv" ]] || return 2; return "$rc" ;;
    no-papermill) mkdir "$NBT/restricted"; for x in bash git mktemp tail dirname; do ln -s "$(command -v "$x")" "$NBT/restricted/$x" || return 1; done; PATH="$NBT/restricted" NB_EXEC_NOTEBOOKS=nb/a.ipynb /bin/bash "$ROOT/harness/examples/gate.d/nb-exec.sh" ;;
    tmpdir-slash) NB_EXEC_NOTEBOOKS=nb/a.ipynb TMPDIR="$TMPDIR/" bash "$ROOT/harness/examples/gate.d/nb-exec.sh" >/dev/null || return 1; grep -F "$TMPDIR/nb-exec." "$NBT/argv" || return 1; ! grep -F '//nb-exec.' "$NBT/argv" || return 1 ;;
    success|override) export NB_EXEC_NOTEBOOKS=nb/a.ipynb NB_EXEC_KERNEL=testkernel; if [[ "$scenario" == override ]]; then mkdir -p "$NBT/override/data" || return 1; cp "$NBT/repo/sub/data/a.csv" "$NBT/override/data/a.csv" || return 1; export NB_DATA_ROOT="$NBT/override"; fi; out=$(bash "$ROOT/harness/examples/gate.d/nb-exec.sh") || return 1; [[ "$out" == *'nb-exec: ok nb/a.ipynb'* ]] || return 1; grep -Fx -- '--cwd' "$NBT/argv" || return 1; grep -Fx 'nb' "$NBT/argv" || return 1; grep -Fx 'smoke' "$NBT/argv" || return 1; grep -Fx '1' "$NBT/argv" || return 1; grep -Fx '600' "$NBT/argv" || return 1; grep -Fx 'testkernel' "$NBT/argv" || return 1; if [[ "$scenario" == override ]]; then grep -Fx "$NBT/override" "$NBT/argv" || return 1; else grep -Fx "$NBT/repo/sub" "$NBT/argv" || return 1; fi; grep -F "$TMPDIR/nb-exec." "$NBT/argv" || return 1; [[ -z "$(git status --porcelain)" ]] || return 1 ;;
    failure)
      printf '{"cells":[{"metadata":{"tags":["parameters"]},"source":"RAISE"}]}' >nb/a.ipynb
      NB_EXEC_NOTEBOOKS=nb/a.ipynb:nb/b.ipynb bash "$ROOT/harness/examples/gate.d/nb-exec.sh" >"$NBT/out" 2>"$NBT/err" || rc=$?
      [[ $rc -eq 1 ]] || return 1; grep -F 'FAILED nb/a.ipynb' "$NBT/err" || return 1; grep -F 'nb/b.ipynb' "$NBT/argv" || return 1; kept=$(sed -n 's/^nb-exec: kept output //p' "$NBT/err"); [[ "$kept" == "$TMPDIR"/* && -f "$kept/a.ipynb" && -f "$kept/out/side-effect" ]] || return 1; git checkout -- nb/a.ipynb || return 1; [[ -z "$(git status --porcelain)" ]] || return 1 ;;
    contracts-fail|contracts-pass) mkdir "$NBT/hooks" || return 1; cp "$ROOT/harness/examples/gate.d/"{nb-exec,data-contract}.sh "$NBT/hooks/" || return 1
      if [[ "$scenario" == contracts-fail ]]; then rm "$NBT/repo/sub/data/a.csv" || return 1; fi
      NB_EXEC_NOTEBOOKS=nb/a.ipynb bash "$NBT/hooks/nb-exec.sh" >"$NBT/out" 2>"$NBT/err" || rc=$?
      if [[ "$scenario" == contracts-fail ]]; then [[ $rc -eq 1 && ! -s "$NBT/argv" ]] || return 1; grep -q 'nb-exec: skipped; data contracts failed' "$NBT/err" || return 1
      else [[ $rc -eq 0 && -s "$NBT/argv" ]] || return 1; fi ;;
    missing-subdir) mkdir -p "$NBT/wt/new"; cd "$NBT/wt/new" || return 1; NB_EXEC_NOTEBOOKS=x bash "$ROOT/harness/examples/gate.d/nb-exec.sh" ;;
  esac
)
# shellcheck disable=SC2317,SC2329
contract_case() (
  local scenario="$1"
  notebook_fixture || return 1
  case "$scenario" in
    idle-subdir) mkdir -p "$NBT/wt/new"; cd "$NBT/wt/new" || return 1; out=$(bash "$ROOT/harness/examples/gate.d/data-contract.sh") || return 1; [[ "$out" == *'no contracts'* ]] || return 1 ;;
    idle) rm -rf contracts; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    override) mkdir -p "$NBT/override/data"; cp "$NBT/repo/sub/data/a.csv" "$NBT/override/data/a.csv"; rm "$NBT/repo/sub/data/a.csv" || return 1; NB_DATA_ROOT="$NBT/override" bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    blank) printf "\n\n" >>"$NBT/repo/sub/data/a.csv"; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    pass) bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    cap) printf '3,abc,true,x\n' >>"$NBT/repo/sub/data/a.csv"; sed 's/\[2,2\]/[3,3]/' contracts/a.json >contracts/b.json; rm contracts/a.json; DATA_CONTRACT_SCAN_ROWS=2 bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    wide) printf '3,4.0,true,x,surplus\n' >>"$NBT/repo/sub/data/a.csv"; sed 's/\[2,2\]/[3,3]/; s/"rows"/"extra_columns":"allow","rows"/' contracts/a.json >contracts/b.json; rm contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    wide-after-cap) printf '3,4.0,true,x,surplus\n' >>"$NBT/repo/sub/data/a.csv"; sed 's/\[2,2\]/[3,3]/' contracts/a.json >contracts/b.json; rm contracts/a.json; DATA_CONTRACT_SCAN_ROWS=2 bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    wide-twice) printf '3,4.0,true,x,surplus\n4,5.0,true,x,surplus\n' >>"$NBT/repo/sub/data/a.csv"; sed 's/\[2,2\]/[4,4]/' contracts/a.json >contracts/b.json; rm contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    missing-column) sed 's/"date":"any"/"absent":"any"/' contracts/a.json >contracts/b.json; rm contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    extra) sed 's/,"date":"any"//' contracts/a.json >contracts/b.json; rm contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    allow) sed 's/,"date":"any"//; s/"rows"/"extra_columns":"allow","rows"/' contracts/a.json >contracts/b.json; rm contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    int|float|bool) case "$scenario" in int) sed 's/^1,2.5/x,2.5/' "$NBT/repo/sub/data/a.csv" >"$NBT/file" ;; float) sed 's/2.5/abc/' "$NBT/repo/sub/data/a.csv" >"$NBT/file" ;; bool) sed 's/true/maybe/' "$NBT/repo/sub/data/a.csv" >"$NBT/file" ;; esac; cp "$NBT/file" "$NBT/repo/sub/data/a.csv"; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    under|over) if [[ "$scenario" == under ]]; then printf '3,3'; else printf '0,1'; fi >"$NBT/range"; sed "s/2,2/$(cat "$NBT/range")/" contracts/a.json >contracts/b.json; rm contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    missing) rm "$NBT/repo/sub/data/a.csv"; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    malformed) echo '{' >contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    unsupported) mv "$NBT/repo/sub/data/a.csv" "$NBT/repo/sub/data/a.txt"; sed 's/a.csv/a.txt/' contracts/a.json >contracts/b.json; rm contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    both) cp contracts/a.json contracts/b.json; rm "$NBT/repo/sub/data/a.csv"; bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    no-arrow) python3 -m venv --without-pip "$NBT/nopa" || return 1; touch "$NBT/repo/sub/data/a.parquet"; sed 's/a.csv/a.parquet/' contracts/a.json >contracts/b.json; rm contracts/a.json; PATH="$NBT/nopa/bin:$PATH" bash "$ROOT/harness/examples/gate.d/data-contract.sh" ;;
    arrow) python3 -I -c 'import pyarrow' 2>/dev/null || { return 0; }; python3 -c 'import pyarrow as p, pyarrow.parquet as q, sys; q.write_table(p.table({"id":[1,2]}),sys.argv[1])' "$NBT/repo/sub/data/a.parquet" || return 1; printf '{"path":"data/a.parquet","columns":{"id":"int"},"rows":[2,2]}' >contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" || return 1; sed 's/"int"/"str"/' contracts/a.json >contracts/b.json; rm contracts/a.json; bash "$ROOT/harness/examples/gate.d/data-contract.sh" >/dev/null 2>"$NBT/err" && return 1; grep -q 'expected str' "$NBT/err" || return 1 ;;
  esac
)
export ROOT TMP
export -f notebook_fixture nb_case contract_case
for scenario in idle idle-subdir success override tmpdir-slash failure contracts-fail contracts-pass; do check "nb-exec $scenario" nb_case "$scenario"; done
check_exit 'nb-exec missing notebook' 1 'missing notebook' nb_case missing
check_exit 'nb-exec no parameters' 1 'has no parameters-tagged cell' nb_case no-parameters
check_exit 'nb-exec missing papermill' 1 'papermill not found' nb_case no-papermill
check_exit 'nb-exec missing primary subfolder' 1 'in the primary checkout' nb_case missing-subdir
if python3 -I -c 'import pyarrow' 2>/dev/null; then echo 'data-contract: pyarrow parquet case ran'; else echo 'data-contract: pyarrow unavailable; parquet case skipped'; fi
for scenario in pass override cap allow arrow blank idle-subdir; do check "data-contract $scenario" contract_case "$scenario"; done
# shellcheck disable=SC2016
check 'data-contract idle' bash -c 'out=$(contract_case idle) || exit 1; grep -q "no contracts" <<<"$out"'
for pair in 'missing-column:missing column' 'wide:row 3 has 5 fields, header has 4' 'wide-after-cap:row 3 has 5 fields, header has 4' 'extra:extra column' 'int:expected int' 'float:expected float' 'bool:expected bool' 'under:row count' 'over:row count' 'missing:primary checkout' 'malformed:bad contract' 'unsupported:unsupported format' 'no-arrow:parquet needs pyarrow'; do
  check_exit "data-contract ${pair%%:*}" 1 "${pair#*:}" contract_case "${pair%%:*}"
done
# shellcheck disable=SC2016
check 'data-contract wide-twice' bash -c 'err=$(contract_case wide-twice 2>&1 >/dev/null); s=$?; [[ $s -eq 1 ]] || exit 1; [[ $(grep -c "row [0-9]* has [0-9]* fields, header has [0-9]*" <<<"$err") -eq 1 ]] || exit 1; grep -q "row 3 has 5 fields, header has 4" <<<"$err"'
# shellcheck disable=SC2016
check 'data-contract reports both contracts' bash -c 'err=$(contract_case both 2>&1 >/dev/null); s=$?; [[ $s -eq 1 ]] || exit 1; grep -q a.json <<<"$err" || exit 1; grep -q b.json <<<"$err"'

# --- night queue: isolated repository and canned session
# shellcheck disable=SC2016,SC2317,SC2329 # Invoked indirectly by check.
night_case() (
  local scenario=$1 tmp repo out advanced rc=0
  tmp=$(mktemp -d) || exit 1
  trap 'rm -rf "$tmp"' EXIT
  export HARNESS_HOME="$tmp/home"
  export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
  export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
  git init -q --bare "$tmp/origin.git" || exit 1
  git init -q -b main "$tmp/repo" || exit 1
  cd "$tmp/repo" || exit 1
  repo=$(pwd -P)
  git remote add origin "$tmp/origin.git"
  cat > "$tmp/stub" <<'STUB'
#!/usr/bin/env bash
path=$(sed -n 's/^Decision file: //p')
printf 'Question: test\nRecommended: test\nBlocked: test\n' > "$path"
STUB
  chmod +x "$tmp/stub"
  printf "night:\n  command: '%s'\n  unit_timeout: 1m\n" "$tmp/stub" > config.yaml
  printf "architecture\n" > ARCHI.md
  git add config.yaml ARCHI.md && git commit -qm init && git push -qu origin main || exit 1
  mkdir -p work/a work/b
  printf 'Plan verdict: APPROVE\n' | tee work/a/plan.md > work/b/plan.md
  if [[ $scenario == config-urls ]]; then
    local prefix name url push fetch
    prefix=$(sed -n "s/^  command: '\(.*\) claude .*/\1/p" "$ROOT/config.yaml")
    [[ -n $prefix ]] || exit 1
    for name in scp ssh https; do
      case $name in
        scp) url=git@github.com:o/r.git ;;
        ssh) url=ssh://git@github.com/o/r.git ;;
        https) url=https://github.com/o/r.git ;;
      esac
      git remote add "$name" "$url" || exit 1
      push=$(bash -c "$prefix git remote get-url --push $name") || exit 1
      fetch=$(bash -c "$prefix git remote get-url $name") || exit 1
      [[ $push == /nonexistent/no-pusho/r.git && $fetch == "$url" ]] || exit 1
    done
    exit 0
  fi
  case "$scenario" in
    no-slugs) set -- ;;
    invalid) set -- "../bad" ;;
    tracked) git add work/a/plan.md; git commit -qm shipped; set -- a ;;
    registry) mkdir -p "$HARNESS_HOME/projects/test"; printf 'root=%s\n' "$repo" > "$HARNESS_HOME/projects/test/project"; set -- a ;;
    worktree) git worktree add -qb other "$tmp/linked"; cd "$tmp/linked" || exit 1; set -- a ;;
    timeout) printf '#!/usr/bin/env bash\nsleep 2\n' > "$tmp/stub"; printf "night:\n  command: '%s'\n  unit_timeout: 1s\n" "$tmp/stub" > config.yaml; git add config.yaml; git commit -qm timeout; git push -q origin main; set -- a ;;
    ready|archi-stale) cat > "$tmp/stub" <<'STUB'
#!/usr/bin/env bash
path=$(sed -n 's/^Decision file: //p')
slug=${path%/.decision.md}; slug=${slug##*/}
git checkout -qb "wt/$slug"
if [[ ${NIGHT_STALE:-} == 1 ]]; then
  printf 'changed\n' >> config.yaml
  git add config.yaml
  GIT_AUTHOR_DATE='2030-01-01T00:00:00Z' GIT_COMMITTER_DATE='2030-01-01T00:00:00Z' git commit -qm source
fi
git add "work/$slug/plan.md"
printf 'Code-review verdict: APPROVE\nCodex-review verdict: APPROVE\n' >> "work/$slug/plan.md"
git add "work/$slug/plan.md" && git commit -qm review
git checkout -q main
mkdir -p "work/$slug"
git show "wt/$slug:work/$slug/plan.md" > "work/$slug/plan.md"
STUB
      [[ $scenario != archi-stale ]] || export NIGHT_STALE=1
      set -- a ;;
    no-timeout)
      mkdir "$tmp/bin"
      for dir in ${PATH//:/ }; do
        for tool in "$dir"/*; do
          [[ -x $tool && ! -d $tool && ${tool##*/} != timeout && ! -e $tmp/bin/${tool##*/} ]] || continue
          ln -s "$tool" "$tmp/bin/${tool##*/}" 2>/dev/null || :
        done
      done
      export PATH="$tmp/bin"; set -- a ;;
    decision-worktree) cat > "$tmp/stub" <<STUB
#!/usr/bin/env bash
path=\$(sed -n 's/^Decision file: //p')
bash "$ROOT/harness/scripts/worktree.sh" add a || exit 1
printf decision > "\$path"
STUB
      set -- a ;;
    pull-ref) printf '#!/usr/bin/env bash\ngit --git-dir="%s/origin.git" update-ref refs/pull/1/head HEAD\n' "$tmp" > "$tmp/stub"; set -- a ;;
    release-commit) cat > "$tmp/stub" <<'STUB'
#!/usr/bin/env bash
path=$(sed -n 's/^Decision file: //p'); slug=${path%/.decision.md}; slug=${slug##*/}
if [[ $slug == a ]]; then
  git branch "wt/$slug"
  git checkout -q "wt/$slug"
  git commit -q --allow-empty -m 'Release v9.9.9'
  git commit -q --allow-empty -m 'follow up'
  git checkout -q main
fi
STUB
      set -- a b ;;
    branch-after) printf '#!/usr/bin/env bash\ngit checkout -qb other\n' > "$tmp/stub"; set -- a b ;;
    dirty-after) printf '#!/usr/bin/env bash\nprintf dirty >> config.yaml\n' > "$tmp/stub"; set -- a b ;;
    local-last) printf '#!/usr/bin/env bash\nprintf changed >> config.yaml\ngit add config.yaml\ngit commit -qm local\n' > "$tmp/stub"; set -- a ;;
    fast-forward|sync-fail)
      git clone -q "$tmp/origin.git" "$tmp/other" 2>/dev/null
      git -C "$tmp/other" checkout -q main
      git -C "$tmp/other" commit -q --allow-empty -m advanced
      if [[ $scenario == sync-fail ]]; then
        git -C "$tmp/other" push -q origin main
        git commit -q --allow-empty -m local
      else
        git fetch -q "$tmp/other" main
        advanced=$(git rev-parse FETCH_HEAD)
        printf '#!/usr/bin/env bash\ngit update-ref refs/remotes/origin/main %s\ngit merge -q --ff-only origin/main\n' "$advanced" > "$tmp/stub"
      fi
      set -- a ;;
    tag) printf '#!/usr/bin/env bash\ngit tag unwanted 2>/dev/null || :\n' > "$tmp/stub"; set -- a b ;;
    local-commit) printf '#!/usr/bin/env bash\nprintf changed >> config.yaml\ngit add config.yaml\ngit commit -qm local\n' > "$tmp/stub"; set -- a b ;;
    push-url) git init -q --bare "$tmp/push.git"; git remote set-url --push origin "$tmp/push.git"; printf '#!/usr/bin/env bash\ngit push origin HEAD:refs/heads/unwanted\n' > "$tmp/stub"; set -- a b ;;
    revalidate)
      git clone -q "$tmp/origin.git" "$tmp/other" 2>/dev/null
      git -C "$tmp/other" checkout -q main
      mkdir -p "$tmp/other/work/b"
      cp work/b/plan.md "$tmp/other/work/b/plan.md"
      git -C "$tmp/other" add work/b/plan.md
      git -C "$tmp/other" commit -qm shipped
      git fetch -q "$tmp/other" main
      advanced=$(git rev-parse FETCH_HEAD)
      printf '#!/usr/bin/env bash\nrm work/b/plan.md\ngit update-ref refs/remotes/origin/main %s\ngit merge -q --ff-only origin/main\n' "$advanced" > "$tmp/stub"; set -- a b ;;
    quoted) printf '#!/usr/bin/env bash\nprintf "%%s %%s" "$FOO" "$1" > "%s/seen"\n' "$tmp" > "$tmp/stub"; printf "night:\n  command: 'FOO=bar %s arg'\n" "$tmp/stub" > config.yaml; git add config.yaml; git commit -qm quoted; git push -q origin main; set -- a ;;
    snapshot-fail) printf '#!/usr/bin/env bash\ngit remote set-url origin "%s/missing.git"\n' "$tmp" > "$tmp/stub"; set -- a b ;;
    interrupt-remote) printf '#!/usr/bin/env bash\ngit push -q origin HEAD:refs/heads/unwanted\necho $$ > "%s/pid"\nexec sleep 600\n' "$tmp" > "$tmp/stub"; set -- a b ;;
    interrupt-snapshot-fail) printf '#!/usr/bin/env bash\ngit remote set-url origin "%s/missing.git"\necho $$ > "%s/pid"\nexec sleep 600\n' "$tmp" "$tmp" > "$tmp/stub"; set -- a b ;;
    interrupt) cat > "$tmp/stub" <<STUB
#!/usr/bin/env bash
trap 'trap "" TERM; sleep 2; git tag interrupted; exit 0' TERM
sleep 600 &
echo \$\$ > "$tmp/pid"
wait
STUB
      set -- a b ;;

    remote) printf '#!/usr/bin/env bash\ngit push origin HEAD:refs/heads/unwanted\n' > "$tmp/stub"; set -- a b ;;
    unapproved) printf 'pending\n' > work/a/plan.md; set -- a ;;
    stacked) printf 'Stacked on: b\n' >> work/a/plan.md; set -- a ;;
    decision) touch work/a/.decision.md; set -- a ;;
    dirty) printf 'dirty\n' >> config.yaml; set -- a ;;
    branch) git checkout -qb other; set -- a ;;
    lock) mkdir -p "$HARNESS_HOME/night/repo/.lock"; set -- a ;;
    integration) printf 'integration_branch: dev\n' >> config.yaml; git add config.yaml; git commit -qm config; set -- a ;;
    empty) printf "night:\n  unit_timeout: 1m\nreviewer:\n  command: 'true'\n" > config.yaml; git add config.yaml; git commit -qm config; set -- a ;;
    dry) mkdir "$tmp/bin"; printf '#!/usr/bin/env bash\n[[ $1 != pull && $1 != fetch ]] || exit 99\nexec "%s" "$@"\n' "$(command -v git)" > "$tmp/bin/git"; chmod +x "$tmp/bin/git"; export PATH="$tmp/bin:$PATH"; set -- --dry-run a b ;;
    duplicate) set -- a a ;;
    resolve-fail) cd "$tmp" || exit 1; set -- a ;;
    run) set -- a ;;
  esac
  if [[ $scenario == interrupt* ]]; then
    bash "$ROOT/harness/scripts/night.sh" "$@" > "$tmp/out" 2>/dev/null &
    night_pid=$!
    for ((i=0; i<200; i++)); do [[ ! -f $tmp/pid ]] || break; sleep 0.05; done
    [[ -f $tmp/pid ]] || { kill "$night_pid"; exit 1; }
    kill -TERM "$night_pid"
    for ((i=0; i<100; i++)); do
      kill -0 "$night_pid" 2>/dev/null || break
      sleep 0.1
    done
    if kill -0 "$night_pid" 2>/dev/null; then
      kill -KILL "$night_pid" 2>/dev/null || :
      pkill -KILL -P "$(cat "$tmp/pid")" 2>/dev/null || :
      kill -KILL "$(cat "$tmp/pid")" 2>/dev/null || :
      wait "$night_pid" 2>/dev/null || :
      exit 1
    fi
    wait "$night_pid" || rc=$?
    out=$(cat "$tmp/out")
  else
    out=$(bash "$ROOT/harness/scripts/night.sh" "$@" 2>/dev/null) || rc=$?
  fi
  case "$scenario" in
    sync-fail) [[ $out == *'a: not run'* ]] || exit 1 ;;
    dirty-after|branch-after|local-commit) [[ $out == *'b: not run'* ]] || exit 1 ;;
  esac
  case "$scenario" in
    remote|push-url|sync-fail|dirty-after|branch-after|local-commit|local-last|snapshot-fail|interrupt*)
      for unit in "$@"; do
        [[ $(grep -c "^$unit: " "$HARNESS_HOME"/night/repo/*/digest.md) == 1 ]] || exit 1
      done ;;
  esac
  case "$scenario" in
    dry) [[ $rc == 0 && $out == $'a\nb' && ! -e $HARNESS_HOME/night/repo/.lock && ! -e work/a/.decision.md ]] ;;
    archi-stale) [[ $rc == 0 && $out == *'a: needs attention (archi stale)'* ]] ;;
    ready) [[ $rc == 0 && $out == *'a: ready for /4-release'* ]] ;;
    timeout) [[ $rc == 0 && $out == *'needs attention (exit 124;'* ]] ;;
    tag|release-commit) [[ $rc == 0 && $out == *'a: needs attention (release attempted)'* && $out == *'b: '* ]] && ls "$HARNESS_HOME"/night/repo/*/b.log >/dev/null 2>&1 ;;
    decision-worktree) [[ $rc == 0 && $out == *'a: needs decision'* ]] || exit 1
      bash "$ROOT/harness/scripts/worktree.sh" sync-artifacts a >/dev/null || exit 1
      [[ -z $(git ls-tree -r wt/a -- work/a/.decision.md) ]] ;;
    pull-ref) [[ $rc == 0 && $out != *'aborted:'* ]] ;;
    fast-forward) [[ $rc == 0 && $out != *'aborted:'* && $(git rev-parse main) == "$advanced" ]] ;;
    dirty-after|branch-after|local-last|sync-fail) [[ $rc == 1 && $out == *'aborted:'* && ! -e $HARNESS_HOME/night/repo/.lock ]] && ! ls "$HARNESS_HOME"/night/repo/*/b.log >/dev/null 2>&1 && { [[ $scenario != sync-fail ]] || { [[ $out == *'aborted: sync failed'* ]] && ! ls "$HARNESS_HOME"/night/repo/*/a.log >/dev/null 2>&1; }; } ;;
    local-commit) [[ $rc == 1 && $out == *'aborted:'* ]] && ! ls "$HARNESS_HOME"/night/repo/*/b.log >/dev/null 2>&1 ;;
    quoted) [[ $rc == 0 && $(cat "$tmp/seen") == 'bar arg' ]] ;;
    revalidate) [[ $rc == 0 && $out == *'b: skipped ('* && $out == *'b plan is tracked'* && $out == *'skipped: 1'* ]] && ! ls "$HARNESS_HOME"/night/repo/*/b.log >/dev/null 2>&1 ;;
    interrupt*)
      case "$scenario" in interrupt) expected='release attempted';; interrupt-remote) expected='remote changed';; *) expected='fact check failed';; esac
      [[ $rc == 1 && $out == *"a: interrupted ($expected)"* && $out == *'b: not run'* && $out == *'not run: 1'* && $out == *'needs attention: 1'* && $out == *'aborted: interrupted'* && ! -e $HARNESS_HOME/night/repo/.lock ]] && ! kill -0 "$(cat "$tmp/pid")" 2>/dev/null ;;
    snapshot-fail) [[ $rc == 1 && $out == *'a: needs attention (not classified)'* && $out == *'b: not run'* && $out == *'needs attention: 1'* && $out == *'aborted: remote snapshot failed'* ]] ;;
    remote|push-url) [[ $rc == 1 && $out == *'a: remote changed'* && $out == *'b: not run'* && $out == *'not run: 1'* && $out == *'ready for /4-release: '* && $out == *'needs decision: '* && $out == *'needs attention: 1'* && $out == *'digest: '* && ! -e $HARNESS_HOME/night/repo/.lock ]] && grep -qx 'a: remote changed' "$HARNESS_HOME"/night/repo/*/digest.md && ! ls "$HARNESS_HOME"/night/repo/*/b.log >/dev/null 2>&1 ;;
    run) [[ $rc == 0 && $out == *'a: needs decision'* && $out == *'ready for /4-release: 0'* && $out == *'needs decision: 1'* && $out == *'needs attention: 0'* && $out == *'digest: '* && -f work/a/.decision.md && ! -e $HARNESS_HOME/night/repo/.lock ]] || exit 1
      grep -q 'a: needs decision' "$HARNESS_HOME"/night/repo/*/digest.md && [[ $(git status --porcelain) == '?? work/' ]] && grep -Fxq "Decision file: $repo/work/a/.decision.md" "$HARNESS_HOME"/night/repo/*/prompt ;;
    invalid) [[ $rc == 2 && $out == 'refused: invalid slug: ../bad' ]] ;;
    registry) [[ $rc == 2 && $out == 'refused: registry mode is not supported' && ! -e work/a/.decision.md ]] ;;
    *) [[ $rc == 2 && $out == 'refused: '?* && ( ! -e work/a/.decision.md || $scenario == decision ) ]] && { [[ $scenario != lock ]] || [[ $out == *"$HARNESS_HOME/night/repo/.lock"* ]]; } ;;
  esac
)
for scenario in config-urls no-slugs invalid duplicate resolve-fail tracked registry worktree unapproved stacked decision dirty branch lock integration empty no-timeout dry run decision-worktree ready archi-stale timeout tag release-commit local-commit local-last fast-forward sync-fail dirty-after branch-after remote push-url revalidate interrupt interrupt-remote interrupt-snapshot-fail snapshot-fail quoted pull-ref; do
  check "night $scenario" night_case "$scenario"
done

# --- statusline and gate records
# shellcheck disable=SC2329
status_gate_case() (
  local scenario=$1 repo bin sha record out base rc base_rc
  setup_gate_fixture "status-gate-$scenario"
  repo=$GATE_REPO bin=$GATE_BIN
  cd "$repo" || exit 1
  git checkout -qb wt/x
  sha=$(git rev-parse HEAD)
  record="$repo/.git/harness-gate-wt_x"
  case "$scenario" in
    fail|hook) mkdir -p scripts/gate.d; if [[ $scenario == fail ]]; then printf 'exit 1\n' >scripts/gate.d/check.sh; else printf 'echo x > leftover\n' >scripts/gate.d/check.sh; fi; git add scripts/gate.d; git commit -qm hook; sha=$(git rev-parse HEAD) ;;
    dirty) echo x > change ;;
    work) mkdir -p work/x; echo x >work/x/plan.md ;;
    linked) git worktree add -q "$repo-linked" wt/x 2>/dev/null && exit 1; git checkout -q main; git worktree add -q "$repo-linked" wt/x; cd "$repo-linked" || exit 1 ;;
    detached) git checkout -q --detach ;;
    unborn) git checkout -q --orphan unborn; git rm -q -r --cached . ;;
  esac
  rc=0; out=$(PATH="$bin" bash "$repo/scripts/gate.sh" 2>&1) || rc=$?
  case "$scenario" in
    pass|linked|hook|work) [[ $rc == 0 && $(cat "$record") == "PASS $sha clean" ]] ;;
    fail) [[ $rc != 0 && $(cat "$record") == "FAIL $sha clean" ]] ;;
    dirty) [[ $rc == 0 && $(cat "$record") == "PASS $sha dirty" ]] ;;
    detached|unborn) ! compgen -G "$repo/.git/harness-gate-*" >/dev/null ;;
    preflight) rc=0; out=$(GATE_REQUIRED_TOOLS=missingtool PATH="$bin" bash scripts/gate.sh 2>&1) || rc=$?; [[ $rc != 0 && $(cat "$record") == "FAIL $sha clean" ]] ;;
    unwritable) base=$out; base_rc=$rc; rm -f "$record"; mkdir "$record"; rc=0; out=$(PATH="$bin" bash scripts/gate.sh 2>&1) || rc=$?; [[ $rc == "$base_rc" && $out == "$base" ]] ;;
  esac
)
for scenario in pass fail dirty linked detached unborn preflight hook work unwritable; do
  check "status gate $scenario" status_gate_case "$scenario"
done

# shellcheck disable=SC2329
status_line_case() (
  local scenario=$1 repo="$TMP/status-line-$1/repo" wt="$TMP/status-line-$1/wt" json out sha record expected bin tool
  mkdir -p "$repo"
  git init -q -b main "$repo"
  git -C "$repo" config user.name Tester
  git -C "$repo" config user.email tester@example.com
  printf 'profile: software\n' >"$repo/config.yaml"
  git -C "$repo" add . && git -C "$repo" commit -qm init
  mkdir -p "$repo/work/u"
  printf 'Plan verdict: APPROVE\n' >"$repo/work/u/plan.md"
  git -C "$repo" checkout -qb wt/u
  git -C "$repo" add work/u/plan.md && git -C "$repo" commit -qm plan
  git -C "$repo" checkout -q main
  git -C "$repo" worktree add -q "$wt" wt/u
  mkdir -p "$repo/work/u"
  printf 'Plan verdict: APPROVE\n' >"$repo/work/u/plan.md"
  printf '1\n' >"$repo/work/u/review-round"
  sha=$(git -C "$wt" rev-parse HEAD)
  record="$repo/.git/harness-gate-wt_u"
  printf 'PASS %s clean\n' "$sha" >"$record"
  json=$(printf '{"workspace":{"current_dir":"%s"},"cost":{"total_cost_usd":1.234}}' "$repo")
  expected='u · review · next: /3-review · gate pass · $1.23'
  case "$scenario" in
    locale) export LC_ALL=de_DE.UTF-8 ;;
    fail) printf 'FAIL %s clean\n' "$sha" >"$record"; expected='u · review · next: /3-review · gate fail · $1.23' ;;
    work-pass|work-fail) [[ $scenario == work-pass ]] || { printf 'FAIL %s clean\n' "$sha" >"$record"; expected='u · review · next: /3-review · gate fail · $1.23'; }; echo x >"$wt/work/u/note"; git -C "$wt" add work && git -C "$wt" commit -qm note ;;
    outside) echo x >"$wt/code"; git -C "$wt" add code && git -C "$wt" commit -qm code; expected='u · review · next: /3-review · gate stale · $1.23' ;;
    missing-sha) printf 'PASS deadbeef clean\n' >"$record"; expected='u · review · next: /3-review · gate stale · $1.23' ;;
    dirty) printf 'PASS %s dirty\n' "$sha" >"$record"; expected='u · review · next: /3-review · gate stale · $1.23' ;;
    none) rm "$record"; expected='u · review · next: /3-review · gate none · $1.23' ;;
    suppress) rm "$repo/work/u/review-round"; expected='u · review · gate pass · $1.23' ;;
    retain) rm "$repo/work/u/review-round"; printf 'FAIL %s clean\n' "$sha" >"$record"; expected='u · review · next: run harness gate · gate fail · $1.23' ;;
    linked|retro) [[ $scenario != retro ]] || git -C "$repo" worktree add -qb wt/retro-x "$TMP/status-line-$scenario/retro" main; [[ $scenario != retro ]] || wt="$TMP/status-line-$scenario/retro"; json=$(printf '{"workspace":{"current_dir":"%s"},"cost":{"total_cost_usd":1.234}}' "$wt"); expected='$1.23' ;;
    tracked) git -C "$repo" add work/u/plan.md && git -C "$repo" commit -qm tracked; expected='no unit in flight · $1.23' ;;
    multiple) mkdir -p "$repo/work/a"; printf 'Plan verdict: APPROVE\n' >"$repo/work/a/plan.md"; expected='a implement, u review · $1.23' ;;
    empty) rm -rf "$repo/work"; expected='no unit in flight · $1.23' ;;
    registry|duplicate) mkdir -p "$HARNESS_HOME/projects/$scenario"; printf 'root=%s\n' "$repo" >"$HARNESS_HOME/projects/$scenario/project"; if [[ $scenario == duplicate ]]; then mkdir -p "$HARNESS_HOME/projects/second"; cp "$HARNESS_HOME/projects/$scenario/project" "$HARNESS_HOME/projects/second/project"; fi; expected='$1.23' ;;
    plain) rm -rf "$repo/work"; rm "$repo/config.yaml"; expected='$1.23' ;;
    outside-dir) json=$(printf '{"workspace":{"current_dir":"%s"},"cost":{"total_cost_usd":1.234}}' "$TMP"); expected='$1.23' ;;
    invalid) json='not json'; expected='u · review · next: /3-review · gate pass' ;;
    input-empty) json=; expected='u · review · next: /3-review · gate pass' ;;
    state-fail) git -C "$wt" rm -q work/u/plan.md && git -C "$wt" commit -qm remove-plan; expected='u · state unknown · $1.23' ;;
    no-jq) bin="$TMP/status-line-$scenario/bin"; mkdir "$bin"; for tool in bash git awk dirname cat grep; do ln -s "$(command -v "$tool")" "$bin/$tool"; done; expected='u · review · next: /3-review · gate pass' ;;
  esac
  cd "$repo" || exit 1
  if [[ $scenario == no-jq ]]; then out=$(printf '%s' "$json" | PATH="$bin" bash "$ROOT/harness/scripts/statusline.sh") || exit 1
  else out=$(printf '%s' "$json" | bash "$ROOT/harness/scripts/statusline.sh") || exit 1; fi
  [[ "$out" == "$expected" ]]
)
for scenario in one locale fail work-pass work-fail outside missing-sha dirty none suppress retain linked retro tracked multiple empty registry duplicate plain outside-dir invalid input-empty state-fail no-jq; do
  if ! command -v jq >/dev/null && [[ $scenario != no-jq && $scenario != invalid && $scenario != input-empty ]]; then
    echo "skip: status line $scenario (jq unavailable)"
  elif [[ $scenario == locale ]] && ! locale -a | grep -Ei '^de_DE\.utf-?8$' >/dev/null; then
    echo "skip: status line locale (de_DE.UTF-8 unavailable)"
  else
    check "status line $scenario" status_line_case "$scenario"
  fi
done

# Cost reads only isolated transcript fixtures.
# shellcheck disable=SC2329
cost_case() (
  local dir root wt out before after
  dir=$(mktemp -d) || exit 1
  trap 'rm -rf "$dir"' EXIT
  dir=$(cd -P "$dir" && pwd)
  root=$(git worktree list --porcelain | awk '/^worktree / {print substr($0,10); exit}')
  root=$(cd -P "$root" && pwd)
  wt="$dir/wt"
  mkdir -p "$dir/claude/projects/test" "$dir/codex/sessions/2026/01/01"
  jq -nc --arg root "$root" --arg wt "$wt" '
    def usage($id;$model;$cwd): {type:"assistant",cwd:$cwd,message:{id:$id,model:$model,usage:{input_tokens:1,cache_creation_input_tokens:2,cache_read_input_tokens:3,output_tokens:4}}};
    usage("before";"excluded";$root),
    {type:"user",cwd:$root,message:{content:"<command-name>/1-plan</command-name>\n<command-args>prose ledger per unit.</command-args>"}},
    usage("after-marker";"claude";$root),
    {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Write",input:{file_path:($root+"/other")}}]}},
    usage("after-other";"claude";$root),
    {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Write",input:{file_path:($root+"/work/unit/plan.md")}}]}},
    {type:"assistant",cwd:$root,message:{id:"exec",model:"claude",usage:{input_tokens:1,cache_creation_input_tokens:2,cache_read_input_tokens:3,output_tokens:4},content:[{type:"tool_use",name:"Bash",input:{command:("harness agent-exec "+$wt+"/unit handoff.md")}}]}},
    {type:"assistant",cwd:$root,message:{id:"review",model:"claude",usage:{input_tokens:1,cache_creation_input_tokens:2,cache_read_input_tokens:3,output_tokens:4},content:[{type:"tool_use",name:"Bash",input:{command:"REVIEW_ROUND=1 harness codex-review unit > review.md"}}]}},
    {type:"assistant",cwd:$root,message:{id:"release",model:"claude",usage:{input_tokens:1,cache_creation_input_tokens:2,cache_read_input_tokens:3,output_tokens:4},content:[{type:"tool_use",name:"Bash",input:{command:"harness release unit"}}]}},
    usage("a";"claude";($root+"/work/unit")), usage("a";"claude";$root), usage("a";"claude";$root), usage("synthetic";"<synthetic>";$root),
    {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Agent",id:"included"}]}},
    {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Skill",input:{skill:"1-plan",args:"other"}}]}}, usage("other";"excluded";$root), {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Agent",id:"excluded"}]}},
    {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Skill",input:{skill:"3-review",args:"unit"}}]}},
    usage("resumed";"claude";$root), {type:"assistant",cwd:($root+"/work/unit"),message:{content:[{type:"tool_use",name:"Agent",id:"code"}]}},
    {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Skill",input:{skill:"5-retro",args:"unit"}}]}},
    {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Write",input:{file_path:($root+"/work/new-unit/plan.md")}}]}}, usage("new";"excluded";$root), {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Agent",id:"new"}]}}
  ' >"$dir/claude/projects/test/main.jsonl"
  jq -nc --arg root "$root" '{type:"user",cwd:$root,message:{content:"<task-notification><command-name>/1-plan</command-name><command-args>unit</command-args>"}}, {type:"assistant",cwd:$root,message:{id:"notification",model:"excluded",usage:{input_tokens:9}}}' >"$dir/claude/projects/test/notification.jsonl"
  jq -nc --arg root "$root" '{type:"user",cwd:$root,message:{content:[{type:"tool_result",content:"<command-name>/1-plan</command-name><command-args>unit</command-args>"}]}}, {type:"assistant",cwd:$root,message:{id:"result",model:"excluded",usage:{input_tokens:9}}}' >"$dir/claude/projects/test/result.jsonl"
  mkdir -p "$dir/claude/projects/test/main/subagents"
  jq -nc '{toolUseId:"included",agentType:"plan-reviewer"}' >"$dir/claude/projects/test/main/subagents/agent-one.meta.json"
  jq -nc '{toolUseId:"excluded",agentType:"plan-reviewer"}' >"$dir/claude/projects/test/main/subagents/agent-two.meta.json"
  jq -nc '{toolUseId:"code",agentType:"code-reviewer"}' >"$dir/claude/projects/test/main/subagents/agent-code.meta.json"
  jq -nc '{type:"assistant",message:{id:"code",model:"code-model",usage:{input_tokens:3}}}' >"$dir/claude/projects/test/main/subagents/agent-code.jsonl"
  jq -nc '{toolUseId:"new",agentType:"plan-reviewer"}' >"$dir/claude/projects/test/main/subagents/agent-new.meta.json"
  jq -nc '{type:"assistant",message:{id:"new",model:"excluded-new",usage:{input_tokens:3}}}' >"$dir/claude/projects/test/main/subagents/agent-new.jsonl"
  jq -nc '{toolUseId:"missing",agentType:"plan-reviewer"}' >"$dir/claude/projects/test/main/subagents/agent-orphan.meta.json"
  jq -nc '{type:"assistant",message:{id:"sub",model:"reviewer",usage:{input_tokens:5}}}' >"$dir/claude/projects/test/main/subagents/agent-one.jsonl"
  jq -nc '{type:"assistant",message:{id:"sub",model:"excluded",usage:{input_tokens:9}}}' >"$dir/claude/projects/test/main/subagents/agent-two.jsonl"
  jq -nc --arg cwd "$wt/unit" '{type:"session_meta",payload:{cwd:$cwd}}, {type:"turn_context",payload:{model:"codex"}}, {type:"event_msg",payload:{type:"token_count",info:{total_token_usage:{input_tokens:100}}}}, {type:"event_msg",payload:{type:"token_count",info:{total_token_usage:{input_tokens:10,cached_input_tokens:4,output_tokens:2}}}}, {type:"event_msg",payload:{type:"token_count",info:null}}' >"$dir/codex/sessions/2026/01/01/session.jsonl"
  printf '%s\n' '{"type":' >>"$dir/codex/sessions/2026/01/01/session.jsonl"
  # Separate files ensure each exclusion would otherwise add a distinct row.
  jq -nc --arg root "$root" '{type:"user",cwd:($root+"-other"),message:{content:"<command-name>/1-plan</command-name><command-args>unit</command-args>"}}, {type:"assistant",cwd:($root+"-other"),message:{id:"outside",model:"outside",usage:{input_tokens:1}}}' >"$dir/claude/projects/test/outside.jsonl"
  jq -nc --arg root "$root" '{type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Skill",input:{skill:"1-plan",args:"unit"}}]}}, {type:"assistant",cwd:$root,message:{id:"fallback",model:"fallback",usage:{input_tokens:7}}}, {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Skill",input:{skill:"3-review",args:"other"}}]}}, {type:"assistant",cwd:$root,message:{content:[{type:"tool_use",name:"Write",input:{file_path:($root+"/work/new-unit/plan.md")}}]}}' >"$dir/claude/projects/test/fallback.jsonl"
  jq -nc --arg cwd "$wt/unit" '{type:"assistant",cwd:$cwd,message:{id:"implement",model:"claude-impl",usage:{input_tokens:8}}}' >"$dir/claude/projects/test/implement.jsonl"
  jq -nc --arg cwd "$wt/unit-fan-2" '{type:"session_meta",payload:{cwd:$cwd}}, {type:"turn_context",payload:{model:"fan"}}, {type:"event_msg",payload:{type:"token_count",info:{total_token_usage:{input_tokens:4}}}}' >"$dir/codex/sessions/2026/01/01/fan.jsonl"
  for suffix in unit-other retro-unit; do
    jq -nc --arg cwd "$wt/$suffix" --arg model "$suffix" '{type:"session_meta",payload:{cwd:$cwd}}, {type:"turn_context",payload:{model:$model}}, {type:"event_msg",payload:{type:"token_count",info:{total_token_usage:{input_tokens:9}}}}' >"$dir/codex/sessions/2026/01/01/$suffix.jsonl"
  done
  for location in "$root" "$dir/outside"; do
    jq -nc --arg cwd "$location" '{type:"session_meta",payload:{cwd:$cwd}}, {type:"response_item",payload:{role:"user",content:[{type:"input_text",text:"<environment_context>"}]}}, {type:"response_item",payload:{role:"user",content:[{type:"input_text",text:"--- DIFF (main excluding work/unit) ---"}]}}, {type:"turn_context",payload:{model:"review-codex"}}, {type:"event_msg",payload:{type:"token_count",info:null}}, {type:"event_msg",payload:{type:"token_count",info:{total_token_usage:{input_tokens:6,cached_input_tokens:2,output_tokens:1}}}}' >"$dir/codex/sessions/2026/01/01/review-${location##*/}.jsonl"
  done
  before=$(find "$dir" -type f -exec cksum {} \; | sort)
  local status_before status_after
  status_before=$(git status --porcelain)
  out=$(CLAUDE_CONFIG_DIR="$dir/claude" CODEX_HOME="$dir/codex" WORKTREES_DIR="$dir/unused/../wt" bash "$ROOT/harness/scripts/cost.sh" unit) || exit 1
  after=$(find "$dir" -type f -exec cksum {} \; | sort)
  status_after=$(git status --porcelain)
  [[ "$before" == "$after" && "$status_before" == "$status_after" ]] || exit 1
  [[ "$out" == '| Stage | Actor | Model | Input | Cache write | Cache read | Output |
|---|---|---|---|---|---|---|
| plan | plan-reviewer | reviewer | 5 | 0 | 0 | 0 |
| implement | implementer | claude-impl | 8 | 0 | 0 | 0 |
| implement | implementer | codex | 6 | 0 | 4 | 2 |
| implement | implementer | fan | 4 | 0 | 0 | 0 |
| review | code-reviewer | code-model | 3 | 0 | 0 | 0 |
| review | codex-reviewer | review-codex | 4 | 0 | 2 | 1 |
| all | orchestrator | claude | 7 | 14 | 21 | 28 |
| all | orchestrator | fallback | 7 | 0 | 0 | 0 |
| total |  | claude | 7 | 14 | 21 | 28 |
| total |  | claude-impl | 8 | 0 | 0 | 0 |
| total |  | code-model | 3 | 0 | 0 | 0 |
| total |  | codex | 6 | 0 | 4 | 2 |
| total |  | fallback | 7 | 0 | 0 | 0 |
| total |  | fan | 4 | 0 | 0 | 0 |
| total |  | review-codex | 4 | 0 | 2 | 1 |
| total |  | reviewer | 5 | 0 | 0 | 0 |' ]] || exit 1
  out=$(CLAUDE_CONFIG_DIR="$dir/claude" CODEX_HOME="$dir/codex" WORKTREES_DIR="$wt" bash "$ROOT/harness/scripts/cost.sh" new-unit) || exit 1
  [[ "$out" == *'| plan | plan-reviewer | excluded-new | 3 | 0 | 0 | 0 |'* ]] || exit 1
  CLAUDE_CONFIG_DIR="$dir/claude" CODEX_HOME="$dir/codex" WORKTREES_DIR="$wt" bash "$ROOT/harness/scripts/cost.sh" missing >/dev/null 2>"$dir/error"
  [[ $? -eq 1 ]] || exit 1
  grep -Fx 'No usage found for missing' "$dir/error"
)
if command -v jq >/dev/null 2>&1; then
  check "cost ledger fixture and read-only behavior" cost_case
else
  echo 'skip: cost ledger fixture (jq unavailable)'
fi
check_exit "cost rejects invalid slug" 2 'usage:' bash "$ROOT/harness/scripts/cost.sh" ../x
# shellcheck disable=SC2329
cost_no_jq() (
  local dir path
  dir=$(mktemp -d) || exit 1
  trap 'rm -rf "$dir"' EXIT
  path=$(command -v bash); ln -s "$path" "$dir/bash"
  PATH="$dir" bash "$ROOT/harness/scripts/cost.sh" unit
)
check_exit "cost requires jq" 2 'requires jq' cost_no_jq

# --- gate.sh runs and exits cleanly on this repo
check "gate.sh runs on this repo" bash "$ROOT/harness/bin/harness" gate

echo
echo "passed: $pass, failed: $fail"
if [[ "$skipped" -gt 0 ]]; then echo "skipped: $skipped (TEST_FILTER=$TEST_FILTER)"; fi
exit "$((fail > 0 ? 1 : 0))"
