/// - **Overlay**: c-procedural — Cumulative 1/64-pixel zero-seam device-pixel rounding (`snap_pixel`, `span`, `round_box_cumulative`, `LayoutTree::round_tree_cumulative`).

///|
/// Device-pixel rounding for layout boxes.
///
/// Layout runs in points (`LayoutBox` Doubles). `snap_pixel` snaps each
/// cumulative edge to 1/64th of a device pixel before rounding half-up (`+0.5`),
/// eliminating fractional-DPI drift (e.g., 28pt at 2.625x = 73.5px) and ensuring
/// adjacent boxes share exact boundary pixels via cumulative `span(from, to)`.

///|
/// Snaps a cumulative point coordinate `v` at `ratio` device pixels per point
/// (values `<= 0.0` default to `1.0`) to 1/64th of a device pixel first, then
/// returns the integer device pixel (`floor(x + 0.5)`).
pub fn snap_pixel(v : Double, ratio : Double) -> Double {
  let r = if ratio > 0.0 { ratio } else { 1.0 }
  let p = v * r
  ((p * 64.0).round() / 64.0 + 0.5).floor()
}

///|
/// Distance in points from cumulative `from` to `to`, each snapped to whole
/// device pixels via `snap_pixel`. Adjacent boxes `[a, b]` and `[b, c]` share
/// `snap_pixel(b, ratio)`, preventing 1px subpixel seams.
pub fn span(from : Double, to : Double, ratio : Double) -> Double {
  let r = if ratio > 0.0 { ratio } else { 1.0 }
  (snap_pixel(to, r) - snap_pixel(from, r)) / r
}

///|
fn frac64(v : Double, ratio : Double) -> Double {
  let r = if ratio > 0.0 { ratio } else { 1.0 }
  let p = (v * r * 64.0).round()
  p - 64.0 * (p / 64.0).floor()
}

///|
/// Reports whether children carried from `(ax, ay)` and `(bx, by)` snap to
/// the same device pixels relative to their origin (equal or separated by a
/// whole number of device pixels).
pub fn same_snap(
  ax : Double,
  ay : Double,
  bx : Double,
  by : Double,
  ratio : Double,
) -> Bool {
  (ax == bx && ay == by) ||
  (
    frac64(ax, ratio) == frac64(bx, ratio) &&
    frac64(ay, ratio) == frac64(by, ratio)
  )
}

///|
/// Snap one length in points onto the device-pixel grid at `scale_factor`.
/// When `scale_factor <= 0.0`, returns `points` unchanged (avoid /0).
pub fn round_points_to_device(points : Double, scale_factor : Double) -> Double {
  if !(scale_factor > 0.0) {
    return points
  }
  (points * scale_factor).round() / scale_factor
}

///|
/// Device-pixel integer count for a length in points (no convert-back).
/// When `scale_factor <= 0.0`, returns `0`.
pub fn points_to_device_pixels(points : Double, scale_factor : Double) -> Int32 {
  if !(scale_factor > 0.0) {
    return 0
  }
  (points * scale_factor).round().to_int()
}

///|
/// Return a copy of `box_` with `x` / `y` / `width` / `height` snapped to the
/// device-pixel grid independently. `order`, `z_index`, and `clip` are preserved.
pub fn round_layout_box_to_device(
  box_ : LayoutBox,
  scale_factor : Double,
) -> LayoutBox {
  {
    order: box_.order,
    z_index: box_.z_index,
    x: round_points_to_device(box_.x, scale_factor),
    y: round_points_to_device(box_.y, scale_factor),
    width: round_points_to_device(box_.width, scale_factor),
    height: round_points_to_device(box_.height, scale_factor),
    content_width: round_points_to_device(box_.content_width, scale_factor),
    content_height: round_points_to_device(box_.content_height, scale_factor),
    clip: box_.clip,
  }
}

///|
/// Snaps `box_` relative to its parent's cumulative origin `(parent_x, parent_y)`
/// using 1/64px `snap_pixel` and `span(from, to, ratio)`.
pub fn round_box_cumulative(
  box_ : LayoutBox,
  parent_x : Double,
  parent_y : Double,
  ratio : Double,
) -> LayoutBox {
  if !(ratio > 0.0) {
    return box_
  }
  let x = parent_x + box_.x
  let y = parent_y + box_.y
  {
    order: box_.order,
    z_index: box_.z_index,
    x: span(parent_x, x, ratio),
    y: span(parent_y, y, ratio),
    width: span(x, x + box_.width, ratio),
    height: span(y, y + box_.height, ratio),
    content_width: span(x, x + box_.content_width, ratio),
    content_height: span(y, y + box_.content_height, ratio),
    clip: box_.clip,
  }
}

///|
const PIXEL_GRID_EPS : Double = 1.0e-4

///|
fn snap_pixel_floor(v : Double, ratio : Double) -> Double {
  let r = if ratio > 0.0 { ratio } else { 1.0 }
  let scaled = v * r
  let nearest = scaled.round()
  if (scaled - nearest).abs() <= PIXEL_GRID_EPS {
    nearest
  } else {
    scaled.floor()
  }
}

///|
fn snap_pixel_ceil(v : Double, ratio : Double) -> Double {
  let r = if ratio > 0.0 { ratio } else { 1.0 }
  let scaled = v * r
  let nearest = scaled.round()
  if (scaled - nearest).abs() <= PIXEL_GRID_EPS {
    nearest
  } else {
    scaled.ceil()
  }
}

///|
fn text_pixel_span(from : Double, size : Double, ratio : Double) -> Double {
  let r = if ratio > 0.0 { ratio } else { 1.0 }
  let scaled_size = size * r
  let nearest_size = scaled_size.round()
  if (scaled_size - nearest_size).abs() <= PIXEL_GRID_EPS {
    nearest_size / r
  } else {
    (snap_pixel_ceil(from + size, r) - snap_pixel_floor(from, r)) / r
  }
}

///|
/// Snaps a text leaf `box_` relative to its parent's cumulative origin
/// `(parent_x, parent_y)` using Yoga `PixelGrid.cpp`-style text ceiling:
/// floors left/top edges and ceils fractional right/bottom edges so rounded
/// width and height never shrink below measured glyph dimensions, while
/// keeping already pixel-aligned dimensions from inflating by +1px.
pub fn round_text_box_cumulative(
  box_ : LayoutBox,
  parent_x : Double,
  parent_y : Double,
  ratio : Double,
) -> LayoutBox {
  if !(ratio > 0.0) {
    return box_
  }
  let x = parent_x + box_.x
  let y = parent_y + box_.y
  {
    order: box_.order,
    z_index: box_.z_index,
    x: snap_pixel_floor(box_.x, ratio) / ratio,
    y: snap_pixel_floor(box_.y, ratio) / ratio,
    width: text_pixel_span(x, box_.width, ratio),
    height: text_pixel_span(y, box_.height, ratio),
    content_width: text_pixel_span(x, box_.content_width, ratio),
    content_height: text_pixel_span(y, box_.content_height, ratio),
    clip: box_.clip,
  }
}

///|
/// Snaps `box_` relative to `(parent_x, parent_y)` with optional text-leaf
/// pixel-grid ceiling (`is_text=true` delegates to [`round_text_box_cumulative`]).
pub fn round_box_cumulative_with(
  box_ : LayoutBox,
  parent_x : Double,
  parent_y : Double,
  ratio : Double,
  is_text~ : Bool = false,
) -> LayoutBox {
  if is_text {
    round_text_box_cumulative(box_, parent_x, parent_y, ratio)
  } else {
    round_box_cumulative(box_, parent_x, parent_y, ratio)
  }
}

///|
/// Rounds every node in `root`'s subtree cumulatively from `(0, 0)` using
/// `span` and `snap_pixel`, applying text-node pixel-grid ceiling
/// ([`round_text_box_cumulative`]) to text leaf nodes (`context is Some(_)`).
pub fn LayoutTree::round_tree_cumulative(
  self : LayoutTree,
  root : NodeId,
  ratio : Double,
) -> Map[NodeId, LayoutBox] {
  let out : Map[NodeId, LayoutBox] = Map([], capacity=self.nodes.length())
  fn walk(
    tree : LayoutTree,
    nid : NodeId,
    parent_x : Double,
    parent_y : Double,
    ratio : Double,
    out : Map[NodeId, LayoutBox],
  ) -> Unit {
    let raw = tree.unrounded_layout(nid)
    let is_text_leaf = tree.child_count(nid) == 0 &&
      tree.get_node_context(nid) is Some(_)
    out[nid] = if is_text_leaf {
      round_text_box_cumulative(raw, parent_x, parent_y, ratio)
    } else {
      round_box_cumulative(raw, parent_x, parent_y, ratio)
    }
    let cx = parent_x + raw.x
    let cy = parent_y + raw.y
    for child in tree.children(nid) {
      if !tree.style(child).position.is_out_of_flow() {
        walk(tree, child, cx, cy, ratio, out)
      }
    }
    for hoisted_child in tree.hoisted(nid) {
      walk(tree, hoisted_child, cx, cy, ratio, out)
    }
  }
  walk(self, root, 0.0, 0.0, ratio, out)
  out
}

///|
/// Method form of [`round_layout_box_to_device`].
pub fn LayoutBox::round_to_device_pixels(
  self : LayoutBox,
  scale_factor : Double,
) -> LayoutBox {
  round_layout_box_to_device(self, scale_factor)
}
