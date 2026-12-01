#!/bin/sh
# Every check that must pass before a push (tech spec section 12, TX64):
# format, analyze and tests for the three Dart packages, then the rule-ID
# coverage check (TX57). Run from anywhere: sh tool/check.sh
set -e
cd "$(git rev-parse --show-toplevel)"

step() { printf '\n== %s\n' "$*"; }

for pkg in packages/tend_domain packages/tend_data; do
  step "$pkg: format, analyze, test"
  (cd "$pkg" && dart format --output=none --set-exit-if-changed lib test \
    && dart analyze --fatal-infos && dart test)
done

step "app: format, analyze, test"
(cd app && dart format --output=none --set-exit-if-changed lib test \
  && flutter analyze --fatal-infos && flutter test)

step "rule IDs named in tests (TX57)"
dart tool/check_rule_tests.dart

printf '\nAll checks passed.\n'
