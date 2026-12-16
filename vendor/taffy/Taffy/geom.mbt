/// - **Overlay**: builder-values — Consumer-neutral 2D geometry primitives (`Point`, `Size`, `Rect`, `Edges`, `NodeFlags`), `DEFAULT_BORDER_COLOR`, and package `version()`.

///|
/// Return the semantic version of `opraying/taffy`.
pub fn version() -> String {
  "0.3.17"
}

///|
/// Default packed RGBA border color (`0x000000FFU`, opaque black).
pub const DEFAULT_BORDER_COLOR : UInt32 = 0x000000FFU

///|
/// 2D point / vector in layout coordinates (`x` right, `y` down).
#valtype
#derive(Eq, Debug)
pub(all) struct Point {
  x : Double
  y : Double
}

///|
/// Format a `Point` using its debug representation.
pub impl Show for Point with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Construct a `Point` from `x` and `y` coordinates.
pub fn Point::new(x~ : Double, y~ : Double) -> Point {
  { x, y, }
}

///|
/// Return the origin point `(0.0, 0.0)`.
pub fn Point::zero() -> Point {
  { x: 0.0, y: 0.0, }
}

///|
/// Return a `Point` with both coordinates set to `v`.
pub fn Point::splat(v : Double) -> Point {
  { x: v, y: v, }
}

///|
/// Component-wise addition of two points.
pub fn Point::add(self : Point, other : Point) -> Point {
  { x: self.x + other.x, y: self.y + other.y, }
}

///|
/// Component-wise subtraction (`self - other`).
pub fn Point::sub(self : Point, other : Point) -> Point {
  { x: self.x - other.x, y: self.y - other.y, }
}

///|
/// Scale both coordinates by scalar `s`.
pub fn Point::scale(self : Point, s : Double) -> Point {
  { x: self.x * s, y: self.y * s, }
}

///|
/// Negate both coordinates.
pub fn Point::neg(self : Point) -> Point {
  { x: -self.x, y: -self.y, }
}

///|
/// Euclidean length (`hypot(x, y)`).
pub fn Point::length(self : Point) -> Double {
  @math.hypot(self.x, self.y)
}

///|
/// Dot product of two 2D vectors.
pub fn Point::dot(self : Point, other : Point) -> Double {
  self.x * other.x + self.y * other.y
}

///|
/// Component-wise minimum of two points.
pub fn Point::min(self : Point, other : Point) -> Point {
  {
    x: if self.x <= other.x {
      self.x
    } else {
      other.x
    },
    y: if self.y <= other.y {
      self.y
    } else {
      other.y
    },
  }
}

///|
/// Component-wise maximum of two points.
pub fn Point::max(self : Point, other : Point) -> Point {
  {
    x: if self.x >= other.x {
      self.x
    } else {
      other.x
    },
    y: if self.y >= other.y {
      self.y
    } else {
      other.y
    },
  }
}

///|
/// 2D size in layout coordinates (`width`, `height`).
#valtype
#derive(Eq, Debug)
pub(all) struct Size {
  width : Double
  height : Double
}

///|
/// Format a `Size` using its debug representation.
pub impl Show for Size with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Construct a `Size` from `width` and `height`.
pub fn Size::new(width~ : Double, height~ : Double) -> Size {
  { width, height, }
}

///|
/// Return the zero size `(0.0, 0.0)`.
pub fn Size::zero() -> Size {
  { width: 0.0, height: 0.0, }
}

///|
/// Return a square `Size` with both dimensions set to `v`.
pub fn Size::splat(v : Double) -> Size {
  { width: v, height: v, }
}

///|
/// Axis-aligned rectangle stored as `x, y, w, h` (top-left origin, `y` down).
#derive(Eq, Debug)
pub(all) struct Rect {
  x : Double
  y : Double
  w : Double
  h : Double
}

///|
/// Format a `Rect` using its debug representation.
pub impl Show for Rect with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Construct a `Rect` from `x`, `y`, `w`, and `h`.
pub fn Rect::new(x~ : Double, y~ : Double, w~ : Double, h~ : Double) -> Rect {
  { x, y, w, h, }
}

///|
/// Return the empty rectangle at `(0, 0)` with zero width and height.
pub fn Rect::zero() -> Rect {
  { x: 0.0, y: 0.0, w: 0.0, h: 0.0, }
}

///|
/// Construct a `Rect` from a top-left `origin` and `size`.
pub fn Rect::from_origin_size(origin~ : Point, size~ : Size) -> Rect {
  { x: origin.x, y: origin.y, w: size.width, h: size.height, }
}

///|
/// Top-left origin `(x, y)` of the rectangle.
pub fn Rect::origin(self : Rect) -> Point {
  { x: self.x, y: self.y, }
}

///|
/// Dimensions `(w, h)` of the rectangle as a `Size`.
pub fn Rect::size(self : Rect) -> Size {
  { width: self.w, height: self.h, }
}

///|
/// Left edge coordinate (`x`).
pub fn Rect::left(self : Rect) -> Double {
  self.x
}

///|
/// Top edge coordinate (`y`).
pub fn Rect::top(self : Rect) -> Double {
  self.y
}

///|
/// Right edge coordinate (`x + w`).
#inline
pub fn Rect::right(self : Rect) -> Double {
  self.x + self.w
}

///|
/// Bottom edge coordinate (`y + h`).
#inline
pub fn Rect::bottom(self : Rect) -> Double {
  self.y + self.h
}

///|
/// Width of the rectangle (`w`).
pub fn Rect::width(self : Rect) -> Double {
  self.w
}

///|
/// Height of the rectangle (`h`).
pub fn Rect::height(self : Rect) -> Double {
  self.h
}

///|
/// Return `true` when width or height is `<= 0.0`.
pub fn Rect::is_empty(self : Rect) -> Bool {
  self.w <= 0.0 || self.h <= 0.0
}

///|
/// Return `true` when `p` lies inside `[left, right) x [top, bottom)`.
pub fn Rect::contains(self : Rect, p : Point) -> Bool {
  p.x >= self.x && p.y >= self.y && p.x < self.right() && p.y < self.bottom()
}

///|
/// Translate the rectangle by delta vector `d`.
pub fn Rect::translate(self : Rect, d : Point) -> Rect {
  { x: self.x + d.x, y: self.y + d.y, w: self.w, h: self.h, }
}

///|
/// Inset the rectangle by `dx` horizontally and `dy` vertically (negative expands).
pub fn Rect::inset(self : Rect, dx~ : Double, dy~ : Double) -> Rect {
  {
    x: self.x + dx,
    y: self.y + dy,
    w: self.w - dx * 2.0,
    h: self.h - dy * 2.0,
  }
}

///|
/// Bounding box enclosing both `self` and `other` (ignoring empty inputs).
pub fn Rect::union(self : Rect, other : Rect) -> Rect {
  if self.is_empty() {
    return other
  }
  if other.is_empty() {
    return self
  }
  let left = if self.x <= other.x { self.x } else { other.x }
  let top = if self.y <= other.y { self.y } else { other.y }
  let right = if self.right() >= other.right() {
    self.right()
  } else {
    other.right()
  }
  let bottom = if self.bottom() >= other.bottom() {
    self.bottom()
  } else {
    other.bottom()
  }
  { x: left, y: top, w: right - left, h: bottom - top, }
}

///|
/// Intersection of `self` and `other` (non-positive `w`/`h` when disjoint).
pub fn Rect::intersect(self : Rect, other : Rect) -> Rect {
  let left = if self.x >= other.x { self.x } else { other.x }
  let top = if self.y >= other.y { self.y } else { other.y }
  let right = if self.right() <= other.right() {
    self.right()
  } else {
    other.right()
  }
  let bottom = if self.bottom() <= other.bottom() {
    self.bottom()
  } else {
    other.bottom()
  }
  { x: left, y: top, w: right - left, h: bottom - top, }
}

///|
/// Per-edge scalar insets (padding, margin, border widths, scroll-padding/margin).
#derive(Eq, Debug)
pub(all) struct Edges {
  top : Double
  right : Double
  bottom : Double
  left : Double
}

///|
/// Format `Edges` using its debug representation.
pub impl Show for Edges with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Return zero insets on all four sides.
pub fn Edges::zero() -> Edges {
  { top: 0.0, right: 0.0, bottom: 0.0, left: 0.0, }
}

///|
/// Return uniform insets `v` on all four sides.
pub fn Edges::all(v : Double) -> Edges {
  { top: v, right: v, bottom: v, left: v, }
}

///|
/// Return symmetric insets (`left`/`right` = `horizontal`, `top`/`bottom` = `vertical`).
pub fn Edges::symmetric(horizontal~ : Double, vertical~ : Double) -> Edges {
  { top: vertical, right: horizontal, bottom: vertical, left: horizontal, }
}

///|
/// Sum of left and right edges.
#inline
pub fn Edges::horizontal(self : Edges) -> Double {
  self.left + self.right
}

///|
/// Sum of top and bottom edges.
#inline
pub fn Edges::vertical(self : Edges) -> Double {
  self.top + self.bottom
}

///|
/// Consumer-neutral semantic flags on a `LayoutNode` replacing framework view kinds.
/// - `is_scrollport`: marks this node as a vertical sticky scrollport target when no explicit `ScrollPortInfo` is set.
/// - `breaks_page_walk`: stops `LayoutTree::measure` ancestor page-coordinate accumulation (e.g. modals, portals, overlays).
#valtype
#derive(Eq, Debug)
pub(all) struct NodeFlags {
  is_scrollport : Bool
  breaks_page_walk : Bool
}

///|
/// Format `NodeFlags` using its debug representation.
pub impl Show for NodeFlags with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Return default node flags (neither scrollport nor page-walk boundary).
pub fn NodeFlags::default() -> NodeFlags {
  { is_scrollport: false, breaks_page_walk: false, }
}

///|
/// Return flags marking a scrollport node.
pub fn NodeFlags::scrollport() -> NodeFlags {
  { is_scrollport: true, breaks_page_walk: false, }
}

///|
/// Return flags marking a page-walk boundary node (modal/portal/overlay).
pub fn NodeFlags::page_boundary() -> NodeFlags {
  { is_scrollport: false, breaks_page_walk: true, }
}
