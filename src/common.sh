kata_error() {
  printf 'kata: %s\n' "$*" >&2
  exit 1
}

kata_compare_ref() {
  jq -rn --arg v "$1" '$v | @uri | gsub("%2F"; "/")'
}

kata_usage() {
  case "$1" in
    guide) echo "Usage: kata guide [route|epic|stack|submit]" ;;
    start) echo "Usage: kata start <branch> [--from <layer-below>] [directory] | kata start --epic <epic> <task> [directory]" ;;
    stack) echo "Usage: kata stack [status] | kata stack restack [<layer-below>] | kata stack pending <note> | kata stack clear" ;;
    epic) echo "Usage: kata epic start <epic> | kata epic submit [--review] <epic> | kata epic status <epic>" ;;
    submit) echo "Usage: kata submit [--force] [--base <layer-below>] [--] '<what the user asked for>' | kata submit [--force] [--base <layer-below>] --intent-file <path> | kata submit (reattach to the branch's run)" ;;
    status) echo "Usage: kata status [PR number] | kata status --all [dirs...]" ;;
    land) echo "Usage: kata land <PR number> <full reviewed head SHA> [<PR number> <full reviewed head SHA>...] (stack layers bottom to top, or a task PR into its integration branch)" ;;
    remove) echo "Usage: kata remove <branch> <full merged head SHA>" ;;
  esac
}

kata_primary() {
  local entry
  IFS= read -r -d '' entry < <(git worktree list --porcelain -z) ||
    kata_error "Run this inside a Git working copy."
  printf '%s\n' "${entry#worktree }"
}

kata_repo() {
  local url
  url=$(git remote get-url origin)
  if [[ "$url" =~ ^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)([[:alnum:]_.-]+/[[:alnum:]_.-]+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[2]%.git}"
  else
    kata_error "Use an origin URL pointing to a repository on github.com."
  fi
}

kata_gh_pull() {
  local err status=0 pull
  err=$(mktemp)
  pull=$(gh api --hostname github.com "repos/$1/pulls/$2" 2>"$err") || status=$?
  [ "$status" -eq 0 ] || cat "$err" >&2
  rm -f "$err"
  [ "$status" -eq 0 ] || return "$status"
  jq -e 'type == "object"' <<<"$pull" >/dev/null || return 1
  printf '%s\n' "$pull"
}

kata_worktree_of() {
  git -C "$1" worktree list --porcelain |
    awk -v ref="branch refs/heads/$2" '/^worktree /{path=substr($0, 10)} $0 == ref {print path}'
}

kata_default_branch() {
  local remote_head
  remote_head=$(git ls-remote --symref origin HEAD)
  if [[ "$remote_head" =~ ^ref:\ refs/heads/([^[:space:]]+)[[:space:]]+HEAD$'\n' ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  else
    kata_error "origin has no default branch. Push the initial project before starting work."
  fi
}

kata_worktree_lock() {
  local dir=${1-.} lock
  lock=$(git -C "$dir" rev-parse --path-format=absolute --git-path project.lock) ||
    kata_error "Could not read the worktree at $dir."
  exec 8>"$lock"
  flock -w 300 8 || kata_error "Another kata or project command is still preparing this worktree; run this again when it finishes."
}

kata_worktree_unlock() {
  flock -u 8
  exec 8>&-
}

kata_rebase_guard() {
  local state head
  for state in rebase-merge rebase-apply; do
    state=$(git rev-parse --git-path "$state")
    [ -d "$state" ] || continue
    head=$(cat "$state/head-name" 2>/dev/null || true)
    head=${head#refs/heads/}
    kata_error "A rebase is in progress on ${head:-this branch}: finish it with git rebase --continue or undo it with git rebase --abort, then re-run."
  done
}

kata_patch_key() {
  local dir=$1 commit=$2 diff
  diff=$(git -C "$dir" diff-tree -p --unified=0 --binary --src-prefix=a/ --dst-prefix=b/ --full-index --no-renames --no-ext-diff --no-textconv --no-commit-id -r --root "$commit") || return 1
  printf '%s\n' "$diff" |
    awk '/^index / || /^@@ / || /^ / { next } { print }' |
    git -C "$dir" hash-object --stdin
}

kata_commits_without_patch() {
  local dir=$1 upstream=$2 tip=$3 commit key present_list candidates merges
  local -A present=()
  [ "$upstream" != "$tip" ] || return 0
  merges=$(git -C "$dir" log --merges --format='  %h %s' "$upstream..$tip" 2>/dev/null) || return 1
  present_list=$(git -C "$dir" rev-list --no-merges "$tip..$upstream" 2>/dev/null) || return 1
  candidates=$(git -C "$dir" rev-list --no-merges "$upstream..$tip" 2>/dev/null) || return 1
  [ -n "$merges" ] && printf '%s\n' "$merges"
  while IFS= read -r commit; do
    [ -n "$commit" ] || continue
    key=$(kata_patch_key "$dir" "$commit") || return 1
    present[$key]=$((${present[$key]-0} + 1))
  done <<<"$present_list"
  while IFS= read -r commit; do
    [ -n "$commit" ] || continue
    key=$(kata_patch_key "$dir" "$commit") || return 1
    if [ "${present[$key]-0}" -gt 0 ]; then
      present[$key]=$((present[$key] - 1))
    else
      git -C "$dir" show -s --format='  %h %s' "$commit" || return 1
    fi
  done <<<"$candidates"
}

kata_commits_lacking() {
  kata_commits_without_patch "$1" "$3" "$2"
}
