#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

# Runtime files only. Keep README, scripts and Git metadata out of the package.
rm -f SimpleIPTVRoku.zip
zip -r -X SimpleIPTVRoku.zip \
  manifest \
  source \
  components \
  images \
  feeds.json \
  mx.m3u \
  -x '*.DS_Store' '*/.*' >/dev/null

echo "Built $(pwd)/SimpleIPTVRoku.zip"
unzip -l SimpleIPTVRoku.zip | tail -n 1
