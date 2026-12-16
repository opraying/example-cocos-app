/// - **Overlay**: c-procedural — Shared CSS sizing keywords (`min-content`, `max-content`, `fit-content`, `stretch`), `BoxSizing`, `scrollbar_width` gutters, and W3C `ScrollableOverflow` helpers (Taffy 0.16.0 `compute/common/**`).

///|
/// Resolution result for an intrinsic or stretch sizing keyword (`taffy/compute/common/sizing_keyword.rs`).
#derive(Eq, Debug)
pub(all) enum SizingKeywordResolution {
  /// Resolve by measuring the item under the given `AvailableSpace`.
  Measure(AvailableSpace)
  /// Resolve directly to an exact border-box size without measuring.
  Exact(Double)
}

///|
/// Format `SizingKeywordResolution` using its debug representation.
pub impl Show for SizingKeywordResolution with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Return `true` when `dim` is an intrinsic or stretch sizing keyword.
pub fn Dimension::is_sizing_keyword(self : Dimension) -> Bool {
  match self {
    MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch => true
    Auto | Content | Length(_) | Percent(_) | Fr(_) | Calc(_) => false
  }
}

///|
/// Resolve a sizing keyword (`min-content`, `max-content`, `fit-content(...)`, `fit-content`,
/// or `stretch`) in one axis (Taffy `resolve_sizing_keyword`).
pub fn resolve_sizing_keyword(
  dim : Dimension,
  stretch_size : Double?,
  percent_basis : Double?,
) -> SizingKeywordResolution? {
  match dim {
    MinContent => Some(Measure(AvailableSpace::MinContent))
    MaxContent => Some(Measure(AvailableSpace::MaxContent))
    FitContent(px) => Some(Measure(AvailableSpace::Definite(px)))
    FitContentPercent(p) =>
      match percent_basis {
        Some(b) => Some(Measure(AvailableSpace::Definite(b * p)))
        None => None
      }
    FitContentKeyword =>
      match stretch_size {
        Some(s) => Some(Measure(AvailableSpace::Definite(s)))
        None => None
      }
    Stretch =>
      match stretch_size {
        Some(s) => Some(Exact(s))
        None => None
      }
    Auto | Content | Length(_) | Percent(_) | Fr(_) | Calc(_) => None
  }
}

///|
/// Return `true` when an `overflow` value establishes a scroll container (`Hidden` or `Scroll`).
pub fn LayoutOverflow::is_scroll_container(self : LayoutOverflow) -> Bool {
  match self {
    Hidden | Scroll => true
    Visible | Clip => false
  }
}

///|
/// Return the `(horizontal_gutter, vertical_gutter)` reserved for classic scrollbars
/// when `overflow` is `Scroll` (transposed axes: vertical scroll reserves horizontal gutter).
#inline
pub fn style_scrollbar_gutter(style : LayoutStyle) -> (Double, Double) {
  let sb = if style.scrollbar_width > 0.0 { style.scrollbar_width } else { 0.0 }
  let gx = if style.overflow_y == Scroll { sb } else { 0.0 }
  let gy = if style.overflow_x == Scroll { sb } else { 0.0 }
  (gx, gy)
}

///|
/// Return `(left, right, top, bottom)` content-box inset = `padding + border + scrollbar_gutter`.
pub fn style_content_box_inset(
  style : LayoutStyle,
) -> (Double, Double, Double, Double) {
  let (gx, gy) = style_scrollbar_gutter(style)
  let left = style.padding.left +
    style.border.left +
    (if style.writing_direction.is_rtl() { gx } else { 0.0 })
  let right = style.padding.right +
    style.border.right +
    (if style.writing_direction.is_rtl() { 0.0 } else { gx })
  let top = style.padding.top + style.border.top
  let bottom = style.padding.bottom + style.border.bottom + gy
  (left, right, top, bottom)
}

///|
/// Scrollable content extent for one axis of a stored box: preserve an exact
/// `0.0` content size when a classic scrollbar gutter consumes the whole
/// client size (so `content == 0` is a real measurement, not the unset
/// sentinel), otherwise fall back to the border-box `size` when unset.
pub fn content_axis_for_box(
  content : Double,
  size : Double,
  border_sum : Double,
  gutter : Double,
) -> Double {
  if content > 0.0 {
    content
  } else if gutter > 0.0 && size - border_sum - gutter <= 0.0 {
    0.0
  } else {
    size
  }
}

///|
/// Return `(horizontal_pb, vertical_pb)` = `padding + border` sum per axis.
pub fn style_padding_border_axes(style : LayoutStyle) -> (Double, Double) {
  (
    style.padding.horizontal() + style.border.horizontal(),
    style.padding.vertical() + style.border.vertical(),
  )
}

///|
/// Return the `box-sizing: content-box` adjustment `(add_w, add_h)` to convert content-box
/// style lengths into border-box sizes (`(0, 0)` for `BorderBox`).
pub fn style_box_sizing_adjustment(style : LayoutStyle) -> (Double, Double) {
  match style.box_sizing {
    ContentBox => style_padding_border_axes(style)
    BorderBox => (0.0, 0.0)
  }
}

///|
/// Physical scrollable overflow rectangle relative to a container's inner border edge.
#valtype
#derive(Eq, Debug)
pub(all) struct OverflowRect {
  left : Double
  top : Double
  right : Double
  bottom : Double
}

///|
/// Zero/empty overflow rectangle.
pub fn OverflowRect::zero() -> OverflowRect {
  { left: 0.0, top: 0.0, right: 0.0, bottom: 0.0, }
}

///|
/// Union two overflow rectangles.
#inline
pub fn OverflowRect::union(
  self : OverflowRect,
  other : OverflowRect,
) -> OverflowRect {
  {
    left: if other.left < self.left {
      other.left
    } else {
      self.left
    },
    top: if other.top < self.top {
      other.top
    } else {
      self.top
    },
    right: if other.right > self.right {
      other.right
    } else {
      self.right
    },
    bottom: if other.bottom > self.bottom {
      other.bottom
    } else {
      self.bottom
    },
  }
}

///|
/// Container metadata for accumulating child scrollable overflow (Taffy `ScrollableOverflowContainer`).
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct ScrollableOverflowContainer {
  parent_is_scroll_container : Bool
  parent_width : Double
  parent_height : Double
  reversed_x : Bool
  reversed_y : Bool
  padding : Edges
}

///|
#valtype
priv struct OvContainerFast {
  parent_is_scroll_container : Bool
  parent_width : Double
  parent_height : Double
  reversed_x : Bool
  reversed_y : Bool
  pad_l : Double
  pad_r : Double
  pad_t : Double
  pad_b : Double
}

///|
#inline
fn ov_container_from_public(c : ScrollableOverflowContainer) -> OvContainerFast {
  {
    parent_is_scroll_container: c.parent_is_scroll_container,
    parent_width: c.parent_width,
    parent_height: c.parent_height,
    reversed_x: c.reversed_x,
    reversed_y: c.reversed_y,
    pad_l: c.padding.left,
    pad_r: c.padding.right,
    pad_t: c.padding.top,
    pad_b: c.padding.bottom,
  }
}

///|
fn compute_scrollable_overflow_contribution_fast(
  loc_x : Double,
  loc_y : Double,
  size_w : Double,
  size_h : Double,
  ov_left : Double,
  ov_top : Double,
  ov_right : Double,
  ov_bottom : Double,
  child_border : Edges,
  child_overflow_x : LayoutOverflow,
  child_overflow_y : LayoutOverflow,
  container : OvContainerFast,
  ml : Double,
  mt : Double,
  mr : Double,
  mb : Double,
) -> OverflowRect {
  let c_left = ov_left + child_border.left
  let c_right = ov_right + child_border.left
  let c_top = ov_top + child_border.top
  let c_bottom = ov_bottom + child_border.top
  let child_is_sc = child_overflow_x.is_scroll_container() ||
    child_overflow_y.is_scroll_container()
  let prop_x = !child_is_sc && child_overflow_x == Visible
  let prop_y = !child_is_sc && child_overflow_y == Visible
  let end_w = if prop_x && c_right > size_w { c_right } else { size_w }
  let end_h = if prop_y && c_bottom > size_h { c_bottom } else { size_h }
  if end_w <= 0.0 || end_h <= 0.0 {
    return OverflowRect::zero()
  }
  let start_x = if prop_x && c_left < 0.0 { c_left } else { 0.0 }
  let start_y = if prop_y && c_top < 0.0 { c_top } else { 0.0 }
  let left = loc_x + start_x
  let right = loc_x + end_w
  let top = loc_y + start_y
  let bottom = loc_y + end_h
  let unreachable_x = if container.reversed_x {
    left >= container.parent_width
  } else {
    right <= 0.0
  }
  let unreachable_y = if container.reversed_y {
    top >= container.parent_height
  } else {
    bottom <= 0.0
  }
  if container.parent_is_scroll_container && (unreachable_x || unreachable_y) {
    return OverflowRect::zero()
  }
  if container.parent_is_scroll_container {
    let mut p_left = left
    let mut p_right = right
    let mut p_top = top
    let mut p_bottom = bottom
    if container.reversed_x {
      let pad_m = container.pad_l + ml
      let cand = loc_x - (if pad_m > 0.0 { pad_m } else { 0.0 })
      if cand < p_left {
        p_left = cand
      }
    } else {
      let pad_m = container.pad_r + mr
      let cand = loc_x + size_w + (if pad_m > 0.0 { pad_m } else { 0.0 })
      if cand > p_right {
        p_right = cand
      }
    }
    if container.reversed_y {
      let pad_m = container.pad_t + mt
      let cand = loc_y - (if pad_m > 0.0 { pad_m } else { 0.0 })
      if cand < p_top {
        p_top = cand
      }
    } else {
      let pad_m = container.pad_b + mb
      let cand = loc_y + size_h + (if pad_m > 0.0 { pad_m } else { 0.0 })
      if cand > p_bottom {
        p_bottom = cand
      }
    }
    { left: p_left, top: p_top, right: p_right, bottom: p_bottom, }
  } else {
    { left, top, right, bottom, }
  }
}

///|
/// Compute one child's physical scrollable overflow contribution in the parent's padding-box frame
/// (Taffy `compute_scrollable_overflow_contribution`).
pub fn compute_scrollable_overflow_contribution(
  loc_x : Double,
  loc_y : Double,
  size_w : Double,
  size_h : Double,
  child_overflow : OverflowRect,
  child_border : Edges,
  child_overflow_x : LayoutOverflow,
  child_overflow_y : LayoutOverflow,
  container : ScrollableOverflowContainer,
  child_margin : Edges,
) -> OverflowRect {
  compute_scrollable_overflow_contribution_fast(
    loc_x,
    loc_y,
    size_w,
    size_h,
    child_overflow.left,
    child_overflow.top,
    child_overflow.right,
    child_overflow.bottom,
    child_border,
    child_overflow_x,
    child_overflow_y,
    ov_container_from_public(container),
    child_margin.left,
    child_margin.top,
    child_margin.right,
    child_margin.bottom,
  )
}

///|
/// Zero-allocation mutable scrollable overflow accumulator used inside container layout hot loops.
#unsafe_cycle_free
priv struct OverflowAcc {
  mut left : Double
  mut top : Double
  mut right : Double
  mut bottom : Double
}

///|
fn OverflowAcc::zero() -> OverflowAcc {
  { left: 0.0, top: 0.0, right: 0.0, bottom: 0.0, }
}

///|
fn OverflowAcc::to_rect(self : OverflowAcc) -> OverflowRect {
  { left: self.left, top: self.top, right: self.right, bottom: self.bottom, }
}

///|
fn OverflowAcc::accumulate_child_fast(
  self : OverflowAcc,
  loc_x : Double,
  loc_y : Double,
  size_w : Double,
  size_h : Double,
  c_ov_l : Double,
  c_ov_t : Double,
  c_ov_r : Double,
  c_ov_b : Double,
  child_border : Edges,
  child_overflow_x : LayoutOverflow,
  child_overflow_y : LayoutOverflow,
  container : OvContainerFast,
  m_l : Double,
  m_t : Double,
  m_r : Double,
  m_b : Double,
) -> Unit {
  let c_left = c_ov_l + child_border.left
  let c_right = c_ov_r + child_border.left
  let c_top = c_ov_t + child_border.top
  let c_bottom = c_ov_b + child_border.top
  let child_is_sc = child_overflow_x.is_scroll_container() ||
    child_overflow_y.is_scroll_container()
  let prop_x = !child_is_sc && child_overflow_x == Visible
  let prop_y = !child_is_sc && child_overflow_y == Visible
  let end_w = if prop_x && c_right > size_w { c_right } else { size_w }
  let end_h = if prop_y && c_bottom > size_h { c_bottom } else { size_h }
  if end_w <= 0.0 || end_h <= 0.0 {
    return
  }
  let start_x = if prop_x && c_left < 0.0 { c_left } else { 0.0 }
  let start_y = if prop_y && c_top < 0.0 { c_top } else { 0.0 }
  let mut left = loc_x + start_x
  let mut right = loc_x + end_w
  let mut top = loc_y + start_y
  let mut bottom = loc_y + end_h
  if container.parent_is_scroll_container {
    let unreachable_x = if container.reversed_x {
      left >= container.parent_width
    } else {
      right <= 0.0
    }
    let unreachable_y = if container.reversed_y {
      top >= container.parent_height
    } else {
      bottom <= 0.0
    }
    if unreachable_x || unreachable_y {
      return
    }
    if container.reversed_x {
      let pad_m = container.pad_l + m_l
      let cand = loc_x - (if pad_m > 0.0 { pad_m } else { 0.0 })
      if cand < left {
        left = cand
      }
    } else {
      let pad_m = container.pad_r + m_r
      let cand = loc_x + size_w + (if pad_m > 0.0 { pad_m } else { 0.0 })
      if cand > right {
        right = cand
      }
    }
    if container.reversed_y {
      let pad_m = container.pad_t + m_t
      let cand = loc_y - (if pad_m > 0.0 { pad_m } else { 0.0 })
      if cand < top {
        top = cand
      }
    } else {
      let pad_m = container.pad_b + m_b
      let cand = loc_y + size_h + (if pad_m > 0.0 { pad_m } else { 0.0 })
      if cand > bottom {
        bottom = cand
      }
    }
  }
  if left < self.left {
    self.left = left
  }
  if top < self.top {
    self.top = top
  }
  if right > self.right {
    self.right = right
  }
  if bottom > self.bottom {
    self.bottom = bottom
  }
}

///|
/// Finalize a container's scrollable overflow rectangle and compute `(content_width, content_height)`
/// matching W3C `scrollWidth` / `scrollHeight` and Taffy `Layout::content_size`.
pub fn finalize_scrollable_overflow(
  rect : OverflowRect,
  padding_box_w : Double,
  padding_box_h : Double,
  reversed_x : Bool,
  reversed_y : Bool,
  is_scroll_container : Bool,
) -> (OverflowRect, Double, Double) {
  let pb_w = if padding_box_w > 0.0 { padding_box_w } else { 0.0 }
  let pb_h = if padding_box_h > 0.0 { padding_box_h } else { 0.0 }
  let mut left = rect.left
  let mut right = rect.right
  let mut top = rect.top
  let mut bottom = rect.bottom
  if is_scroll_container {
    if reversed_x {
      if right > pb_w {
        right = pb_w
      }
    } else {
      left = 0.0
    }
    if reversed_y {
      if bottom > pb_h {
        bottom = pb_h
      }
    } else {
      top = 0.0
    }
  }
  let cw = if is_scroll_container && reversed_x {
    let span = pb_w - (if left < 0.0 { left } else { 0.0 })
    if span > pb_w {
      span
    } else {
      pb_w
    }
  } else {
    let raw = if right > 0.0 { right } else { 0.0 }
    if pb_w > raw {
      pb_w
    } else {
      raw
    }
  }
  let ch = if is_scroll_container && reversed_y {
    let span = pb_h - (if top < 0.0 { top } else { 0.0 })
    if span > pb_h {
      span
    } else {
      pb_h
    }
  } else {
    let raw = if bottom > 0.0 { bottom } else { 0.0 }
    if pb_h > raw {
      pb_h
    } else {
      raw
    }
  }
  ({ left, top, right, bottom, }, cw, ch)
}
