#!/usr/bin/env bash
# Prints the image tag: the last commit that changed the sample app. Other commits
# keep the same tag, so they don't need new images.
set -euo pipefail
cd "$(dirname "$0")/../../sample-app"

if [[ -n "$(git status --porcelain -- .)" ]]; then
  echo "sample-app has uncommitted changes. Commit first: the tag must match the code." >&2
  exit 1
fi
git log -1 --format=%H -- .
