/// - **Overlay**: builder-values — Post-layout `Measurement` (parent-relative frame + root page coordinates) and overflow extent tracking.

///|
/// Post-layout node measurement (`frame` + root-relative `page` origin).
///
/// `frame` is parent-relative. `page` is the top-left in the root coordinate
/// space; ancestor accumulation stops at any node with `breaks_page_walk = true`.
#valtype
#derive(Eq, Debug)
pub(all) struct Measurement {
  frame : Rect
  page : Point
}

///|
/// `Measurement::new` layout helper.
pub fn Measurement::new(frame~ : Rect, page~ : Point) -> Measurement {
  { frame, page, }
}

///|
/// Descendants reaching less than this far out of a view do not count (rounding).
pub const OVERFLOW_EPSILON : Double = 0.5

///|
fn layout_box_valid(b : LayoutBox) -> Bool {
  !(b.x.is_nan() || b.y.is_nan() || b.width.is_nan() || b.height.is_nan())
}

///|
fn layout_box_to_rect(b : LayoutBox) -> Rect {
  Rect::new(x=b.x, y=b.y, w=b.width, h=b.height)
}

///|
/// Whether `node` hangs from `root` (inclusive).
pub fn LayoutTree::in_tree(
  self : LayoutTree,
  node : NodeId,
  root : NodeId,
) -> Bool {
  let mut key = node
  for ;; {
    if key == root {
      return true
    }
    match self.parent(key) {
      None => return false
      Some(parent) => key = parent
    }
  }
}

///|
/// Where node `node` is, from the last layout; `None` when it is not under
/// `root` or its unrounded box is invalid (NaN).
///
/// Leaf measure integration: after
/// [`LayoutTree::compute_layout_with_measure`] (LeafMeasurer path) writes
/// unrounded boxes, call this to obtain host-layout `ref.measure()` semantics.
pub fn LayoutTree::measure(
  self : LayoutTree,
  node : NodeId,
  root~ : NodeId,
) -> Measurement? {
  let n = self.require(node)
  if !layout_box_valid(n.unrounded) {
    return None
  }
  if !(node == root) && !self.in_tree(node, root) {
    return None
  }
  let mut x = 0.0
  let mut y = 0.0
  let mut k : NodeId? = Some(node)
  for ;; {
    match k {
      None => break
      Some(id) => {
        let cur = self.require(id)
        if layout_box_valid(cur.unrounded) {
          x = x + cur.unrounded.x
          y = y + cur.unrounded.y
        }
        if id == root || cur.flags.breaks_page_walk {
          break
        }
        k = cur.parent
      }
    }
  }
  Some(
    Measurement::new(
      frame=layout_box_to_rect(n.unrounded),
      page=Point::new(x~, y~),
    ),
  )
}

///|
/// Run [`LayoutTree::compute_layout_with_measure`] then return host-layout
/// [`Measurement`] for `node` under `root` (often `node == root` for a leaf).
/// Bridges LeafMeasurer → Measurement.
pub fn LayoutTree::compute_layout_then_measure(
  self : LayoutTree,
  root : NodeId,
  node : NodeId,
  available : SizeSpace,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Measurement? {
  let _ = self.compute_layout_with_measure(root, available, measure)
  self.measure(node, root~)
}

///|
/// Stored overflow extent for `node` (`None` = no outside coverage / clips).
#inline(never)
pub fn LayoutTree::overflow(self : LayoutTree, node : NodeId) -> Rect? {
  match self.nodes[node.key()] {
    Some(n) => n.overflow
    None => abort(dangling_node_msg(node))
  }
}

///|
/// Updates the area `node`'s descendants cover outside its bounds (children's
/// frames and overflow areas must be current). Clipping views (`clips=true`)
/// have none: what is outside is not drawn / hit.
///
/// Returns `true` when the stored extent changed (caller may emit
/// `overflow notification`). Port of `Core::update_overflow`.
pub fn LayoutTree::update_overflow(
  self : LayoutTree,
  node : NodeId,
  root~ : NodeId,
  clips~ : Bool,
) -> Bool {
  let n = self.require(node)
  if node == root {
    return false
  }
  let box_ = n.unrounded
  let children = n.children
  let extent : Rect? = if clips ||
    !layout_box_valid(box_) ||
    children.length() == 0 {
    None
  } else {
    let w = box_.width
    let h = box_.height
    let mut x0 = 0.0
    let mut y0 = 0.0
    let mut x1 = w
    let mut y1 = h
    for child in children {
      let c = self.require(child)
      // TODO(core): skip is_layout_root / !created / layout-less spans.
      if c.unrounded.width <= 0.0 ||
        c.unrounded.height <= 0.0 ||
        !layout_box_valid(c.unrounded) {
        continue
      }
      let f = c.unrounded
      x0 = if f.x < x0 { f.x } else { x0 }
      y0 = if f.y < y0 { f.y } else { y0 }
      let fx1 = f.x + f.width
      let fy1 = f.y + f.height
      x1 = if fx1 > x1 { fx1 } else { x1 }
      y1 = if fy1 > y1 { fy1 } else { y1 }
      match c.overflow {
        None => ()
        Some(e) => {
          let ex0 = f.x + e.x
          let ey0 = f.y + e.y
          let ex1 = f.x + e.x + e.w
          let ey1 = f.y + e.y + e.h
          x0 = if ex0 < x0 { ex0 } else { x0 }
          y0 = if ey0 < y0 { ey0 } else { y0 }
          x1 = if ex1 > x1 { ex1 } else { x1 }
          y1 = if ey1 > y1 { ey1 } else { y1 }
        }
      }
    }
    let out = x0 < 0.0 - OVERFLOW_EPSILON ||
      y0 < 0.0 - OVERFLOW_EPSILON ||
      x1 > w + OVERFLOW_EPSILON ||
      y1 > h + OVERFLOW_EPSILON
    if out {
      Some(Rect::new(x=x0, y=y0, w=x1 - x0, h=y1 - y0))
    } else {
      None
    }
  }
  let cur = self.require(node)
  if cur.overflow != extent {
    cur.overflow = extent
    true
  } else {
    false
  }
}
