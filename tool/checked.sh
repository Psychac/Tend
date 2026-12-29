# Which code has passed every check (TX64), for check.sh and pre_push.sh.
# Code is named by its git tree: the same files give the same name, on any
# branch, committed or not.

passed_list="$(git rev-parse --git-common-dir)/tend-checks-passed"

# The name of the code in the working folder, new files included. $1 is a
# scratch index, so what is staged is left alone.
code_now() {
  rm -f "$1"
  cp "$(git rev-parse --git-path index)" "$1"
  GIT_INDEX_FILE="$1" git add -A 2>/dev/null
  GIT_INDEX_FILE="$1" git write-tree
}

has_passed() { grep -qx "$1" "$passed_list" 2>/dev/null; }

note_passed() { has_passed "$1" || echo "$1" >>"$passed_list"; }
