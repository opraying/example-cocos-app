# opraying/fabric — Consumer Guide

## Architecture

`opraying/fabric` provides the platform-neutral UI runtime (`Fabric`) and dual-mode styling engine (`FabricStyle`) shared across native and web widget backends (`native+js`, zero FFI). A backend implements `ToolkitDriver` (14 required methods plus optional helpers), while `FabricCoordinator[D]` owns scroll physics, virtual list windows, navigation transitions, overlay focus/z-order, keymap routing, element delivery, and accessibility diffing.

## Packages

- `opraying/fabric/Fabric` — `ToolkitDriver`, `FabricCoordinator[D]`, `DisplayFrameSummary`, `ViewKind`, `ViewPropsPatch`, `visual_patch_to_view_props`, `ScrollAndVirtualList`, `NavAndOverlayController`, `KeymapDispatcher`, `ElementDeliveryRouter`, `AxTreeSynchronizer`, `HoverTracker`, `LayoutTreeAuditReport`
- `opraying/fabric/FabricStyle` — `StyleEngine`, `InheritedContext`, `ChromeMode` (`Styled` / `System`), `NodeVisuals`, `VisualPatch`, `diff_visuals`, `to_taffy_style`, `TransitionTracker`, `measure_system_control`, `resolve_system_chrome`
- `opraying/fabric/FabricKernel` — Verified low-level frame phase, pool recycle, ready-latch, hover, and style-patch state-machine primitives

## Common Usage Patterns

```moonbit
// 1. Resolve Tailwind classes with safe-area context and convert to ViewPropsPatch
let engine = @FabricStyle.StyleEngine::new()
let ctx = @FabricStyle.InheritedContext::default().with_safe_area(59.0, 0.0, 34.0, 0.0)
let resolved = engine.resolve(class_str="px-4 pt-safe bg-blue-600 text-white", inherited=ctx)
let (vpatch, _) = @FabricStyle.diff_visuals(None, resolved.visuals)
let (props, _) = @Fabric.visual_patch_to_view_props(None, resolved.visuals, vpatch)

// 2. Drive node creation, prop patching, layout frames, and frame stepping
let coord = @Fabric.FabricCoordinator::new(driver)
coord.create_node(2, @Fabric.ViewKind::View)
coord.insert_node(1, 2)
coord.patch_props(2, props)
coord.set_layout_frame(2, @Fabric.Rect::new(x=0.0, y=0.0, w=390.0, h=80.0))
let summary = coord.step_display_frame(16.0)
```

## Consumer Invariants & Pitfalls

- **Node ID `1` is the reserved root**: `FabricCoordinator::new` registers node `1` as the root `View`; allocate application/driver nodes starting at `2` or higher.
- **Prune environment restyles in O(1)**: On viewport, dark-mode, or safe-area updates, check `engine.should_restyle_context(class_str, prev_ctx, next_ctx)` before re-resolving or diffing node styles.
- **Suppress redundant driver patches**: Diff subsequent `ViewPropsPatch` values via `next_props.diff_from(prev_props)` and skip `patch_props` when `changed` is `false`.
- **Keep `StyleEngine` stateful across frames**: Reusing a single `StyleEngine` preserves compiled Tailwind caches and hit-rate counters across renders.
