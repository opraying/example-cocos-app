#!/usr/bin/env bash
# Save or diff public API baselines (*/pkg.generated.mbti) under mbt-platforms/api-baselines/colors/<version>/.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
REPO_ROOT="$(pwd)"

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
BASE_ROOT="${REPO_ROOT}/../../mbt-platforms/api-baselines/colors/${VERSION}"
CMD="${1:-diff}"

case "${CMD}" in
  save)
    mkdir -p "${BASE_ROOT}"
    for f in */pkg.generated.mbti; do
      pkg="$(dirname "$f")"
      cp "$f" "${BASE_ROOT}/${pkg}.mbti"
    done
    git rev-parse HEAD > "${BASE_ROOT}/REVISION" 2>/dev/null || echo "uncommitted" > "${BASE_ROOT}/REVISION"
    echo "saved API baseline to ${BASE_ROOT}"
    ;;
  diff)
    if [[ ! -d "${BASE_ROOT}" ]]; then
      echo "no baseline at ${BASE_ROOT}; run '$0 save' first" >&2
      exit 1
    fi
    STATUS=0
    for f in */pkg.generated.mbti; do
      pkg="$(dirname "$f")"
      if ! diff -u "${BASE_ROOT}/${pkg}.mbti" "$f"; then
        STATUS=1
      fi
    done
    exit "${STATUS}"
    ;;
  *)
    echo "Usage: $0 [save|diff]" >&2
    exit 2
    ;;
esac
