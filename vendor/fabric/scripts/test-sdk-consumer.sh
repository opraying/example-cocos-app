#!/usr/bin/env bash
# Unpack a packed SDK tarball into a temporary workspace and verify a standalone
# consumer app via moon.work on both --target native and --target js.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

export PATH="${HOME}/.moon/bin:${PATH}"
ROOT="$(pwd)"
if [[ -z "${MOON_HOME:-}" && -d "${ROOT}/../../mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="$(cd "${ROOT}/../../mbt-platforms/local-registry/moon-home" && pwd)"
fi
unset MOON_REGISTRY_API MOONCAKES_REGISTRY

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/mbt-fabric-sdk-consumer.XXXXXX")"
trap 'rm -rf "${WORK}"' EXIT

mkdir -p _release
TARBALL="${ROOT}/_release/fabric-${VERSION}.tar.gz"
./scripts/pack-sdk.sh

SDK="fabric-${VERSION}"
tar -xzf "${TARBALL}" -C "${WORK}"

DEMO="${WORK}/hello-consumer"
mkdir -p "${DEMO}"

cat > "${WORK}/moon.work" <<EOF
members = [
  "${SDK}",
  "hello-consumer",
]
EOF

cat > "${DEMO}/moon.mod" <<EOF
name = "demo/hello_consumer"
version = "0.1.0"
import {
  "opraying/fabric@${VERSION}",
}
preferred_target = "native"
supported_targets = "native+js"
EOF

cat > "${DEMO}/moon.pkg" <<'EOF'
import {
  "opraying/fabric/Fabric",
  "opraying/fabric/FabricStyle",
}

pkgtype(kind: "executable")

supported_targets = "native+js"
EOF

cat > "${DEMO}/main.mbt" <<'EOF'
///|
struct SmokeDriver {
  mut created : Int32
  mut patched : Int32
  mut framed : Int32
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn platform_kind(_self) {
  @Fabric.PlatformKind::MacOS
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn create_node(
  self,
  _id,
  _kind,
) {
  self.created += 1
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn mount_node(
  _self,
  _parent,
  _child,
  _before,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn unmount_node(
  _self,
  _id,
  _destroy,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn patch_node_props(
  self,
  _id,
  _patch,
) {
  self.patched += 1
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn apply_layout_and_transform(
  self,
  _id,
  _frame,
  _transform,
  _opacity,
) {
  self.framed += 1
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn measure_text(
  _self,
  _text,
  _font_size,
  _font_weight,
  _max_width,
) {
  (64.0, 20.0)
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn viewport_metrics(_self) {
  (390.0, 844.0, 3.0)
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn set_scroll_state(
  _self,
  _id,
  _ox,
  _oy,
  _z,
  _cw,
  _ch,
  _ia,
  _iv,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn apply_nav_layer(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn present_overlay(_self, _op) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn configure_input_and_focus(
  _self,
  _focus_id,
  _focus_scope,
  _keymap_active_count,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn sync_ax_node(
  _self,
  _id,
  _patch,
) {
  ()
}

///|
impl @Fabric.ToolkitDriver for SmokeDriver with fn request_display_frame(
  _self,
  _active,
  _now_ms,
) {
  ()
}

///|
fn main {
  let engine = @FabricStyle.StyleEngine::new()
  let ctx = @FabricStyle.InheritedContext::default().with_safe_area(
    59.0, 0.0, 34.0, 0.0,
  )
  let resolved = engine.resolve(
    class_str="px-4 py-2 pt-safe bg-blue-600 text-white rounded-lg",
    inherited=ctx,
  )
  let (vpatch, _) = @FabricStyle.diff_visuals(None, resolved.visuals)
  let (props, _) = @Fabric.visual_patch_to_view_props(
    None,
    resolved.visuals,
    vpatch,
  )
  let drv : SmokeDriver = { created: 0, patched: 0, framed: 0 }
  let coord = @Fabric.FabricCoordinator::new(drv)
  coord.create_node(2, @Fabric.ViewKind::View)
  coord.insert_node(1, 2)
  coord.patch_props(2, props)
  coord.set_layout_frame(
    2,
    @Fabric.Rect::new(
      x=0.0,
      y=0.0,
      w=390.0,
      h=resolved.layout.padding.top + 32.0,
    ),
  )
  ignore(coord.step_display_frame(16.0))
  println(
    "mbt-fabric sdk consumer: ok (created=" +
    drv.created.to_string() +
    ", patched=" +
    drv.patched.to_string() +
    ", framed=" +
    drv.framed.to_string() +
    ", pad_top=" +
    resolved.layout.padding.top.to_string() +
    ")",
  )
}
EOF

echo "==> native consumer check + run"
NATIVE_OUT="$(cd "${DEMO}" && moon check . --target native --deny-warn >/dev/null && moon run . --target native)"
case "${NATIVE_OUT}" in
  "mbt-fabric sdk consumer: ok ("*) ;;
  *) echo "error: unexpected native output: ${NATIVE_OUT}" >&2; exit 1 ;;
esac

echo "==> js consumer check + run"
JS_OUT="$(cd "${DEMO}" && moon check . --target js --deny-warn >/dev/null && moon run . --target js)"
if [[ "${JS_OUT}" != "${NATIVE_OUT}" ]]; then
  echo "error: js output mismatch: ${JS_OUT} vs ${NATIVE_OUT}" >&2
  exit 1
fi

echo "mbt-fabric sdk consumer: ok (native + js)"
