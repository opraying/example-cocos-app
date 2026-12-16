#!/usr/bin/env bash
# Main CI gate for pure-MoonBit opraying/taffy. Run once at the end of a change.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo "==> 1. tree integrity (scripts/check-tree.sh)"
./scripts/check-tree.sh

echo "==> 1b. MoonBit idiom & overlay ratchet (scripts/check-mbt-idioms.mjs)"
node scripts/check-mbt-idioms.mjs

echo "==> 2. moonfmt (tracked MoonBit sources)"
./scripts/check-fmt.sh check

echo "==> 2b. version() matches moon.mod (scripts/check-version.sh)"
./scripts/check-version.sh Taffy/geom.mbt

echo "==> 3. whole-module 0-warning check (native + js)"
./scripts/taffy-build.sh check

echo "==> 4. package tests (debug: native + js)"
./scripts/taffy-build.sh test

echo "==> 5. package tests (release: native + js)"
./scripts/taffy-build.sh test --release

echo "==> 5b. Chrome golden conformance ratchet (6,840 fixtures: native + js)"
./scripts/verify-conformance.sh

echo "==> 5c. formal verification (moon prove: TaffyKernel)"
./scripts/verify-prove.sh TaffyKernel

echo "==> 6. .moonignore packaging check"
./scripts/taffy-build.sh publish-check

echo "==> 7. consumer SDK tarball & standalone check"
./scripts/pack-sdk.sh --check
./scripts/test-sdk-consumer.sh

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
baseline="${API_BASELINE_DIR:-}"
if [[ -z "${baseline}" ]]; then
  cand="$(cd ../.. && pwd)/mbt-platforms/api-baselines/taffy/${VERSION}"
  if [[ -d "${cand}" ]]; then
    baseline="${cand}"
  else
    common_dir="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
    primary_root="${common_dir%/.git}"
    if [[ -n "${primary_root}" && -d "${primary_root}/../../mbt-platforms/api-baselines/taffy" ]]; then
      baseline="$(cd "${primary_root}/../.." && pwd)/mbt-platforms/api-baselines/taffy/${VERSION}"
    else
      baseline="${cand}"
    fi
  fi
fi
if [[ ! -d "${baseline}" && -d "$(dirname "${baseline}")" ]]; then
  prev="$( (ls "$(dirname "${baseline}")"; echo "${VERSION}") | sort -V | awk -v v="${VERSION}" '$0 == v { print last; exit } { last = $0 }')"
  if [[ -n "${prev}" ]]; then
    echo "==> 8. public API diff vs previous release ${prev} (no baseline for ${VERSION} yet)"
    top_entry="$(awk '/^## /{n++} n==1' CHANGELOG.md)"
    if ! ./scripts/api-snapshot.sh diff "$(dirname "${baseline}")/${prev}"; then
      if grep -q '\*\*Breaking' <<<"${top_entry}"; then
        echo "api diff: removals declared in CHANGELOG (${VERSION})"
      else
        echo "FAIL: public API removed vs ${prev} without a **Breaking** CHANGELOG entry for ${VERSION}" >&2
        exit 1
      fi
    fi
    baseline=""
  fi
fi
if [[ -n "${baseline}" && -d "${baseline}" ]]; then
  echo "==> 8. public API diff vs ${baseline}"
  ./scripts/api-snapshot.sh diff "${baseline}"
elif [[ -z "${baseline}" ]]; then
  :
else
  echo "==> 8. public API diff skipped (no baseline at ${baseline}; set API_BASELINE_DIR)"
fi

echo "ci: ok"
