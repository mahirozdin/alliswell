#!/usr/bin/env bash
#
# One shard of the Flutter suite: every N-th test FILE.
#
# Not `flutter test --total-shards`: that slices the tests inside each file, so every
# shard still compiles all of them — and compiling is most of the wall time here. Whole
# files also keep each file's own test order and setUpAll exactly as a full run has them.
#
# The list is what a bare `flutter test` collects (test/**/*_test.dart), so a new file
# lands in a shard by itself and the shards always add up to the whole suite.
#
#   bash scripts/ci/flutter-test-shard.sh <index from 0> <total>          run it
#   bash scripts/ci/flutter-test-shard.sh <index from 0> <total> --list   print its files
#
set -euo pipefail

index=${1:?shard index, from 0}
total=${2:?number of shards}
if ! [[ "$index" =~ ^[0-9]+$ && "$total" =~ ^[1-9][0-9]*$ ]] || [ "$index" -ge "$total" ]; then
  echo "flutter-test-shard: no shard $index of $total" >&2
  exit 2
fi

cd "$(dirname "$0")/../../apps/app"
all=$(find test -type f -name '*_test.dart' | LC_ALL=C sort)
mapfile -t files < <(awk -v i="$index" -v n="$total" '(NR - 1) % n == i' <<<"$all")
if [ -z "${files[0]:-}" ]; then
  # `flutter test` without a file would run everything, or nothing: neither is this shard.
  echo "flutter-test-shard: shard $index of $total is empty" >&2
  exit 1
fi

if [ "${3:-}" = --list ]; then
  printf '%s\n' "${files[@]}"
  exit 0
fi
echo "Shard $((index + 1))/$total: ${#files[@]} of $(wc -l <<<"$all") test files"
exec flutter test "${files[@]}"
