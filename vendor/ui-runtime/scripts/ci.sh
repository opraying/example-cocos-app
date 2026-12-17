#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

export PATH="${HOME}/.moon/bin:${PATH}"

pkgs=(
  HostDriverCore
  UiHost
  UiGuest
  HostTesting
  HostSsr
  UiNative
  UiNativeReconciler
  UiKitHost
  UiKitGuest
  UiNativePlugins
  UiNativeTesting
  UiNativeSsr
  UiNativeCaps
)

echo "==> 1. moon fmt --check"
moon fmt --check

echo "==> 2. moon check --deny-warn (native + js)"
moon check --deny-warn --target native "${pkgs[@]}"
moon check --deny-warn --target js "${pkgs[@]}"

echo "==> 3. moon test (native + js)"
moon test --target native "${pkgs[@]}"
moon test --target js "${pkgs[@]}"

echo "ui-runtime ci: PASS"
