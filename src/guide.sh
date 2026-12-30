kata_guide() {
  local guides="$KATA_GUIDES/references"
  if [ "$#" -eq 0 ]; then
    cat "$guides/index.md"
    return 0
  fi
  [ "$#" -eq 1 ] || kata_error "$(kata_usage guide)"
  case "$1" in
    route | epic | stack | submit)
      cat "$guides/$1.md"
      ;;
    *)
      kata_error "Unknown guide topic: $1 (available: route, epic, stack, submit)"
      ;;
  esac
}
