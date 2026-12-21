#!/usr/bin/env bash
# Remakes the v0.1 fixture for the move test (tech spec TX87):
# packages/tend_data/test/fixtures/v01/tend.db and expected.json.
#
# It writes a real PowerSync database with v0.1.0's own code: the
# controller and store from the v0.1.0 tag, over powersync 2.6.3, in a
# scratch Flutter project. The scenario is test/make_test.dart.
#
# Usage: bash tool/v01_fixture/make.sh   (from the repo root; needs flutter)
set -euo pipefail
root=$(pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

git archive v0.1.0 packages | tar -x -C "$work"
mkdir -p "$work/gen/lib" "$work/gen/test"
for f in controller store zones powersync_store; do
  git show "v0.1.0:app/lib/state/$f.dart" > "$work/gen/lib/$f.dart"
done
# Open the database in a given folder instead of the app's support folder.
python - "$work/gen/lib/powersync_store.dart" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
s = s.replace(
    "static Future<PowerSyncStore> open({String fileName = 'tend.db'}) async {\n"
    "    final dir = await getApplicationSupportDirectory();",
    "static Future<PowerSyncStore> open({String fileName = 'tend.db', "
    "required String dirPath}) async {\n    final dir = (path: dirPath);")
s = s.replace("import 'package:path_provider/path_provider.dart';\n", "")
open(p, 'w', encoding='utf-8').write(s)
PY
cp "$root/tool/v01_fixture/test/make_test.dart" "$work/gen/test/"
cat > "$work/gen/pubspec.yaml" <<'YAML'
name: v01gen
publish_to: none
environment:
  sdk: ^3.14.0
dependencies:
  flutter:
    sdk: flutter
  tend_data:
    path: ../packages/tend_data
  tend_domain:
    path: ../packages/tend_domain
  shared_preferences: ^2.5.6
  uuid: ^4.6.0
  flutter_timezone: ^5.1.1
  timezone: ^0.10.0
  powersync: 2.6.3
  path: ^1.9.1
dev_dependencies:
  flutter_test:
    sdk: flutter
YAML
out="$root/packages/tend_data/test/fixtures/v01"
(cd "$work/gen" && flutter pub get >/dev/null && V01_OUT="$out" flutter test test/make_test.dart)
rm -f "$out/tend.db-wal" "$out/tend.db-shm"
echo "Wrote $out"
