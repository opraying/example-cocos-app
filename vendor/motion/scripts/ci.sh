#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

echo "=== [CI 1/4] check-tree + moonfmt ==="
./scripts/check-tree.sh
./scripts/check-fmt.sh

echo "=== [CI 2/4] motion-build check ==="
./scripts/motion-build.sh check

echo "=== [CI 3/4] motion-build test ==="
./scripts/motion-build.sh test

echo "=== [CI 4/4] motion-build verify ==="
./scripts/motion-build.sh verify

echo "=== [CI] ALL 4 GATES PASSED ==="
