#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${DIR}"

echo "==> 1. Formatting check (scripts/check-fmt.sh)"
./scripts/check-fmt.sh

echo "==> 2. Version check (scripts/check-version.sh)"
./scripts/check-version.sh UiKit/lib.mbt

echo "==> 2b. Kernel import gate (scripts/check-core-imports.sh)"
./scripts/check-core-imports.sh

echo "==> 2c. Kernel single-definition gate (scripts/check-single-definition.sh)"
./scripts/check-single-definition.sh

echo "==> 3. Interfaces (moon info)"
moon info

echo "==> 4. Native tests (moon test --target native)"
moon test --target native

echo "==> 5. JS tests (moon test --target js)"
moon test --target js

echo "==> 6. Basic example smoke run (moon run examples/basic)"
moon run examples/basic

echo "CI passed!"
