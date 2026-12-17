# Mutation checks

Each diff was captured against the implemented file before the filtered test; each file was restored afterward.

## Disable title refusal

```diff
--- /tmp/slim-release-original	2026-12-17 09:43:47
+++ harness/scripts/release.sh	2026-12-17 09:43:47
@@ -347,7 +347,7 @@
   [[ $(git -C "$wt" rev-parse HEAD) == "$reviewed" ]] || die "$branch moved after review; re-run /3-review"
   note=$(extract_release_note "$plan")
   title=$(sed -n -E 's/^PR title:[[:space:]]*//p' "$plan" | head -n 1)
-  [[ -n "$title" && "$title" =~ [^[:space:]] ]] || die "$plan is missing a PR title: line; add PR title: <title> to the Release section and re-run"
+  [[ 1 == 1 ]] || die "$plan is missing a PR title: line; add PR title: <title> to the Release section and re-run"
   git fetch origin "${base#origin/}" || die "cannot fetch $base"
   git merge-base --is-ancestor "$base" "$branch" || die "$branch is not based on $base; rebase onto $base, then re-run /3-review"
   (cd "$wt" && bash "$HERE/gate.sh") || die "harness gate failed"
```

`TEST_FILTER="registry release (no-title|empty-title)" bash harness/tests/test-scripts.sh` exited 1: `FAIL: registry release no-title`, `FAIL: registry release empty-title`.

## Move title refusal after gate

```diff
--- /tmp/slim-release-original	2026-12-17 09:43:47
+++ harness/scripts/release.sh	2026-12-17 09:44:14
@@ -347,10 +347,10 @@
   [[ $(git -C "$wt" rev-parse HEAD) == "$reviewed" ]] || die "$branch moved after review; re-run /3-review"
   note=$(extract_release_note "$plan")
   title=$(sed -n -E 's/^PR title:[[:space:]]*//p' "$plan" | head -n 1)
-  [[ -n "$title" && "$title" =~ [^[:space:]] ]] || die "$plan is missing a PR title: line; add PR title: <title> to the Release section and re-run"
   git fetch origin "${base#origin/}" || die "cannot fetch $base"
   git merge-base --is-ancestor "$base" "$branch" || die "$branch is not based on $base; rebase onto $base, then re-run /3-review"
   (cd "$wt" && bash "$HERE/gate.sh") || die "harness gate failed"
+  [[ -n "$title" && "$title" =~ [^[:space:]] ]] || die "$plan is missing a PR title: line; add PR title: <title> to the Release section and re-run"
   check_clean_worktree "$wt" "$branch"
   [[ $(git -C "$wt" rev-parse HEAD) == "$reviewed" ]] || die "$branch moved after review; re-run /3-review"
   "$HERE/archi-fresh.sh" "$branch" || die "ARCHI.md is stale"
```

The same filtered command exited 1: both title cases failed on the gate marker.

## Accept empty retro

```diff
--- /tmp/slim-state-original	2026-12-17 09:43:47
+++ harness/scripts/state.sh	2026-12-17 09:44:38
@@ -91,7 +91,7 @@
   if [[ -z "$reviewed" || "$reviewed" != "$pr_reviewed" ]]; then
     stage=pr
     next_action='write the PR draft (/3-review step 8)'
-  elif [[ ! -s "$unit_dir/retro.md" ]]; then
+  elif [[ ! -f "$unit_dir/retro.md" ]]; then
     stage=retro
     next_action='/5-retro'
   elif ! git merge-base --is-ancestor "${reviewed#Reviewed-SHA: }" "refs/remotes/origin/$base" 2>/dev/null; then
```

`TEST_FILTER="registry release and state flow" bash harness/tests/test-scripts.sh` exited 1: `FAIL: registry release and state flow`.

After adding the no-release assertion to every state read, repeated the empty-retro mutation: the diff again changed `! -s` to `! -f`; the same filtered check exited 1 with `FAIL: registry release and state flow`.

## Review follow-up mutations

- Removed the exact unfinished-placeholder check from `state.sh`; verified its `grep -Fxq` occurrence count was 0. `TEST_FILTER='registry release and state flow' bash harness/tests/test-scripts.sh` failed that case (exit 1).
- Replaced `plan_section "Release" "$plan" |` with `cat "$plan" |` in the title lookup; verified the replacement occurred once. The same filtered suite failed the flow case on the earlier decoy title (exit 1).

Both mutations were restored.
