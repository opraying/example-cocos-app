/// - **Overlay**: higher-order — Root and incremental dirty-boundary layout dispatch (`compute_layout_with_measure`, `compute_child_layout`, `default_leaf_measure`).

///|
/// LeafMeasurer callback shape used by [`LayoutTree::compute_layout_with_measure`].
/// Inline fn type (no `pub type Fn` / typealias):
/// `(input, node, context, style) -> output`.
/// After layout, [`LayoutTree::measure`] / [`LayoutTree::compute_layout_then_measure`]
/// expose host-layout `Measurement` (frame + page) from unrounded boxes.

///|
fn f64_eq_nan_safe(a : Double, b : Double) -> Bool {
  a == b || (a.is_nan() && b.is_nan())
}

///|
fn opt_f64_eq_nan_safe(a : Double?, b : Double?) -> Bool {
  match (a, b) {
    (None, None) => true
    (Some(x), Some(y)) => f64_eq_nan_safe(x, y)
    _ => false
  }
}

///|
fn avail_eq_nan_safe(a : AvailableSpace, b : AvailableSpace) -> Bool {
  match (a, b) {
    (Definite(x), Definite(y)) => f64_eq_nan_safe(x, y)
    (MinContent, MinContent) => true
    (MaxContent, MaxContent) => true
    _ => false
  }
}

///|
fn layout_input_eq_nan_safe(a : LayoutInput, b : LayoutInput) -> Bool {
  a.run_mode == b.run_mode &&
  a.sizing_mode == b.sizing_mode &&
  a.axis == b.axis &&
  a.collapsible_top == b.collapsible_top &&
  a.collapsible_bottom == b.collapsible_bottom &&
  avail_eq_nan_safe(a.available.width, b.available.width) &&
  avail_eq_nan_safe(a.available.height, b.available.height) &&
  opt_f64_eq_nan_safe(a.known_width, b.known_width) &&
  opt_f64_eq_nan_safe(a.known_height, b.known_height) &&
  opt_f64_eq_nan_safe(a.parent_width, b.parent_width) &&
  opt_f64_eq_nan_safe(a.parent_height, b.parent_height)
}

///|
/// Record a leaf measure answer into `measured` history (ring buffer capped at [`MEASURED`]).
#inline(never)
fn LayoutTree::record_measured(
  self : LayoutTree,
  node : NodeId,
  input : LayoutInput,
  output : LayoutOutput,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) =>
      match n.measured {
        None => {
          n.measured = Some([(input, output)])
          n.measured_cursor = 0
        }
        Some(measured) => {
          for i = 0; i < measured.length(); i = i + 1 {
            let (asked, _) = measured[i]
            if layout_input_eq_nan_safe(asked, input) {
              measured[i] = (input, output)
              return
            }
          }
          if measured.is_empty() {
            n.measured = Some([(input, output)])
            n.measured_cursor = 0
          } else if measured.length() < MEASURED {
            measured.push((input, output))
          } else {
            let idx = if n.measured_cursor >= 0 && n.measured_cursor < MEASURED {
              n.measured_cursor
            } else {
              0
            }
            measured[idx] = (input, output)
            n.measured_cursor = (idx + 1) % MEASURED
          }
        }
      }
    None => abort(dangling_node_msg(node))
  }
}

///|
/// Assign unrounded layout, rewriting through holders (taffy
/// `LayoutPartialTree::set_unrounded_layout`).
pub fn LayoutTree::set_unrounded_layout(
  self : LayoutTree,
  node : NodeId,
  layout : LayoutBox,
) -> Unit {
  let mut at = node
  let mut own = layout
  for ;; {
    match self.parent(at) {
      None => {
        self.set_unrounded(at, own)
        return
      }
      Some(parent) =>
        if self.through(parent) {
          own = {
            order: layout.order,
            z_index: layout.z_index,
            x: 0.0,
            y: 0.0,
            width: layout.width,
            height: layout.height,
            content_width: layout.content_width,
            content_height: layout.content_height,
            clip: layout.clip,
          }
          self.set_unrounded(at, own)
          at = parent
          own = {
            order: layout.order,
            z_index: layout.z_index,
            x: layout.x,
            y: layout.y,
            width: layout.width,
            height: layout.height,
            content_width: layout.content_width,
            content_height: layout.content_height,
            clip: layout.clip,
          }
        } else {
          self.set_unrounded(at, own)
          return
        }
    }
  }
}

///|
/// Cache helpers (taffy `CacheTree`).
#inline
pub fn LayoutTree::cache_get(
  self : LayoutTree,
  node : NodeId,
  input : LayoutInput,
) -> LayoutOutput? {
  match self.nodes[node.key()] {
    Some(n) => n.cache.get(input)
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::cache_store` layout helper.
#inline
pub fn LayoutTree::cache_store(
  self : LayoutTree,
  node : NodeId,
  input : LayoutInput,
  output : LayoutOutput,
) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.cache.store(input, output)
    None => abort_dangling_node(node)
  }
}

///|
/// `LayoutTree::cache_clear` layout helper.
#inline
pub fn LayoutTree::cache_clear(self : LayoutTree, node : NodeId) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.clear_cache()
    None => abort_dangling_node(node)
  }
}

///|
#inline
fn LayoutTree::cache_clear_final_only(self : LayoutTree, node : NodeId) -> Unit {
  match self.nodes[node.key()] {
    Some(n) => n.clear_final_cache()
    None => abort_dangling_node(node)
  }
}

///|
/// Child id as laid out (holders skipped) — taffy `TraversePartialTree::get_child_id`.
#inline
pub fn LayoutTree::get_child_id(
  self : LayoutTree,
  parent : NodeId,
  index : Int32,
) -> NodeId {
  let raw = match self.nodes[parent.key()] {
    Some(n) => n.children[index]
    None => abort_dangling_node(parent)
  }
  self.laid_out(raw)
}

///|
/// `LayoutTree::child_count` layout helper.
#inline
pub fn LayoutTree::child_count(self : LayoutTree, parent : NodeId) -> Int32 {
  match self.nodes[parent.key()] {
    Some(n) => n.children.length()
    None => abort_dangling_node(parent)
  }
}

///|
/// taffy `compute_hidden_layout` — zero this node and recurse hidden on children.
fn compute_hidden_layout(
  tree : LayoutTree,
  node : NodeId,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  tree.clear_hidden_node(node)
  tree.set_unrounded_layout(node, LayoutBox::with_order(0U))
  let n = tree.child_count(node)
  let mut i = 0
  while i < n {
    let child = tree.get_child_id(node, i)
    let _ = tree.compute_child_layout(child, LayoutInput::hidden(), measure)
    i = i + 1
  }
  LayoutOutput::hidden()
}

///|
/// Return `true` when a greedy-wrap text measurement of `measured_width`
/// taken under `constraint_width` (where `MaxContent` means unconstrained)
/// remains valid for `next_constraint` under unconstrained height:
/// `measured_width <= next_constraint <= constraint_width`.
pub fn monotonic_text_width_hit(
  measured_width~ : Double,
  constraint_width~ : AvailableSpace,
  next_constraint~ : AvailableSpace,
) -> Bool {
  if measured_width.is_nan() || measured_width < 0.0 {
    return false
  }
  match (constraint_width, next_constraint) {
    (MaxContent, Definite(next_w)) =>
      !next_w.is_nan() && next_w >= measured_width
    (Definite(prev_w), Definite(next_w)) =>
      !prev_w.is_nan() &&
      !next_w.is_nan() &&
      measured_width <= next_w &&
      next_w <= prev_w
    _ => false
  }
}

///|
const LEAF_CACHE_EPS : Double = 1.0e-4

///|
fn approx_f64_eq(a : Double, b : Double) -> Bool {
  a == b ||
  (a.is_nan() && b.is_nan()) ||
  (!a.is_nan() && !b.is_nan() && (a - b).abs() <= LEAF_CACHE_EPS)
}

///|
fn dim_depends_on_parent(d : Dimension) -> Bool {
  match d {
    Percent(_) | FitContentPercent(_) | Calc(_) => true
    _ => false
  }
}

///|
fn dim_depends_on_available(d : Dimension) -> Bool {
  match d {
    Auto | Length(_) => false
    _ => true
  }
}

///|
fn inset_edges_depend_on_parent(e : InsetEdges?) -> Bool {
  match e {
    None => false
    Some(ins) =>
      dim_depends_on_parent(ins.left) ||
      dim_depends_on_parent(ins.right) ||
      dim_depends_on_parent(ins.top) ||
      dim_depends_on_parent(ins.bottom)
  }
}

///|
fn leaf_depends_on_parent_width(style : LayoutStyle) -> Bool {
  dim_depends_on_parent(style.width) ||
  dim_depends_on_parent(style.min_width) ||
  dim_depends_on_parent(style.max_width) ||
  inset_edges_depend_on_parent(style.padding_dim) ||
  inset_edges_depend_on_parent(style.border_dim)
}

///|
fn leaf_depends_on_parent_height(style : LayoutStyle) -> Bool {
  dim_depends_on_parent(style.height) ||
  dim_depends_on_parent(style.min_height) ||
  dim_depends_on_parent(style.max_height)
}

///|
/// Reports whether a Flex / Block container's layout can read its parent's
/// size: only through `%` / `calc()` in its own sizes, padding, border,
/// margin, inset, gaps or flex-basis (children are laid out against this
/// box's own content box). Grid and Table containers count as dependent.
fn container_depends_on_parent(style : LayoutStyle) -> Bool {
  match style.display {
    Flex | Block => ()
    _ => return true
  }
  dim_depends_on_parent(style.width) ||
  dim_depends_on_parent(style.height) ||
  dim_depends_on_parent(style.min_width) ||
  dim_depends_on_parent(style.min_height) ||
  dim_depends_on_parent(style.max_width) ||
  dim_depends_on_parent(style.max_height) ||
  dim_depends_on_parent(style.flex_basis) ||
  dim_depends_on_parent(style.inset.left) ||
  dim_depends_on_parent(style.inset.right) ||
  dim_depends_on_parent(style.inset.top) ||
  dim_depends_on_parent(style.inset.bottom) ||
  inset_edges_depend_on_parent(style.padding_dim) ||
  inset_edges_depend_on_parent(style.border_dim) ||
  inset_edges_depend_on_parent(style.margin_dim) ||
  (style.row_gap_dim is Some(g) && dim_depends_on_parent(g)) ||
  (style.column_gap_dim is Some(g) && dim_depends_on_parent(g))
}

///|
fn leaf_width_is_simple(style : LayoutStyle) -> Bool {
  !dim_depends_on_available(style.width) &&
  !dim_depends_on_available(style.min_width) &&
  !dim_depends_on_available(style.max_width) &&
  !inset_edges_depend_on_parent(style.padding_dim) &&
  !inset_edges_depend_on_parent(style.border_dim)
}

///|
fn leaf_height_is_simple(style : LayoutStyle) -> Bool {
  !dim_depends_on_available(style.height) &&
  !dim_depends_on_available(style.min_height) &&
  !dim_depends_on_available(style.max_height)
}

///|
/// Whether `SizingMode::ContentSize` and `SizingMode::InherentSize` must
/// produce identical leaf measurements for `style`: no explicit
/// size/min/max in any axis (so inherent sizing resolves nothing the
/// content measurement would not), no intrinsic size, no aspect-ratio
/// transfer, and no parent-relative padding/border. Flex/grid containers
/// probe leaves with `ContentSize` and lay them out finally with
/// `InherentSize`; when this holds the probe answer is reusable verbatim.
fn leaf_sizing_mode_irrelevant(style : LayoutStyle) -> Bool {
  // `min_*` of `Length(0)` (the `LayoutStyle::default()` floor) clamps
  // nothing beyond the padding+border floor both modes already apply.
  let min_w_ok = match style.min_width {
    Auto => true
    Length(v) => v == 0.0
    _ => false
  }
  let min_h_ok = match style.min_height {
    Auto => true
    Length(v) => v == 0.0
    _ => false
  }
  style.width == Auto &&
  style.height == Auto &&
  min_w_ok &&
  min_h_ok &&
  style.max_width == Auto &&
  style.max_height == Auto &&
  style.aspect_ratio is None &&
  style.intrinsic_width is None &&
  style.intrinsic_height is None &&
  leaf_width_is_simple(style) &&
  leaf_height_is_simple(style) &&
  !inset_edges_depend_on_parent(style.padding_dim) &&
  !inset_edges_depend_on_parent(style.border_dim)
}

///|
/// Yoga-style single-axis leaf measurement reuse:
/// 1. `hasSameSpec` (within `LEAF_CACHE_EPS`)
/// 2. `sizeIsExactAndMatchesOldMeasuredSize` (`query_known == Some(k)` with `|k - measured| <= 1e-4`)
/// 3. `oldSizeIsMaxContentAndStillFits` (`MaxContent -> Definite(qa >= measured)`)
/// 4. `newSizeIsStricterAndStillValid` (`Definite(aa) -> Definite(measured <= qa <= aa)`)
/// 5. Optional vertical relaxation (`allow_unconstrained_relax`): when a horizontal
///    text leaf did not saturate a definite height cap (`measured < aa`), a taller
///    definite height (`qa >= measured`) or `MaxContent` yields the same layout.
fn leaf_axis_matches_yoga(
  asked_known : Double?,
  asked_avail : AvailableSpace,
  measured : Double,
  query_known : Double?,
  query_avail : AvailableSpace,
  allow_unconstrained_relax : Bool,
) -> Bool {
  if measured.is_nan() || measured < 0.0 {
    return false
  }
  // Rule 1: hasSameSpec
  match (asked_known, query_known) {
    (Some(ak), Some(qk)) => if approx_f64_eq(ak, qk) { return true }
    (None, None) =>
      match (asked_avail, query_avail) {
        (Definite(aa), Definite(qa)) => if approx_f64_eq(aa, qa) { return true }
        (MaxContent, MaxContent) | (MinContent, MinContent) => return true
        _ => ()
      }
    _ => ()
  }
  // Rule 2: sizeIsExactAndMatchesOldMeasuredSize
  match query_known {
    Some(qk) => if approx_f64_eq(qk, measured) { return true }
    None => ()
  }
  if !(asked_known is None) || !(query_known is None) {
    return false
  }
  // Rules 3 & 4: MaxContent -> Definite(>= measured) and Definite(aa) -> Definite([measured, aa])
  if monotonic_text_width_hit(
      measured_width=measured,
      constraint_width=asked_avail,
      next_constraint=query_avail,
    ) {
    return true
  }
  // Rule 5 (vertical axis of horizontal text): unconstrained definite height
  if allow_unconstrained_relax {
    match (asked_avail, query_avail) {
      (Definite(aa), MaxContent) =>
        !aa.is_nan() && measured + LEAF_CACHE_EPS < aa
      (Definite(aa), Definite(qa)) =>
        !aa.is_nan() &&
        !qa.is_nan() &&
        measured + LEAF_CACHE_EPS < aa &&
        qa >= measured
      _ => false
    }
  } else {
    false
  }
}

///|
/// Look up a reusable cached leaf measurement (including `first_baseline`) in `node.measured`:
/// - Tier 1 (all leaves): exact-input deduplication across `RunMode` and `RequestedAxis`,
///   ignoring `parent_width`/`parent_height` when style has no `%`/`Calc` dependency.
/// - Tier 2 (text leaves `ctx is Some(_)` without `aspect_ratio`): Yoga cross-mode and
///   monotonic width/height reuse (including under definite-height Flex containers).

///|
#inline
fn opt_f64_eq_opt_nan_safe(a : Double?, b : OptF64) -> Bool {
  match a {
    None => b.is_none()
    Some(x) => b.is_some() && f64_eq_nan_safe(x, b.0)
  }
}

///|
#inline
fn avail_eq_compact_nan_safe(a : AvailableSpace, b : CompactAvail) -> Bool {
  match a {
    Definite(x) => b.tag == 0 && f64_eq_nan_safe(x, b.val)
    MinContent => b.tag == 1
    MaxContent => b.tag == 2
  }
}

///|
#inline
fn leaf_axis_matches_yoga_fast(
  asked_known : Double?,
  asked_avail : AvailableSpace,
  measured : Double,
  query_known : OptF64,
  query_avail : CompactAvail,
  allow_unconstrained_relax : Bool,
) -> Bool {
  if measured.is_nan() || measured < 0.0 {
    return false
  }
  // Rule 1: hasSameSpec
  match asked_known {
    Some(ak) =>
      if query_known.is_some() && approx_f64_eq(ak, query_known.0) {
        return true
      }
    None =>
      if query_known.is_none() {
        match asked_avail {
          Definite(aa) =>
            if query_avail.tag == 0 && approx_f64_eq(aa, query_avail.val) {
              return true
            }
          MinContent => if query_avail.tag == 1 { return true }
          MaxContent => if query_avail.tag == 2 { return true }
        }
      }
  }
  // Rule 2: sizeIsExactAndMatchesOldMeasuredSize
  if query_known.is_some() && approx_f64_eq(query_known.0, measured) {
    return true
  }
  if !(asked_known is None) || query_known.is_some() {
    return false
  }
  // Rules 3 & 4: MaxContent -> Definite(>= measured) and Definite(aa) -> Definite([measured, aa])
  if query_avail.tag == 0 {
    let nw = query_avail.val
    if !nw.is_nan() {
      match asked_avail {
        MaxContent => if nw >= measured { return true }
        Definite(pw) =>
          if !pw.is_nan() && measured <= nw && nw <= pw {
            return true
          }
        MinContent => ()
      }
    }
  }
  // Rule 5 (vertical axis of horizontal text): unconstrained definite height
  if allow_unconstrained_relax {
    match asked_avail {
      Definite(aa) =>
        if !aa.is_nan() && measured + LEAF_CACHE_EPS < aa {
          if query_avail.tag == 2 {
            true
          } else if query_avail.tag == 0 {
            let qa = query_avail.val
            !qa.is_nan() && qa >= measured
          } else {
            false
          }
        } else {
          false
        }
      _ => false
    }
  } else {
    false
  }
}

///|
fn LayoutTree::find_leaf_measured_hit_fast(
  _self : LayoutTree,
  n : LayoutNode,
  style : LayoutStyle,
  sizing_mode : SizingMode,
  known_width : OptF64,
  known_height : OptF64,
  parent_width : OptF64,
  parent_height : OptF64,
  avail_width : CompactAvail,
  avail_height : CompactAvail,
  collapsible_top : Bool,
  collapsible_bottom : Bool,
) -> LayoutOutput? {
  let measured = match n.measured {
    None => return None
    Some(m) => if m.is_empty() { return None } else { m }
  }
  let mode_irrelevant = node_leaf_sizing_irrelevant(n)
  let dep_pw = leaf_depends_on_parent_width(style)
  let dep_ph = leaf_depends_on_parent_height(style)
  // Tier 1: exact-input deduplication across RunMode / RequestedAxis (and parent size when unused).
  for pair in measured {
    let (asked, out) = pair
    if (asked.sizing_mode == sizing_mode || mode_irrelevant) &&
      asked.collapsible_top == collapsible_top &&
      asked.collapsible_bottom == collapsible_bottom &&
      opt_f64_eq_opt_nan_safe(asked.known_width, known_width) &&
      opt_f64_eq_opt_nan_safe(asked.known_height, known_height) &&
      avail_eq_compact_nan_safe(asked.available.width, avail_width) &&
      avail_eq_compact_nan_safe(asked.available.height, avail_height) &&
      (!dep_pw || opt_f64_eq_opt_nan_safe(asked.parent_width, parent_width)) &&
      (!dep_ph || opt_f64_eq_opt_nan_safe(asked.parent_height, parent_height)) {
      return Some(out)
    }
  }
  // Tier 2: Yoga cross-mode + monotonic reuse for text leaves without aspect-ratio transfer.
  if !(n.context is Some(_)) || !(style.aspect_ratio is None) {
    return None
  }
  let simple_w = leaf_width_is_simple(style)
  let simple_h = leaf_height_is_simple(style)
  let horiz_text = style.writing_mode.is_horizontal()
  for pair in measured {
    let (asked, out) = pair
    if (asked.sizing_mode != sizing_mode && !mode_irrelevant) ||
      asked.collapsible_top != collapsible_top ||
      asked.collapsible_bottom != collapsible_bottom {
      continue
    }
    let w_ok = if simple_w {
      leaf_axis_matches_yoga_fast(
        asked.known_width,
        asked.available.width,
        out.width,
        known_width,
        avail_width,
        false,
      )
    } else {
      opt_f64_eq_opt_nan_safe(asked.parent_width, parent_width) &&
      opt_f64_eq_opt_nan_safe(asked.known_width, known_width) &&
      avail_eq_compact_nan_safe(asked.available.width, avail_width)
    }
    if !w_ok {
      continue
    }
    let h_ok = if simple_h {
      leaf_axis_matches_yoga_fast(
        asked.known_height,
        asked.available.height,
        out.height,
        known_height,
        avail_height,
        horiz_text,
      )
    } else {
      opt_f64_eq_opt_nan_safe(asked.parent_height, parent_height) &&
      opt_f64_eq_opt_nan_safe(asked.known_height, known_height) &&
      avail_eq_compact_nan_safe(asked.available.height, avail_height)
    }
    if h_ok {
      return Some(out)
    }
  }
  None
}

///|
fn LayoutTree::find_leaf_measured_hit(
  self : LayoutTree,
  node : NodeId,
  style : LayoutStyle,
  ctx : LeafContext?,
  input : LayoutInput,
) -> LayoutOutput? {
  let (measured, mode_irrelevant) = match self.nodes[node.key()] {
    Some(n) =>
      match n.measured {
        None => return None
        Some(m) =>
          if m.is_empty() {
            return None
          } else {
            (m, node_leaf_sizing_irrelevant(n))
          }
      }
    None => abort(dangling_node_msg(node))
  }
  let dep_pw = leaf_depends_on_parent_width(style)
  let dep_ph = leaf_depends_on_parent_height(style)
  // Tier 1: exact-input deduplication across RunMode / RequestedAxis (and parent size when unused).
  for pair in measured {
    let (asked, out) = pair
    if (asked.sizing_mode == input.sizing_mode || mode_irrelevant) &&
      asked.collapsible_top == input.collapsible_top &&
      asked.collapsible_bottom == input.collapsible_bottom &&
      opt_f64_eq_nan_safe(asked.known_width, input.known_width) &&
      opt_f64_eq_nan_safe(asked.known_height, input.known_height) &&
      avail_eq_nan_safe(asked.available.width, input.available.width) &&
      avail_eq_nan_safe(asked.available.height, input.available.height) &&
      (!dep_pw || opt_f64_eq_nan_safe(asked.parent_width, input.parent_width)) &&
      (!dep_ph || opt_f64_eq_nan_safe(asked.parent_height, input.parent_height)) {
      return Some(out)
    }
  }
  // Tier 2: Yoga cross-mode + monotonic reuse for text leaves without aspect-ratio transfer.
  if !(ctx is Some(_)) || !(style.aspect_ratio is None) {
    return None
  }
  let simple_w = leaf_width_is_simple(style)
  let simple_h = leaf_height_is_simple(style)
  let horiz_text = style.writing_mode.is_horizontal()
  for pair in measured {
    let (asked, out) = pair
    if (asked.sizing_mode != input.sizing_mode && !mode_irrelevant) ||
      asked.collapsible_top != input.collapsible_top ||
      asked.collapsible_bottom != input.collapsible_bottom {
      continue
    }
    let w_ok = if simple_w {
      leaf_axis_matches_yoga(
        asked.known_width,
        asked.available.width,
        out.width,
        input.known_width,
        input.available.width,
        false,
      )
    } else {
      opt_f64_eq_nan_safe(asked.parent_width, input.parent_width) &&
      opt_f64_eq_nan_safe(asked.known_width, input.known_width) &&
      avail_eq_nan_safe(asked.available.width, input.available.width)
    }
    if !w_ok {
      continue
    }
    let h_ok = if simple_h {
      leaf_axis_matches_yoga(
        asked.known_height,
        asked.available.height,
        out.height,
        input.known_height,
        input.available.height,
        horiz_text,
      )
    } else {
      opt_f64_eq_nan_safe(asked.parent_height, input.parent_height) &&
      opt_f64_eq_nan_safe(asked.known_height, input.known_height) &&
      avail_eq_nan_safe(asked.available.height, input.available.height)
    }
    if h_ok {
      return Some(out)
    }
  }
  None
}

///|
fn compute_leaf_layout_node(
  tree : LayoutTree,
  node : NodeId,
  style : LayoutStyle,
  eff_inputs : LayoutInput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  let ctx = tree.get_node_context(node)
  match tree.find_leaf_measured_hit(node, style, ctx, eff_inputs) {
    Some(hit) => return hit
    None => ()
  }
  let out = measure(eff_inputs, node, ctx, style)
  tree.record_measured(node, eff_inputs, out)
  out
}

///|
fn dispatch_full_container(
  tree : LayoutTree,
  node : NodeId,
  style : LayoutStyle,
  has_children : Bool,
  eff_inputs : LayoutInput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  match (style.display, has_children) {
    (DisplayNone, _) => compute_hidden_layout(tree, node, measure)
    (Block, true)
    | (FlowRoot, true)
    | (TableCell, true)
    | (TableCaption, true)
    | (TableHeaderGroup, true)
    | (TableRowGroup, true)
    | (TableFooterGroup, true) =>
      compute_block_layout(tree, node, eff_inputs, measure)
    (Flex, true) => compute_flexbox_layout(tree, node, eff_inputs, measure)
    (Grid, true) =>
      compute_grid_layout_with_measure(tree, node, eff_inputs, measure)
    (Table, _) => compute_table_layout(tree, node, eff_inputs, measure)
    (TableRow, true) =>
      compute_table_row_layout(tree, node, eff_inputs, measure)
    // table-column / colgroup: no principal box (width consumed by table_compute).
    (TableColumn, _) => compute_hidden_layout(tree, node, measure)
    (TableColumnGroup, _) => compute_hidden_layout(tree, node, measure)
    (_, false) =>
      compute_leaf_layout_node(tree, node, style, eff_inputs, measure)
  }
}

///|
/// Taffy `compute_oof_layout` claim pass delegating to `compute_oof_layout_full`.
fn compute_oof_layout_stub(
  tree : LayoutTree,
  node : NodeId,
  output : LayoutOutput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  compute_oof_layout_full(tree, node, output, measure)
}

///|
/// Synthesized first baseline of a flex container: bottom margin edge of its
/// first in-flow item, relative to the container's border box. `None` when
/// the container has no in-flow item.
fn synthesized_first_baseline(
  tree : LayoutTree,
  node : NodeId,
  outer_width : Double,
) -> Double? {
  let n = tree.child_count(node)
  let mut i = 0
  while i < n {
    let child = tree.get_child_id(node, i)
    let cs = tree.style(child)
    if cs.display == DisplayNone ||
      cs.position.is_out_of_flow() ||
      cs.css_float != FloatNone {
      i = i + 1
      continue
    }
    let cbox = tree.unrounded_layout(child)
    let mb = if cs.margin_auto.bottom {
      0.0
    } else {
      resolve_style_margin(cs, Some(outer_width), tree.calc_resolver).bottom
    }
    return Some(cbox.y + cbox.height + mb)
  }
  None
}

///|
#inline
fn make_layout_input_from_fast(
  run_mode : RunMode,
  sizing_mode : SizingMode,
  axis : RequestedAxis,
  known_width : OptF64,
  known_height : OptF64,
  parent_width : OptF64,
  parent_height : OptF64,
  avail_width : CompactAvail,
  avail_height : CompactAvail,
  collapsible_top : Bool,
  collapsible_bottom : Bool,
) -> LayoutInput {
  {
    run_mode,
    sizing_mode,
    axis,
    available: {
      width: compact_to_avail(avail_width),
      height: compact_to_avail(avail_height),
    },
    known_width: known_width.to_opt(),
    known_height: known_height.to_opt(),
    parent_width: parent_width.to_opt(),
    parent_height: parent_height.to_opt(),
    collapsible_top,
    collapsible_bottom,
  }
}

///|
fn LayoutTree::compute_child_layout_miss(
  self : LayoutTree,
  node : NodeId,
  n : LayoutNode,
  inputs : LayoutInput,
  mode : UInt32,
  kd_key : UInt64,
  parent_key : UInt64,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  if inputs.run_mode == PerformLayout {
    self.compute_count += 1
  }
  let prev_calc = active_calc_resolver.val
  let swap_calc = !physical_equal(prev_calc, self.calc_resolver)
  if swap_calc {
    active_calc_resolver.val = self.calc_resolver
  }
  defer (if swap_calc { active_calc_resolver.val = prev_calc })
  let style = n.style
  let has_children = n.children.length() > 0
  let mut eff_inputs = inputs
  if has_children && (style.contain.size || style.contain.inline_size) {
    let pw = OptF64::from_opt(inputs.parent_width).or_else(
      avail_definite_opt(inputs.available.width),
    )
    let pb = resolve_padding_border_axes_opt(style, pw, self.calc_resolver)
    let pb_w = pb.a
    let pb_h = pb.b
    let kw = if (style.contain.size || style.contain.inline_size) &&
      inputs.known_width is None &&
      style.width == Auto {
      Some(pb_w)
    } else {
      inputs.known_width
    }
    let kh = if style.contain.size &&
      inputs.known_height is None &&
      style.height == Auto {
      Some(pb_h)
    } else {
      inputs.known_height
    }
    eff_inputs = { ..inputs, known_width: kw, known_height: kh, }
  }
  let output = dispatch_full_container(
    self, node, style, has_children, eff_inputs, measure,
  )
  // A flex container whose items report no baseline synthesizes its first
  // baseline from the bottom margin edge of its first in-flow item (CSS
  // Flexbox §8.5: the container's baseline is generated from its first item,
  // synthesizing that item's baseline from its bottom margin edge). Block
  // containers deliberately keep taffy's `None` here (their parent flex
  // falls back to the block's own height). Skipped when containment
  // suppresses the baseline (handled just below).
  let output = if output.first_baseline is None &&
    !style.contain.suppresses_baseline() &&
    inputs.run_mode == PerformLayout &&
    has_children &&
    style.display == Flex {
    match synthesized_first_baseline(self, node, output.width) {
      Some(b) => { ..output, first_baseline: Some(b), }
      None => output
    }
  } else {
    output
  }
  let output = if style.contain.suppresses_baseline() {
    { ..output, first_baseline: None, }
  } else {
    output
  }
  let output = if inputs.run_mode == PerformLayout &&
    (!output.oof_candidates.is_empty() || self.has_hoisted(node)) {
    compute_oof_layout_stub(self, node, output, measure)
  } else {
    output
  }
  // Non-Grid ComputeSize always computes both width and height (plus first_baseline),
  // so storing under `RequestedAxis::Both` lets Horizontal/Vertical/Both probes share slots.
  let store_parent_key = if inputs.run_mode == ComputeSize &&
    inputs.axis != Both &&
    !(has_children && style.display == Grid) {
    cache_parent_key_with_both(parent_key)
  } else {
    parent_key
  }
  n.cache.store_keys(inputs.run_mode, mode, kd_key, store_parent_key, output)
  if inputs.run_mode == PerformLayout {
    n.last = Some((inputs, output))
    n.cache.measure_modes = n.cache.measure_modes | NODE_FLAG_LAST_SYNCED
    // Write a simple unrounded box for leaves / stubs so callers can read frames.
    if !has_children ||
      (
        style.display != Flex &&
        style.display != Grid &&
        style.display != DisplayNone
      ) {
      let stub_clip : ClipRect? = if layout_style_clips(style) {
        Some({ x: 0.0, y: 0.0, w: output.width, h: output.height, })
      } else {
        None
      }
      let (stub_gx, stub_gy) = style_scrollbar_gutter(style)
      self.set_unrounded_layout(node, {
        order: 0U,
        z_index: style.z_index,
        x: 0.0,
        y: 0.0,
        width: output.width,
        height: output.height,
        content_width: content_axis_for_box(
          output.content_width,
          output.width,
          style.border.horizontal(),
          stub_gx,
        ),
        content_height: content_axis_for_box(
          output.content_height,
          output.height,
          style.border.vertical(),
          stub_gy,
        ),
        clip: stub_clip,
      })
    }
  }
  output
}

///|
/// Central child layout dispatch (taffy `View::compute_child_layout` + cache).
/// Supports all CSS display modes (Flex, Grid, Block, Table).
pub fn LayoutTree::compute_child_layout(
  self : LayoutTree,
  node : NodeId,
  inputs : LayoutInput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  if inputs.run_mode == PerformHiddenLayout {
    return compute_hidden_layout(self, node, measure)
  }
  let n = self.require(node)
  let drops_parent = (
      !(inputs.parent_width is None) || !(inputs.parent_height is None)
    ) &&
    n.children.length() > 0 &&
    !node_style_depends_on_parent(n)
  let mode = cache_mode_bits(inputs)
  let kd_key = cache_kd_key(inputs)
  let parent_key = if drops_parent {
    cache_parent_key_dropped(inputs)
  } else {
    cache_parent_key(inputs)
  }
  match n.cache.get_keys(inputs.run_mode, mode, kd_key, parent_key) {
    Some(hit) => {
      if inputs.run_mode == PerformLayout {
        self.set_last_if_changed(node, inputs, hit)
      }
      return hit
    }
    None => ()
  }
  self.compute_child_layout_miss(
    node, n, inputs, mode, kd_key, parent_key, measure,
  )
}

///|
#inline(never)
fn LayoutTree::measure_leaf_size_fast(
  self : LayoutTree,
  node : NodeId,
  n : LayoutNode,
  style : LayoutStyle,
  sizing_mode : SizingMode,
  axis : RequestedAxis,
  known_width : OptF64,
  known_height : OptF64,
  parent_width : OptF64,
  parent_height : OptF64,
  avail_width : CompactAvail,
  avail_height : CompactAvail,
  collapsible_top : Bool,
  collapsible_bottom : Bool,
  mode : UInt32,
  kd_key : UInt64,
  parent_key : UInt64,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> MeasureSize {
  let leaf_out = match n.measured {
    Some(_) =>
      match
        self.find_leaf_measured_hit_fast(
          n, style, sizing_mode, known_width, known_height, parent_width, parent_height,
          avail_width, avail_height, collapsible_top, collapsible_bottom,
        ) {
        Some(hit) => hit
        None => {
          let inputs = make_layout_input_from_fast(
            ComputeSize,
            sizing_mode,
            axis,
            known_width,
            known_height,
            parent_width,
            parent_height,
            avail_width,
            avail_height,
            collapsible_top,
            collapsible_bottom,
          )
          let prev_calc = active_calc_resolver.val
          let swap_calc = !physical_equal(prev_calc, self.calc_resolver)
          if swap_calc {
            active_calc_resolver.val = self.calc_resolver
          }
          let out = measure(inputs, node, n.context, style)
          if swap_calc {
            active_calc_resolver.val = prev_calc
          }
          self.record_measured(node, inputs, out)
          out
        }
      }
    None => {
      let inputs = make_layout_input_from_fast(
        ComputeSize,
        sizing_mode,
        axis,
        known_width,
        known_height,
        parent_width,
        parent_height,
        avail_width,
        avail_height,
        collapsible_top,
        collapsible_bottom,
      )
      let prev_calc = active_calc_resolver.val
      let swap_calc = !physical_equal(prev_calc, self.calc_resolver)
      if swap_calc {
        active_calc_resolver.val = self.calc_resolver
      }
      let out = measure(inputs, node, n.context, style)
      if swap_calc {
        active_calc_resolver.val = prev_calc
      }
      self.record_measured(node, inputs, out)
      out
    }
  }
  let bl_opt = if style.contain.suppresses_baseline() {
    OptF64::none()
  } else {
    OptF64::from_opt(leaf_out.first_baseline)
  }
  if !leaf_out.margins_can_collapse_through &&
    leaf_out.top_margin_pos == 0.0 &&
    leaf_out.top_margin_neg == 0.0 &&
    leaf_out.bottom_margin_pos == 0.0 &&
    leaf_out.bottom_margin_neg == 0.0 {
    let store_parent_key = if axis != Both {
      cache_parent_key_with_both(parent_key)
    } else {
      parent_key
    }
    n.cache.store_measure_scalars(
      mode,
      kd_key,
      store_parent_key,
      leaf_out.width,
      leaf_out.height,
      bl_opt,
    )
  }
  { width: leaf_out.width, height: leaf_out.height, baseline: bl_opt.0, }
}

///|
/// Zero-alloc `ComputeSize` child measurement taking bare scalars (`OptF64`,
/// `CompactAvail`) so cache hits never box `LayoutInput` or `LayoutOutput`.
fn LayoutTree::measure_child_size_fast(
  self : LayoutTree,
  node : NodeId,
  sizing_mode : SizingMode,
  axis : RequestedAxis,
  known_width : OptF64,
  known_height : OptF64,
  parent_width : OptF64,
  parent_height : OptF64,
  avail_width : CompactAvail,
  avail_height : CompactAvail,
  collapsible_top : Bool,
  collapsible_bottom : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> MeasureSize {
  let n = self.require(node)
  let drops_parent = (parent_width.is_some() || parent_height.is_some()) &&
    n.children.length() > 0 &&
    !node_style_depends_on_parent(n)
  let mode = cache_mode_bits_fast(
    sizing_mode, collapsible_top, collapsible_bottom,
  )
  let kd_key = cache_kd_key_fast(
    known_width, known_height, avail_width, avail_height,
  )
  let parent_key = if drops_parent {
    cache_parent_key_dropped_fast(axis)
  } else {
    cache_parent_key_fast(parent_width, parent_height, axis)
  }
  let hit = n.cache.get_measure_keys(mode, kd_key, parent_key)
  if hit.is_hit() {
    return hit
  }
  let style = n.style
  let has_children = n.children.length() > 0
  if has_children && (style.display == Flex || style.display == Grid) {
    let prev_calc = active_calc_resolver.val
    let swap_calc = !physical_equal(prev_calc, self.calc_resolver)
    if swap_calc {
      active_calc_resolver.val = self.calc_resolver
    }
    let mut eff_kw = known_width
    let mut eff_kh = known_height
    if style.contain.size || style.contain.inline_size {
      let pw = parent_width.or_else(avail_width.definite_opt())
      let pb = resolve_padding_border_axes_opt(style, pw, self.calc_resolver)
      if (style.contain.size || style.contain.inline_size) &&
        eff_kw.is_none() &&
        style.width == Auto {
        eff_kw = OptF64::some(pb.a)
      }
      if style.contain.size && eff_kh.is_none() && style.height == Auto {
        eff_kh = OptF64::some(pb.b)
      }
    }
    let raw_res = if style.display == Flex {
      compute_flexbox_size_fast(
        self, node, sizing_mode, eff_kw, eff_kh, parent_width, parent_height, avail_width,
        avail_height, measure,
      )
    } else {
      compute_grid_size_fast(
        self, node, sizing_mode, axis, eff_kw, eff_kh, parent_width, parent_height,
        avail_width, avail_height, measure,
      )
    }
    if swap_calc {
      active_calc_resolver.val = prev_calc
    }
    let bl_opt = if style.contain.suppresses_baseline() {
      OptF64::none()
    } else {
      OptF64(raw_res.baseline)
    }
    let store_parent_key = if axis != Both && style.display != Grid {
      cache_parent_key_with_both(parent_key)
    } else {
      parent_key
    }
    n.cache.store_measure_scalars(
      mode,
      kd_key,
      store_parent_key,
      raw_res.width,
      raw_res.height,
      bl_opt,
    )
    return { width: raw_res.width, height: raw_res.height, baseline: bl_opt.0, }
  }
  if !has_children &&
    n.measured is Some(_) &&
    style.display != DisplayNone &&
    style.display != Table &&
    style.display != TableColumn &&
    style.display != TableColumnGroup &&
    !(style.contain.size || style.contain.inline_size) {
    return self.measure_leaf_size_fast(
      node, n, style, sizing_mode, axis, known_width, known_height, parent_width,
      parent_height, avail_width, avail_height, collapsible_top, collapsible_bottom,
      mode, kd_key, parent_key, measure,
    )
  }
  let inputs = make_layout_input_from_fast(
    ComputeSize,
    sizing_mode,
    axis,
    known_width,
    known_height,
    parent_width,
    parent_height,
    avail_width,
    avail_height,
    collapsible_top,
    collapsible_bottom,
  )
  MeasureSize::from_output(
    self.compute_child_layout_miss(
      node, n, inputs, mode, kd_key, parent_key, measure,
    ),
  )
}

///|
#inline
fn opt_f64_matches_opt(a : Double?, b : OptF64) -> Bool {
  match a {
    Some(av) => b.is_some() && (av == b.0 || (av.is_nan() && b.0.is_nan()))
    None => b.is_none()
  }
}

///|
#inline
fn avail_matches_compact(a : AvailableSpace, b : CompactAvail) -> Bool {
  match a {
    Definite(v) => b.tag == 0 && (v == b.val || (v.is_nan() && b.val.is_nan()))
    MinContent => b.tag == 1
    MaxContent => b.tag == 2
  }
}

///|
#inline
fn layout_input_matches_fast(
  li : LayoutInput,
  run_mode : RunMode,
  sizing_mode : SizingMode,
  axis : RequestedAxis,
  known_width : OptF64,
  known_height : OptF64,
  parent_width : OptF64,
  parent_height : OptF64,
  avail_width : CompactAvail,
  avail_height : CompactAvail,
  collapsible_top : Bool,
  collapsible_bottom : Bool,
) -> Bool {
  li.run_mode == run_mode &&
  li.sizing_mode == sizing_mode &&
  li.axis == axis &&
  li.collapsible_top == collapsible_top &&
  li.collapsible_bottom == collapsible_bottom &&
  opt_f64_matches_opt(li.known_width, known_width) &&
  opt_f64_matches_opt(li.known_height, known_height) &&
  opt_f64_matches_opt(li.parent_width, parent_width) &&
  opt_f64_matches_opt(li.parent_height, parent_height) &&
  avail_matches_compact(li.available.width, avail_width) &&
  avail_matches_compact(li.available.height, avail_height)
}

///|
/// Zero-alloc `PerformLayout` / generic child dispatch taking bare scalars
/// so `PerformLayout` cache hits with `NODE_FLAG_LAST_SYNCED` allocate 0 bytes.
fn LayoutTree::compute_child_layout_fast(
  self : LayoutTree,
  node : NodeId,
  run_mode : RunMode,
  sizing_mode : SizingMode,
  axis : RequestedAxis,
  known_width : OptF64,
  known_height : OptF64,
  parent_width : OptF64,
  parent_height : OptF64,
  avail_width : CompactAvail,
  avail_height : CompactAvail,
  collapsible_top : Bool,
  collapsible_bottom : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  if run_mode == PerformHiddenLayout {
    return compute_hidden_layout(self, node, measure)
  }
  let n = self.require(node)
  let drops_parent = (parent_width.is_some() || parent_height.is_some()) &&
    n.children.length() > 0 &&
    !node_style_depends_on_parent(n)
  let mode = cache_mode_bits_fast(
    sizing_mode, collapsible_top, collapsible_bottom,
  )
  let kd_key = cache_kd_key_fast(
    known_width, known_height, avail_width, avail_height,
  )
  let parent_key = if drops_parent {
    cache_parent_key_dropped_fast(axis)
  } else {
    cache_parent_key_fast(parent_width, parent_height, axis)
  }
  match n.cache.get_keys(run_mode, mode, kd_key, parent_key) {
    Some(hit) => {
      if run_mode == PerformLayout {
        let needs_sync = if (n.cache.measure_modes & NODE_FLAG_LAST_SYNCED) ==
          0U {
          true
        } else if drops_parent ||
          known_width.is_some() ||
          known_height.is_some() {
          match n.last {
            Some((li, lo)) =>
              !(physical_equal(lo, hit) &&
              layout_input_matches_fast(
                li, run_mode, sizing_mode, axis, known_width, known_height, parent_width,
                parent_height, avail_width, avail_height, collapsible_top, collapsible_bottom,
              ))
            None => true
          }
        } else {
          false
        }
        if needs_sync {
          let inputs = make_layout_input_from_fast(
            run_mode, sizing_mode, axis, known_width, known_height, parent_width,
            parent_height, avail_width, avail_height, collapsible_top, collapsible_bottom,
          )
          self.set_last_if_changed(node, inputs, hit)
        }
      }
      return hit
    }
    None => ()
  }
  let inputs = make_layout_input_from_fast(
    run_mode, sizing_mode, axis, known_width, known_height, parent_width, parent_height,
    avail_width, avail_height, collapsible_top, collapsible_bottom,
  )
  self.compute_child_layout_miss(
    node, n, inputs, mode, kd_key, parent_key, measure,
  )
}

///|
fn clips_both_axes(style : LayoutStyle) -> Bool {
  style.overflow_x != Visible && style.overflow_y != Visible
}

///|
fn same_clipped_margins(a : LayoutOutput, b : LayoutOutput) -> Bool {
  a.top_margin_pos == b.top_margin_pos &&
  a.top_margin_neg == b.top_margin_neg &&
  a.bottom_margin_pos == b.bottom_margin_pos &&
  a.bottom_margin_neg == b.bottom_margin_neg &&
  a.margins_can_collapse_through == b.margins_can_collapse_through
}

///|
fn LayoutTree::has_baseline_ancestor(self : LayoutTree, node : NodeId) -> Bool {
  let mut child = node
  let mut at = self.parent(node)
  while at is Some(cur) {
    let ps = self.style(cur)
    if ps.align_items.is_baseline() {
      return true
    }
    match self.style(child).align_self {
      Some(a) if a.is_baseline() => return true
      _ => ()
    }
    child = cur
    at = self.parent(cur)
  }
  false
}

///|
fn LayoutTree::has_hidden_ancestor(self : LayoutTree, node : NodeId) -> Bool {
  let mut at = self.parent(node)
  while at is Some(cur) {
    if self.style(cur).display == DisplayNone {
      return true
    }
    at = self.parent(cur)
  }
  false
}

///|
fn LayoutTree::all_ancestors_dirty_up_to(
  self : LayoutTree,
  node : NodeId,
  root : NodeId,
) -> Bool {
  if node == root {
    return true
  }
  let mut at = self.parent(node)
  while at is Some(cur) {
    if !self.dirty(cur) {
      return false
    }
    if cur == root {
      return true
    }
    at = self.parent(cur)
  }
  false
}

///|
fn LayoutTree::relayout_boundaries_inner(
  self : LayoutTree,
  root_filter : NodeId?,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Array[UInt32] {
  let relaid : Array[UInt32] = []
  if self.dirty_boundaries.is_empty() {
    return relaid
  }
  let mut deferred : Array[NodeId] = empty_node_id_arr
  for ;; {
    match self.dirty_boundaries.pop() {
      None => break
      Some(node) => {
        match root_filter {
          Some(r) =>
            if !self.in_tree(node, r) {
              if deferred.is_empty() {
                deferred = [node]
              } else {
                deferred.push(node)
              }
              continue
            }
          None => ()
        }
        self.set_queued(node, false)
        if !self.dirty(node) {
          continue
        }
        match root_filter {
          Some(r) => if self.all_ancestors_dirty_up_to(node, r) { continue }
          None => ()
        }
        if self.has_hidden_ancestor(node) {
          continue
        }
        let parent = self.parent(node)
        if !self.is_boundary(node) {
          match parent {
            Some(p) => self.mark_dirty(p)
            None => ()
          }
          continue
        }
        let last = self.get_last(node)
        match last {
          None =>
            abort("LayoutTree::relayout_boundaries: boundary without last")
          Some(pair) => {
            let (input, before) = pair
            // Child compute as a sub-root writes location 0,0; keep the
            // parent-relative frame when the boundary's output stands.
            let prev_box = self.unrounded_layout(node)
            let prev_overflow = self.overflow(node)
            let style = self.style(node)
            let (rel_gx, rel_gy) = style_scrollbar_gutter(style)
            let after = self.compute_child_layout(node, input, measure)
            let exact_equal = after == before
            let same_size = after.width == before.width &&
              after.height == before.height
            let same_baseline = after.first_baseline == before.first_baseline
            let baseline_relevant = !same_baseline &&
              self.has_baseline_ancestor(node)
            let same_margins = same_clipped_margins(after, before)
            let has_escaping_oof = !after.oof_candidates.is_empty() ||
              !before.oof_candidates.is_empty()
            let stands = @TaffyKernel.boundary_output_stands(
              exact_equal,
              clips_both_axes(style),
              same_size,
              baseline_relevant,
              same_baseline,
              same_margins,
              has_escaping_oof,
            )
            if stands {
              if clips_both_axes(style) && prev_overflow != self.overflow(node) {
                self.mark_stale(node)
              }
              self.set_unrounded_layout(node, {
                order: prev_box.order,
                z_index: prev_box.z_index,
                x: prev_box.x,
                y: prev_box.y,
                width: after.width,
                height: after.height,
                content_width: content_axis_for_box(
                  after.content_width,
                  after.width,
                  style.border.horizontal(),
                  rel_gx,
                ),
                content_height: content_axis_for_box(
                  after.content_height,
                  after.height,
                  style.border.vertical(),
                  rel_gy,
                ),
                clip: prev_box.clip,
              })
              match self.get_tag(node) {
                Some(tag) => relaid.push(tag)
                None => ()
              }
            } else {
              if self.get_node_context(node) is Some(_) {
                self.set_boundary_backoff(node, TEXT_BOUNDARY_BACKOFF)
              }
              match parent {
                Some(p) => self.mark_dirty(p)
                None => ()
              }
            }
          }
        }
      }
    }
  }
  if !deferred.is_empty() {
    for b in deferred {
      self.dirty_boundaries.push(b)
    }
  }
  relaid
}

///|
/// Relayout dirty boundaries with frozen last inputs; return tags that stood.
pub fn LayoutTree::relayout_boundaries(
  self : LayoutTree,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Array[UInt32] {
  self.relayout_boundaries_inner(None, measure)
}

///|
/// Root layout entry (taffy `compute_layout_with_measure` / `compute_root_layout`).
/// Automatically drains pending dirty relayout boundaries belonging to `root`
/// before resolving `root` so incremental edits inside fixed/inset boundaries
/// are never skipped when callers do not call `relayout_boundaries` manually.
/// Supports full CSS display dispatch (Flex, Grid, Block, Table).
pub fn LayoutTree::compute_layout_with_measure(
  self : LayoutTree,
  root : NodeId,
  available : SizeSpace,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  if !self.dirty_boundaries.is_empty() {
    ignore(self.relayout_boundaries_inner(Some(root), measure))
  }
  let root_style = self.style(root)
  let icb_w = flex_available_definite(available.width)
  let icb_h = flex_available_definite(available.height)
  let is_rtl_root = root_style.writing_direction.is_rtl()
  // Taffy `compute_root_layout`: an out-of-flow root with a definite ICB in
  // both axes is laid out by the OOF routine against the ICB.
  if root_style.position.is_out_of_flow() {
    match (icb_w, icb_h) {
      (Some(w), Some(h)) =>
        return layout_oof_root_icb(self, root, w, h, measure)
      _ => ()
    }
  }
  // The available space passed to the root excludes the root's margins.
  let root_margin = resolve_style_margin(root_style, icb_w, self.calc_resolver)
  let root_avail_w : Double? = match icb_w {
    Some(v) => {
      let r = v - root_margin.horizontal()
      Some(if r > 0.0 { r } else { 0.0 })
    }
    None => None
  }
  let root_avail_h : Double? = match icb_h {
    Some(v) => {
      let r = v - root_margin.vertical()
      Some(if r > 0.0 { r } else { 0.0 })
    }
    None => None
  }
  let root_available : SizeSpace = {
    width: match available.width {
      Definite(_) =>
        match root_avail_w {
          Some(v) => Definite(v)
          None => available.width
        }
      other => other
    },
    height: match available.height {
      Definite(_) =>
        match root_avail_h {
          Some(v) => Definite(v)
          None => available.height
        }
      other => other
    },
  }
  // Block roots stretch to the (margin-excluded) available width unless a
  // definite style/min-max size wins (taffy `compute_in_flow_root_layout`).
  let mut root_known_w : Double? = None
  let mut root_known_h : Double? = None
  if root_style.display == Block {
    let prev_calc = active_calc_resolver.val
    active_calc_resolver.val = self.calc_resolver
    let icb_w_opt = OptF64::from_opt(icb_w)
    let icb_h_opt = OptF64::from_opt(icb_h)
    let adj = resolve_box_sizing_adjustment_opt(
      root_style,
      icb_w_opt,
      self.calc_resolver,
    )
    let pb = resolve_padding_border_axes_opt(
      root_style,
      icb_w_opt,
      self.calc_resolver,
    )
    let styled = style_sized_axes_opt(root_style, icb_w_opt, icb_h_opt)
    let min_ar = size_apply_aspect_ratio_opt(
      flex_resolve_dim_opt(root_style.min_width, icb_w_opt),
      flex_resolve_dim_opt(root_style.min_height, icb_h_opt),
      root_style.aspect_ratio,
    )
    let max_ar = size_apply_aspect_ratio_opt(
      flex_resolve_dim_opt(root_style.max_width, icb_w_opt),
      flex_resolve_dim_opt(root_style.max_height, icb_h_opt),
      root_style.aspect_ratio,
    )
    active_calc_resolver.val = prev_calc
    let min_w = min_ar.a.add(adj.a)
    let min_h = min_ar.b.add(adj.b)
    let max_w = max_ar.a.add(adj.a)
    let max_h = max_ar.b.add(adj.b)
    let mm_w = if min_w.is_some() && max_w.is_some() && max_w.0 <= min_w.0 {
      min_w
    } else {
      OptF64::none()
    }
    let mm_h = if min_h.is_some() && max_h.is_some() && max_h.0 <= min_h.0 {
      min_h
    } else {
      OptF64::none()
    }
    let kw0 = mm_w.or_else(styled.a).or_else(OptF64::from_opt(root_avail_w))
    let kh0 = mm_h.or_else(styled.b)
    root_known_w = kw0.max_floor(pb.a).to_opt()
    root_known_h = kh0.max_floor(pb.b).to_opt()
  }
  let inputs : LayoutInput = {
    run_mode: PerformLayout,
    sizing_mode: InherentSize,
    axis: Both,
    available: root_available,
    known_width: root_known_w,
    known_height: root_known_h,
    parent_width: icb_w,
    parent_height: icb_h,
    collapsible_top: false,
    collapsible_bottom: false,
  }
  let output = self.compute_child_layout(root, inputs, measure)
  // If available is definite and container stub returned zeros, still seed
  // root unrounded from available so mount paths have a box.
  let output = match
    (available.width, available.height, output.width, output.height) {
    (Definite(w), Definite(h), 0.0, 0.0) =>
      // Do not reseed DisplayNone / hidden roots (taffy compute_hidden_layout).
      if self.child_count(root) > 0 {
        let root_style = self.style(root)
        if root_style.display != DisplayNone {
          let seeded = LayoutOutput::new(width=w, height=h)
          let root_clip : ClipRect? = if layout_style_clips(root_style) {
            Some({ x: 0.0, y: 0.0, w, h, })
          } else {
            None
          }
          self.set_unrounded_layout(root, {
            order: 0U,
            z_index: root_style.z_index,
            x: 0.0,
            y: 0.0,
            width: w,
            height: h,
            content_width: w,
            content_height: h,
            clip: root_clip,
          })
          self.set_last(root, Some((inputs, seeded)))
          seeded
        } else {
          output
        }
      } else {
        output
      }
    _ => output
  }
  // Taffy `compute_in_flow_root_layout`: the root's margin box is placed at
  // the ICB origin (RTL: margin-right edge at the ICB end); a relative root
  // is then offset by its insets resolved against the ICB.
  if root_style.display != DisplayNone &&
    (output.width > 0.0 || output.height > 0.0) {
    let cur = self.unrounded_layout(root)
    if cur.width > 0.0 || cur.height > 0.0 {
      let mut loc_x = if is_rtl_root {
        match icb_w {
          Some(v) => v - output.width - root_margin.right
          None => root_margin.left
        }
      } else {
        root_margin.left
      }
      let mut loc_y = root_margin.top
      if root_style.position == Relative {
        let inset = root_style.inset
        let left = inset_resolve(inset.left, icb_w)
        let right = inset_resolve(inset.right, icb_w)
        let top = inset_resolve(inset.top, icb_h)
        let bottom = inset_resolve(inset.bottom, icb_h)
        loc_x += if is_rtl_root {
          match right {
            Some(r) => 0.0 - r
            None =>
              match left {
                Some(l) => l
                None => 0.0
              }
          }
        } else {
          match left {
            Some(l) => l
            None =>
              match right {
                Some(r) => 0.0 - r
                None => 0.0
              }
          }
        }
        loc_y += match top {
          Some(t) => t
          None =>
            match bottom {
              Some(b) => 0.0 - b
              None => 0.0
            }
        }
      }
      self.set_unrounded_layout(root, { ..cur, x: loc_x, y: loc_y, })
    }
  }
  output
}

///|
/// Convenience: leaf measure from [`LeafContext`] text length × 8pt height 16 —
/// host should pass a real measurer. Bridges toward façade `measure_with`.
pub fn default_leaf_measure(
  input : LayoutInput,
  _node : NodeId,
  context : LeafContext?,
  style : LayoutStyle,
) -> LayoutOutput {
  let parent_w = flex_available_definite(input.available.width)
  let parent_h = flex_available_definite(input.available.height)
  // Replaced / aspect: prefer style+intrinsic+aspect when either axis resolves.
  let (sw, sh) = style_sized_axes(style, parent_w, parent_h)
  let (stub_w, stub_h) = style_content_size_stub(
    style,
    input.available.width,
    input.available.height,
  )
  let styled_w = match sw {
    Some(_) => sw
    None => stub_w
  }
  let styled_h = match sh {
    Some(_) => sh
    None => stub_h
  }
  match (styled_w, styled_h) {
    (Some(w), Some(h)) => return LayoutOutput::new(width=w, height=h)
    _ => ()
  }
  let (tw0, th0) = match (style.width, style.height) {
    (Length(w), Length(h)) => (w, h)
    (Length(w), _) => (w, 16.0)
    (_, Length(h)) => {
      let text_w = match context {
        Some(c) => c.text.length().to_double() * 8.0
        None => 0.0
      }
      (text_w, h)
    }
    (_, _) =>
      match context {
        Some(c) => (c.text.length().to_double() * 8.0, 16.0)
        None => (0.0, 0.0)
      }
  }
  let tw1 = match styled_w {
    Some(v) => v
    None => tw0
  }
  let th1 = match styled_h {
    Some(v) => v
    None => th0
  }
  let (tw, th) = size_apply_aspect_ratio(
    Some(tw1),
    Some(th1),
    style.aspect_ratio,
  )
  LayoutOutput::new(
    width=match tw {
      Some(v) => v
      None => tw1
    },
    height=match th {
      Some(v) => v
      None => th1
    },
  )
}
