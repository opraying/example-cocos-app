#!/usr/bin/env bash
# One-shot gate for cocos-app. Run once, from the repo root.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

source "./scripts/setup-env.sh"

echo "==> 1. Format check (scripts/check-fmt.sh)"
./scripts/check-fmt.sh

echo "==> 2. Type check (moon check --deny-warn --target native cmd/Macos cmd/UiMacos cmd/Ios cmd/Android + js cmd/Web)"
moon check --deny-warn --target native cmd/Macos cmd/UiMacos cmd/Ios cmd/Android
moon check --deny-warn --target js cmd/Web

echo "==> 3. Release build (moon build --target native --release cmd/Macos)"
moon build --target native --release cmd/Macos

echo "==> 4. mx manifest check (mx check)"
mx check

echo "==> 5. mx pack standalone (mx pack -t macos-arm64 --release)"
mx pack -t macos-arm64 --release

echo "==> 6. mx pack iOS simulator (mx pack -C . -m cmd/UiMacos/mx.jsonc -t ios-sim-arm64 --release)"
mx pack -C . -m cmd/UiMacos/mx.jsonc -t ios-sim-arm64 --release

echo "==> 7. mx pack embedded UI (mx pack -C . -m cmd/UiMacos/mx.jsonc -t macos-arm64 --release)"
mx check -C . -m cmd/UiMacos/mx.jsonc
mx pack -C . -m cmd/UiMacos/mx.jsonc -t macos-arm64 --release

echo "==> 8. mx pack web (mx pack -t web --release)"
mx pack -t web --release

echo "CI passed!"
