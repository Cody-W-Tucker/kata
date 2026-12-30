show_help() {
  cat <<'HELP'
Usage: kata <command> [arguments]

Commands:
  guide [topic]         Show just-in-time workflow guides (route, sprint, stack, ship)
  start <branch> [--from <layer>] [dir]  Create a worktree from origin's default branch or on a stack layer
  start --sprint <goal> <part> [dir]  Create a worktree for a sprint part from origin/sprint/<goal>
  stack [status]        Show the layers below and above the current branch
  stack restack [<layer>]  Rebase the current layer onto the layer below it, or onto a new one
  stack pending <note> | clear  Record or clear dependent work that blocks shipping
  sprint start <goal>   Create sprint/<goal> from the default branch and push it
  sprint ship <goal>    Open the sprint PR into the default branch with its merged part intents
  sprint status <goal>  List the sprint's parts with their PR and state
  ship '<what the user asked for>'  Submit committed work to No Mistakes
  ship --intent-file <path>          Submit it with a longer intent written to a file
  ship --base <layer> '<intent>'     Place the branch on that layer, then submit it as a stack layer
  ship                  Reattach to the branch's run after a wait expires
  status [pr]           Show a PR's head, what the local branch lacks, and the finish command
  status --all [dirs...]  Show worktrees, starter, integration, open PRs and check progress
  finish <pr> <sha> [<pr> <sha>...]  Squash-merge the reviewed PR or stack heads, run after-merge, print cleanup
  remove <branch> <sha>  Remove a merged branch and its worktree when they hold nothing the PR lacks
HELP
}

if [ $# -lt 1 ]; then
  show_help
  exit 1
fi

case "$1" in
  guide | start | stack | sprint | ship | status | finish | remove)
    command_name=$1
    shift
    case "${1-}" in
      --help | -h) kata_usage "$command_name" ;;
      *) "kata_$command_name" "$@" ;;
    esac
    ;;
  help | --help | -h)
    show_help
    ;;
  *)
    echo "Unknown command: $1"
    show_help
    exit 1
    ;;
esac
