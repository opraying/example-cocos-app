#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

echo "[check-tree] 1/3 Checking Git index for legacy lowercase package paths..."
BAD_INDEX="$(git ls-files | grep -E '^(motion|core|curve|lower|svg|widget|apple/ca|apple/demo|apple/preview|hosts/ui-native/motionview|hosts/ui-native/uidemo|Internal/Film/film)/' || true)"
if [[ -n "${BAD_INDEX}" ]]; then
  echo "[check-tree] FAIL: legacy lowercase paths found in Git index:"
  echo "${BAD_INDEX}"
  exit 1
fi
echo "[check-tree] OK: Git index has no legacy lowercase package paths."

echo "[check-tree] 2/3 Checking zero-FFI isolation in root module opraying/motion..."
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

FFI_FILES="$(find "${ROOT_PKGS[@]}" -type f \( -name '*.c' -o -name '*.m' -o -name '*.mm' -o -name '*.h' \) 2>/dev/null || true)"
if [[ -n "${FFI_FILES}" ]]; then
  echo "[check-tree] FAIL: C/ObjC files found in zero-FFI root module:"
  echo "${FFI_FILES}"
  exit 1
fi

EXTERN_HITS="$(grep -rnE '^[[:space:]]*(pub[[:space:]]+)?extern[[:space:]]+"(C|c|js|JS)"' "${ROOT_PKGS[@]}" --include='*.mbt' || true)"
if [[ -n "${EXTERN_HITS}" ]]; then
  echo "[check-tree] FAIL: extern FFI declarations found in zero-FFI root module:"
  echo "${EXTERN_HITS}"
  exit 1
fi
echo "[check-tree] OK: root module opraying/motion has 0 C/ObjC files and 0 extern FFI."

echo "[check-tree] 3/3 Checking @Pkg. references against moon.pkg declarations..."
python3 - "${REPO_ROOT}" <<'PY'
import os
import re
import sys

root = sys.argv[1]
pkg_dirs = [
    "MotionCore",
    "MotionCurve",
    "Motion",
    "MotionSvg",
    "MotionLower",
    "MotionUi",
    "MotionWidget",
    "MotionQuery",
    "examples/MotionExamples",
    "cmd/MotionCli",
    "bench/MotionBench",
    "MotionCa",
    "cmd/MotionVerify",
    "cmd/MotionPreview",
    "bench/MotionCaBench",
    "Internal/Spike/MotionSpike",
    "MotionWaapi",
]

# Builtin / standard prelude packages that may be referenced without explicit import
builtin_aliases = {"builtin"}

import_block_re = re.compile(r'import\s*\{([^}]*)\}(?:\s*for\s*"([^"]+)")?', re.S)
import_entry_re = re.compile(r'"([^"]+)"(?:\s+as\s+@([A-Za-z0-9_]+))?')
ref_re = re.compile(r'@([A-Za-z_][A-Za-z0-9_]*)\.')

errors = []
checked_files = 0

for rel in pkg_dirs:
    pkg_path = os.path.join(root, rel)
    moon_pkg = os.path.join(pkg_path, "moon.pkg")
    if not os.path.isfile(moon_pkg):
        errors.append(f"Missing moon.pkg in {rel}")
        continue
    with open(moon_pkg, "r", encoding="utf-8") as f:
        pkg_text = f.read()
    declared = set(builtin_aliases)
    for m in import_block_re.finditer(pkg_text):
        body, scope = m.group(1), m.group(2)
        if scope is not None:
            continue
        for em in import_entry_re.finditer(body):
            path_str, alias = em.group(1), em.group(2)
            if alias:
                declared.add(alias)
            else:
                declared.add(path_str.split("/")[-1])

    for name in sorted(os.listdir(pkg_path)):
        if not name.endswith(".mbt"):
            continue
        if name.endswith("_test.mbt") or name.endswith("_wbtest.mbt"):
            continue
        fpath = os.path.join(pkg_path, name)
        checked_files += 1
        with open(fpath, "r", encoding="utf-8") as f:
            lines = f.readlines()
        for lineno, line in enumerate(lines, 1):
            stripped = line.lstrip()
            if stripped.startswith("//"):
                continue
            # Strip double-quoted string literals to avoid doc/message false positives
            code_part = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
            # Strip trailing // comments
            if "//" in code_part:
                code_part = code_part.split("//", 1)[0]
            for rm in ref_re.finditer(code_part):
                alias = rm.group(1)
                if alias not in declared:
                    errors.append(
                        f"{rel}/{name}:{lineno}: @{alias}. not declared in {rel}/moon.pkg (declared: {sorted(declared)})"
                    )

if errors:
    print("[check-tree] FAIL: undeclared @Pkg. references found:")
    for e in errors:
        print("  " + e)
    sys.exit(1)

print(f"[check-tree] OK: {checked_files} non-test .mbt files across {len(pkg_dirs)} packages verified.")
PY
