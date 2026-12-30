kata_submit_format() {
  local root has_formatter
  root=$(git rev-parse --show-toplevel)
  [ -f "$root/flake.nix" ] || return 0
  has_formatter=$(PROJECT_FLAKE=$root nix eval --impure --option warn-dirty false --json --expr \
    "((builtins.getFlake (builtins.getEnv \"PROJECT_FLAKE\")).formatter or { }) ? \${builtins.currentSystem}" 2>/dev/null) || return 0
  [ "$has_formatter" = true ] || return 0
  if ! (cd "$root" && nix fmt --option warn-dirty false -- .) >&2; then
    kata_error "nix fmt failed, so nothing was submitted."
  fi
  if [ -n "$(git -C "$root" status --porcelain)" ]; then
    git -C "$root" add -A
    git -C "$root" commit -q -m "chore: format with nix fmt" ||
      kata_error "Could not commit the nix fmt changes."
    printf 'Formatted with nix fmt and committed the changes.\n' >&2
  fi
}

kata_require_no_mistakes() {
  command -v no-mistakes >/dev/null || kata_error "Install No Mistakes first."
  git remote get-url no-mistakes >/dev/null 2>&1 ||
    kata_error "This repository is not set up for No Mistakes, so nothing can review the branch. Run no-mistakes init in $(kata_primary), then submit it again."
}

kata_submit() {
  local intent=() root primary changes branch status force=false parent base_args=() requested_base="" task_epic="" output
  if [ "${1-}" = --force ]; then
    force=true
    shift
  fi
  if [ "${1-}" = --base ]; then
    [ "$#" -ge 2 ] && [ -n "$2" ] || kata_error "$(kata_usage submit)"
    requested_base=$2
    shift 2
  fi
  if [ "$#" -eq 0 ]; then
    [ "$force" = false ] && [ -z "$requested_base" ] || kata_error "$(kata_usage submit)"
  elif [ "${1-}" = --intent-file ]; then
    [ "$#" -eq 2 ] || kata_error "$(kata_usage submit)"
    [ -f "$2" ] && [ -r "$2" ] || kata_error "No readable intent file at $2."
    grep -q '[^[:space:]]' <"$2" || kata_error "The intent file $2 is empty; write what the user asked for in it."
    intent=(--intent-file "$(realpath -- "$2")")
  else
    if [ "${1-}" = -- ]; then
      shift
    elif [[ "${1-}" == -* ]]; then
      kata_error "$(kata_usage submit)"
    fi
    [ "$#" -eq 1 ] && [[ "$1" =~ [^[:space:]] ]] || kata_error "$(kata_usage submit)"
    intent=(--intent "$1")
  fi
  root=$(git rev-parse --show-toplevel)
  primary=$(kata_primary)
  [ "$root" != "$primary" ] || kata_error "Use kata start and work in the separate working copy."
  kata_worktree_lock
  kata_rebase_guard
  branch=$(git symbolic-ref --short --quiet HEAD) || kata_error "Use a named feature branch."
  kata_epic_refuse_sprint "$branch"
  kata_require_no_mistakes
  cd "$root"
  if [ "${#intent[@]}" -eq 0 ]; then
    printf 'Reattaching to the No Mistakes run for %s\n' "$branch" >&2
  else
    kata_submit_pending_guard "$branch" "$force"
    changes=$(git status --porcelain)
    [ -z "$changes" ] || kata_error "Commit your work before submitting it."
    if [[ "$branch" == epic/* ]]; then
      kata_error "Submit the epic with: kata epic submit ${branch#epic/}"
    fi
    task_epic=$(kata_epic_of "$branch")
    kata_epic_refuse_unlabelled_task "$branch"
    if [ -n "$task_epic" ] && [ -n "$requested_base" ]; then
      kata_error "A task is submitted to epic/$task_epic; do not pass --base."
    fi
    kata_catch_up "$branch"
    if [ -z "$task_epic" ]; then
      kata_submit_restack "$branch" "$requested_base"
    fi
    kata_submit_format
    kata_submit_refuse_ignored_intent "$branch"
    if [ -n "$task_epic" ]; then
      base_args=(--base-branch "epic/$task_epic" --skip lint)
      printf 'Submitting %s as a task of epic/%s.\n' "$branch" "$task_epic" >&2
    else
      parent=$(kata_stack_parent_of "$branch")
      if [ -n "$parent" ]; then
        base_args=(--base-branch "$parent")
        printf 'Submitting %s as a stack layer on %s.\n' "$branch" "$parent" >&2
      fi
    fi
    if (kata_repo) >/dev/null 2>&1; then
      project protect --status >&2 ||
        printf 'WARNING: GitHub protection is unverified. You can submit a repair PR, but kata land requires protection.\n' >&2
    fi
    if [ "${intent[0]}" = --intent-file ]; then
      printf 'Submitting to No Mistakes with the intent in %s\n' "${intent[1]}" >&2
    else
      printf 'Submitting to No Mistakes with intent: %s\n' "${intent[1]}" >&2
    fi
  fi
  kata_worktree_unlock
  status=0
  output=$(mktemp)
  no-mistakes axi run ${base_args[@]+"${base_args[@]}"} ${intent[@]+"${intent[@]}"} | tee "$output" || status=$?
  no-mistakes axi sync >/dev/null 2>&1 || true
  kata_submit_report_behind "$branch"
  if grep -qx 'outcome: checks-passed' "$output"; then
    (kata_stack_passed "$branch") ||
      printf 'WARNING: could not work out the next step for the stack; run kata stack in this worktree.\n' >&2
  fi
  rm -f "$output"
  return "$status"
}

kata_submit_refuse_ignored_intent() {
  local branch=$1 head run resubmit='kata submit "<intent>"'
  head=$(git rev-parse HEAD)
  run=$(no-mistakes axi status 2>/dev/null) || return 0
  grep -qxF "  branch: $branch" <<<"$run" || return 0
  grep -qEx '  status: (pending|running)' <<<"$run" || return 0
  grep -qE "^ +([A-Za-z0-9_.]+\.)?(head_sha|submitted_head): \"?$head\"?$" <<<"$run" || return 0
  [[ "$branch" == epic/* ]] && resubmit="kata epic submit ${branch#epic/}"
  kata_error "No Mistakes is already running on this commit and would ignore a new intent, so nothing was submitted. To follow that run, use kata submit with no arguments. If the request changed, make a commit first (git commit --allow-empty works), then submit again with: $resubmit"
}

kata_submit_report_behind() {
  local branch=$1 pushed
  pushed=$(git ls-remote origin "refs/heads/$branch" 2>/dev/null | cut -f1) || pushed=""
  [ -n "$pushed" ] || return 0
  git merge-base --is-ancestor "$pushed" HEAD 2>/dev/null && return 0
  printf 'The local %s does not have the commits No Mistakes pushed at %s. The next kata submit with an intent brings them in.\n' "$branch" "$pushed" >&2
}

kata_catch_up() {
  local branch=$1 pushed
  pushed=$(git ls-remote origin "refs/heads/$branch" 2>/dev/null | cut -f1) || return 0
  [ -n "$pushed" ] || return 0
  git merge-base --is-ancestor "$pushed" HEAD 2>/dev/null && return 0
  no-mistakes axi sync >/dev/null 2>&1 || true
  git merge-base --is-ancestor "$pushed" HEAD 2>/dev/null && return 0
  git fetch -q origin "refs/heads/$branch" ||
    kata_error "Could not fetch origin's $branch to bring in the commits No Mistakes pushed."
  pushed=$(git rev-parse FETCH_HEAD)
  if git rebase -q "$pushed" >/dev/null 2>&1; then
    printf 'Brought in the commits on origin'\''s %s and put yours on top of them.\n' "$branch" >&2
    return 0
  fi
  git rebase --abort
  kata_error "Your commits conflict with ones on origin's $branch, such as No Mistakes' own fixes, so nothing was submitted and your branch is unchanged. Run git rebase $pushed, resolve the conflicts, then submit again."
}

kata_submit_pending_guard() {
  local branch=$1 force=$2 pending
  [ "$force" != true ] || return 0
  pending=$(kata_stack_pending_of "$branch")
  if [ -n "$pending" ]; then
    kata_error "$branch has pending dependent work: $pending. Clear it with 'kata stack clear' before submitting, or pass --force."
  fi
}

kata_submit_restack() {
  local branch=$1 requested=${2-} parent remote local_sha default
  if [ -n "$requested" ]; then
    default=$(kata_default_branch)
    kata_stack_check_parent "$branch" "$requested" "$default"
    if [ "$requested" = "$default" ]; then
      kata_stack_onto "$branch" "$default" "$default"
      return 0
    fi
    parent=$requested
  else
    parent=$(kata_stack_parent_of "$branch")
  fi
  [ -n "$parent" ] || return 0
  default=${default:-$(kata_default_branch)}
  remote=$(kata_stack_remote "$parent")
  [ -n "$remote" ] ||
    kata_error "Submit $parent first: submit a layer after the layer below it is pushed. If $parent has merged, put $branch at the bottom with: kata stack restack $default"
  local_sha=$(git rev-parse --verify --quiet "refs/heads/$parent^{commit}" || true)
  if [ -n "$local_sha" ] && kata_stack_unsubmitted "$local_sha" "$remote"; then
    kata_error "$parent has commits origin lacks. Submit $parent again first, then submit $branch."
  fi
  kata_stack_onto "$branch" "$parent" "$default"
}
