#!/bin/sh
# The pre-push gate (tech spec TX64): every branch being pushed must have
# passed tool/check.sh. Code that already has is not checked again. For the
# branch that is checked out the checks run now; another one is refused, as
# only the code in the working folder can be tested.
# git gives a line for each: local ref, local commit, remote ref and commit.
set -e
cd "$(git rev-parse --show-toplevel)"
. tool/checked.sh

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
here=$(code_now "$out/index")
run=''
refused=''
while read -r ref commit _; do
  case $commit in *[!0]*) ;; *) continue ;; esac # a branch being deleted
  name=${ref#refs/heads/}
  code=$(git rev-parse "$commit^{tree}")
  if has_passed "$code"; then
    echo "$name: already checked"
  elif ! git cat-file -e "$commit:tool/check.sh" 2>/dev/null; then
    echo "$name: has no checks to run"
  elif [ "$code" = "$here" ]; then
    run=yes
  else
    refused="$refused $name"
  fi
done

if [ -n "$refused" ]; then
  echo "Not pushed. Not checked yet:$refused"
  echo 'Switch to it with nothing uncommitted, run "sh tool/check.sh", then'
  echo 'push again.'
  exit 1
fi
[ -z "$run" ] || sh tool/check.sh </dev/null
