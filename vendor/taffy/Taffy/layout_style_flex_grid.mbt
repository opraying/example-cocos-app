/// - **Overlay**: builder-values — Flexbox and CSS Grid track/placement builders for `LayoutStyle`.

///|
/// `LayoutStyle::with_grid_template_columns` layout helper.
pub fn LayoutStyle::with_grid_template_columns(
  self : LayoutStyle,
  cols : ArrayView[Dimension],
) -> LayoutStyle {
  self.with_grid_tracks_columns(grid_tracks_from_dimensions(cols))
}

///|
/// Set explicit column tracks including `minmax(...)`.
pub fn LayoutStyle::with_grid_tracks_columns(
  self : LayoutStyle,
  grid_template_columns : ArrayView[GridTrackSize],
) -> LayoutStyle {
  { ..self, grid_template_columns: grid_template_columns.to_owned(), }
}

///|
/// `LayoutStyle::with_grid_template_rows` layout helper.
pub fn LayoutStyle::with_grid_template_rows(
  self : LayoutStyle,
  rows : ArrayView[Dimension],
) -> LayoutStyle {
  self.with_grid_tracks_rows(grid_tracks_from_dimensions(rows))
}

///|
/// Set explicit row tracks including `minmax(...)`.
pub fn LayoutStyle::with_grid_tracks_rows(
  self : LayoutStyle,
  grid_template_rows : ArrayView[GridTrackSize],
) -> LayoutStyle {
  { ..self, grid_template_rows: grid_template_rows.to_owned(), }
}

///|
/// `LayoutStyle::with_position` layout helper.
pub fn LayoutStyle::with_position(
  self : LayoutStyle,
  position : Position,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    position,
    self.inset,
    self.z_index,
    self.opacity,
    self.has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// `LayoutStyle::with_inset` layout helper.
pub fn LayoutStyle::with_inset(
  self : LayoutStyle,
  inset : InsetEdges,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    inset,
    self.z_index,
    self.opacity,
    self.has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// `LayoutStyle::with_z_index` layout helper.
pub fn LayoutStyle::with_z_index(
  self : LayoutStyle,
  z_index : Int32,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    z_index,
    self.opacity,
    self.has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// `LayoutStyle::with_opacity` layout helper.
pub fn LayoutStyle::with_opacity(
  self : LayoutStyle,
  opacity : Double,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    self.z_index,
    opacity,
    self.has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// `LayoutStyle::with_has_transform` layout helper.
pub fn LayoutStyle::with_has_transform(
  self : LayoutStyle,
  has_transform : Bool,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    self.z_index,
    self.opacity,
    has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// `LayoutStyle::with_has_filter` layout helper.
pub fn LayoutStyle::with_has_filter(
  self : LayoutStyle,
  has_filter : Bool,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    self.z_index,
    self.opacity,
    self.has_transform,
    has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// `LayoutStyle::with_overflow` layout helper.
pub fn LayoutStyle::with_overflow(
  self : LayoutStyle,
  overflow_x : LayoutOverflow,
  overflow_y : LayoutOverflow,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    self.z_index,
    self.opacity,
    self.has_transform,
    self.has_filter,
    overflow_x,
    overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// True when either axis clips descendants (Hidden/Clip/Scroll).

///|
pub fn LayoutStyle::with_aspect_ratio(
  self : LayoutStyle,
  ratio : Double?,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    self.z_index,
    self.opacity,
    self.has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// `LayoutStyle::with_intrinsic_size` layout helper.
pub fn LayoutStyle::with_intrinsic_size(
  self : LayoutStyle,
  width~ : Double?,
  height~ : Double?,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    self.z_index,
    self.opacity,
    self.has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    width,
    height,
    self.margin_auto,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// Fill missing axes from aspect-ratio (CSS width/height). Ratio is w/h.
#inline
pub fn size_apply_aspect_ratio(
  width : Double?,
  height : Double?,
  ratio : Double?,
) -> (Double?, Double?) {
  match ratio {
    None => (width, height)
    Some(r) => {
      if r <= 0.0 {
        return (width, height)
      }
      match (width, height) {
        (Some(_), Some(_)) => (width, height)
        (Some(w), None) => (Some(w), Some(w / r))
        (None, Some(h)) => (Some(h * r), Some(h))
        (None, None) => (None, None)
      }
    }
  }
}

///|
/// Width half of `size_apply_aspect_ratio` (`ratio <= 0.0` = no ratio).
fn ar_transfer_w(width : Double?, height : Double?, ratio : Double) -> Double? {
  if ratio <= 0.0 {
    return width
  }
  match width {
    Some(_) => width
    None =>
      match height {
        Some(h) => Some(h * ratio)
        None => None
      }
  }
}

///|
/// Height half of `size_apply_aspect_ratio` (`ratio <= 0.0` = no ratio).
fn ar_transfer_h(width : Double?, height : Double?, ratio : Double) -> Double? {
  if ratio <= 0.0 {
    return height
  }
  match height {
    Some(_) => height
    None =>
      match width {
        Some(w) => Some(w / ratio)
        None => None
      }
  }
}

///|
/// Prefer style size; if Auto, use replaced intrinsic; apply aspect-ratio +
/// `box-sizing: content-box` adjustment; then clamp by min/max.
#inline
pub fn style_sized_axes(
  style : LayoutStyle,
  parent_w : Double?,
  parent_h : Double?,
) -> (Double?, Double?) {
  let (adj_w, adj_h) = resolve_box_sizing_adjustment(
    style,
    parent_w,
    active_calc_resolver.val,
  )
  fn add_opt(v : Double?, delta : Double) -> Double? {
    match v {
      Some(x) =>
        // `x + 0.0` only differs from `x` for `-0.0`; reuse the box otherwise.
        if delta == 0.0 && x != 0.0 {
          v
        } else {
          Some(x + delta)
        }
      None => None
    }
  }
  let w0 = flex_resolve_dimension(style.width, parent_w)
  let h0 = flex_resolve_dimension(style.height, parent_h)
  let w = match w0 {
    Some(_) => w0
    None => style.intrinsic_width
  }
  let h = match h0 {
    Some(_) => h0
    None => style.intrinsic_height
  }
  // Aspect-ratio transfer per axis without intermediate tuples; identical to
  // `size_apply_aspect_ratio` (a ratio <= 0 or None leaves both axes as is).
  let ratio = match style.aspect_ratio {
    Some(r) if r > 0.0 => r
    _ => 0.0
  }
  let w2 = ar_transfer_w(w, h, ratio)
  let h2 = ar_transfer_h(w, h, ratio)
  let w2b = if w0 is Some(_) || (w is None && w2 is Some(_)) {
    add_opt(w2, adj_w)
  } else {
    w2
  }
  let h2b = if h0 is Some(_) || (h is None && h2 is Some(_)) {
    add_opt(h2, adj_h)
  } else {
    h2
  }
  let min_w0 = flex_resolve_dimension(style.min_width, parent_w)
  let min_h0 = flex_resolve_dimension(style.min_height, parent_h)
  let max_w0 = flex_resolve_dimension(style.max_width, parent_w)
  let max_h0 = flex_resolve_dimension(style.max_height, parent_h)
  let min_w = add_opt(ar_transfer_w(min_w0, min_h0, ratio), adj_w)
  let min_h = add_opt(ar_transfer_h(min_w0, min_h0, ratio), adj_h)
  let max_w = add_opt(ar_transfer_w(max_w0, max_h0, ratio), adj_w)
  let max_h = add_opt(ar_transfer_h(max_w0, max_h0, ratio), adj_h)
  let w3 = flex_clamp_size(w2b, min_w, max_w)
  let h3 = flex_clamp_size(h2b, min_h, max_h)
  (w3, h3)
}

///|
/// Min/max-content stub: when available space is MinContent/MaxContent and the
/// axis is Auto, use replaced intrinsic (same value for min and max lite).
pub fn style_content_size_stub(
  style : LayoutStyle,
  space_w : AvailableSpace,
  space_h : AvailableSpace,
) -> (Double?, Double?) {
  fn axis(
    dim : Dimension,
    space : AvailableSpace,
    intrinsic : Double?,
  ) -> Double? {
    match dim {
      Length(_) | Percent(_) | Fr(_) | Calc(_) => None
      Auto
      | Content
      | MinContent
      | MaxContent
      | FitContent(_)
      | FitContentPercent(_)
      | FitContentKeyword
      | Stretch =>
        match space {
          MinContent | MaxContent => intrinsic
          Definite(_) => None
        }
    }
  }
  size_apply_aspect_ratio(
    axis(style.width, space_w, style.intrinsic_width),
    axis(style.height, space_h, style.intrinsic_height),
    style.aspect_ratio,
  )
}

///|
/// `LayoutStyle::with_margin_auto` layout helper.
pub fn LayoutStyle::with_margin_auto(
  self : LayoutStyle,
  autos : MarginAutos,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    self.z_index,
    self.opacity,
    self.has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    autos,
    self.scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// Horizontal margin:auto — distribute free space (CSS2 §10.3.3 lite).
/// Auto sides share free equally; free ≤ 0 → auto resolves to 0.
pub fn resolve_horizontal_auto_margins(
  content_w : Double,
  border_w : Double,
  margin_left : Double,
  margin_right : Double,
  left_auto : Bool,
  right_auto : Bool,
) -> (Double, Double) {
  let ml0 = if left_auto { 0.0 } else { margin_left }
  let mr0 = if right_auto { 0.0 } else { margin_right }
  if !(left_auto || right_auto) {
    return (margin_left, margin_right)
  }
  let free = content_w - border_w - ml0 - mr0
  if free <= 0.0 {
    return (ml0, mr0)
  }
  match (left_auto, right_auto) {
    (true, true) => (free / 2.0, free / 2.0)
    (true, false) => (free, mr0)
    (false, true) => (ml0, free)
    (false, false) => (ml0, mr0)
  }
}

///|
/// `LayoutStyle::with_scroll_padding` layout helper.
pub fn LayoutStyle::with_scroll_padding(
  self : LayoutStyle,
  scroll_padding : Edges,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    self.z_index,
    self.opacity,
    self.has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    scroll_padding,
    self.scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
/// `LayoutStyle::with_scroll_margin` layout helper.
pub fn LayoutStyle::with_scroll_margin(
  self : LayoutStyle,
  scroll_margin : Edges,
) -> LayoutStyle {
  self.clone_with(
    self.display,
    self.flex_direction,
    self.flex_wrap,
    self.writing_direction,
    self.writing_mode,
    self.flex_grow,
    self.flex_shrink,
    self.flex_basis,
    self.width,
    self.height,
    self.min_width,
    self.min_height,
    self.max_width,
    self.max_height,
    self.padding,
    self.margin,
    self.gap,
    self.align_items,
    self.align_content,
    self.align_self,
    self.css_float,
    self.clear,
    self.grid_template_columns,
    self.grid_template_rows,
    self.position,
    self.inset,
    self.z_index,
    self.opacity,
    self.has_transform,
    self.has_filter,
    self.overflow_x,
    self.overflow_y,
    self.aspect_ratio,
    self.intrinsic_width,
    self.intrinsic_height,
    self.margin_auto,
    self.scroll_padding,
    scroll_margin,
    self.border_collapse,
    self.border,
  )
}

///|
