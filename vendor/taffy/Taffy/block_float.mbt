/// - **Overlay**: c-procedural — Block formatting context helpers: `CollapsibleMarginSet` and multi-float `FloatBands` placement / clearance / BFC-slot search.

///|
/// Taffy `CollapsibleMarginSet` (`tree/layout.rs`): largest positive + most
/// negative adjoining margins; `resolve()` = `positive + negative`.
#valtype
priv struct CollapsibleMarginSet {
  positive : Double
  negative : Double
}

///|
fn CollapsibleMarginSet::zero() -> CollapsibleMarginSet {
  { positive: 0.0, negative: 0.0, }
}

///|
fn CollapsibleMarginSet::from_parts(
  positive : Double,
  negative : Double,
) -> CollapsibleMarginSet {
  { positive, negative, }
}

///|
fn CollapsibleMarginSet::collapse_with_margin(
  self : CollapsibleMarginSet,
  margin : Double,
) -> CollapsibleMarginSet {
  if margin >= 0.0 {
    let p = if margin > self.positive { margin } else { self.positive }
    { positive: p, negative: self.negative, }
  } else {
    let n = if margin < self.negative { margin } else { self.negative }
    { positive: self.positive, negative: n, }
  }
}

///|
fn CollapsibleMarginSet::collapse_with_set(
  self : CollapsibleMarginSet,
  other : CollapsibleMarginSet,
) -> CollapsibleMarginSet {
  let p = if other.positive > self.positive {
    other.positive
  } else {
    self.positive
  }
  let n = if other.negative < self.negative {
    other.negative
  } else {
    self.negative
  }
  { positive: p, negative: n, }
}

///|
fn CollapsibleMarginSet::resolve(self : CollapsibleMarginSet) -> Double {
  self.positive + self.negative
}

///|
/// One placed float rectangle (margin box) inside a BFC.
#unsafe_cycle_free
priv struct PlacedFloat {
  side : CssFloat
  top : Double
  bottom : Double
  left : Double
  right : Double
}

///|
/// Multi-float occupancy context for a Block Formatting Context (CSS2 §9.5.1).
#unsafe_cycle_free
priv struct FloatBands {
  content_left : Double
  content_right : Double
  floats : Array[PlacedFloat]
  mut ceiling : Double?
}

///|
fn FloatBands::new(content_left : Double, content_width : Double) -> FloatBands {
  {
    content_left,
    content_right: content_left + content_width,
    floats: [],
    ceiling: None,
  }
}

///|
fn FloatBands::has_floats(self : FloatBands) -> Bool {
  !self.floats.is_empty()
}

///|
/// Float-avoid edges `(left_edge, right_edge)` active over vertical range `[y0, y1)`.
/// When `y1 <= y0`, checks floats active at point `y0` (`top <= y0 < bottom`).
fn FloatBands::avoid_edges_range(
  self : FloatBands,
  y0 : Double,
  y1 : Double,
) -> (Double?, Double?) {
  let mut left_e : Double? = None
  let mut right_e : Double? = None
  for f in self.floats {
    let overlaps = if y1 > y0 {
      f.top < y1 && f.bottom > y0
    } else {
      f.top <= y0 && f.bottom > y0
    }
    if !overlaps {
      continue
    }
    match f.side {
      FloatLeft =>
        left_e = match left_e {
          Some(cur) => Some(if f.right > cur { f.right } else { cur })
          None => Some(f.right)
        }
      FloatRight =>
        right_e = match right_e {
          Some(cur) => Some(if f.left < cur { f.left } else { cur })
          None => Some(f.left)
        }
      FloatNone => ()
    }
  }
  (left_e, right_e)
}

///|
/// Float-avoid edges active at point `y`.
fn FloatBands::avoid_edges_at(
  self : FloatBands,
  y : Double,
) -> (Double?, Double?) {
  self.avoid_edges_range(y, y)
}

///|
/// Lowest bottom of all prior floats relevant to `clear`, clamped >= `min_y` and `ceiling`.
fn FloatBands::cleared_y(
  self : FloatBands,
  clear : Clear,
  min_y : Double,
  respect_ceiling~ : Bool = true,
) -> Double {
  let mut y = min_y
  if respect_ceiling {
    match self.ceiling {
      Some(c) => if c > y { y = c }
      None => ()
    }
  }
  match clear {
    ClearNone => y
    ClearLeft => {
      for f in self.floats {
        if f.side == FloatLeft && f.bottom > y {
          y = f.bottom
        }
      }
      y
    }
    ClearRight => {
      for f in self.floats {
        if f.side == FloatRight && f.bottom > y {
          y = f.bottom
        }
      }
      y
    }
    ClearBoth => {
      for f in self.floats {
        if f.bottom > y {
          y = f.bottom
        }
      }
      y
    }
  }
}

///|
/// Raw bottom of floats relevant to `clear` (upstream `cleared_threshold`),
/// or `None` when no float on the cleared side(s) has been placed.
fn FloatBands::clear_bottom(self : FloatBands, clear : Clear) -> Double? {
  let mut m : Double? = None
  for f in self.floats {
    let relevant = match clear {
      ClearNone => false
      ClearLeft => f.side == FloatLeft
      ClearRight => f.side == FloatRight
      ClearBoth => true
    }
    if relevant {
      m = match m {
        Some(cur) => Some(if f.bottom > cur { f.bottom } else { cur })
        None => Some(f.bottom)
      }
    }
  }
  m
}

///|
/// Record an already-placed float margin box (used for floats harvested
/// from same-BFC subtrees) and raise the float ceiling to its top.
fn FloatBands::add_placed(
  self : FloatBands,
  side : CssFloat,
  left : Double,
  top : Double,
  width : Double,
  height : Double,
) -> Unit {
  self.floats.push({
    side,
    top,
    bottom: top + height,
    left,
    right: left + width,
  })
  self.ceiling = Some(
    match self.ceiling {
      Some(c) => if top > c { top } else { c }
      None => top
    },
  )
}

///|
/// Lowest bottom across all placed floats (for BFC auto-height enclosure).
fn FloatBands::max_bottom(self : FloatBands) -> Double {
  let mut m = 0.0
  for f in self.floats {
    if f.bottom > m {
      m = f.bottom
    }
  }
  m
}

///|
/// Place a floated box (CSS2 §9.5.1 rules 1–9).
/// `margin_box_w` / `margin_box_h` include the float's margins.
/// Returns `(margin_box_left, margin_box_top)` in container coordinates.
fn FloatBands::place_float(
  self : FloatBands,
  direction : CssFloat,
  clear : Clear,
  margin_box_w : Double,
  margin_box_h : Double,
  min_y : Double,
) -> (Double, Double) {
  let eps = 0.001
  let mut y = self.cleared_y(clear, min_y, respect_ceiling=true)
  let eff_h = if margin_box_h > 0.0 { margin_box_h } else { 0.0 }
  for ;; {
    let (le, re) = self.avoid_edges_range(y, y + eff_h)
    let has_left = le is Some(_)
    let has_right = re is Some(_)
    let left_bound = match le {
      Some(e) => if e > self.content_left { e } else { self.content_left }
      None => self.content_left
    }
    let right_bound = match re {
      Some(e) => if e < self.content_right { e } else { self.content_right }
      None => self.content_right
    }
    let fits = match direction {
      FloatLeft => {
        let fits_opp = !has_right ||
          left_bound + margin_box_w <= right_bound + eps
        let fits_cb = !has_left ||
          left_bound + margin_box_w <= self.content_right + eps
        fits_opp && fits_cb
      }
      FloatRight => {
        let fits_opp = !has_left ||
          right_bound - margin_box_w >= left_bound - eps
        let fits_cb = !has_right ||
          right_bound - margin_box_w >= self.content_left - eps
        fits_opp && fits_cb
      }
      FloatNone => true
    }
    if fits {
      let mx = match direction {
        FloatLeft => left_bound
        FloatRight => right_bound - margin_box_w
        FloatNone => self.content_left
      }
      let bottom = y + eff_h
      self.floats.push({
        side: direction,
        top: y,
        bottom,
        left: mx,
        right: mx + margin_box_w,
      })
      self.ceiling = Some(
        match self.ceiling {
          Some(c) => if y > c { y } else { c }
          None => y
        },
      )
      return (mx, y)
    }
    // Find the smallest float bottom strictly > y among overlapping floats.
    let mut next_y : Double? = None
    for f in self.floats {
      let overlaps = if eff_h > 0.0 {
        f.top < y + eff_h && f.bottom > y
      } else {
        f.top <= y && f.bottom > y
      }
      if overlaps && f.bottom > y {
        next_y = match next_y {
          Some(ny) => Some(if f.bottom < ny { f.bottom } else { ny })
          None => Some(f.bottom)
        }
      }
    }
    match next_y {
      Some(ny) => y = ny
      None => {
        let mx = match direction {
          FloatLeft => self.content_left
          FloatRight => self.content_right - margin_box_w
          FloatNone => self.content_left
        }
        self.floats.push({
          side: direction,
          top: y,
          bottom: y + eff_h,
          left: mx,
          right: mx + margin_box_w,
        })
        self.ceiling = Some(
          match self.ceiling {
            Some(c) => if y > c { y } else { c }
            None => y
          },
        )
        return (mx, y)
      }
    }
  }
}

///|
/// Find the highest slot `(slot_left, slot_width, slot_y)` at `>= min_y` where a
/// BFC-establishing block child of border-box width `need_w` fits without overlapping floats.
/// `height` is the child's margin-box height: floats beside any part of the box
/// (including zero-height floats crossed by its bottom edge) narrow the slot.
fn FloatBands::find_bfc_slot(
  self : FloatBands,
  min_y : Double,
  need_w : Double,
  ml : Double,
  mr : Double,
  height : Double,
  rtl : Bool,
) -> (Double, Double, Double, Double) {
  let eps = 0.001
  let mut y = min_y
  for ;; {
    let (le, re) = if height > 0.0 {
      self.avoid_edges_range(y, y + height)
    } else {
      self.avoid_edges_at(y)
    }
    // Upstream `BfcSlot`: `border_width` insets only the leading margin
    // against the containing block (the trailing margin may overflow or
    // overlap a float); `stretch_width` additionally subtracts the
    // trailing margin except the part absorbed by a trailing-side float.
    let cb_l = self.content_left
    let cb_r = self.content_right
    let b_left = if rtl {
      match le {
        Some(e) => e
        None => cb_l
      }
    } else {
      match le {
        Some(e) => if e > cb_l + ml { e } else { cb_l + ml }
        None => cb_l + ml
      }
    }
    let b_right = if rtl {
      match re {
        Some(e) => if e < cb_r - mr { e } else { cb_r - mr }
        None => cb_r - mr
      }
    } else {
      match re {
        Some(e) => e
        None => cb_r
      }
    }
    let s_left = match le {
      Some(e) => if e > cb_l + ml { e } else { cb_l + ml }
      None => cb_l + ml
    }
    let s_right = match re {
      Some(e) => if e < cb_r - mr { e } else { cb_r - mr }
      None => cb_r - mr
    }
    let stretch_left = if rtl { s_left } else { b_left }
    let stretch_right = if rtl { b_right } else { s_right }
    let border_w = b_right - b_left
    let stretch_w = stretch_right - stretch_left
    if border_w + eps >= need_w {
      return (b_left, if border_w > 0.0 { border_w } else { 0.0 }, stretch_w, y)
    }
    let mut next_y : Double? = None
    for f in self.floats {
      let overlaps = if height > 0.0 {
        f.top < y + height && f.bottom > y
      } else {
        f.top <= y && f.bottom > y
      }
      if overlaps && f.bottom > y {
        next_y = match next_y {
          Some(ny) => Some(if f.bottom < ny { f.bottom } else { ny })
          None => Some(f.bottom)
        }
      }
    }
    match next_y {
      Some(ny) => y = ny
      None =>
        return (
          self.content_left + ml,
          self.content_right - self.content_left - ml - mr,
          self.content_right - self.content_left - ml - mr,
          y,
        )
    }
  }
}

///|
/// Harvest floats placed inside a same-BFC in-flow subtree into `bands`.
/// `origin_x`/`origin_y` are the border-box position of `parent_node` in the
/// band container's coordinates. Floats' stored layouts are relative to their
/// containing blocks, so offsets accumulate down the same-BFC chain. Descent
/// stops at floats (their subtree belongs to the float's own BFC),
/// out-of-flow boxes, and BFC-establishing blocks. Returns `(has_left, has_right)`.
fn harvest_same_bfc_floats(
  tree : LayoutTree,
  bands : FloatBands,
  parent_node : NodeId,
  origin_x : Double,
  origin_y : Double,
) -> (Bool, Bool) {
  let mut has_l = false
  let mut has_r = false
  let parent_style = tree.style(parent_node)
  let (in_l, in_r, _, _) = style_content_box_inset(parent_style)
  let parent_lay = tree.unrounded_layout(parent_node)
  let mut pw = parent_lay.width - in_l - in_r
  if pw < 0.0 {
    pw = 0.0
  }
  let mut i : Int32 = 0
  let n = tree.child_count(parent_node)
  while i < n {
    let g = tree.get_child_id(parent_node, i)
    let gs = tree.style(g)
    if gs.display != DisplayNone && !gs.position.is_out_of_flow() {
      if gs.css_float != FloatNone {
        let lay = tree.unrounded_layout(g)
        let gm = resolve_style_margin(gs, Some(pw), tree.calc_resolver)
        let gml = if gs.margin_auto.left { 0.0 } else { gm.left }
        let gmr = if gs.margin_auto.right { 0.0 } else { gm.right }
        let gmt = if gs.margin_auto.top { 0.0 } else { gm.top }
        let gmb = if gs.margin_auto.bottom { 0.0 } else { gm.bottom }
        bands.add_placed(
          gs.css_float,
          origin_x + lay.x - gml,
          origin_y + lay.y - gmt,
          lay.width + gml + gmr,
          lay.height + gmt + gmb,
        )
        match gs.css_float {
          FloatLeft => has_l = true
          FloatRight => has_r = true
          FloatNone => ()
        }
      } else if !block_establishes_new_bfc(gs) &&
        (gs.align_content == Normal || gs.align_content == Stretch) {
        let lay = tree.unrounded_layout(g)
        let (hl, hr) = harvest_same_bfc_floats(
          tree,
          bands,
          g,
          origin_x + lay.x,
          origin_y + lay.y,
        )
        if hl {
          has_l = true
        }
        if hr {
          has_r = true
        }
      }
    }
    i = i + 1
  }
  (has_l, has_r)
}

///|
/// Resolve outer width/height candidates from style + known + padding/border floor,
/// respecting `BoxSizing::ContentBox`, `scrollbar_width`, and `aspect_ratio`.
fn block_known_axes(
  style : LayoutStyle,
  inputs : LayoutInput,
) -> (Double?, Double?, Double, Double) {
  let parent_w = match inputs.parent_width {
    Some(_) => inputs.parent_width
    None => flex_available_definite(inputs.available.width)
  }
  let parent_h = match inputs.parent_height {
    Some(_) => inputs.parent_height
    None => flex_available_definite(inputs.available.height)
  }
  let (styled_w0, styled_h0) = if inputs.sizing_mode == InherentSize {
    flex_styled_known_size(style, parent_w, parent_h)
  } else {
    (None, None)
  }
  let (stub_w, stub_h) = if inputs.sizing_mode == InherentSize {
    style_content_size_stub(
      style,
      inputs.available.width,
      inputs.available.height,
    )
  } else {
    (None, None)
  }
  let styled_w = match styled_w0 {
    Some(_) => styled_w0
    None => stub_w
  }
  let styled_h = match styled_h0 {
    Some(_) => styled_h0
    None => stub_h
  }
  let pb = resolve_padding_border_axes_opt(
    style,
    OptF64::from_opt(parent_w),
    active_calc_resolver.val,
  )
  let pb_w = pb.a
  let pb_h = pb.b
  let known_w = match inputs.known_width {
    Some(v) => Some(if v < pb_w { pb_w } else { v })
    None =>
      match styled_w {
        Some(v) => Some(if v < pb_w { pb_w } else { v })
        None => None
      }
  }
  let known_h = match inputs.known_height {
    Some(v) => Some(if v < pb_h { pb_h } else { v })
    None =>
      match styled_h {
        Some(v) => Some(if v < pb_h { pb_h } else { v })
        None => None
      }
  }
  let (known_w2, known_h2) = size_apply_aspect_ratio(
    known_w,
    known_h,
    style.aspect_ratio,
  )
  (known_w2, known_h2, pb_w, pb_h)
}

///|
/// Resolve a block child's known axes: Length + Percent + `BoxSizing::ContentBox`
/// + sizing keywords (`MinContent`/`MaxContent`/`FitContent`/`Stretch`) +
/// `aspect_ratio` + `min`/`max` clamp.
fn block_child_known_axes(
  tree : LayoutTree,
  child : NodeId,
  child_style : LayoutStyle,
  content_w : Double,
  content_h : Double?,
  is_float : Bool,
  ml_for_stretch : Double,
  mr_for_stretch : Double,
  same_bfc : Bool,
  adjoin_start : Bool,
  adjoin_end : Bool,
  justify_fit : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> (Double?, Double?, Bool) {
  let content_w_opt = OptF64::some(content_w)
  let content_h_opt = OptF64::from_opt(content_h)
  let pb = resolve_padding_border_axes_opt(
    child_style,
    content_w_opt,
    tree.calc_resolver,
  )
  let pb_w = pb.a
  let pb_h = pb.b
  let adj = resolve_box_sizing_adjustment_opt(
    child_style,
    content_w_opt,
    tree.calc_resolver,
  )
  let adj_w = adj.a
  let adj_h = adj.b
  let stretch_w = {
    let s = content_w - ml_for_stretch - mr_for_stretch
    if s > 0.0 {
      s
    } else {
      0.0
    }
  }
  let resolved_w = flex_resolve_dim_opt(child_style.width, content_w_opt).add(
    adj_w,
  )
  let resolved_h = flex_resolve_dim_opt(child_style.height, content_h_opt).add(
    adj_h,
  )
  let kw_w = if resolved_w.is_none() && child_style.width.is_sizing_keyword() {
    let kw = resolve_sizing_keyword_fast(
      child_style.width,
      OptF64::some(stretch_w),
      content_w_opt,
    )
    if kw.tag == 1 {
      OptF64::some(kw.val)
    } else if kw.tag >= 2 {
      let out = tree.measure_child_size_fast(
        child,
        InherentSize,
        Horizontal,
        OptF64::none(),
        OptF64::none(),
        content_w_opt,
        content_h_opt,
        kw.measure_avail(),
        CompactAvail::max_content(),
        same_bfc,
        same_bfc,
        measure,
      )
      OptF64::some(out.width)
    } else {
      OptF64::none()
    }
  } else {
    OptF64::none()
  }
  let kw_h = if resolved_h.is_none() && child_style.height == Stretch {
    if content_h_opt.is_some() {
      let ch = content_h_opt.0
      let mt = if adjoin_start || child_style.margin_auto.top {
        0.0
      } else {
        child_style.margin.top
      }
      let mb = if adjoin_end || child_style.margin_auto.bottom {
        0.0
      } else {
        child_style.margin.bottom
      }
      let v = ch - mt - mb
      OptF64::some(if v > 0.0 { v } else { 0.0 })
    } else {
      OptF64::none()
    }
  } else {
    OptF64::none()
  }
  let justify_fit_w = if justify_fit &&
    resolved_w.is_none() &&
    child_style.width == Auto &&
    tree.child_count(child) > 0 {
    let (ci_l, ci_r, _, _) = style_content_box_inset(child_style)
    let cw_in = block_content_based_width(tree, child, MaxContent, measure)
    OptF64::some(cw_in + ci_l + ci_r)
  } else {
    OptF64::none()
  }
  let ar = size_apply_aspect_ratio_opt(
    resolved_w,
    resolved_h,
    child_style.aspect_ratio,
  )
  let width_from_style = ar.a.is_some() ||
    kw_w.is_some() ||
    justify_fit_w.is_some()
  let w0 = if ar.a.is_some() {
    ar.a
  } else if justify_fit_w.is_some() {
    justify_fit_w
  } else if kw_w.is_some() {
    kw_w
  } else {
    match child_style.width {
      Auto | Content | Fr(_) | Percent(_) | Stretch | Calc(_) =>
        if is_float || justify_fit {
          OptF64::none()
        } else {
          OptF64::some(stretch_w)
        }
      Length(_)
      | MinContent
      | MaxContent
      | FitContent(_)
      | FitContentPercent(_)
      | FitContentKeyword => OptF64::none()
    }
  }
  let h0 = if ar.b.is_some() { ar.b } else { kw_h }
  let min_raw = size_apply_aspect_ratio_opt(
    flex_resolve_dim_opt(child_style.min_width, content_w_opt).add(adj_w),
    flex_resolve_dim_opt(child_style.min_height, content_h_opt).add(adj_h),
    child_style.aspect_ratio,
  )
  let max_raw = size_apply_aspect_ratio_opt(
    flex_resolve_dim_opt(child_style.max_width, content_w_opt).add(adj_w),
    flex_resolve_dim_opt(child_style.max_height, content_h_opt).add(adj_h),
    child_style.aspect_ratio,
  )
  let min_w = min_raw.a.max_floor(pb_w)
  let min_w = if min_w.is_some() { min_w } else { OptF64::some(pb_w) }
  let max_w = max_raw.a
  let min_h = min_raw.b.max_floor(pb_h)
  let min_h = if min_h.is_some() { min_h } else { OptF64::some(pb_h) }
  let max_h = max_raw.b
  let w2 = flex_clamp_opt(w0, min_w, max_w)
  let h2 = flex_clamp_opt(h0, min_h, max_h)
  (w2.to_opt(), h2.to_opt(), width_from_style)
}

///|
/// Determine intrinsic content-based width of a block container when `known_w` is None
/// and available width is `MinContent` / `MaxContent` (Taffy `determine_content_based_container_width`).
fn block_content_based_width(
  tree : LayoutTree,
  node : NodeId,
  available_width : AvailableSpace,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Double {
  let mut max_w = 0.0
  // Upstream `FloatIntrinsicWidthCalculator`: adjacent uncleared floats on
  // the same side accumulate (they sit side by side on one line).
  let mut side_l = 0.0
  let mut side_r = 0.0
  let mut float_contrib = 0.0
  let mut widest_float = 0.0
  let n = tree.child_count(node)
  let mut i : Int32 = 0
  while i < n {
    let child = tree.get_child_id(node, i)
    let cs = tree.style(child)
    if cs.display == DisplayNone || cs.position.is_out_of_flow() {
      i = i + 1
      continue
    }
    let (pb_w, _) = style_padding_border_axes(cs)
    let (adj_w, _) = style_box_sizing_adjustment(cs)
    let mx = (if cs.margin_auto.left { 0.0 } else { cs.margin.left }) +
      (if cs.margin_auto.right { 0.0 } else { cs.margin.right })
    let w_child_opt = flex_resolve_dim_opt(cs.width, OptF64::none())
    let w_child = if w_child_opt.is_some() {
      w_child_opt.0 + adj_w
    } else {
      let kw = resolve_sizing_keyword_fast(
        cs.width,
        OptF64::none(),
        OptF64::none(),
      )
      let child_aw = if kw.tag == 1 {
        CompactAvail::definite(kw.val)
      } else if kw.tag >= 2 {
        kw.measure_avail()
      } else {
        match available_width {
          Definite(av) =>
            CompactAvail::definite(if av - mx > 0.0 { av - mx } else { 0.0 })
          MinContent => CompactAvail::min_content()
          MaxContent => CompactAvail::max_content()
        }
      }
      let same_bfc = !block_establishes_new_bfc(cs)
      let out = tree.measure_child_size_fast(
        child,
        InherentSize,
        Horizontal,
        OptF64::none(),
        OptF64::none(),
        OptF64::none(),
        OptF64::none(),
        child_aw,
        CompactAvail::max_content(),
        same_bfc,
        same_bfc,
        measure,
      )
      out.width
    }
    let clamped = flex_clamp_f64_opt(
      if w_child > pb_w {
        w_child
      } else {
        pb_w
      },
      flex_resolve_dim_opt(cs.min_width, OptF64::none()).add(adj_w),
      flex_resolve_dim_opt(cs.max_width, OptF64::none()).add(adj_w),
    )
    // Padding+border floor overrides max-width (upstream `.maybe_max(pb)`).
    let clamped = if clamped < pb_w { pb_w } else { clamped }
    let total = clamped + mx
    if cs.css_float != FloatNone {
      match available_width {
        MinContent => if total > float_contrib { float_contrib = total }
        _ => {
          match cs.clear {
            ClearLeft | ClearBoth => side_l = 0.0
            _ => ()
          }
          match cs.clear {
            ClearRight | ClearBoth => side_r = 0.0
            _ => ()
          }
          match cs.css_float {
            FloatLeft => side_l = side_l + total
            FloatRight => side_r = side_r + total
            FloatNone => ()
          }
          let both = side_l + side_r
          if both > float_contrib {
            float_contrib = both
          }
        }
      }
      if total > widest_float {
        widest_float = total
      }
    } else if total > max_w {
      max_w = total
    }
    i = i + 1
  }
  let float_result = match available_width {
    Definite(av) => {
      let c = if float_contrib < av { float_contrib } else { av }
      if c > widest_float {
        c
      } else {
        widest_float
      }
    }
    _ => float_contrib
  }
  if float_result > max_w {
    float_result
  } else {
    max_w
  }
}
