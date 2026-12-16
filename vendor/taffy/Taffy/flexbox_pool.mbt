///|
/// Package-private zero-alloc scratch pools for Flexbox layout (`FlexSlot`,
/// `FlexLineSlot`, `FlexConsts`) indexed by nesting depth. Keeps all `pub` /
/// `pub(all)` `.mbti` types untouched while eliminating `FlexItem`, `FlexLine`,
/// `FlexAlgoConstants`, and `Option[Double]` heap churn inside `compute_flexbox_layout`.

///|
#unsafe_cycle_free
priv struct FlexSlot {
  mut node : NodeId
  mut order : UInt32
  mut flex_grow : Double
  mut flex_shrink : Double
  mut flex_basis : Double
  mut inner_flex_basis : Double
  mut flex_basis_is_definite : Bool
  mut violation : Double
  mut frozen : Bool
  mut target_main : Double
  mut target_cross : Double
  mut outer_target_main : Double
  mut offset_main : Double
  mut offset_cross : Double
  mut hypothetical_main : Double
  mut hypothetical_cross : Double
  mut hypothetical_outer_main : Double
  mut resolved_minimum_main : Double
  mut max_main : OptF64
  mut align_self : AlignItems
  mut margin_main_start : Double
  mut margin_main_end : Double
  mut margin_cross_start : Double
  mut margin_cross_end : Double
  mut margin_main_start_auto : Bool
  mut margin_main_end_auto : Bool
  mut margin_cross_start_auto : Bool
  mut margin_cross_end_auto : Bool
  mut baseline : Double
  mut first_baseline : OptF64
  mut overflow_main : LayoutOverflow
  mut style_min_main : OptF64
  mut style_preferred_main : OptF64
  mut style_cross_size : OptF64
  mut content_flex_fraction : Double
}

///|
fn FlexSlot::blank() -> FlexSlot {
  {
    node: NodeId::from_index(0),
    order: 0U,
    flex_grow: 0.0,
    flex_shrink: 0.0,
    flex_basis: 0.0,
    inner_flex_basis: 0.0,
    flex_basis_is_definite: false,
    violation: 0.0,
    frozen: false,
    target_main: 0.0,
    target_cross: 0.0,
    outer_target_main: 0.0,
    offset_main: 0.0,
    offset_cross: 0.0,
    hypothetical_main: 0.0,
    hypothetical_cross: 0.0,
    hypothetical_outer_main: 0.0,
    resolved_minimum_main: 0.0,
    max_main: OptF64::none(),
    align_self: Stretch,
    margin_main_start: 0.0,
    margin_main_end: 0.0,
    margin_cross_start: 0.0,
    margin_cross_end: 0.0,
    margin_main_start_auto: false,
    margin_main_end_auto: false,
    margin_cross_start_auto: false,
    margin_cross_end_auto: false,
    baseline: 0.0,
    first_baseline: OptF64::none(),
    overflow_main: Visible,
    style_min_main: OptF64::none(),
    style_preferred_main: OptF64::none(),
    style_cross_size: OptF64::none(),
    content_flex_fraction: 0.0,
  }
}

///|
#inline
fn FlexSlot::reset(self : FlexSlot, node : NodeId, order : UInt32) -> Unit {
  self.node = node
  self.order = order
  self.flex_grow = 0.0
  self.flex_shrink = 0.0
  self.flex_basis = 0.0
  self.inner_flex_basis = 0.0
  self.flex_basis_is_definite = false
  self.violation = 0.0
  self.frozen = false
  self.target_main = 0.0
  self.target_cross = 0.0
  self.outer_target_main = 0.0
  self.offset_main = 0.0
  self.offset_cross = 0.0
  self.hypothetical_main = 0.0
  self.hypothetical_cross = 0.0
  self.hypothetical_outer_main = 0.0
  self.resolved_minimum_main = 0.0
  self.max_main = OptF64::none()
  self.align_self = Stretch
  self.margin_main_start = 0.0
  self.margin_main_end = 0.0
  self.margin_cross_start = 0.0
  self.margin_cross_end = 0.0
  self.margin_main_start_auto = false
  self.margin_main_end_auto = false
  self.margin_cross_start_auto = false
  self.margin_cross_end_auto = false
  self.baseline = 0.0
  self.first_baseline = OptF64::none()
  self.overflow_main = Visible
  self.style_min_main = OptF64::none()
  self.style_preferred_main = OptF64::none()
  self.style_cross_size = OptF64::none()
  self.content_flex_fraction = 0.0
}

///|
#inline
fn FlexSlot::margin_main_sum(self : FlexSlot) -> Double {
  self.margin_main_start + self.margin_main_end
}

///|
#unsafe_cycle_free
priv struct FlexLineSlot {
  mut start : Int32
  mut count : Int32
  mut cross_size : Double
  mut offset_cross : Double
}

///|
fn FlexLineSlot::blank() -> FlexLineSlot {
  { start: 0, count: 0, cross_size: 0.0, offset_cross: 0.0, }
}

///|
#inline
fn FlexLineSlot::reset(
  self : FlexLineSlot,
  start : Int32,
  count : Int32,
) -> Unit {
  self.start = start
  self.count = count
  self.cross_size = 0.0
  self.offset_cross = 0.0
}

///|
#unsafe_cycle_free
priv struct FlexConsts {
  mut dir : FlexDirection
  mut is_row : Bool
  mut is_rtl : Bool
  mut is_wrap : Bool
  mut is_wrap_reverse : Bool
  mut gap_main : Double
  mut gap_cross : Double
  mut justify_content : AlignContent
  mut align_items : AlignItems
  mut align_content : AlignContent
  mut container_main : Double
  mut container_cross : Double
  mut inner_main : Double
  mut inner_cross : Double
  mut content_box_main : Double
  mut content_box_cross : Double
  mut has_definite_main : Bool
  mut has_definite_cross : Bool
  mut known_main_size_is_definite : Bool
  mut min_main : OptF64
  mut max_main : OptF64
  mut min_cross : OptF64
  mut max_cross : OptF64
  mut line_count : Int32
  mut is_scroll_main : Bool
}

///|
fn FlexConsts::blank() -> FlexConsts {
  {
    dir: Column,
    is_row: false,
    is_rtl: false,
    is_wrap: false,
    is_wrap_reverse: false,
    gap_main: 0.0,
    gap_cross: 0.0,
    justify_content: FlexStart,
    align_items: Stretch,
    align_content: Stretch,
    container_main: 0.0,
    container_cross: 0.0,
    inner_main: 0.0,
    inner_cross: 0.0,
    content_box_main: 0.0,
    content_box_cross: 0.0,
    has_definite_main: false,
    has_definite_cross: false,
    known_main_size_is_definite: false,
    min_main: OptF64::none(),
    max_main: OptF64::none(),
    min_cross: OptF64::none(),
    max_cross: OptF64::none(),
    line_count: 1,
    is_scroll_main: false,
  }
}

///|
fn FlexConsts::init_from_style(
  self : FlexConsts,
  style : LayoutStyle,
  known_w : OptF64,
  known_h : OptF64,
  cbi_w : Double,
  cbi_h : Double,
  parent_w : OptF64,
  parent_h : OptF64,
  adj_w : Double,
  adj_h : Double,
  calc : ((Int32, Double) -> Double)?,
) -> Unit {
  let is_row = style.flex_direction.is_row()
  let known_main = if is_row { known_w } else { known_h }
  let known_cross = if is_row { known_h } else { known_w }
  let cbi_main = if is_row { cbi_w } else { cbi_h }
  let cbi_cross = if is_row { cbi_h } else { cbi_w }
  let has_def_main = known_main.is_some()
  let has_def_cross = known_cross.is_some()
  let iw_opt = known_w.sub_floor0(cbi_w)
  let ih_opt = known_h.sub_floor0(cbi_h)
  let col_gap = resolve_style_column_gap_opt(style, iw_opt, calc)
  let row_gap = resolve_style_row_gap_opt(style, ih_opt, calc)
  self.dir = style.flex_direction
  self.is_row = is_row
  self.is_rtl = style.writing_direction.is_rtl()
  self.is_wrap = style.flex_wrap.is_wrap()
  self.is_wrap_reverse = style.flex_wrap.is_reverse()
  self.gap_main = if is_row { col_gap } else { row_gap }
  self.gap_cross = if is_row { row_gap } else { col_gap }
  self.justify_content = match style.justify_content {
    Normal => FlexStart
    other => other
  }
  self.align_items = flex_resolve_normal_alignment(style.align_items)
  self.align_content = match style.align_content {
    Normal => Stretch
    other => other
  }
  self.container_main = if has_def_main { known_main.0 } else { 0.0 }
  self.container_cross = if has_def_cross { known_cross.0 } else { 0.0 }
  self.inner_main = if has_def_main { known_main.0 - cbi_main } else { 0.0 }
  self.inner_cross = if has_def_cross { known_cross.0 - cbi_cross } else { 0.0 }
  self.content_box_main = cbi_main
  self.content_box_cross = cbi_cross
  self.has_definite_main = has_def_main
  self.has_definite_cross = has_def_cross
  self.known_main_size_is_definite = has_def_main
  self.min_main = if is_row {
    flex_resolve_dim_opt(style.min_width, parent_w).add(adj_w)
  } else {
    flex_resolve_dim_opt(style.min_height, parent_h).add(adj_h)
  }
  self.max_main = if is_row {
    flex_resolve_dim_opt(style.max_width, parent_w).add(adj_w)
  } else {
    flex_resolve_dim_opt(style.max_height, parent_h).add(adj_h)
  }
  self.min_cross = if is_row {
    flex_resolve_dim_opt(style.min_height, parent_h).add(adj_h)
  } else {
    flex_resolve_dim_opt(style.min_width, parent_w).add(adj_w)
  }
  self.max_cross = if is_row {
    flex_resolve_dim_opt(style.max_height, parent_h).add(adj_h)
  } else {
    flex_resolve_dim_opt(style.max_width, parent_w).add(adj_w)
  }
  self.line_count = if style.flex_wrap.is_wrap() {
    match style.flex_line_count {
      Some(c) => if c < 1 { 1 } else { c }
      None => 1
    }
  } else {
    1
  }
  self.is_scroll_main = if is_row {
    style.overflow_x == LayoutOverflow::Scroll
  } else {
    style.overflow_y == LayoutOverflow::Scroll
  }
}

///|
const FLEX_POOL_MAX_DEPTH : Int32 = 12

///|
const FLEX_POOL_MAX_RETAIN : Int32 = 64

///|
let flex_item_pools : Array[Array[FlexSlot]] = []

///|
let flex_line_pools : Array[Array[FlexLineSlot]] = []

///|
let flex_consts_pool : Array[FlexConsts] = []

///|
let flex_collapsed_pools : Array[Array[(NodeId, UInt32, Double)]] = []

///|
let flex_pool_depth : Ref[Int32] = Ref(0)

///|
fn acquire_flex_pools(
  depth : Int32,
) -> (
  Array[FlexSlot],
  Array[FlexLineSlot],
  FlexConsts,
  Array[(NodeId, UInt32, Double)],
) {
  if depth < FLEX_POOL_MAX_DEPTH {
    while flex_item_pools.length() <= depth {
      flex_item_pools.push([])
    }
    while flex_line_pools.length() <= depth {
      flex_line_pools.push([])
    }
    while flex_consts_pool.length() <= depth {
      flex_consts_pool.push(FlexConsts::blank())
    }
    while flex_collapsed_pools.length() <= depth {
      flex_collapsed_pools.push([])
    }
    flex_collapsed_pools[depth].clear()
    (
      flex_item_pools[depth],
      flex_line_pools[depth],
      flex_consts_pool[depth],
      flex_collapsed_pools[depth],
    )
  } else {
    ([], [], FlexConsts::blank(), [])
  }
}

///|
fn release_flex_pools(depth : Int32) -> Unit {
  if depth < FLEX_POOL_MAX_DEPTH {
    if depth < flex_item_pools.length() &&
      flex_item_pools[depth].length() > FLEX_POOL_MAX_RETAIN {
      flex_item_pools[depth] = []
    }
    if depth < flex_line_pools.length() &&
      flex_line_pools[depth].length() > FLEX_POOL_MAX_RETAIN {
      flex_line_pools[depth] = []
    }
    if depth < flex_collapsed_pools.length() {
      if flex_collapsed_pools[depth].length() > FLEX_POOL_MAX_RETAIN {
        flex_collapsed_pools[depth] = []
      } else {
        flex_collapsed_pools[depth].clear()
      }
    }
  }
}

///|
#inline
fn ensure_flex_slot(
  pool : Array[FlexSlot],
  idx : Int32,
  node : NodeId,
  order : UInt32,
) -> FlexSlot {
  if idx < pool.length() {
    let s = pool[idx]
    s.reset(node, order)
    s
  } else {
    let s = FlexSlot::blank()
    s.reset(node, order)
    pool.push(s)
    s
  }
}

///|
#inline
fn push_flex_line_slot(
  pool : Array[FlexLineSlot],
  count : Int32,
  start : Int32,
  line_count : Int32,
) -> Int32 {
  if count < pool.length() {
    pool[count].reset(start, line_count)
  } else {
    let ls = FlexLineSlot::blank()
    ls.reset(start, line_count)
    pool.push(ls)
  }
  count + 1
}

///|
fn flex_items_to_slots(items : ArrayView[FlexItem]) -> Array[FlexSlot] {
  let out : Array[FlexSlot] = Array(capacity=items.length())
  for it in items {
    out.push({
      node: it.node,
      order: it.order,
      flex_grow: it.flex_grow,
      flex_shrink: it.flex_shrink,
      flex_basis: it.flex_basis,
      inner_flex_basis: it.inner_flex_basis,
      flex_basis_is_definite: it.flex_basis_is_definite,
      violation: it.violation,
      frozen: it.frozen,
      target_main: it.target_main,
      target_cross: it.target_cross,
      outer_target_main: it.outer_target_main,
      offset_main: it.offset_main,
      offset_cross: it.offset_cross,
      hypothetical_main: it.hypothetical_main,
      hypothetical_cross: it.hypothetical_cross,
      hypothetical_outer_main: it.hypothetical_outer_main,
      resolved_minimum_main: it.resolved_minimum_main,
      max_main: OptF64::from_opt(it.max_main),
      align_self: it.align_self,
      margin_main_start: it.margin_main_start,
      margin_main_end: it.margin_main_end,
      margin_cross_start: it.margin_cross_start,
      margin_cross_end: it.margin_cross_end,
      margin_main_start_auto: it.margin_main_start_auto,
      margin_main_end_auto: it.margin_main_end_auto,
      margin_cross_start_auto: it.margin_cross_start_auto,
      margin_cross_end_auto: it.margin_cross_end_auto,
      baseline: it.baseline,
      first_baseline: OptF64::from_opt(it.first_baseline),
      overflow_main: it.overflow_main,
      style_min_main: OptF64::from_opt(it.style_min_main),
      style_preferred_main: OptF64::from_opt(it.style_preferred_main),
      style_cross_size: OptF64::from_opt(it.style_cross_size),
      content_flex_fraction: it.content_flex_fraction,
    })
  }
  out
}

///|
fn flex_slots_copy_back(
  slots : ArrayView[FlexSlot],
  items : ArrayView[FlexItem],
) -> Unit {
  let n = slots.length()
  for i = 0; i < n; i = i + 1 {
    let s = slots[i]
    let it = items[i]
    it.flex_grow = s.flex_grow
    it.flex_shrink = s.flex_shrink
    it.flex_basis = s.flex_basis
    it.inner_flex_basis = s.inner_flex_basis
    it.flex_basis_is_definite = s.flex_basis_is_definite
    it.violation = s.violation
    it.frozen = s.frozen
    it.target_main = s.target_main
    it.target_cross = s.target_cross
    it.outer_target_main = s.outer_target_main
    it.offset_main = s.offset_main
    it.offset_cross = s.offset_cross
    it.hypothetical_main = s.hypothetical_main
    it.hypothetical_cross = s.hypothetical_cross
    it.hypothetical_outer_main = s.hypothetical_outer_main
    it.resolved_minimum_main = s.resolved_minimum_main
    it.max_main = s.max_main.to_opt()
    it.align_self = s.align_self
    it.margin_main_start = s.margin_main_start
    it.margin_main_end = s.margin_main_end
    it.margin_cross_start = s.margin_cross_start
    it.margin_cross_end = s.margin_cross_end
    it.margin_main_start_auto = s.margin_main_start_auto
    it.margin_main_end_auto = s.margin_main_end_auto
    it.margin_cross_start_auto = s.margin_cross_start_auto
    it.margin_cross_end_auto = s.margin_cross_end_auto
    it.baseline = s.baseline
    it.first_baseline = s.first_baseline.to_opt()
    it.overflow_main = s.overflow_main
    it.style_min_main = s.style_min_main.to_opt()
    it.style_preferred_main = s.style_preferred_main.to_opt()
    it.style_cross_size = s.style_cross_size.to_opt()
    it.content_flex_fraction = s.content_flex_fraction
  }
}

///|
fn flex_slot_to_public(s : FlexSlot) -> FlexItem {
  {
    node: s.node,
    order: s.order,
    flex_grow: s.flex_grow,
    flex_shrink: s.flex_shrink,
    flex_basis: s.flex_basis,
    inner_flex_basis: s.inner_flex_basis,
    flex_basis_is_definite: s.flex_basis_is_definite,
    violation: s.violation,
    frozen: s.frozen,
    target_main: s.target_main,
    target_cross: s.target_cross,
    outer_target_main: s.outer_target_main,
    offset_main: s.offset_main,
    offset_cross: s.offset_cross,
    hypothetical_main: s.hypothetical_main,
    hypothetical_cross: s.hypothetical_cross,
    hypothetical_outer_main: s.hypothetical_outer_main,
    resolved_minimum_main: s.resolved_minimum_main,
    max_main: s.max_main.to_opt(),
    align_self: s.align_self,
    margin_main_start: s.margin_main_start,
    margin_main_end: s.margin_main_end,
    margin_cross_start: s.margin_cross_start,
    margin_cross_end: s.margin_cross_end,
    margin_main_start_auto: s.margin_main_start_auto,
    margin_main_end_auto: s.margin_main_end_auto,
    margin_cross_start_auto: s.margin_cross_start_auto,
    margin_cross_end_auto: s.margin_cross_end_auto,
    baseline: s.baseline,
    first_baseline: s.first_baseline.to_opt(),
    overflow_main: s.overflow_main,
    style_min_main: s.style_min_main.to_opt(),
    style_preferred_main: s.style_preferred_main.to_opt(),
    style_cross_size: s.style_cross_size.to_opt(),
    content_flex_fraction: s.content_flex_fraction,
  }
}

///|
fn flex_lines_to_slots(lines : ArrayView[FlexLine]) -> Array[FlexLineSlot] {
  let out : Array[FlexLineSlot] = Array(capacity=lines.length())
  for l in lines {
    out.push({
      start: l.start,
      count: l.count,
      cross_size: l.cross_size,
      offset_cross: l.offset_cross,
    })
  }
  out
}

///|
fn flex_line_slots_copy_back(
  slots : ArrayView[FlexLineSlot],
  lines : ArrayView[FlexLine],
) -> Unit {
  let n = slots.length()
  for i = 0; i < n; i = i + 1 {
    lines[i].cross_size = slots[i].cross_size
    lines[i].offset_cross = slots[i].offset_cross
  }
}

///|
fn flex_consts_from_public(c : FlexAlgoConstants) -> FlexConsts {
  {
    dir: c.dir,
    is_row: c.is_row,
    is_rtl: c.is_rtl,
    is_wrap: c.is_wrap,
    is_wrap_reverse: c.is_wrap_reverse,
    gap_main: c.gap_main,
    gap_cross: c.gap_cross,
    justify_content: c.justify_content,
    align_items: c.align_items,
    align_content: c.align_content,
    container_main: c.container_main,
    container_cross: c.container_cross,
    inner_main: c.inner_main,
    inner_cross: c.inner_cross,
    content_box_main: c.content_box_main,
    content_box_cross: c.content_box_cross,
    has_definite_main: c.has_definite_main,
    has_definite_cross: c.has_definite_cross,
    known_main_size_is_definite: c.known_main_size_is_definite,
    min_main: OptF64::from_opt(c.min_main),
    max_main: OptF64::from_opt(c.max_main),
    min_cross: OptF64::from_opt(c.min_cross),
    max_cross: OptF64::from_opt(c.max_cross),
    line_count: c.line_count,
    is_scroll_main: c.is_scroll_main,
  }
}
