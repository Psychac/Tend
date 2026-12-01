#!/bin/sh
# Copies the tracked hooks in .githooks into this clone's .git/hooks.
# Copying, rather than setting core.hooksPath, keeps a global hooks chain
# that calls the repository's own hooks working.
set -e
root="$(git rev-parse --show-toplevel)"
target="$(git rev-parse --absolute-git-dir)/hooks"
mkdir -p "$target"
for hook in "$root"/.githooks/*; do
  cp "$hook" "$target/"
  chmod +x "$target/$(basename "$hook")"
  echo "installed $(basename "$hook")"
done
