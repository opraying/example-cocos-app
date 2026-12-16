/// - **Overlay**: c-procedural — Out-of-flow (`Absolute`/`Fixed`) candidate bubbling, containing-block placement, and stacking-context paint order.

///|
/// Containing-block / absolute scaffolding (taffy `compute/oof.rs` types + claim pass).
/// Float-avoid is applied at Absolute/Fixed claim place via OofCandidate.avoid_*.

///|
/// CSS `position` (taffy `Position`).
/// `Static` is in-flow and does NOT establish an `Absolute` containing block.
/// `Relative` is in-flow, establishes an `Absolute` containing block, and non-Auto `inset` shifts the used box.
#derive(Eq, Debug)
pub(all) enum Position {
  Static
  Relative
  Absolute
  Fixed
  /// In-flow sticky (layout-engine maps CSS sticky → Relative + sticky insets).
  Sticky
}

///|
/// Which out-of-flow kinds this box is a containing block for.
#valtype
#derive(Eq, Debug)
pub(all) struct ContainingBlockClaims {
  absolute : Bool
  fixed : Bool
}

///|
/// `ContainingBlockClaims::none` layout helper.
pub fn ContainingBlockClaims::none() -> ContainingBlockClaims {
  { absolute: false, fixed: false, }
}

///|
/// `ContainingBlockClaims::absolute_only` layout helper.
pub fn ContainingBlockClaims::absolute_only() -> ContainingBlockClaims {
  { absolute: true, fixed: false, }
}

///|
/// `ContainingBlockClaims::absolute_and_fixed` layout helper.
pub fn ContainingBlockClaims::absolute_and_fixed() -> ContainingBlockClaims {
  { absolute: true, fixed: true, }
}

///|
/// Inset edges as dimensions (`top`/`right`/`bottom`/`left`). `Auto` = unspecified.
#derive(Eq, Debug)
pub(all) struct InsetEdges {
  top : Dimension
  right : Dimension
  bottom : Dimension
  left : Dimension
}

///|
/// `InsetEdges::auto` layout helper.
pub fn InsetEdges::auto() -> InsetEdges {
  { top: Auto, right: Auto, bottom: Auto, left: Auto, }
}

///|
/// Bubbling absolute/fixed candidate (taffy `OofCandidate` — static position area & alignment
/// plus optional float-avoid edges from the collecting BFC).
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct OofCandidate {
  node : NodeId
  position : Position
  static_x : Double
  static_y : Double
  /// Static-position rectangle & alignment in the horizontal axis.
  static_x_pos : AxisStaticPosition
  /// Static-position rectangle & alignment in the vertical axis.
  static_y_pos : AxisStaticPosition
  /// Content x past an active left float at static_y (None = no left float).
  avoid_left : Double?
  /// Content x before an active right float at static_y.
  avoid_right : Double?
}

///|
/// Construct an `OofCandidate` with point static coordinates `(static_x, static_y)`.
pub fn OofCandidate::new(
  node : NodeId,
  position : Position,
  static_x~ : Double = 0.0,
  static_y~ : Double = 0.0,
  avoid_left~ : Double? = None,
  avoid_right~ : Double? = None,
) -> OofCandidate {
  {
    node,
    position,
    static_x,
    static_y,
    static_x_pos: AxisStaticPosition::point(static_x),
    static_y_pos: AxisStaticPosition::point(static_y),
    avoid_left,
    avoid_right,
  }
}

///|
/// Translate an `OofCandidate`'s static position and float-avoid coordinates by `(dx, dy)`.
pub fn oof_candidate_translate(
  cand : OofCandidate,
  dx : Double,
  dy : Double,
) -> OofCandidate {
  {
    ..cand,
    static_x: cand.static_x + dx,
    static_y: cand.static_y + dy,
    static_x_pos: {
      ..cand.static_x_pos,
      area_start: cand.static_x_pos.area_start + dx,
      area_end: cand.static_x_pos.area_end + dx,
    },
    static_y_pos: {
      ..cand.static_y_pos,
      area_start: cand.static_y_pos.area_start + dy,
      area_end: cand.static_y_pos.area_end + dy,
    },
    avoid_left: match cand.avoid_left {
      Some(v) => Some(v + dx)
      None => None
    },
    avoid_right: match cand.avoid_right {
      Some(v) => Some(v + dx)
      None => None
    },
  }
}

///|
/// Positioning area for an oof pass (border-box of the CB, lite).
#valtype
#derive(Eq, Debug)
pub(all) struct OofPositioningArea {
  width : Double
  height : Double
  offset_x : Double
  offset_y : Double
}

///|
/// `Position::is_out_of_flow` layout helper.
pub fn Position::is_out_of_flow(self : Position) -> Bool {
  match self {
    Absolute | Fixed => true
    Static | Relative | Sticky => false
  }
}

///|
/// `Position::is_sticky` layout helper.
pub fn Position::is_sticky(self : Position) -> Bool {
  match self {
    Sticky => true
    Static | Relative | Absolute | Fixed => false
  }
}

///|
/// Containing-block claims per CSS Position 3 & CSS Containment 2:
/// - Root, `transform`, `filter`, or `contain: layout | paint` claim both `absolute` and `fixed`.
/// - `Relative`, `Absolute`, `Fixed`, `Sticky` claim `absolute`.
/// - `Static` (without root/transform/filter/contain) claims neither (does not trap `position: absolute`).
pub fn layout_style_containing_block_claims(
  style : LayoutStyle,
  is_root : Bool,
) -> ContainingBlockClaims {
  if is_root || establishes_fixed_containing_block(style) {
    ContainingBlockClaims::absolute_and_fixed()
  } else if style.position != Static {
    ContainingBlockClaims::absolute_only()
  } else {
    ContainingBlockClaims::none()
  }
}

///|
/// CSS: non-none `transform` / `filter` or `contain: layout | paint` make the element a
/// containing block for Fixed (and Absolute) descendants.
pub fn establishes_fixed_containing_block(style : LayoutStyle) -> Bool {
  style.has_transform ||
  style.has_filter ||
  style.contain.layout ||
  style.contain.paint
}

///|
/// Whether `claims` accepts this candidate kind.
pub fn containing_block_claims_accepts(
  claims : ContainingBlockClaims,
  position : Position,
) -> Bool {
  let pos_code = match position {
    Static => 0
    Relative => 1
    Sticky => 2
    Absolute => 3
    Fixed => 4
  }
  @TaffyKernel.oof_cb_claims_accepts(claims.absolute, claims.fixed, pos_code)
}

///|
/// Resolve Length/Percent/Calc inset against `axis` (CB width for L/R, height for T/B).
pub fn inset_resolve_with_calc(
  dim : Dimension,
  axis : Double?,
  calc : ((Int32, Double) -> Double)?,
) -> Double? {
  match dim {
    Length(v) => Some(v)
    Percent(p) =>
      match axis {
        None => None
        Some(basis) => Some(p * basis)
      }
    Calc(id) =>
      match (axis, calc) {
        (Some(basis), Some(f)) => Some(f(id, basis))
        (Some(_), None) => Some(0.0)
        (None, _) => None
      }
    Auto
    | Content
    | Fr(_)
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch => None
  }
}

///|
/// Resolve Length inset, or Percent against `axis` (CB width for L/R, height for T/B).
/// `Auto` / intrinsic / Percent without axis → None.
pub fn inset_resolve(dim : Dimension, axis : Double?) -> Double? {
  inset_resolve_with_calc(dim, axis, active_calc_resolver.val)
}

///|
/// Length-only inset resolve (Percent treated as unspecified). Prefer `inset_resolve`.
pub fn inset_length(dim : Dimension) -> Double? {
  inset_resolve(dim, None)
}

///|
/// Place oof: Length **and** Percent insets resolve against CB axes.
/// Auto-inset stretch (CSS abspos auto-size lite):
/// - Both insets on an axis → stretch-fit size = CB − insets − margins (ignores known).
/// - One inset + auto size (known None) → treat auto inset as 0, stretch-fit remaining.
/// - Explicit known size wins when the other inset is auto (or both auto).
/// - Both insets auto + no known → size 0, static position.
/// Returns border-box (x, y, w, h) relative to CB border box.
pub fn oof_scaffold_place(
  area : OofPositioningArea,
  cand : OofCandidate,
  inset : InsetEdges,
  margin : Edges,
  known_w : Double?,
  known_h : Double?,
) -> (Double, Double, Double, Double) {
  let left = inset_resolve(inset.left, Some(area.width))
  let right = inset_resolve(inset.right, Some(area.width))
  let top = inset_resolve(inset.top, Some(area.height))
  let bottom = inset_resolve(inset.bottom, Some(area.height))
  fn stretch_fit(
    cb : Double,
    start : Double?,
    end : Double?,
    ms : Double,
    me : Double,
  ) -> Double {
    let s = match start {
      Some(v) => v
      None => 0.0
    }
    let e = match end {
      Some(v) => v
      None => 0.0
    }
    let inner = cb - s - e - ms - me
    if inner > 0.0 {
      inner
    } else {
      0.0
    }
  }
  let w = match (left, right, known_w) {
    (Some(l), Some(r), _) =>
      stretch_fit(area.width, Some(l), Some(r), margin.left, margin.right)
    // One inset + auto size → stretch remaining (auto opposite = 0).
    (Some(l), None, None) =>
      stretch_fit(area.width, Some(l), None, margin.left, margin.right)
    (None, Some(r), None) =>
      stretch_fit(area.width, None, Some(r), margin.left, margin.right)
    (_, _, Some(ww)) => ww
    (None, None, None) => 0.0
  }
  let h = match (top, bottom, known_h) {
    (Some(t), Some(b), _) =>
      stretch_fit(area.height, Some(t), Some(b), margin.top, margin.bottom)
    (Some(t), None, None) =>
      stretch_fit(area.height, Some(t), None, margin.top, margin.bottom)
    (None, Some(b), None) =>
      stretch_fit(area.height, None, Some(b), margin.top, margin.bottom)
    (_, _, Some(hh)) => hh
    (None, None, None) => 0.0
  }
  let x = match left {
    Some(l) => l + margin.left
    None =>
      match right {
        Some(r) => area.width - r - margin.right - w
        None => cand.static_x - area.offset_x
      }
  }
  let y = match top {
    Some(t) => t + margin.top
    None =>
      match bottom {
        Some(b) => area.height - b - margin.bottom - h
        None => cand.static_y - area.offset_y
      }
  }
  ignore(cand.position)
  (x, y, w, h)
}

///|
/// Map a layout inset Dimension to sticky edge (Length / % / Auto).
pub fn inset_to_sticky_edge(dim : Dimension) -> StickyEdge {
  match dim {
    Length(v) => StickyLength(v)
    Percent(p) => StickyPercent(p)
    Auto
    | Content
    | Fr(_)
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch
    | Calc(_) => StickyAuto
  }
}

///|
/// Sticky lite on the oof path: travel range for an in-flow sticky box.
/// Uses [`sticky_compute_range`]; no float-avoid / scroller walk (caller
/// supplies viewport + content `at` / `bound`).
pub fn oof_sticky_range(
  cell : Int32,
  horizontal : Bool,
  viewport_main : Double,
  inset : InsetEdges,
  at : Double,
  size_main : Double,
  bound : Double,
) -> ViewStickyRange? {
  let (lead, trail) = if horizontal {
    (inset_to_sticky_edge(inset.left), inset_to_sticky_edge(inset.right))
  } else {
    (inset_to_sticky_edge(inset.top), inset_to_sticky_edge(inset.bottom))
  }
  sticky_compute_range({
    cell,
    horizontal,
    viewport_main,
    lead,
    trail,
    at,
    size_main,
    bound,
    anim_offset: None,
  })
}

///|
/// Float-avoid lite: nudge oof `x` clear of optional left/right float edges.
/// `avoid_left` = min x past a left float; `avoid_right` = max content x before
/// a right float. Width keeps the box inside the right edge when possible.
pub fn oof_float_avoid_x(
  x : Double,
  width : Double,
  avoid_left : Double?,
  avoid_right : Double?,
) -> Double {
  let mut out = x
  match avoid_left {
    Some(lo) => if out < lo { out = lo }
    None => ()
  }
  match avoid_right {
    Some(hi) => {
      let max_x = hi - width
      if out > max_x {
        out = max_x
      }
    }
    None => ()
  }
  match avoid_left {
    Some(lo) => if out < lo { out = lo }
    None => ()
  }
  out
}

///|
/// CSS `position: relative` used-box shift from inset (Length / Percent).
/// Left wins over right; top over bottom. Auto / unresolved Percent → 0 on that edge.
/// Percent resolves against CB width (L/R) and height (T/B).
pub fn oof_relative_offset(
  inset : InsetEdges,
  cb_width : Double?,
  cb_height : Double?,
) -> (Double, Double) {
  let left = inset_resolve(inset.left, cb_width)
  let right = inset_resolve(inset.right, cb_width)
  let top = inset_resolve(inset.top, cb_height)
  let bottom = inset_resolve(inset.bottom, cb_height)
  let dx = match left {
    Some(v) => v
    None =>
      match right {
        Some(v) => 0.0 - v
        None => 0.0
      }
  }
  let dy = match top {
    Some(v) => v
    None =>
      match bottom {
        Some(v) => 0.0 - v
        None => 0.0
      }
  }
  (dx, dy)
}

///|
/// True when Relative (not Sticky) — candidate for relative inset offset.
pub fn Position::is_relative(self : Position) -> Bool {
  match self {
    Relative => true
    Static | Absolute | Fixed | Sticky => false
  }
}

///|
/// Paint/stack key: higher z draws later. Ties broken by tree_index (document order).
pub fn stack_paint_key(z_index : Int32, tree_index : Int32) -> (Int32, Int32) {
  (z_index, tree_index)
}

///|
/// Sort sibling node ids by (`z_index` from style, then tree index). Stable lite
/// stacking for a single stacking context (parent's children).
#locals(z_of)
pub fn stack_sort_siblings(
  children : ArrayView[NodeId],
  z_of : (NodeId) -> Int32,
) -> Array[NodeId] {
  let n = children.length()
  let keys : Array[(Int32, Int32, NodeId)] = []
  let mut i = 0
  while i < n {
    let id = children[i]
    keys.push((z_of(id), i, id))
    i = i + 1
  }
  // Insertion sort — n is small in tests / lite trees.
  let mut a = 1
  while a < keys.length() {
    let mut b = a
    while b > 0 {
      let (z0, t0, _) = keys[b - 1]
      let (z1, t1, _) = keys[b]
      let less = if z1 < z0 { true } else if z1 > z0 { false } else { t1 < t0 }
      if less {
        let tmp = keys[b - 1]
        keys[b - 1] = keys[b]
        keys[b] = tmp
        b = b - 1
      } else {
        break
      }
    }
    a = a + 1
  }
  let out : Array[NodeId] = []
  for k in keys {
    let (_, _, id) = k
    out.push(id)
  }
  out
}

///|
/// CSS lite: opacity < 1, non-none transform, or non-zero z-index creates a
/// stacking context (positioned/float not required for z in this lite port).
pub fn establishes_stacking_context(style : LayoutStyle) -> Bool {
  if style.opacity < 1.0 {
    true
  } else if style.has_transform {
    true
  } else if style.z_index != 0 {
    true
  } else {
    false
  }
}

///|
/// Paint layer within one stacking context (CSS appendix 9.9.1 lite for block+OOF):
/// 0 = negative-z SC, 1 = in-flow non-float, 2 = floats, 3 = OOF/positioned z≈0,
/// 4 = positive-z SC.
pub fn stack_paint_layer(
  style : LayoutStyle,
  is_float : Bool,
  is_oof : Bool,
) -> Int32 {
  let sc = establishes_stacking_context(style)
  let z = style.z_index
  if sc && z < 0 {
    0
  } else if sc && z > 0 {
    4
  } else if is_float {
    2
  } else if is_oof || (sc && z == 0) {
    // OOF, or opacity/transform SC at z 0
    3
  } else {
    1
  }
}

///|
/// Extended paint key: (layer, z_index, tree_index).
pub fn stack_paint_key3(
  layer : Int32,
  z_index : Int32,
  tree_index : Int32,
) -> (Int32, Int32, Int32) {
  (layer, z_index, tree_index)
}

///|
/// Paint-order walk over block + OOF siblings in one stacking context.
/// `style_of` / float / oof predicates come from the tree.
#locals(style_of)
pub fn stack_paint_order_walk(
  children : ArrayView[NodeId],
  style_of : (NodeId) -> LayoutStyle,
) -> Array[NodeId] {
  let n = children.length()
  let keys : Array[(Int32, Int32, Int32, NodeId)] = []
  let mut i = 0
  while i < n {
    let id = children[i]
    let st = style_of(id)
    let is_float = match st.css_float {
      FloatNone => false
      FloatLeft | FloatRight => true
    }
    let is_oof = st.position.is_out_of_flow()
    let layer = stack_paint_layer(st, is_float, is_oof)
    keys.push((layer, st.z_index, i, id))
    i = i + 1
  }
  // Insertion sort by (layer, z, tree_index)
  let mut a = 1
  while a < keys.length() {
    let mut b = a
    while b > 0 {
      let (l0, z0, t0, _) = keys[b - 1]
      let (l1, z1, t1, _) = keys[b]
      let less = if l1 != l0 {
        l1 < l0
      } else if z1 != z0 {
        z1 < z0
      } else {
        t1 < t0
      }
      if less {
        let tmp = keys[b - 1]
        keys[b - 1] = keys[b]
        keys[b] = tmp
        b = b - 1
      } else {
        break
      }
    }
    a = a + 1
  }
  let out : Array[NodeId] = []
  for k in keys {
    let (_, _, _, id) = k
    out.push(id)
  }
  out
}
