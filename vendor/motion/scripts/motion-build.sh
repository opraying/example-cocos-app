#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=setup-env.sh
source "${REPO_ROOT}/scripts/setup-env.sh"
cd "${REPO_ROOT}"

ROOT_PKGS=(
  MotionCore
  MotionCurve
  Motion
  MotionSvg
  MotionLower
  MotionUi
  MotionWidget
  MotionQuery
  examples/MotionExamples
  cmd/MotionCli
  bench/MotionBench
)

APPLE_PKGS=(
  MotionCa
  cmd/MotionVerify
  cmd/MotionPreview
  bench/MotionCaBench
  Internal/Spike/MotionSpike
)

WEB_PKGS=(
  MotionWaapi
)

NATIVE_PKGS=("${ROOT_PKGS[@]}" "${APPLE_PKGS[@]}")
JS_PKGS=("${ROOT_PKGS[@]}" "${WEB_PKGS[@]}")

usage() {
  cat <<'EOF'
Usage: scripts/motion-build.sh <command> [args...]

Commands:
  check    Single-process moon check --deny-warn (native + js) and moon info sync
  test     Run unit tests on opraying/motion (native + js), MotionCa, MotionPreview, and MotionWaapi
  verify   Run Core Animation presentation_layer parity verifier (cmd/MotionVerify --verify)
EOF
}

cmd="${1:-}"
shift || true

case "${cmd}" in
  check)
    echo "[motion-build] Checking native workspace packages (--deny-warn)..."
    MBT_TARGET=macos moon check --target native --deny-warn "${NATIVE_PKGS[@]}"
    echo "[motion-build] Checking js root & web packages (--deny-warn)..."
    MBT_TARGET=js moon check --target js --deny-warn "${JS_PKGS[@]}"
    echo "[motion-build] Syncing pkg.generated.mbti via moon info..."
    MBT_TARGET=macos moon info --target native "${NATIVE_PKGS[@]}"
    MBT_TARGET=js moon info --target js "${WEB_PKGS[@]}"
    echo "[motion-build] check PASS."
    ;;
  test)
    echo "[motion-build] Running native unit & CA parity tests..."
    MBT_TARGET=macos moon test --target native \
      MotionCore MotionCurve Motion MotionSvg MotionLower MotionUi MotionWidget MotionQuery examples/MotionExamples \
      MotionCa cmd/MotionPreview
    echo "[motion-build] Running js unit tests (pure + MotionWaapi)..."
    MBT_TARGET=js moon test --target js \
      MotionCore MotionCurve Motion MotionSvg MotionLower MotionUi MotionWidget MotionQuery examples/MotionExamples \
      MotionWaapi
    echo "[motion-build] test PASS."
    ;;
  verify)
    echo "[motion-build] Running Core Animation presentation_layer verifier (--release)..."
    MBT_TARGET=macos moon run --release --target native cmd/MotionVerify -- --verify "$@"
    ;;
  *)
    usage
    exit 2
    ;;
esac
