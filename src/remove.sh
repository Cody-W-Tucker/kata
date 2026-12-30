kata_remove() {
  [ "$#" -eq 2 ] && [[ "$1" != -* && "$2" =~ ^[0-9a-f]{40}$ ]] || kata_error "$(kata_usage remove)"
  git check-ref-format "refs/heads/$1" || kata_error "$(kata_usage remove)"
  kata_epic_refuse_sprint "$1"
  local branch=$1 sha=$2 primary tip worktree repo merged lacking changes
  primary=$(kata_primary)
  repo=$(kata_repo)
  merged=$(gh api --hostname github.com "repos/$repo/pulls?state=closed&head=${repo%%/*}:$(jq -rn --arg v "$branch" '$v | @uri')&per_page=100") ||
    kata_error "Could not ask GitHub whether $branch merged at $sha, so nothing was removed."
  jq -e --arg sha "$sha" 'any(.[]; .merged_at != null and .head.sha == $sha)' <<<"$merged" >/dev/null ||
    kata_error "No merged PR from $branch has the head $sha, so nothing was removed; ask the person before removing it."
  worktree=$(kata_worktree_of "$primary" "$branch")
  [ -n "$worktree" ] || kata_error "No worktree has $branch checked out."
  [ "$worktree" != "$primary" ] || kata_error "$branch is checked out in the primary checkout; switch it to the default branch first."
  kata_worktree_lock "$worktree"
  tip=$(git -C "$primary" rev-parse --verify --quiet "refs/heads/$branch^{commit}") ||
    kata_error "There is no local branch $branch."
  if [ "$tip" != "$sha" ] && ! git -C "$primary" cat-file -e "$sha^{commit}" 2>/dev/null; then
    git -C "$primary" fetch -q origin "$sha" 2>/dev/null || true
  fi
  lacking=$(kata_commits_lacking "$primary" "$tip" "$sha") ||
    kata_error "Could not compare $branch at $tip with $sha, so nothing was removed; ask the person before removing it."
  [ -z "$lacking" ] ||
    kata_error "$branch has commits with no identical patch in $sha, so it may hold work the PR lacks; ask the person before removing it:"$'\n'"$lacking"
  changes=$(git -C "$worktree" status --porcelain) || kata_error "Could not read the state of $worktree, so nothing was removed."
  [ -z "$changes" ] ||
    kata_error "$worktree has changes or untracked files the PR lacks; ask the person before removing it."
  wt -C "$primary" remove --foreground --no-hooks --yes --no-delete-branch "$branch" >&2 ||
    kata_error "Could not remove $worktree (see above), so $branch was kept."
  git -C "$primary" update-ref -d "refs/heads/$branch" "$tip" ||
    kata_error "$branch gained commits while it was being removed, so the branch was kept; its worktree $worktree is gone. Look at them with git log $tip..$branch and ask the person."
  git -C "$primary" config --local --remove-section "branch.$branch" 2>/dev/null || true
  printf 'Removed %s and its worktree %s.\n' "$branch" "$worktree"
}
