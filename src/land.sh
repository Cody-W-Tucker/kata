kata_land_check_landed() {
  local pr=$1 sha=$2
  jq -e --arg sha "$sha" '.head.sha == $sha' <<<"$pr" >/dev/null ||
    kata_error "PR #$(jq -r '.number' <<<"$pr") merged, but GitHub now shows its head as $(jq -r '.head.sha' <<<"$pr"), not the reviewed $sha. A commit pushed while the merge ran is not in $base, but someone may also have merged a different head, so compare $base with $(jq -r '.head.sha' <<<"$pr") before removing the branch."
}

kata_land_confirm() {
  local i pr merged missing=()
  for i in "${!numbers[@]}"; do
    pr=$(kata_gh_pull "$repo" "${numbers[i]}") ||
      kata_error "Could not confirm with GitHub whether PR #${numbers[i]} merged. Run the same command again: it continues from whatever landed."
    merged=$(jq -r '.merged' <<<"$pr")
    if [ "$merged" = true ]; then
      kata_land_check_landed "$pr" "${shas[i]}"
    else
      missing+=("#${numbers[i]}")
    fi
  done
  [ "${#missing[@]}" -eq 0 ] ||
    kata_error "GitHub shows ${missing[*]} as not merged (see above). Run the same command again to retry; if a stack never merges, check that stacked pull requests are enabled in the settings of $repo."
}

kata_land_merge_stack() {
  local top=$1 sha=$2 answer uuid status tries=0
  answer=$(gh api --hostname github.com --method PUT "repos/$repo/pulls/$top/merge-async" \
    -f merge_method=squash -f "sha=$sha") || return 1
  uuid=$(jq -r '.details.uuid // empty' <<<"$answer") || return 1
  while :; do
    status=$(jq -r '.status // empty' <<<"$answer") || status=""
    case "$status" in
      merged) return 0 ;;
      failed)
        jq -r '"GitHub: " + (.details.message // "the merge failed")' <<<"$answer" >&2
        return 1
        ;;
      enqueued) kata_error "GitHub added the stack to the merge queue. Run the same command again once the queue has merged it." ;;
    esac
    [ -n "$uuid" ] || return 1
    tries=$((tries + 1))
    [ "$tries" -le 300 ] || kata_error "GitHub is still merging the stack. Run the same command again to see whether it landed."
    sleep 1
    answer=$(gh api --hostname github.com "repos/$repo/pulls/$top/merge-async/$uuid") || answer=""
  done
}

kata_land_merge() {
  if [ "$task" = true ]; then
    project protect --passed --gate "${shas[0]}"
  else
    project protect --passed "${shas[@]}"
  fi
  if [ -n "${heads[-1]}" ]; then
    top_child=$(gh api --hostname github.com "repos/$repo/pulls?state=open&base=$(jq -rn --arg v "${heads[-1]}" '$v | @uri')&per_page=100" --jq '.[0].number // empty') ||
      kata_error "Could not ask GitHub which PRs sit above ${heads[-1]}, so this command merged nothing. Run it again."
    if [ -n "$top_child" ] || [ -n "$(kata_stack_children "${heads[-1]}")" ]; then
      kata_stack_refuse_land "${numbers[-1]}" "${heads[-1]}" "$top_child"
    fi
  fi
  if [ "${#numbers[@]}" -eq 1 ]; then
    result=$(gh api --hostname github.com --method PUT "repos/$repo/pulls/${numbers[0]}/merge" -f merge_method=squash -f "sha=${shas[0]}") || result=""
    jq -e '.merged == true' <<<"$result" >/dev/null 2>&1 || kata_land_confirm
  else
    GH_REPO=$repo gh-stack link --base "$base" "${numbers[@]}" >&2 ||
      kata_error "Could not link PRs ${numbers[*]} into a stack on GitHub, so nothing was merged."
    kata_land_merge_stack "${numbers[-1]}" "${shas[-1]}" ||
      printf 'GitHub reported a problem merging the stack, so checking what landed.\n' >&2
    kata_land_confirm
  fi
}

kata_land() {
  [ "$#" -ge 2 ] && [ $(($# % 2)) -eq 0 ] || kata_error "$(kata_usage land)"
  local numbers=() shas=() heads=() repo pr base expected head head_ref primary result worktree i n top_child task=false task_epic="" actual_base landed=0
  while [ "$#" -gt 0 ]; do
    [[ "$1" =~ ^[1-9][0-9]*$ && "$2" =~ ^[0-9a-f]{40}$ ]] || kata_error "$(kata_usage land)"
    for n in ${numbers[@]+"${numbers[@]}"}; do
      [ "$n" != "$1" ] || kata_error "PR #$1 is listed twice."
    done
    numbers+=("$1")
    shas+=("$2")
    shift 2
  done
  repo=$(kata_repo)
  base=""
  for i in "${!numbers[@]}"; do
    pr=$(kata_gh_pull "$repo" "${numbers[i]}") ||
      kata_error "Could not read PR #${numbers[i]} from GitHub, so this command merged nothing. Run it again."
    if [ "$i" -eq 0 ]; then
      base=$(jq -er '.base.repo.default_branch' <<<"$pr") ||
        kata_error "Could not read PR #${numbers[i]} from GitHub, so this command merged nothing. Run it again."
      expected=$base
    fi
    actual_base=$(jq -r '.base.ref // empty' <<<"$pr")
    kata_epic_refuse_sprint "$actual_base"
    head=$(jq -er --arg repo "$repo" 'select((.head.repo.full_name | ascii_downcase) == ($repo | ascii_downcase)) | .head.ref' <<<"$pr") ||
      head=""
    head_ref=$(jq -er '.head.ref' <<<"$pr") || head_ref=""
    task_epic=""
    if [ -n "$head_ref" ]; then
      kata_epic_refuse_sprint "$head_ref"
      task_epic=$(kata_epic_of "$head_ref")
      if [ -n "$task_epic" ] && [ -z "$head" ]; then
        kata_error "PR #${numbers[i]} comes from another repository; a task must come from this repository, so nothing was merged."
      fi
      if [ -n "$task_epic" ] && [ "$actual_base" != "epic/$task_epic" ]; then
        kata_error "PR #${numbers[i]} is a task PR and must be aimed at its recorded integration branch epic/$task_epic, not $actual_base."
      fi
      if [ "${#numbers[@]}" -eq 1 ] && [ -n "$task_epic" ]; then
        task=true
        base=$actual_base
        expected=$base
      fi
    fi
    if jq -e --arg base "$expected" --argjson stack "$([ "${#numbers[@]}" -gt 1 ] && echo true || echo false)" \
      '.merged == true and ($stack or .base.ref == $base)' <<<"$pr" >/dev/null; then
      kata_land_check_landed "$pr" "${shas[i]}"
      landed=$((landed + 1))
      heads+=("$head")
      expected=$head
      continue
    fi
    if ! jq -e --arg base "$expected" --arg sha "${shas[i]}" \
      '.state == "open" and (.draft | not) and .base.ref == $base and .head.sha == $sha' <<<"$pr" >/dev/null; then
      [ "$landed" -eq 0 ] || break
      if [ "${#numbers[@]}" -eq 1 ]; then
        if [ "$task" = true ]; then
          kata_error "The PR must be open, ready for review, aimed at its recorded integration branch $base, and still at the reviewed SHA."
        fi
        kata_error "The PR must be open, ready for review, aimed at the default branch, and still at the reviewed SHA."
      fi
      kata_error "PR #${numbers[i]} must be open, ready for review, aimed at $expected, and still at the reviewed SHA."
    fi
    if [ -z "$head" ] && [ "${#numbers[@]}" -gt 1 ]; then
      kata_error "PR #${numbers[i]} comes from another repository; a stack needs every layer in $repo."
    fi
    heads+=("$head")
    expected=$head
  done
  primary=$(kata_primary)
  if [ "$landed" -eq "${#numbers[@]}" ]; then
    printf 'GitHub had already merged this at the reviewed head; finishing the remaining steps.\n' >&2
  elif [ "$landed" -gt 0 ]; then
    kata_error "GitHub already merged $landed of these ${#numbers[@]} PRs, so this command merged nothing. Restack the rest onto $base with kata stack restack $base, then submit them again."
  else
    kata_land_merge
  fi
  for n in "${numbers[@]}"; do
    printf 'Merged https://github.com/%s/pull/%s\n' "$repo" "$n"
  done
  if [ "$task" = false ]; then
    if kata_update_primary "$primary" "$base"; then
      kata_after_merge "$primary"
    elif [ -f "$primary/flake.nix" ]; then
      printf 'Any after-merge package did not run. Once the main checkout has the merge, run cd %q && nix run .#after-merge if the flake has one.\n' "$primary" >&2
    fi
  fi
  for i in "${!heads[@]}"; do
    head=${heads[i]}
    [ -n "$head" ] || continue
    worktree=$(kata_worktree_of "$primary" "$head")
    if [ -n "$worktree" ]; then
      if [ "$task" = true ]; then
        printf 'The work for this PR is still in %s on %s. Remove both with kata remove %q %s; it refuses when they hold anything the PR lacks.\n' \
          "$worktree" "$head" "$head" "${shas[i]}"
      else
        printf 'The work for this PR is still in %s on %s. Remove both with kata remove %q %s; it refuses when they hold anything the PR lacks, and then ask the person.\n' \
          "$worktree" "$head" "$head" "${shas[i]}"
      fi
    fi
  done
}

kata_update_primary() {
  local primary=$1 base=$2 current
  current=$(git -C "$primary" symbolic-ref --short --quiet HEAD || true)
  if [ "$current" != "$base" ]; then
    printf 'Left the main checkout at %s on %s; switch it to %s and pull to get the merge.\n' \
      "$primary" "${current:-a detached HEAD}" "$base" >&2
    return 1
  elif git -C "$primary" pull -q --ff-only origin "$base"; then
    printf 'Updated %s in %s to include the merge.\n' "$base" "$primary"
  else
    printf 'Left %s in %s as it was, because Git could not fast-forward it (see above). Resolve that, then run git -C %q pull --ff-only.\n' \
      "$base" "$primary" "$primary" >&2
    return 1
  fi
}

kata_after_merge() {
  local primary=$1 exposed
  [ -f "$primary/flake.nix" ] || return 0
  if exposed=$(PROJECT_FLAKE=$primary nix eval --impure --json --expr \
    "((builtins.getFlake (builtins.getEnv \"PROJECT_FLAKE\")).packages.\${builtins.currentSystem} or { }) ? after-merge"); then
    [ "$exposed" = true ] || return 0
    (cd "$primary" && nix run .#after-merge) && return 0
  fi
  printf 'WARNING: the PR is merged, but the after-merge step failed (see above). Retry with cd %q && nix run .#after-merge\n' "$primary" >&2
}
