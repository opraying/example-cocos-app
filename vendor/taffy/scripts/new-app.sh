#!/usr/bin/env bash
# Scaffold a minimal standalone MoonBit app importing opraying/taffy.
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <target-dir> [module-name]" >&2
  exit 2
fi

DEST="$1"
MOD="${2:-demo/taffy_app}"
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
  "opraying/taffy@${VERSION}",
}
EOF

cat > "${DEST}/moon.pkg" <<'EOF'
import {
  "opraying/taffy/Taffy",
}

pkgtype(kind: "executable")

supported_targets = "native+js"
EOF

cat > "${DEST}/main.mbt" <<'EOF'
///|
fn main {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(@Taffy.LayoutStyle::fixed(120.0, 40.0))
  let root = tree.new_with_children(@Taffy.LayoutStyle::flex_row(), [child])
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=400.0, height=100.0),
    @Taffy.default_leaf_measure,
  )
  let b = tree.unrounded_layout(child)
  println("box=" + b.width.to_string() + "x" + b.height.to_string())
}
EOF

echo "scaffolded ${MOD} in ${DEST} (opraying/taffy@${VERSION})"
