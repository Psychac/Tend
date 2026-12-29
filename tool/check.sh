#!/bin/sh
# Every check that must pass before a push (tech spec section 12, TX64):
# format, analyze and tests for the Dart packages, the server tests on
# Postgres in PGlite (TX88, needs Node 20 or later), the invite page, then
# the rule-ID coverage check (TX57). A branch without one of these skips it.
# Run from anywhere: sh tool/check.sh
#
# The parts run at the same time, and only one that fails shows its output.
# When all pass, the exact code they passed on is noted, so that pushing it
# does not run them again (tool/pre_push.sh).
set -e
cd "$(git rev-parse --show-toplevel)"
. tool/checked.sh

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
before=$(code_now "$out/index")
parts=''

# start NAME FOLDER COMMAND: runs it in the background, output kept.
start() {
  (cd "$2" && eval "$3") >"$out/$1" 2>&1 &
  parts="$parts $1:$!"
}

lint='dart format --output=none --set-exit-if-changed lib test'
# Measures time, so it runs by itself at the end.
timed=packages/tend_domain/test/perf_test.dart

echo 'Checking: format, analyze and tests, side by side (about 2 minutes)'
start domain-analyze packages/tend_domain "$lint && dart analyze --fatal-infos"
start domain-test packages/tend_domain \
  'dart test $(find test -name "*_test.dart" ! -name perf_test.dart)'
start data-analyze packages/tend_data "$lint && dart analyze --fatal-infos"
start data-test packages/tend_data 'dart test'
start app-analyze app "$lint && flutter analyze --fatal-infos"
start app-test app 'flutter test'
if [ -f supabase/tests/package.json ]; then
  start server supabase/tests 'command -v node >/dev/null ||
    { echo "Node 20 or later is needed for the server tests"; exit 1; }
    { [ -d node_modules ] || npm ci --silent; } && npm test --silent'
fi
if [ -f site/invite.test.mjs ]; then
  start invite-page site 'node --test invite.test.mjs'
fi
start rule-ids . 'dart tool/check_rule_tests.dart'

failed=''
finish() {
  if wait "${1#*:}"; then
    echo "  ok      ${1%%:*}"
  else
    echo "  FAILED  ${1%%:*}"
    failed="$failed ${1%%:*}"
  fi
}
for part in $parts; do finish "$part"; done
if [ -f "$timed" ]; then
  parts=''
  start speed packages/tend_domain 'dart test test/perf_test.dart'
  finish "${parts# }"
fi

if [ -n "$failed" ]; then
  for name in $failed; do
    printf '\n== %s\n' "$name"
    tail -n 80 "$out/$name"
  done
  printf '\nFailed:%s\n' "$failed"
  exit 1
fi

# Not if a file changed meanwhile: the parts may have seen different code.
if [ "$before" = "$(code_now "$out/index")" ]; then
  note_passed "$before"
else
  echo 'Files changed during the checks, so a push will run them again.'
fi
printf '\nAll checks passed.\n'
