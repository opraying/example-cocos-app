# opraying/taffy — Consumer Guide

Zero-FFI pure-MoonBit CSS layout engine and headless virtualized list / overlay geometry (`native+js`, stdlib-only).

## Architecture

Three layered packages: `TaffyKernel` provides pure integer/fixed-point layout, cache-key, grid-line, and pixel-snapping math; `Taffy` implements the arena-backed `LayoutTree` solver (Flexbox, Grid, Block, Table, Out-of-Flow, Sticky, intrinsic leaf measurement, scrollable overflow, and cumulative pixel rounding); `TaffyVirtual` builds headless `Fenwick` prefix sums, `ListState` virtual windowing, and `overlay_place` / `OverlayBook` geometry on top of `Taffy`.

## Packages

- `opraying/taffy/Taffy`: `LayoutTree`, `NodeId`, `LayoutStyle`, `LayoutInput`, `LayoutOutput`, `LayoutBox`, `SizeSpace`, `AvailableSpace`, `Dimension`, `Edges`, `LeafContext`, `default_leaf_measure`, `round_tree_cumulative`.
- `opraying/taffy/TaffyVirtual`: `Fenwick`, `ListState`, `ListContentStyle`, `ListWindowUpdate`, `OverlayConfig`, `OverlayAnchor`, `OverlayPlaced`, `OverlayBook`, `overlay_place`, `overlay_place_fitted`.
- `opraying/taffy/TaffyKernel`: `IntRange`, `snap_pixel64`, `list_window_item_bounds`, `grid_resolve_line_pair`.

## Common Usage Patterns

```moonbit
// Build and solve a flex container with custom leaf text measurement
let tree = @Taffy.LayoutTree::new()
let leaf = tree.new_leaf_with_context(@Taffy.LayoutStyle::default(), @Taffy.LeafContext::new(text="Hello"))
let root = tree.new_with_children(
  { ..@Taffy.LayoutStyle::flex_column(), width: @Taffy.Length(320.0), height: @Taffy.Length(200.0) },
  [leaf],
)
let _ = tree.compute_layout_with_measure(
  root,
  @Taffy.SizeSpace::definite(width=320.0, height=200.0),
  fn(_input, _id, ctx, _style) {
    let w = match ctx { Some(c) => c.text.length().to_double() * 8.0; None => 0.0 }
    @Taffy.LayoutOutput::new(width=w, height=20.0)
  },
)
let snapped = tree.round_tree_cumulative(root, 2.0) // 2x Retina scale
```

```moonbit
// Virtualized list prefix sums and viewport-clamped overlay placement
let fw = @TaffyVirtual.Fenwick::from_sizes([40.0, 56.0, 44.0, 60.0])
let placed = @TaffyVirtual.overlay_place(
  @Taffy.Rect::new(x=100.0, y=40.0, w=80.0, h=32.0),
  extent_w=120.0, extent_h=80.0,
  @Taffy.Rect::new(x=0.0, y=0.0, w=800.0, h=480.0),
  @TaffyVirtual.OverlayConfig::default(), rtl=false,
)
```

## Consumer Invariants & Pitfalls

- **Dirty propagation on mutations**: Modifying styles (`set_style`), tree children (`add_child`, `set_children`), or leaf contexts (`set_node_context` / `mark_content_dirty`) updates cached dirty flags; prefer `update_context_only` + `mark_content_dirty` when only intrinsic text changes so unchanged subtrees hit the layout cache.
- **Unrounded vs cumulative device-pixel coordinates**: `unrounded_layout(node)` returns fractional layout coordinates (`LayoutBox`). For crisp rendering on HiDPI displays, call `round_tree_cumulative(root, scale_factor)` rather than rounding each box's `x`/`y`/`width`/`height` independently, which causes 1px gaps or overlaps.
- **Sticky & out-of-flow queries**: `compute_sticky_range(node)` and `sticky_offset_in_tree` depend on `set_scrollport(node, true)` and overflow settings (`LayoutOverflow::Scroll` / `Hidden`); `Taffy` computes geometry only and never paints.
- **Measure callback purity**: The measure closure passed to `compute_layout_with_measure` may be called multiple times for `Definite`, `MinContent`, and `MaxContent` probes and cached across passes; keep it deterministic with respect to `(LayoutInput, LeafContext?, LayoutStyle)`.
