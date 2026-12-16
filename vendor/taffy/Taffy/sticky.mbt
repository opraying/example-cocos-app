/// - **Overlay**: c-procedural — CSS `position: sticky` travel-range calculation, scroll-padding/margin adjustments, and scrollport grouping.

///|
/// Portable CSS `position: sticky` travel-range calculation and scrollport
/// grouping (`LayoutTree::sticky_groups`).

///|
/// Inset on one edge: length, % of viewport, or auto (unsupported trail).
#derive(Eq, Debug)
pub(all) enum StickyEdge {
  StickyLength(Double)
  StickyPercent(Double)
  StickyAuto
}

///|
/// Sticky insets (taffy Rect LengthPercentageAuto subset).
#derive(Eq, Debug)
pub(all) struct StickyInsets {
  top : StickyEdge
  right : StickyEdge
  bottom : StickyEdge
  left : StickyEdge
}

///|
/// `StickyInsets::top_left` layout helper.
pub fn StickyInsets::top_left(
  top~ : StickyEdge,
  left~ : StickyEdge,
) -> StickyInsets {
  { top, right: StickyAuto, bottom: StickyAuto, left, }
}

///|
/// View sticky range (= list [`ListStickyRange`] shape).
#derive(Eq, Debug)
pub(all) struct ViewStickyRange {
  cell : Int32
  start : Double
  end : Double
  /// Animated sticky offset node; TODO(animation).
  offset : Int32?
}

///|
/// Inputs for one sticky view's range (caller supplies layout facts).
#derive(Eq, Debug)
pub(all) struct StickyRangeInput {
  cell : Int32
  horizontal : Bool
  viewport_main : Double
  /// Leading inset (top or left).
  lead : StickyEdge
  /// Trailing inset (bottom or right) — only used for warn/auto detect.
  trail : StickyEdge
  /// Content offset of the sticky view in the scroller.
  at : Double
  size_main : Double
  /// End of travel in scroller content coords.
  bound : Double
  /// Animated sticky offset node id.
  anim_offset : Int32?
}

///|
/// Format `StickyRangeInput` using its debug representation.
pub impl Show for StickyRangeInput with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Resolve lead inset against viewport; `None` if Auto without animation.
pub fn sticky_resolve_inset(
  lead : StickyEdge,
  trail : StickyEdge,
  viewport : Double,
  has_anim_offset : Bool,
) -> Double? {
  match lead {
    StickyLength(v) => Some(v)
    StickyPercent(p) => Some(p * viewport)
    StickyAuto =>
      if has_anim_offset {
        Some(0.0)
      } else {
        // bottom/right-only sticky unsupported → None
        ignore(trail)
        None
      }
  }
}

///|
/// Pure sticky travel range (Rust `sticky_range` arithmetic).
pub fn sticky_compute_range(input : StickyRangeInput) -> ViewStickyRange? {
  let inset = sticky_resolve_inset(
    input.lead,
    input.trail,
    input.viewport_main,
    input.anim_offset is Some(_),
  )
  match inset {
    None => None
    Some(inset) => {
      let start = input.at - inset
      let travel = (input.bound - input.at - input.size_main).max(0.0)
      let end = start + travel
      Some({ cell: input.cell, start, end, offset: input.anim_offset, })
    }
  }
}

///|
/// Sum parent-relative origins along an axis up to `view` (Rust `offset_in`).
pub fn sticky_offset_in(origins : ArrayView[Double]) -> Double? {
  let mut at = 0.0
  for o in origins {
    if o.is_nan() {
      return None
    }
    at = at + o
  }
  Some(at)
}

///|
/// Registry of sticky keys + dirty flag (Rust sticky_nodes / sticky_changed).
pub(all) struct StickyBook {
  mut nodes : Array[Int32]
  mut changed : Bool
  mut scrollers : Array[Int32]
  mut warned_inset : Bool
  mut warned_axis : Bool
}

///|
/// `StickyBook::new` layout helper.
pub fn StickyBook::new() -> StickyBook {
  {
    nodes: [],
    changed: false,
    scrollers: [],
    warned_inset: false,
    warned_axis: false,
  }
}

///|
/// `set_sticky`: track key when insets appear/disappear.
pub fn StickyBook::set_sticky(
  self : StickyBook,
  key : Int32,
  sticky : Bool,
) -> Unit {
  let was = self.nodes.contains(key)
  if sticky && !was {
    self.nodes.push(key)
  } else if was && !sticky {
    self.nodes.retain(fn(k) { k != key })
  }
  self.changed = true
}

///|
/// Consume dirty bit; true if ranges should be recomputed.
pub fn StickyBook::take_changed(self : StickyBook, relayout : Bool) -> Bool {
  if relayout {
    self.changed = false
    true
  } else if self.changed {
    self.changed = false
    true
  } else {
    false
  }
}

///|
/// Apply scroller scroll-padding + target scroll-margin to sticky inputs (lite).
/// Returns adjusted (viewport, at, bound) for [`sticky_compute_range`].
pub fn sticky_apply_scroll_pad(
  viewport : Double,
  at : Double,
  bound : Double,
  pad_lead : Double,
  pad_trail : Double,
  margin_lead : Double,
  margin_trail : Double,
) -> (Double, Double, Double) {
  let vp = (viewport - pad_lead - pad_trail).max(0.0)
  let at_adj = at - pad_lead + margin_lead
  let bound_adj = bound - pad_lead - margin_trail
  (vp, at_adj, bound_adj)
}

///|
/// Sticky ranges grouped by their nearest scrollport container id.
#derive(Eq, Debug)
pub(all) struct StickyGroup {
  scroller : Int32
  cells : Array[ViewStickyRange]
}

///|
/// Format `StickyGroup` using its debug representation.
pub impl Show for StickyGroup with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
fn sticky_host_id(tree : LayoutTree, node : NodeId, fallback : Int32) -> Int32 {
  match tree.get_tag(node) {
    Some(t) => t.reinterpret_as_int()
    None => fallback
  }
}

///|
/// Collect all live nodes with computed `sticky_range`s, grouped by their nearest
/// scrollport (using node tag if set, else slab `NodeId::key()`), sorted ascending
/// by scrollport id for deterministic host consumption.
pub fn LayoutTree::sticky_groups(self : LayoutTree) -> Array[StickyGroup] {
  let by_scroll : Map[Int32, Array[ViewStickyRange]] = Map([])
  let mut i = 0
  while i < self.nodes.length() {
    match self.nodes[i] {
      None => ()
      Some(n) =>
        match n.sticky_range {
          None => ()
          Some(range) => {
            let nid = NodeId::from_index(i)
            match self.sticky_scroller(nid) {
              None => ()
              Some((scroll, _)) => {
                let sid = sticky_host_id(self, scroll, scroll.key())
                let cell_id = sticky_host_id(self, nid, range.cell)
                let cell : ViewStickyRange = {
                  cell: cell_id,
                  start: range.start,
                  end: range.end,
                  offset: range.offset,
                }
                match by_scroll.get(sid) {
                  None => by_scroll.set(sid, [cell])
                  Some(arr) => arr.push(cell)
                }
              }
            }
          }
        }
    }
    i = i + 1
  }
  let sids : Array[Int32] = []
  by_scroll.each(fn(sid, _cells) { sids.push(sid) })
  let mut a = 1
  while a < sids.length() {
    let mut b = a
    while b > 0 && sids[b - 1] > sids[b] {
      let tmp = sids[b - 1]
      sids[b - 1] = sids[b]
      sids[b] = tmp
      b = b - 1
    }
    a = a + 1
  }
  let groups : Array[StickyGroup] = []
  for sid in sids {
    match by_scroll.get(sid) {
      None => ()
      Some(cells) => groups.push({ scroller: sid, cells, })
    }
  }
  groups
}
