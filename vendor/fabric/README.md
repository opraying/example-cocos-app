# opraying/fabric

Zero-FFI cross-platform native UI scheduler (`FabricCoordinator[D]` + `ToolkitDriver`) and dual-mode Tailwind v4 styling engine (`FabricStyle`) for MoonBit (`native` and `js`).

- **Supported targets**: `native+js`
- **Dependencies**: `opraying/colors`, `opraying/taffy`, `opraying/tailwind`

## Packages

| Package | Role |
| --- | --- |
| `opraying/fabric/Fabric` | `ToolkitDriver` trait, `FabricCoordinator[D]`, 5 parity controllers (`ScrollAndVirtualList`, `NavAndOverlayController`, `KeymapDispatcher`, `ElementDeliveryRouter`, `AxTreeSynchronizer`), `visual_patch_to_view_props`, `ViewPropsPatch::diff_from`, `HoverTracker`, typography estimation/prewarm queues, and `LayoutTreeAuditReport` |
| `opraying/fabric/FabricStyle` | Dual-mode `ChromeMode` (`Styled` vs `System`), 7-stage Tailwind v4 cascade (`StyleEngine`), first-class safe-area insets (`InheritedContext::with_safe_area`, `TW_DEP_SAFE_AREA`), reset-safe `VisualPatch` / `diff_visuals`, lossless `to_taffy_style` lowering, `TransitionTracker`, and system control metrics |
| `opraying/fabric/FabricKernel` | Pure kernel primitives for frame phase depth, node pool recycling, ready latch transitions, hover events, and style patch diff/apply laws |

## Usage

Add `opraying/fabric` to your `moon.mod` (and import `"opraying/fabric/Fabric"` and `"opraying/fabric/FabricStyle"` in `moon.pkg`):

```json
{
  "opraying/fabric": "0.5.26"
}
```

Implement `ToolkitDriver` for your platform backend, resolve styles with `StyleEngine`, lower visuals via `visual_patch_to_view_props`, and drive frames through `FabricCoordinator[D]`:

```moonbit
struct DemoDriver {
  mut created : Int32
  mut patched : Int32
  mut framed : Int32
}

impl @Fabric.ToolkitDriver for DemoDriver with fn platform_kind(_self) {
  @Fabric.PlatformKind::IOS
}

impl @Fabric.ToolkitDriver for DemoDriver with fn create_node(self, _id, _kind) {
  self.created += 1
}

impl @Fabric.ToolkitDriver for DemoDriver with fn mount_node(_self, _p, _c, _b) {
  ()
}

impl @Fabric.ToolkitDriver for DemoDriver with fn unmount_node(_self, _id, _d) {
  ()
}

impl @Fabric.ToolkitDriver for DemoDriver with fn patch_node_props(self, _id, _p) {
  self.patched += 1
}

impl @Fabric.ToolkitDriver for DemoDriver with fn apply_layout_and_transform(
  self,
  _id,
  _frame,
  _transform,
  _opacity,
) {
  self.framed += 1
}

impl @Fabric.ToolkitDriver for DemoDriver with fn measure_text(_self, _t, _fs, _fw, _mw) {
  (64.0, 20.0)
}

impl @Fabric.ToolkitDriver for DemoDriver with fn viewport_metrics(_self) {
  (390.0, 844.0, 3.0)
}

impl @Fabric.ToolkitDriver for DemoDriver with fn set_scroll_state(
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

impl @Fabric.ToolkitDriver for DemoDriver with fn apply_nav_layer(_self, _op) {
  ()
}

impl @Fabric.ToolkitDriver for DemoDriver with fn present_overlay(_self, _op) {
  ()
}

impl @Fabric.ToolkitDriver for DemoDriver with fn configure_input_and_focus(
  _self,
  _focus_id,
  _scope,
  _keymap_count,
) {
  ()
}

impl @Fabric.ToolkitDriver for DemoDriver with fn sync_ax_node(_self, _id, _patch) {
  ()
}

impl @Fabric.ToolkitDriver for DemoDriver with fn request_display_frame(
  _self,
  _active,
  _now_ms,
) {
  ()
}

fn main {
  let engine = @FabricStyle.StyleEngine::new()
  let portrait = @FabricStyle.InheritedContext::default().with_safe_area(
    59.0, 0.0, 34.0, 0.0,
  )
  let header_style = engine.resolve(
    class_str="px-4 py-2 pt-safe bg-blue-600 text-white rounded-lg",
    inherited=portrait,
  )
  let (vpatch, _) = @FabricStyle.diff_visuals(None, header_style.visuals)
  let (props, _) = @Fabric.visual_patch_to_view_props(
    None,
    header_style.visuals,
    vpatch,
  )

  let driver : DemoDriver = { created: 0, patched: 0, framed: 0 }
  let coord = @Fabric.FabricCoordinator::new(driver)
  coord.create_node(2, @Fabric.ViewKind::View)
  coord.insert_node(1, 2)
  coord.patch_props(2, props)
  coord.set_layout_frame(
    2,
    @Fabric.Rect::new(
      x=0.0,
      y=0.0,
      w=390.0,
      h=header_style.layout.padding.top + 32.0,
    ),
  )
  let summary = coord.step_display_frame(16.0)
  println(
    "created=" +
    driver.created.to_string() +
    " patched=" +
    driver.patched.to_string() +
    " framed=" +
    driver.framed.to_string() +
    " wants_next=" +
    summary.wants_next_frame.to_string(),
  )
}
```

### Runtime Notes

- **Safe-area restyle pruning**: When safe-area insets change (rotation or keyboard presentation), call `engine.should_restyle_context(class_str, prev_ctx, next_ctx)` to skip subtrees without `TW_DEP_SAFE_AREA` in O(1).
- **Minimal prop commits**: Call `ViewPropsPatch::diff_from` before forwarding patches to `ToolkitDriver::patch_node_props` so unchanged fields are suppressed.

## Changelog & License

See [CHANGELOG.md](CHANGELOG.md) for release history and [LICENSE](LICENSE) (Apache-2.0). Copyright the opraying contributors.
