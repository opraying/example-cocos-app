# opraying/taffy

Zero-FFI pure-MoonBit CSS layout engine and headless virtual geometry library (`native` and `js`, zero external dependencies beyond `moonbitlang/core`).

## Packages

| Package | Role |
| --- | --- |
| `opraying/taffy/Taffy` | Slab `LayoutTree`, `LayoutStyle`, Flexbox, Grid, Block, Table, Out-of-Flow, Sticky positioning, intrinsic leaf measurement (`compute_layout_with_measure`), scrollable overflow, and cumulative device-pixel rounding (`round_tree_cumulative`) |
| `opraying/taffy/TaffyVirtual` | O(log N) `Fenwick` prefix-sum tree, virtualized variable-height list windowing (`ListState`, `ListContentStyle`, `ListPinTarget`), and viewport-clamped overlay placement (`overlay_place`, `overlay_place_fitted`, `OverlayConfig`, `OverlayBook`) |
| `opraying/taffy/TaffyKernel` | Pure integer/fixed-point layout, cache-key, grid-line resolution, and 1/64px pixel-snapping helpers (`IntRange`, `snap_pixel64`, `list_window_item_bounds`) |

## Usage

Add `"opraying/taffy"` to your `moon.mod` and import `opraying/taffy/Taffy` (and `opraying/taffy/TaffyVirtual` as needed) in `moon.pkg`:

```moonbit
fn main {
  let tree = @Taffy.LayoutTree::new()
  let sidebar = tree.new_leaf(@Taffy.LayoutStyle::fixed(200.0, 480.0))
  let content = tree.new_leaf({
    ..@Taffy.LayoutStyle::default(),
    flex_grow: 1.0,
    height: @Taffy.Length(480.0),
  })
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      width: @Taffy.Length(800.0),
      height: @Taffy.Length(480.0),
      column_gap: 16.0,
    },
    [sidebar, content],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=800.0, height=480.0),
    @Taffy.default_leaf_measure,
  )
  println(tree.unrounded_layout(content).width.to_string())
}
```

## Design

`Taffy` models CSS Flexbox, Grid, Block, Table, Out-of-Flow, and Sticky layout in a flat slab `LayoutTree` with per-node 8-slot measure caching (`CACHE_MEASURE_SLOTS`) and dirty-boundary tracking, producing `LayoutBox` coordinates and overflow rects without DOM or renderer assumptions. `TaffyVirtual` maintains O(log N) item offsets for large virtualized lists and computes flipped/clamped popup/tooltip placement rectangles against viewport bounds.

## Changelog & License

See [`CHANGELOG.md`](CHANGELOG.md) for release notes. Licensed under Apache-2.0 (see [`LICENSE`](LICENSE)). Adapted from the Rust `taffy` crate (MIT License).
