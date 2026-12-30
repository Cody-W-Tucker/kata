kata_status() {
  if [ "${1-}" = --all ]; then
    shift
    local dir failed=0 trees prs owners parents pendings repo attempted
    [ "$#" -gt 0 ] || set -- .
    printf 'REPOSITORY\tBRANCH\tSTACK\tFILES\tINTEGRATION\tSTARTED_BY\tPR\tCHECKS\tPATH\n'
    for dir in "$@"; do
      trees=$(wt -C "$dir" list --format=json) || {
        failed=1
        continue
      }
      jq -e 'if type != "object" then false elif .schema != 2 then false else ((if .repo == null then {} else .repo end) | if type == "object" then ((if .forge == null then {} else .forge end) | type == "object") else false end) end' <<<"$trees" >/dev/null || {
        failed=1
        continue
      }
      repo=$(jq -r 'if .repo.forge.host == "github.com" then .repo.forge | "\(.owner)/\(.name)" else "" end' <<<"$trees")
      prs=null
      attempted=false
      if [[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
        attempted=true
        prs=$(GH_PROMPT_DISABLED=1 gh pr list --repo "github.com/$repo" --state open --limit 100 \
          --json number,isDraft,isCrossRepository,headRefName,headRefOid,statusCheckRollup,mergeStateStatus) || prs=null
      fi
      owners=$(git -C "$dir" config --local --get-regexp '^branch\..*\.projectstarter$' || true)
      parents=$(git -C "$dir" config --local --get-regexp '^branch\..*\.projectstackparent$' || true)
      pendings=$(git -C "$dir" config --local --get-regexp '^branch\..*\.projectpending$' || true)
      jq -r --arg owners "$owners" --arg parents "$parents" --arg pendings "$pendings" --argjson attempted "$attempted" --slurpfile pulls <(printf '%s\n' "$prs") '
        def progress:
          [.statusCheckRollup[]? | (.conclusion | select(. != "")) // .state // .status] as $checks |
          if ($checks | length) == 0 then "none"
          else ([$checks[] | select(. == "SUCCESS" or . == "SKIPPED" or . == "NEUTRAL")] | length) as $ok |
            ([$checks[] | select(. == "PENDING" or . == "IN_PROGRESS" or . == "QUEUED" or . == "WAITING" or . == "REQUESTED" or . == "EXPECTED")] | length) as $pending |
            "\($ok)/\($checks|length) ok, \($pending) pending, \(($checks|length)-$ok-$pending) failed/other"
          end;
        ($owners | split("\n") | map(capture("^branch\\.(?<key>.+)\\.projectstarter (?<value>[a-zA-Z0-9_.@-]+)$")) | from_entries) as $started |
        ($parents | split("\n") | map(capture("^branch\\.(?<key>.+)\\.projectstackparent (?<value>.+)$")) | from_entries) as $parent_map |
        ($pendings | split("\n") | map(capture("^branch\\.(?<key>.+)\\.projectpending (?<value>.+)$")) | from_entries) as $pending_map |
        ($parent_map | to_entries | sort_by(.value) | group_by(.value) | map({key: .[0].value, value: map(.key)}) | from_entries) as $children_map |
        (((if .repo.forge.owner and .repo.forge.name then "\(.repo.forge.owner)/\(.repo.forge.name)" elif .repo.forge.name then .repo.forge.name else null end) // (.items | map(select(.worktree.main))[0].worktree.path) // "?")) as $repo |
        .items[] | select(.worktree) |
        . as $tree |
        (.branch // "") as $b |
        ([
          (if $parent_map[$b] then "on \($parent_map[$b])" else empty end),
          (if ($children_map[$b] // [] | length) > 0 then "above: \($children_map[$b] | join(","))" else empty end),
          (if $pending_map[$b] then "pending: \($pending_map[$b])" else empty end)
        ] | if length > 0 then join("; ") else "-" end) as $stack_col |
        ([$pulls[0][]? | select(.isCrossRepository == false and .headRefName == $tree.branch)][0]) as $pr |
        [$repo, (.branch // .head.short_sha), $stack_col,
         (if .worktree.prunable then "prunable"
          elif .worktree.changes == null then "unknown"
          elif .worktree.changes.conflicted then "conflicts"
          elif any(.worktree.changes[]; . == true) then "dirty"
          else "clean" end),
         (.display.state // "unknown"), ($started[.branch // ""] // "-"),
         (if $pr then "#\($pr.number) \(if $pr.isDraft then "draft" else $pr.mergeStateStatus end)"
          elif $attempted == false then "-"
          elif $pulls[0] == null or ($pulls[0]|length) == 100 then "unknown" else "-" end),
         (if $pr then ($pr | progress) + (if $pr.headRefOid == .head.sha then "" else " (remote head)" end) else "-" end),
         .worktree.path] | @tsv' <<<"$trees" || failed=1
    done
    return "$failed"
  fi
  [ "$#" -le 1 ] && [[ "${1-}" =~ ^([1-9][0-9]*)?$ ]] || kata_error "$(kata_usage status)"
  local repo branch number pr sha ref tip missing child_pr task_epic="" print_epic="" epic_ref=false
  repo=$(kata_repo)
  if [ -n "${1-}" ]; then
    number=$1
  else
    branch=$(git symbolic-ref --short --quiet HEAD) || kata_error "$(kata_usage status)"
    number=$(gh api --hostname github.com "repos/$repo/pulls?state=open&head=${repo%%/*}:$branch" --jq '.[0].number // empty')
    if [ -z "$number" ]; then
      kata_epic_refuse_sprint "$branch"
      print_epic=$(kata_epic_of "$branch")
      if [ -z "$print_epic" ] && [[ "$branch" == epic/* ]]; then
        print_epic=${branch#epic/}
      fi
      if [ -n "$print_epic" ]; then
        kata_epic_print_status "$print_epic"
      fi
      if [[ "$branch" == epic/* ]]; then
        kata_error "No open PR for $branch yet; submit it with kata epic submit ${branch#epic/}."
      fi
      kata_error "No open PR for $branch yet; submit it with kata submit."
    fi
  fi
  pr=$(gh api --hostname github.com "repos/$repo/pulls/$number")
  sha=$(jq -er '.head.sha' <<<"$pr")
  ref=$(jq -er '.head.ref' <<<"$pr")
  kata_epic_refuse_sprint "$ref"
  kata_epic_refuse_sprint "$(jq -r '.base.ref // empty' <<<"$pr")"
  if [[ "$ref" == epic/* ]]; then
    epic_ref=true
  fi
  task_epic=$(kata_epic_of "$ref")
  if [ -n "$task_epic" ]; then
    kata_epic_print_status "$task_epic"
  elif [[ "$ref" == epic/* ]]; then
    kata_epic_print_status "${ref#epic/}"
  fi
  printf 'PR:    https://github.com/%s/pull/%s (%s)\n' "$repo" "$number" \
    "$(jq -r 'if .merged then "merged" elif .state != "open" then .state elif .draft then "draft" else "open" end' <<<"$pr")"
  printf 'Head:  %s\n' "$sha"
  kata_stack_print_status "$ref"
  if tip=$(git rev-parse --verify --quiet "refs/heads/$ref^{commit}"); then
    if ! git cat-file -e "$sha^{commit}" 2>/dev/null &&
      ! git fetch -q origin "refs/pull/$number/head" 2>/dev/null; then
      printf 'Could not fetch the head to compare it with the local %s.\n' "$ref"
    else
      missing=$(git log --format='  %h %s' "$tip..$sha")
      if [ -n "$missing" ]; then
        printf 'On the PR but not in the local %s; read them before merging. kata submit brings them in under any new commits:\n%s\n' "$ref" "$missing"
      fi
      missing=$(git log --format='  %h %s' "$sha..$tip")
      if [ -n "$missing" ]; then
        printf 'In the local %s but not on the PR; submit them before merging:\n%s\n' "$ref" "$missing"
      fi
    fi
  fi
  if [ -n "$task_epic" ]; then
    if ! jq -e --arg repo "$repo" 'select((.head.repo.full_name | ascii_downcase) == ($repo | ascii_downcase))' <<<"$pr" >/dev/null; then
      printf 'Not ready to land: a task PR must come from this repository.\n'
    elif jq -e --arg base "epic/$task_epic" '.base.ref == $base' <<<"$pr" >/dev/null; then
      if jq -e '.state == "open" and (.draft | not)' <<<"$pr" >/dev/null; then
        child_pr=$(gh api --hostname github.com "repos/$repo/pulls?state=open&base=$(jq -rn --arg v "$ref" '$v | @uri')&per_page=100" --jq '.[0].number // empty')
        if [ -n "$child_pr" ] || [ -n "$(kata_stack_children "$ref")" ]; then
          printf 'Not ready to land: PRs targeting %s are still open.\n' "$ref"
        else
          printf 'When the PR gate has passed on this head (no person needed): kata land %s %s\n' "$number" "$sha"
        fi
      else
        printf 'Not ready to land: the PR must be open and ready for review.\n'
      fi
    else
      printf 'Not ready to land: the PR must be aimed at its recorded integration branch epic/%s.\n' "$task_epic"
    fi
    return
  fi
  child_pr=$(gh api --hostname github.com "repos/$repo/pulls?state=open&base=$(jq -rn --arg v "$ref" '$v | @uri')&per_page=100" --jq '.[0].number // empty')
  if [ "$epic_ref" = true ]; then
    if [ -n "$child_pr" ] || [ -n "$(kata_stack_children "$ref")" ]; then
      printf 'Not ready to land: task PRs targeting %s are still open.\n' "$ref"
      return
    fi
  elif [ -n "$(kata_stack_children "$ref")" ] || [ -n "$child_pr" ]; then
    printf 'The layers above stay open; run kata status in the top layer for the command that merges the whole stack.\n'
    return
  fi
  if jq -e '.base.ref == .base.repo.default_branch' <<<"$pr" >/dev/null; then
    if jq -e '.state == "open" and (.draft | not)' <<<"$pr" >/dev/null; then
      printf 'Review: https://github.com/%s/compare/%s...%s\n' "$repo" "$(kata_compare_ref "$(jq -r '.base.ref' <<<"$pr")")" "$(kata_compare_ref "$ref")"
      printf 'To merge, unless the person asked to review: kata land %s %s\n' "$number" "$sha"
    else
      printf 'Not ready to land: the PR must be open, ready for review and aimed at the default branch.\n'
    fi
    return
  fi
  local layers=() layer below seen default reason=""
  default=$(jq -er '.base.repo.default_branch' <<<"$pr")
  jq -e '.state == "open" and (.draft | not)' <<<"$pr" >/dev/null || reason="this PR must be open and ready for review"
  layer=$(jq -er '.base.ref' <<<"$pr")
  seen=" $ref "
  while [ -z "$reason" ] && [ "$layer" != "$default" ]; do
    case "$seen" in
      *" $layer "*)
        reason="the layers below loop back to $layer"
        break
        ;;
    esac
    seen+="$layer "
    below=$(gh api --hostname github.com "repos/$repo/pulls?state=open&head=${repo%%/*}:$layer" --jq '.[0] // empty')
    if [ -z "$below" ]; then
      reason="layer $layer has no open PR; submit it first"
    elif ! jq -e '.draft | not' <<<"$below" >/dev/null; then
      reason="the PR for layer $layer must be ready for review"
    else
      layers=("$(jq -r '.number' <<<"$below")" "$(jq -r '.head.sha' <<<"$below")" ${layers[@]+"${layers[@]}"})
      layer=$(jq -er '.base.ref' <<<"$below")
    fi
  done
  if [ -n "$reason" ]; then
    printf 'Not ready to land the stack: %s.\n' "$reason"
  else
    printf 'Stack of %s PRs on %s, bottom to top.\n' $((${#layers[@]} / 2 + 1)) "$default"
    printf 'Review the whole stack: https://github.com/%s/compare/%s...%s\n' "$repo" "$(kata_compare_ref "$default")" "$(kata_compare_ref "$ref")"
    printf 'To merge the whole stack, unless the person asked to review: kata land %s %s %s\n' "${layers[*]}" "$number" "$sha"
  fi
}
