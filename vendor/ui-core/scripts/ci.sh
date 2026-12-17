#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

export PATH="${HOME}/.moon/bin:${PATH}"

pkgs=(
  UiHostCore
  UiCanvas
  UiCanvas2D
  UiGpu
  UiGpuView
  UiVideo
  UiWebView
  HostClock
  UiGuest
)

echo "==> 1. moon fmt --check"
moon fmt --check

echo "==> 2. moon check --deny-warn (native + js)"
moon check --deny-warn --target native "${pkgs[@]}"
moon check --deny-warn --target js "${pkgs[@]}"

echo "==> 3. moon test (native + js)"
moon test --target native "${pkgs[@]}"
moon test --target js "${pkgs[@]}"

echo "ui-core ci: PASS"
