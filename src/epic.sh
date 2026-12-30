kata_epic_of() {
  local branch=$1 dir=${2-.}
  git -C "$dir" config --local --get "branch.$branch.projectSprint" 2>/dev/null || true
}

kata_epic_refuse_sprint() {
  [[ "$1" == sprint/* || "$1" == part/* ]] || return 0
  kata_error "$1 belongs to a sprint started with project, so kata leaves it alone. Finish that sprint with project."
}

kata_epic_refuse_unlabelled_task() {
  local branch=$1 epic
  kata_epic_refuse_sprint "$branch"
  [[ "$branch" =~ ^task/([^/]+)/([^/]+)$ ]] || return 0
  epic=${BASH_REMATCH[1]}
  [ -n "$(kata_epic_of "$branch")" ] && return 0
  kata_error "Branch $branch has no recorded epic. Record it with: git config --local branch.$branch.projectSprint $epic, then run the command again."
}

kata_epic_check_name() {
  [[ "$1" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] ||
    kata_error "Use a lowercase-hyphenated epic name, such as login-flow."
  git check-ref-format "refs/heads/epic/$1" || kata_error "Use a valid epic name."
}

kata_epic_remote_commit() {
  local branch=$1 sha
  sha=$(git ls-remote origin "refs/heads/$branch" | awk -v ref="refs/heads/$branch" '$2 == ref { print $1 }') ||
    kata_error "Could not read origin's $branch."
  printf '%s\n' "$sha"
}

kata_epic_tasks() {
  local epic=$1 dir=${2-.} line key value branch
  {
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      key=${line%% *}
      value=${line#* }
      [ "$value" = "$epic" ] || continue
      branch=${key#branch.}
      branch=${branch%.projectsprint}
      [ -n "$branch" ] && printf '%s\n' "$branch"
    done < <(git -C "$dir" config --local --get-regexp '^branch\..*\.projectsprint$' 2>/dev/null || true)
  } | sort -u
}

kata_epic_print_tasks() {
  local epic=$1 dir=${2-.} filter=${3:-all} repo base_uri pulls branch pr line printed=0 unreadable=false
  local -a tasks=()
  repo=$( (kata_repo) 2>/dev/null) || repo=""
  pulls=""
  if [ -n "$repo" ]; then
    base_uri=$(jq -rn --arg v "epic/$epic" '$v | @uri')
    if ! pulls=$(gh api --hostname github.com --paginate --slurp "repos/$repo/pulls?state=all&base=$base_uri&per_page=100" 2>/dev/null); then
      pulls=""
      unreadable=true
    elif ! jq -e 'type == "array"' <<<"$pulls" >/dev/null 2>&1; then
      pulls=""
      unreadable=true
    fi
  else
    unreadable=true
  fi
  mapfile -t tasks < <({
    kata_epic_tasks "$epic" "$dir"
    if [ -n "$pulls" ]; then
      jq -r --arg base "epic/$epic" --arg repo "$repo" '
        (if type == "array" and length > 0 and (.[0] | type) == "array" then [.[][]] else . end)
        | .[]? | select((.base.ref // "") == $base and ((.head.repo.full_name // "") | ascii_downcase) == ($repo | ascii_downcase)) | .head.ref // empty
      ' <<<"$pulls" 2>/dev/null || true
    fi
  } | sort -u | awk 'NF')
  if [ "$filter" = unmerged ]; then
    printf 'Tasks not merged:\n'
  else
    printf 'Tasks:\n'
  fi
  if [ "$unreadable" = true ]; then
    printf '  Could not read the task PR list from GitHub; this list may be incomplete.\n'
  fi
  if [ "${#tasks[@]}" -eq 0 ]; then
    [ "$unreadable" = true ] || printf '  none\n'
    return 0
  fi
  for branch in "${tasks[@]}"; do
    if [ -z "$repo" ]; then
      printf '  %s: PR unknown (GitHub query failed)\n' "$branch"
      printed=1
      continue
    fi
    if ! pr=$(gh api --hostname github.com "repos/$repo/pulls?state=all&head=${repo%%/*}:$branch" --jq '.[0] // empty' 2>/dev/null); then
      printf '  %s: PR unknown (GitHub query failed)\n' "$branch"
      printed=1
      continue
    fi
    if [ -z "$pr" ]; then
      printf '  %s: no PR\n' "$branch"
      printed=1
      continue
    fi
    if ! line=$(jq -r 'if .number == null then error("missing") else "#\(.number) \(if .merged_at != null then "merged" elif .state != "open" then .state elif .draft then "draft" else "open" end)" end' <<<"$pr" 2>/dev/null); then
      printf '  %s: PR unknown (GitHub query failed)\n' "$branch"
      printed=1
      continue
    fi
    if [ "$filter" = unmerged ] && [[ "$line" == *" merged" ]]; then
      continue
    fi
    printf '  %s: %s\n' "$branch" "$line"
    printed=1
  done
  if [ "$filter" = unmerged ] && [ "$printed" -eq 0 ] && [ "$unreadable" = false ]; then
    printf '  none\n'
  fi
}

kata_epic_print_status() {
  local epic=$1 dir=${2-.}
  printf 'Epic: epic/%s\n' "$epic"
  kata_epic_print_tasks "$epic" "$dir"
}

kata_epic_start() {
  [ "$#" -eq 1 ] || kata_error "$(kata_usage epic)"
  local epic=$1 branch default remote
  kata_epic_check_name "$epic"
  branch="epic/$epic"
  default=$(kata_default_branch)
  if git show-ref --verify --quiet "refs/heads/$branch"; then
    kata_error "Local branch $branch already exists."
  fi
  remote=$(kata_epic_remote_commit "$branch")
  [ -z "$remote" ] || kata_error "Origin already has $branch."
  git fetch -q origin "refs/heads/$default:refs/remotes/origin/$default" ||
    kata_error "Could not fetch origin's $default."
  git push -q origin "refs/remotes/origin/$default:refs/heads/$branch" ||
    kata_error "Could not push $branch to origin."
  printf 'Created %s from origin/%s and pushed it.\n' "$branch" "$default"
  printf 'Start a task with: kata start --epic %s <task>\n' "$epic"
}

kata_epic_status() {
  [ "$#" -eq 1 ] || kata_error "$(kata_usage epic)"
  kata_epic_check_name "$1"
  kata_epic_print_status "$1"
}

kata_epic_submit() {
  local review=false
  if [ "${1-}" = --review ]; then
    review=true
    shift
  fi
  [ "$#" -eq 1 ] && [[ "$1" != -* ]] || kata_error "$(kata_usage epic)"
  local epic=$1 branch primary worktree remote repo base_uri pulls tasks_json intent_file status=0 landed number merge_sha left_out_json included=()
  kata_epic_check_name "$epic"
  branch="epic/$epic"
  kata_require_no_mistakes
  remote=$(kata_epic_remote_commit "$branch")
  [ -n "$remote" ] ||
    kata_error "Integration branch $branch does not exist on origin. Start it with: kata epic start $epic"
  primary=$(kata_primary)
  worktree=$(kata_worktree_of "$primary" "$branch")
  if [ -z "$worktree" ]; then
    if git -C "$primary" show-ref --verify --quiet "refs/heads/$branch"; then
      wt -C "$primary" switch --no-cd --no-hooks --yes "$branch" ||
        kata_error "Could not create a worktree for $branch."
    else
      git fetch -q origin "refs/heads/$branch:refs/remotes/origin/$branch" ||
        kata_error "Could not fetch origin's $branch."
      kata_start_worktree "$primary" "$branch" "origin/$branch"
    fi
    worktree=$(kata_worktree_of "$primary" "$branch")
  fi
  [ -n "$worktree" ] || kata_error "Could not find a worktree for $branch."
  [ "$worktree" != "$primary" ] ||
    kata_error "$branch is checked out in the primary checkout; switch it to the default branch and run this again."
  cd "$worktree"
  kata_worktree_lock
  kata_rebase_guard
  [ -z "$(git status --porcelain)" ] ||
    kata_error "Commit or clean changes in $branch before submitting the epic."
  kata_catch_up "$branch"
  kata_submit_format
  kata_submit_refuse_ignored_intent "$branch"
  repo=$(kata_repo)
  base_uri=$(jq -rn --arg v "$branch" '$v | @uri')
  pulls=$(gh api --hostname github.com --paginate --slurp "repos/$repo/pulls?state=closed&base=$base_uri&per_page=100") ||
    kata_error "Could not read merged task pull requests for $branch from GitHub."
  tasks_json=$(jq -c --arg base "$branch" --arg repo "$repo" '
    (if type == "array" and length > 0 and (.[0] | type) == "array" then [.[][]] else . end)
    | map(select(.merged_at != null and (.base.ref // "") == $base and ((.head.repo.full_name // "") | ascii_downcase) == ($repo | ascii_downcase)))
    | sort_by(.merged_at)
  ' <<<"$pulls") ||
    kata_error "Could not read merged task pull requests for $branch from GitHub."
  landed=$(git log --format=%s HEAD | sed -nE 's/^.*\(#([0-9]+)\)$/\1/p') ||
    kata_error "Could not read the commits on $branch."
  while read -r number merge_sha; do
    [ -n "$merge_sha" ] || continue
    if git merge-base --is-ancestor "$merge_sha" HEAD 2>/dev/null || grep -qx -- "$number" <<<"$landed"; then
      included+=("$merge_sha")
    fi
  done < <(jq -r '.[] | select(.merge_commit_sha != null) | "\(.number) \(.merge_commit_sha)"' <<<"$tasks_json")
  left_out_json=$(jq -c '
    map(select(.merge_commit_sha != null and (.merge_commit_sha | IN($ARGS.positional[]) | not)))
  ' --args ${included[@]+"${included[@]}"} <<<"$tasks_json") ||
    kata_error "Could not select the merged task pull requests for $branch."
  tasks_json=$(jq -c 'map(select(.merge_commit_sha | IN($ARGS.positional[])))' \
    --args ${included[@]+"${included[@]}"} <<<"$tasks_json") ||
    kata_error "Could not select the merged task pull requests for $branch."
  if [ "$(jq 'length' <<<"$left_out_json")" -gt 0 ]; then
    printf 'Merged task PRs targeting %s are not in the submitted HEAD, so they were left out: %s. If one landed on this epic after the branch was synced, run kata epic submit %s again.\n' \
      "$branch" "$(jq -r 'map("#\(.number)") | join(", ")' <<<"$left_out_json")" "$epic" >&2
  fi
  [ "$(jq 'length' <<<"$tasks_json")" -gt 0 ] ||
    kata_error "No merged task pull requests target $branch yet."
  kata_epic_print_tasks "$epic" "$worktree" unmerged >&2
  intent_file=$(mktemp)
  if ! jq -r --arg base "$branch" --arg review "$review" '
    def task_intent:
      (.body // "") | gsub("\r"; "")
      | (split("## Intent\n") | if length > 1 then .[1:] | join("## Intent\n") else .[0] // "" end)
      | (split("\n## What Changed\n")[0] // "") | sub("^\\s+"; "") | sub("\\s+$"; "");
    "Epic \($base) delivers these merged task pull requests:\n\n" +
    (map("## Task PR #\(.number): \(.title)\n\(.html_url)\n\n\(task_intent)\n") | join("\n")) +
    "\nDecisions already answered on the task PRs, including roots and needs raised by review, are settled; do not re-raise them in this run.\n" +
    (if $review == "true" then "The person asked to review this epic, so it must not be landed until they have reviewed it and said to merge.\n" else "" end)
  ' <<<"$tasks_json" >"$intent_file"; then
    rm -f "$intent_file"
    kata_error "Could not build the epic intent."
  fi
  if (kata_repo) >/dev/null 2>&1; then
    project protect --status >&2 ||
      printf 'WARNING: GitHub protection is unverified. You can submit a repair PR, but kata land requires protection.\n' >&2
  fi
  printf 'Submitting epic %s from %s to No Mistakes with the merged task intents.\n' "$epic" "$branch" >&2
  kata_worktree_unlock
  no-mistakes axi run --intent-file "$intent_file" || status=$?
  rm -f "$intent_file"
  no-mistakes axi sync >/dev/null 2>&1 || true
  return "$status"
}

kata_epic() {
  local sub=${1-}
  [ "$#" -eq 0 ] || shift
  case "$sub" in
    start)
      kata_epic_start "$@"
      ;;
    submit)
      kata_epic_submit "$@"
      ;;
    status)
      kata_epic_status "$@"
      ;;
    *)
      kata_error "$(kata_usage epic)"
      ;;
  esac
}
