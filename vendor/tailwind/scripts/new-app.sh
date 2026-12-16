#!/usr/bin/env bash
# Scaffold a minimal standalone MoonBit app importing opraying/tailwind.
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <target-dir> [module-name]" >&2
  exit 2
fi

DEST="$1"
MOD="${2:-demo/tailwind_app}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' "${SCRIPT_DIR}/../moon.mod" | head -1)"
VERSION="${VERSION:-0.1.0}"

mkdir -p "${DEST}"
cat > "${DEST}/moon.mod" <<EOF
name = "${MOD}"
version = "0.1.0"
preferred_target = "native"
supported_targets = "native+js"

import {
  "opraying/tailwind@${VERSION}",
}
EOF

cat > "${DEST}/moon.pkg" <<'EOF'
import {
  "opraying/tailwind/Tailwind",
}

pkgtype(kind: "executable")

supported_targets = "native+js"
EOF

cat > "${DEST}/main.mbt" <<'EOF'
///|
fn main {
  let compiler = @Tailwind.TailwindCompiler::new()
  let compiled = compiler.compile("flex items-center gap-2 p-4 bg-blue-600 text-white rounded-lg")
  let style = compiled.resolve(@Tailwind.TwContext::default())
  println("rules=" + compiled.rules.length().to_string() + " radius=" + style.border_radius.to_string())
}
EOF

echo "scaffolded ${MOD} in ${DEST} (opraying/tailwind@${VERSION})"
