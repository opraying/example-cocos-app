#!/usr/bin/env bash
# Kernel-package import gate (Component Authoring Spec §7).
#
# Kernel packages must stay host-free: no ui-host / ui-native / platform SDK
# imports, no import of an outer (host-dependent) ui-kit package, and no FFI
# (extern declarations or native stubs). The red line is checked per package
# on moon.pkg, not on moon.mod.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${DIR}"

# Kernel packages (§7). Add SkinCore / Components here when they land.
KERNEL=(UiKitSpec UiKitBehaviors UiKitBase UiKit UiKitReactive UiKitAuthoring UiKitCodegen UiKitSkinCore UiKitSkinBuiltin UiKitSkinTesting UiKitComponents)

# Modules a kernel package may never import (host SDKs and FFI bindings).
FORBIDDEN_MODULES='opraying/(ui-host|ui-core|ui-native|ui-hermes|objc2|win32|linux|jni|js|webgpu|webaudio|hermes|caps|caps-native|caps-hermes)/'

fail=0
is_kernel() {
  local p="$1"
  for k in "${KERNEL[@]}"; do
    [[ "$k" == "$p" ]] && return 0
  done
  return 1
}

for pkg in "${KERNEL[@]}"; do
  file="${pkg}/moon.pkg"
  if [[ ! -f "$file" ]]; then
    echo "check-core-imports: missing ${file}" >&2
    fail=1
    continue
  fi
  while IFS= read -r imp; do
    if [[ "$imp" =~ $FORBIDDEN_MODULES ]]; then
      echo "check-core-imports: ${pkg} imports host/FFI package ${imp}" >&2
      fail=1
    fi
    if [[ "$imp" == opraying/ui-kit/* ]]; then
      dep="${imp#opraying/ui-kit/}"
      if ! is_kernel "$dep"; then
        echo "check-core-imports: ${pkg} imports outer ui-kit package ${dep}" >&2
        fail=1
      fi
    fi
  done < <(grep -oE '"[a-z0-9_-]+/[A-Za-z0-9_/.-]+"' "$file" | tr -d '"')
  if grep -qE 'native-stub|"link"' "$file"; then
    echo "check-core-imports: ${pkg} declares native stubs / link flags" >&2
    fail=1
  fi
  if grep -lE '^[[:space:]]*(pub[[:space:]]+)?extern[[:space:]]' "${pkg}"/*.mbt >/dev/null 2>&1; then
    echo "check-core-imports: ${pkg} declares extern (FFI) functions:" >&2
    grep -lE '^[[:space:]]*(pub[[:space:]]+)?extern[[:space:]]' "${pkg}"/*.mbt >&2
    fail=1
  fi
done

for clean_pkg in UiKitAuthoring UiKitComponents; do
  if grep -qE '"opraying/ui-kit/(UiKit|UiKitBase)"' "${clean_pkg}/moon.pkg"; then
    echo "check-core-imports: ${clean_pkg} must not import frozen UiKit/UiKitBase" >&2
    fail=1
  fi
done

if [[ "$fail" -ne 0 ]]; then
  exit 1
fi
echo "check-core-imports: ok (${#KERNEL[@]} kernel packages)"
