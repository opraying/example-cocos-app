///|
/// Package-private unboxed `Double?` (`OptF64`, NaN sentinel) and `#valtype` pair
/// helpers to eliminate `Option[Double]::Some` and tuple heap boxing in hot
/// Flex/Grid/Block/OOF layout routines without changing any public `.mbti` ABI.
///
/// NaN boundary invariant: CSS `<length>`/`<percentage>`/`calc()` dimensions in
/// `Taffy` treat `NaN` identically to `Auto` (`OptF64::none()`), so `NaN` can
/// never represent a valid `Some(v)` length and `OptF64::some(v)` maps any
/// IEEE-754 `NaN` cleanly to `Auto` without changing CSS layout conformance.

///|
#valtype
priv struct OptF64Pair {
  a : OptF64
  b : OptF64
}

///|
#valtype
priv struct F64Pair {
  a : Double
  b : Double
}

///|
#valtype
priv struct F64Quad {
  l : Double
  r : Double
  t : Double
  b : Double
}

///|
#inline
fn OptF64::from_opt(v : Double?) -> OptF64 {
  match v {
    Some(x) => OptF64::some(x)
    None => OptF64::none()
  }
}

///|
#inline
fn OptF64::to_opt(self : OptF64) -> Double? {
  if self.is_some() {
    Some(self.get())
  } else {
    None
  }
}

///|
#inline
fn OptF64::is_none(self : OptF64) -> Bool {
  self.0.is_nan()
}

///|
#inline
fn OptF64::add(self : OptF64, delta : Double) -> OptF64 {
  if self.is_some() {
    OptF64::some(self.0 + delta)
  } else {
    self
  }
}

///|
#inline
fn OptF64::sub_floor0(self : OptF64, delta : Double) -> OptF64 {
  if self.is_some() {
    let v = self.0 - delta
    OptF64::some(if v > 0.0 { v } else { 0.0 })
  } else {
    self
  }
}

///|
#inline
fn OptF64::max_floor(self : OptF64, floor_v : Double) -> OptF64 {
  if self.is_some() {
    OptF64::some(if self.0 < floor_v { floor_v } else { self.0 })
  } else {
    self
  }
}

///|
#inline
fn OptF64::or_else(self : OptF64, fallback : OptF64) -> OptF64 {
  if self.is_some() {
    self
  } else {
    fallback
  }
}

///|
#inline
fn avail_definite_opt(space : AvailableSpace) -> OptF64 {
  match space {
    Definite(v) => OptF64::some(v)
    MinContent | MaxContent => OptF64::none()
  }
}

///|
#inline
fn resolve_dim_opt_with_calc(
  dim : Dimension,
  basis : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> OptF64 {
  match dim {
    Length(v) => OptF64::some(v)
    Percent(p) =>
      if basis.is_some() {
        OptF64::some(basis.0 * p)
      } else {
        OptF64::none()
      }
    Calc(id) =>
      if basis.is_some() {
        match calc {
          Some(f) => OptF64::some(f(id, basis.0))
          None => OptF64::some(0.0)
        }
      } else {
        OptF64::none()
      }
    Auto
    | Content
    | Fr(_)
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch => OptF64::none()
  }
}

///|
#inline
fn flex_resolve_dim_opt(dim : Dimension, parent : OptF64) -> OptF64 {
  match dim {
    Length(v) => OptF64::some(v)
    Percent(p) =>
      if parent.is_some() {
        OptF64::some(parent.0 * p)
      } else {
        OptF64::none()
      }
    Calc(id) =>
      if parent.is_some() {
        match active_calc_resolver.val {
          Some(f) => OptF64::some(f(id, parent.0))
          None => OptF64::some(0.0)
        }
      } else {
        OptF64::none()
      }
    Auto
    | Content
    | Fr(_)
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch => OptF64::none()
  }
}

///|
#inline
fn flex_clamp_f64_opt(val : Double, min : OptF64, max : OptF64) -> Double {
  let mut out = val
  if max.is_some() && out > max.0 {
    out = max.0
  }
  if min.is_some() && out < min.0 {
    out = min.0
  }
  out
}

///|
#inline
fn flex_clamp_opt(size : OptF64, min : OptF64, max : OptF64) -> OptF64 {
  if size.is_some() {
    OptF64::some(flex_clamp_f64_opt(size.0, min, max))
  } else {
    size
  }
}

///|
#inline
fn ar_transfer_w_opt(width : OptF64, height : OptF64, ratio : Double) -> OptF64 {
  if ratio <= 0.0 || width.is_some() {
    width
  } else if height.is_some() {
    OptF64::some(height.0 * ratio)
  } else {
    OptF64::none()
  }
}

///|
#inline
fn ar_transfer_h_opt(width : OptF64, height : OptF64, ratio : Double) -> OptF64 {
  if ratio <= 0.0 || height.is_some() {
    height
  } else if width.is_some() {
    OptF64::some(width.0 / ratio)
  } else {
    OptF64::none()
  }
}

///|
#inline
fn size_apply_aspect_ratio_opt(
  width : OptF64,
  height : OptF64,
  ratio : Double?,
) -> OptF64Pair {
  match ratio {
    None => { a: width, b: height, }
    Some(r) =>
      if r <= 0.0 {
        { a: width, b: height, }
      } else if width.is_some() && height.is_some() {
        { a: width, b: height, }
      } else if width.is_some() {
        { a: width, b: OptF64::some(width.0 / r), }
      } else if height.is_some() {
        { a: OptF64::some(height.0 * r), b: height, }
      } else {
        { a: OptF64::none(), b: OptF64::none(), }
      }
  }
}

///|
#inline
fn resolve_edge_dim_opt(
  dim : Dimension,
  fallback : Double,
  cb_width : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> Double {
  match dim {
    Auto => fallback
    Length(v) => v
    Percent(p) => if cb_width.is_some() { cb_width.0 * p } else { 0.0 }
    Calc(id) =>
      if cb_width.is_some() {
        match calc {
          Some(f) => f(id, cb_width.0)
          None => 0.0
        }
      } else {
        0.0
      }
    _ => fallback
  }
}

///|
#inline
fn resolve_style_padding_opt(
  style : LayoutStyle,
  cb_width : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> Edges {
  match style.padding_dim {
    None => style.padding
    Some(d) =>
      {
        top: resolve_edge_dim_opt(d.top, style.padding.top, cb_width, calc),
        right: resolve_edge_dim_opt(
          d.right,
          style.padding.right,
          cb_width,
          calc,
        ),
        bottom: resolve_edge_dim_opt(
          d.bottom,
          style.padding.bottom,
          cb_width,
          calc,
        ),
        left: resolve_edge_dim_opt(d.left, style.padding.left, cb_width, calc),
      }
  }
}

///|
#inline
fn resolve_style_margin_opt(
  style : LayoutStyle,
  cb_width : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> Edges {
  match style.margin_dim {
    None => style.margin
    Some(d) =>
      {
        top: resolve_edge_dim_opt(d.top, style.margin.top, cb_width, calc),
        right: resolve_edge_dim_opt(d.right, style.margin.right, cb_width, calc),
        bottom: resolve_edge_dim_opt(
          d.bottom,
          style.margin.bottom,
          cb_width,
          calc,
        ),
        left: resolve_edge_dim_opt(d.left, style.margin.left, cb_width, calc),
      }
  }
}

///|
#inline
fn resolve_style_border_opt(
  style : LayoutStyle,
  cb_width : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> Edges {
  match style.border_dim {
    None => style.border
    Some(d) =>
      {
        top: resolve_edge_dim_opt(d.top, style.border.top, cb_width, calc),
        right: resolve_edge_dim_opt(d.right, style.border.right, cb_width, calc),
        bottom: resolve_edge_dim_opt(
          d.bottom,
          style.border.bottom,
          cb_width,
          calc,
        ),
        left: resolve_edge_dim_opt(d.left, style.border.left, cb_width, calc),
      }
  }
}

///|
#inline
fn resolve_padding_border_axes_opt(
  style : LayoutStyle,
  cb_width : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> F64Pair {
  let pad = resolve_style_padding_opt(style, cb_width, calc)
  let bdr = resolve_style_border_opt(style, cb_width, calc)
  {
    a: pad.horizontal() + bdr.horizontal(),
    b: pad.vertical() + bdr.vertical(),
  }
}

///|
#inline
fn resolve_box_sizing_adjustment_opt(
  style : LayoutStyle,
  cb_width : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> F64Pair {
  match style.box_sizing {
    ContentBox => resolve_padding_border_axes_opt(style, cb_width, calc)
    BorderBox => { a: 0.0, b: 0.0, }
  }
}

///|
#inline
fn resolve_content_box_inset_opt(
  style : LayoutStyle,
  cb_width : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> F64Quad {
  let pad = resolve_style_padding_opt(style, cb_width, calc)
  let bdr = resolve_style_border_opt(style, cb_width, calc)
  let (gx, gy) = style_scrollbar_gutter(style)
  let l = pad.left +
    bdr.left +
    (if style.writing_direction.is_rtl() { gx } else { 0.0 })
  let r = pad.right +
    bdr.right +
    (if style.writing_direction.is_rtl() { 0.0 } else { gx })
  let t = pad.top + bdr.top
  let b = pad.bottom + bdr.bottom + gy
  { l, r, t, b, }
}

///|
#inline
fn resolve_style_row_gap_opt(
  style : LayoutStyle,
  cb_height : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> Double {
  match style.row_gap_dim {
    None => if style.row_gap != 0.0 { style.row_gap } else { style.gap }
    Some(dim) => {
      let r = resolve_dim_opt_with_calc(dim, cb_height, calc)
      if r.is_some() && r.0 > 0.0 {
        r.0
      } else {
        0.0
      }
    }
  }
}

///|
#inline
fn resolve_style_column_gap_opt(
  style : LayoutStyle,
  cb_width : OptF64,
  calc : ((Int32, Double) -> Double)?,
) -> Double {
  match style.column_gap_dim {
    None => if style.column_gap != 0.0 { style.column_gap } else { style.gap }
    Some(dim) => {
      let r = resolve_dim_opt_with_calc(dim, cb_width, calc)
      if r.is_some() && r.0 > 0.0 {
        r.0
      } else {
        0.0
      }
    }
  }
}

///|
#inline
fn style_sized_axes_opt(
  style : LayoutStyle,
  parent_w : OptF64,
  parent_h : OptF64,
) -> OptF64Pair {
  let adj = resolve_box_sizing_adjustment_opt(
    style,
    parent_w,
    active_calc_resolver.val,
  )
  let w0 = flex_resolve_dim_opt(style.width, parent_w)
  let h0 = flex_resolve_dim_opt(style.height, parent_h)
  let w = if w0.is_some() {
    w0
  } else {
    OptF64::from_opt(style.intrinsic_width)
  }
  let h = if h0.is_some() {
    h0
  } else {
    OptF64::from_opt(style.intrinsic_height)
  }
  let ratio = match style.aspect_ratio {
    Some(r) if r > 0.0 => r
    _ => 0.0
  }
  let w2 = ar_transfer_w_opt(w, h, ratio)
  let h2 = ar_transfer_h_opt(w, h, ratio)
  let w2b = if w0.is_some() || (w.is_none() && w2.is_some()) {
    w2.add(adj.a)
  } else {
    w2
  }
  let h2b = if h0.is_some() || (h.is_none() && h2.is_some()) {
    h2.add(adj.b)
  } else {
    h2
  }
  let min_w0 = flex_resolve_dim_opt(style.min_width, parent_w)
  let min_h0 = flex_resolve_dim_opt(style.min_height, parent_h)
  let max_w0 = flex_resolve_dim_opt(style.max_width, parent_w)
  let max_h0 = flex_resolve_dim_opt(style.max_height, parent_h)
  let min_w = ar_transfer_w_opt(min_w0, min_h0, ratio).add(adj.a)
  let min_h = ar_transfer_h_opt(min_w0, min_h0, ratio).add(adj.b)
  let max_w = ar_transfer_w_opt(max_w0, max_h0, ratio).add(adj.a)
  let max_h = ar_transfer_h_opt(max_w0, max_h0, ratio).add(adj.b)
  {
    a: flex_clamp_opt(w2b, min_w, max_w),
    b: flex_clamp_opt(h2b, min_h, max_h),
  }
}

///|
#inline
fn oof_axis_imcb_opt(
  cb_size : Double,
  inset_start : OptF64,
  inset_end : OptF64,
  static_pos : AxisStaticPosition,
  reversed : Bool,
) -> F64Pair {
  let end_edge : AxisStaticEdge = if reversed { Start } else { End }
  let (s0, e0, weaker) : (Double, Double, AxisStaticEdge) = if inset_start.is_some() &&
    inset_end.is_some() {
    (inset_start.0, cb_size - inset_end.0, end_edge)
  } else if inset_start.is_some() {
    (inset_start.0, cb_size, End)
  } else if inset_end.is_some() {
    (0.0, cb_size - inset_end.0, Start)
  } else {
    let (sp_s, sp_e) = match static_pos.edge {
      Start => (static_pos.area_start, cb_size)
      End => (0.0, static_pos.area_end)
      Center => {
        let center = (static_pos.area_start + static_pos.area_end) / 2.0
        let d_start = center
        let d_end = cb_size - center
        let abs_s = if d_start < 0.0 { 0.0 - d_start } else { d_start }
        let abs_e = if d_end < 0.0 { 0.0 - d_end } else { d_end }
        if abs_s <= abs_e {
          (0.0, 2.0 * d_start)
        } else {
          (cb_size - 2.0 * d_end, cb_size)
        }
      }
    }
    (sp_s, sp_e, end_edge)
  }
  if e0 < s0 {
    match weaker {
      Start => { a: e0, b: e0, }
      End | Center => { a: s0, b: s0, }
    }
  } else {
    { a: s0, b: e0, }
  }
}

///|
#inline
fn oof_axis_is_stretch_sized_opt(
  inset_start : OptF64,
  inset_end : OptF64,
  align : AlignItems,
  is_replaced : Bool,
  is_table : Bool,
) -> Bool {
  if inset_start.is_some() && inset_end.is_some() {
    match align.keyword() {
      Stretch => true
      Normal => !is_replaced && !is_table
      _ => false
    }
  } else {
    false
  }
}

///|
#inline
fn oof_axis_position_opt(
  imcb_s : Double,
  imcb_e : Double,
  inset_start : OptF64,
  inset_end : OptF64,
  static_pos : AxisStaticPosition,
  align : AlignItems,
  reversed : Bool,
  size : Double,
  rm_s : Double,
  rm_e : Double,
  auto_s : Bool,
  auto_e : Bool,
  cb_size : Double,
  is_scroll_axis : Bool,
) -> Double {
  let start_edge : AxisStaticEdge = if reversed { End } else { Start }
  if inset_start.is_none() && inset_end.is_none() {
    let mbox = size + rm_s + rm_e
    if (static_pos.safe || align.is_safe()) && mbox > imcb_e - imcb_s {
      oof_align_in_line(imcb_s, imcb_e, mbox, start_edge) + rm_s
    } else {
      oof_align_in_line(
        static_pos.area_start,
        static_pos.area_end,
        mbox,
        static_pos.edge,
      ) +
      rm_s
    }
  } else if inset_start.is_some() && inset_end.is_none() {
    imcb_s + rm_s
  } else if inset_start.is_none() && inset_end.is_some() {
    imcb_e - size - rm_e
  } else {
    if auto_s || auto_e {
      return imcb_s + rm_s
    }
    let mbox = size + rm_s + rm_e
    let imcb_size = imcb_e - imcb_s
    if align.is_safe() && mbox > imcb_size {
      return oof_align_in_line(imcb_s, imcb_e, mbox, start_edge) + rm_s
    }
    let edge = oof_alignment_physical_edge(align, reversed)
    if align.is_safe() || align.keyword() == Normal || mbox <= imcb_size {
      oof_align_in_line(imcb_s, imcb_e, mbox, edge) + rm_s
    } else {
      let limit_s = if imcb_s < 0.0 { imcb_s } else { 0.0 }
      let limit_e = if imcb_e > cb_size { imcb_e } else { cb_size }
      if is_scroll_axis || mbox <= limit_e - limit_s {
        let start = oof_align_in_line(imcb_s, imcb_e, mbox, edge)
        let hi = if is_scroll_axis && !reversed {
          start
        } else if start > limit_e - mbox {
          limit_e - mbox
        } else {
          start
        }
        let bounded = if is_scroll_axis && reversed {
          hi
        } else if hi < limit_s {
          limit_s
        } else {
          hi
        }
        bounded + rm_s
      } else {
        oof_align_in_line(limit_s, limit_e, mbox, start_edge) + rm_s
      }
    }
  }
}

///|
/// Unboxed 16-byte `AvailableSpace` (`tag: 0=Definite, 1=MinContent, 2=MaxContent`).
#valtype
priv struct CompactAvail {
  tag : Int32
  val : Double
}

///|
#inline
fn CompactAvail::definite(val : Double) -> CompactAvail {
  { tag: 0, val, }
}

///|
#inline
fn CompactAvail::min_content() -> CompactAvail {
  { tag: 1, val: 0.0, }
}

///|
#inline
fn CompactAvail::max_content() -> CompactAvail {
  { tag: 2, val: 0.0, }
}

///|
#inline
fn CompactAvail::is_definite(self : CompactAvail) -> Bool {
  self.tag == 0
}

///|
#inline
fn CompactAvail::definite_opt(self : CompactAvail) -> OptF64 {
  if self.tag == 0 {
    OptF64::some(self.val)
  } else {
    OptF64::none()
  }
}

///|
#inline
fn CompactAvail::is_min_content(self : CompactAvail) -> Bool {
  self.tag == 1
}

///|
#inline
fn CompactAvail::is_max_content(self : CompactAvail) -> Bool {
  self.tag == 2
}

///|
#inline
fn avail_to_compact(a : AvailableSpace) -> CompactAvail {
  match a {
    Definite(v) => { tag: 0, val: v, }
    MinContent => { tag: 1, val: 0.0, }
    MaxContent => { tag: 2, val: 0.0, }
  }
}

///|
#inline
fn compact_to_avail(c : CompactAvail) -> AvailableSpace {
  if c.tag == 0 {
    Definite(c.val)
  } else if c.tag == 1 {
    MinContent
  } else {
    MaxContent
  }
}

///|
/// Unboxed sizing-keyword resolution (`tag: 0=None, 1=Exact, 2=MeasureDefinite,
/// 3=MeasureMinContent, 4=MeasureMaxContent`).
#valtype
priv struct SizingKeywordFast {
  tag : Int32
  val : Double
}

///|
#inline
fn SizingKeywordFast::none() -> SizingKeywordFast {
  { tag: 0, val: 0.0, }
}

///|
#inline
fn SizingKeywordFast::measure_avail(self : SizingKeywordFast) -> CompactAvail {
  if self.tag == 2 {
    CompactAvail::definite(self.val)
  } else if self.tag == 3 {
    CompactAvail::min_content()
  } else {
    CompactAvail::max_content()
  }
}

///|
#inline
fn resolve_sizing_keyword_fast(
  dim : Dimension,
  stretch_size : OptF64,
  percent_basis : OptF64,
) -> SizingKeywordFast {
  match dim {
    MinContent => { tag: 3, val: 0.0, }
    MaxContent => { tag: 4, val: 0.0, }
    FitContent(px) => { tag: 2, val: px, }
    FitContentPercent(p) =>
      if percent_basis.is_some() {
        { tag: 2, val: percent_basis.0 * p, }
      } else {
        SizingKeywordFast::none()
      }
    FitContentKeyword =>
      if stretch_size.is_some() {
        { tag: 2, val: stretch_size.0, }
      } else {
        SizingKeywordFast::none()
      }
    Stretch =>
      if stretch_size.is_some() {
        { tag: 1, val: stretch_size.0, }
      } else {
        SizingKeywordFast::none()
      }
    Auto | Content | Length(_) | Percent(_) | Fr(_) | Calc(_) =>
      SizingKeywordFast::none()
  }
}
