kata_start() {
  if [ -n "${PROJECT_OWNER-}" ] && [[ ! "$PROJECT_OWNER" =~ ^[a-zA-Z0-9_.@-]{1,64}$ ]]; then
    kata_error "PROJECT_OWNER must be a short agent or person label."
  fi
  local from="" from_given=false epic="" epic_given=false positional=()
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --from)
        shift
        [ "$#" -gt 0 ] || kata_error "$(kata_usage start)"
        [ "$from_given" = false ] || kata_error "$(kata_usage start)"
        from=$1
        from_given=true
        ;;
      --epic)
        shift
        [ "$#" -gt 0 ] || kata_error "$(kata_usage start)"
        [ "$epic_given" = false ] || kata_error "$(kata_usage start)"
        epic=$1
        epic_given=true
        ;;
      -*)
        kata_error "$(kata_usage start)"
        ;;
      *)
        positional+=("$1")
        ;;
    esac
    shift
  done
  [ "${#positional[@]}" -ge 1 ] && [ "${#positional[@]}" -le 2 ] || kata_error "$(kata_usage start)"
  local primary
  primary=$(kata_primary)
  if [ "$epic_given" = true ]; then
    [ "$from_given" = false ] || kata_error "Use either --from or --epic, not both."
    local task=${positional[0]} branch remote
    kata_epic_check_name "$epic"
    [[ "$task" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] ||
      kata_error "Use a lowercase-hyphenated task name, such as api-docs."
    branch="task/$epic/$task"
    git check-ref-format "refs/heads/$branch" || kata_error "Use a valid branch name."
    remote=$(git ls-remote origin "refs/heads/epic/$epic" | awk -v ref="refs/heads/epic/$epic" '$2 == ref { print $1 }') ||
      kata_error "Could not read origin's epic/$epic."
    [ -n "$remote" ] ||
      kata_error "Integration branch epic/$epic does not exist on origin. Start it with: kata epic start $epic"
    git fetch -q origin "refs/heads/epic/$epic:refs/remotes/origin/epic/$epic" ||
      kata_error "Could not fetch origin's epic/$epic."
    kata_start_worktree_record "$primary" "$branch" "origin/epic/$epic" "${positional[1]-}" projectSprint "$epic"
    return
  fi
  local branch=${positional[0]} base
  if [[ "$branch" == -* ]] || ! git check-ref-format "refs/heads/$branch"; then
    kata_error "Use a valid branch name."
  fi
  kata_epic_refuse_sprint "$branch"
  if [ "$from_given" = true ]; then
    if [[ "$from" == -* ]] || ! git check-ref-format "refs/heads/$from"; then
      kata_error "Use a valid base branch name."
    fi
    kata_epic_refuse_sprint "$from"
    [ "$from" != "$branch" ] || kata_error "Use a layer branch name distinct from $from."
    git show-ref --verify --quiet "refs/heads/$from" ||
      kata_error "Local branch $from does not exist."
    kata_start_worktree_record "$primary" "$branch" "$from" "${positional[1]-}" \
      projectStackParent "$from" projectStackBase "$(git rev-parse "refs/heads/$from")"
    kata_stack_started "$branch"
    return
  fi
  base=$(kata_default_branch)
  [ "$base" != "$branch" ] || kata_error "Use a feature branch, not origin's default branch."
  git fetch origin "refs/heads/$base:refs/remotes/origin/$base"
  kata_start_worktree_record "$primary" "$branch" "origin/$base" "${positional[1]-}" \
    projectStackBase "$(git rev-parse "refs/remotes/origin/$base")"
}

kata_start_worktree() {
  local primary=$1 branch=$2 base=$3 directory=${4-} wt_output="" status=0 existed=false fallback path_args=()
  if git show-ref --verify --quiet "refs/heads/$branch"; then
    existed=true
  fi
  [ -z "$directory" ] || path_args=(--path "$directory")
  wt_output=$(wt switch --create --no-cd --no-hooks --yes --base "$base" ${path_args[@]+"${path_args[@]}"} "$branch" 2>&1) || status=$?
  if [ "$status" -eq 0 ]; then
    [ -z "$wt_output" ] || printf '%s\n' "$wt_output"
    return 0
  fi
  if [ -n "$directory" ] || [ "$existed" = true ] || ! git show-ref --verify --quiet "refs/heads/$branch" || [ -n "$(kata_worktree_of "$primary" "$branch")" ]; then
    [ -z "$wt_output" ] || printf '%s\n' "$wt_output" >&2
    return "$status"
  fi
  case "$wt_output" in
    *"could not create leading directories"* | *"Permission denied"*) ;;
    *)
      [ -z "$wt_output" ] || printf '%s\n' "$wt_output" >&2
      return "$status"
      ;;
  esac
  fallback="${XDG_DATA_HOME:-$HOME/.local/share}/worktrees/${primary#/}/$branch"
  if ! git branch -D -- "$branch"; then
    return "$status"
  fi
  status=0
  wt switch --create --no-cd --no-hooks --yes --base "$base" --path "$fallback" "$branch" || status=$?
  if [ "$status" -ne 0 ] && git show-ref --verify --quiet "refs/heads/$branch" && [ -z "$(kata_worktree_of "$primary" "$branch")" ]; then
    git branch -D -- "$branch" || true
  fi
  return "$status"
}

kata_record_owner() {
  local owner=${PROJECT_OWNER-}
  if [ -z "$owner" ]; then
    if [ -n "${OPENCODE_SESSION_ID-}" ]; then
      owner=opencode
    elif [ -n "${CLAUDECODE-}" ]; then
      owner=claude
    elif [ -n "${CODEX_THREAD_ID-}" ]; then
      owner=codex
    else
      return 0
    fi
  fi
  git config --local "branch.$1.projectStarter" "$owner"
}

kata_start_undo() {
  local primary=$1 branch=$2 branch_existed=$3 worktree_existed=$4 worktree
  if [ "$worktree_existed" = false ]; then
    worktree=$(kata_worktree_of "$primary" "$branch")
    if [ -n "$worktree" ]; then
      if ! wt -C "$primary" remove --foreground --no-hooks --yes --force --no-delete-branch "$branch" >/dev/null 2>&1; then
        git -C "$primary" worktree remove --force "$worktree" >/dev/null 2>&1 || true
      fi
    fi
  fi
  if [ "$branch_existed" = false ] && [ -z "$(kata_worktree_of "$primary" "$branch")" ] &&
    git -C "$primary" show-ref --verify --quiet "refs/heads/$branch"; then
    git -C "$primary" branch -D -- "$branch" >/dev/null 2>&1 ||
      git -C "$primary" update-ref -d "refs/heads/$branch" >/dev/null 2>&1 || true
  fi
}

kata_start_record() {
  local primary=$1 branch=$2 branch_existed=$3 worktree_existed=$4 key value failed=false
  local remaining="" removals="" worktree="" command
  shift 4
  if ! kata_record_owner "$branch"; then
    failed=true
  fi
  while [ "$failed" = false ] && [ "$#" -gt 0 ]; do
    key=$1
    value=$2
    shift 2
    git config --local "branch.$branch.$key" "$value" || failed=true
  done
  if [ "$failed" = true ]; then
    kata_start_undo "$primary" "$branch" "$branch_existed" "$worktree_existed"
    if [ "$worktree_existed" = false ]; then
      worktree=$(kata_worktree_of "$primary" "$branch")
      if [ -n "$worktree" ]; then
        remaining="the worktree at $worktree"
        printf -v command 'git -C %q worktree remove --force %q' "$primary" "$worktree"
        removals=$command
      fi
    fi
    if [ "$branch_existed" = false ] && git -C "$primary" show-ref --verify --quiet "refs/heads/$branch"; then
      [ -z "$remaining" ] || remaining="$remaining and "
      remaining="${remaining}the branch $branch"
      printf -v command 'git -C %q branch -D -- %q' "$primary" "$branch"
      removals="${removals:+$removals; }$command"
    fi
    if [ -n "$remaining" ]; then
      kata_error "Could not record the labels for $branch. Still present from this command: $remaining. Remove with: $removals. Fix the Git config failure and run kata start again."
    fi
    if [ "$branch_existed" = false ] && [ "$worktree_existed" = false ]; then
      kata_error "Could not record the labels for $branch, so the worktree and branch this command created were removed. Fix the Git config failure and run kata start again."
    fi
    kata_error "Could not record the labels for $branch, so only state this command created was removed. Fix the Git config failure and run kata start again."
  fi
}

kata_start_worktree_record() {
  local primary=$1 branch=$2 base=$3 directory=$4 branch_existed=false worktree_existed=false
  shift 4
  if git show-ref --verify --quiet "refs/heads/$branch"; then
    branch_existed=true
  fi
  if [ -n "$(kata_worktree_of "$primary" "$branch")" ]; then
    worktree_existed=true
  fi
  kata_start_worktree "$primary" "$branch" "$base" "$directory"
  kata_start_record "$primary" "$branch" "$branch_existed" "$worktree_existed" "$@"
}
