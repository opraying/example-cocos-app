///|
/// Lossless lowering from `@Tailwind.ResolvedStyle` + `StylePatch` layers into `@Taffy.LayoutStyle`.
/// Preserves `RowReverse`, `ColumnReverse`, `WrapReverse`, `Position::Static`, CSS Grid tracks,
/// `BoxSizing`, `AspectRatio`, logical start/end insets, and `%` dimensions.

///|
/// Convert a resolved Tailwind style + optional lowest-priority `base_patch` and highest-priority
/// `inline_patch` into a lossless `@Taffy.LayoutStyle`.
pub fn to_taffy_style(
  resolved : @Tailwind.ResolvedStyle,
  base_patch? : StylePatch,
  inline_patch? : StylePatch,
  default_row~ : Bool = false,
  rtl~ : Bool = false,
  viewport_w~ : Double = 1024.0,
  viewport_h~ : Double = 768.0,
  parent_space_x? : Double,
  parent_space_y? : Double,
  safe_area~ : (Double, Double, Double, Double) = (0.0, 0.0, 0.0, 0.0),
) -> @Taffy.LayoutStyle {
  let effective_base = mask_base_patch_by_inline(base_patch, inline_patch)
  to_taffy_style_premasked(
    resolved,
    effective_base,
    inline_patch,
    default_row~,
    rtl~,
    viewport_w~,
    viewport_h~,
    parent_space_x?,
    parent_space_y?,
    safe_area~,
  )
}

///|
fn to_taffy_style_premasked(
  resolved : @Tailwind.ResolvedStyle,
  effective_base : StylePatch?,
  inline_patch : StylePatch?,
  default_row~ : Bool = false,
  default_align_center~ : Bool = false,
  rtl~ : Bool = false,
  viewport_w~ : Double = 1024.0,
  viewport_h~ : Double = 768.0,
  parent_space_x? : Double,
  parent_space_y? : Double,
  safe_area~ : (Double, Double, Double, Double) = (0.0, 0.0, 0.0, 0.0),
) -> @Taffy.LayoutStyle {
  let base = @Taffy.LayoutStyle::default()
  let eff_default_align_center = default_align_center &&
    !(inline_patch is Some(ip) && ip.align_items is Unset)
  let st = LayoutStyleBuf::new(base, default_row, eff_default_align_center, rtl)
  // 1. Lowest-priority component base defaults (masked by inline `Unset`).
  if effective_base is Some(bp) {
    st.apply_patch(bp, viewport_w, viewport_h)
  }
  // 2. Parent space-x/y-* margins (overridable by child classes/inline).
  match (parent_space_x, parent_space_y) {
    (Some(sx), Some(sy)) => st.margin = { ..st.margin, left: sx, top: sy, }
    (Some(sx), None) => st.margin = { ..st.margin, left: sx, }
    (None, Some(sy)) => st.margin = { ..st.margin, top: sy, }
    (None, None) => ()
  }
  // 3. Resolved Tailwind classes.
  if resolved.display is Some(d) {
    st.display = tw_display_to_taffy(d)
    if (d == Flex || d == InlineFlex) && resolved.flex_direction is None {
      st.flex_direction = @Taffy.FlexDirection::Row
    }
  }
  if resolved.position is Some(p) {
    st.position = tw_position_to_taffy(p)
  }
  match resolved.box_sizing {
    Some(BorderBox) => st.box_sizing = @Taffy.BoxSizing::BorderBox
    Some(ContentBox) => st.box_sizing = @Taffy.BoxSizing::ContentBox
    None => ()
  }
  if resolved.flex_direction is Some(d) {
    st.flex_direction = tw_flex_dir_to_taffy(d)
  }
  if resolved.flex_wrap is Some(w) {
    st.flex_wrap = tw_flex_wrap_to_taffy(w)
  }
  if resolved.flex_grow is Some(g) {
    st.flex_grow = g
  }
  if resolved.flex_shrink is Some(s) {
    st.flex_shrink = s
  }
  if resolved.flex_basis is Some(b) {
    st.flex_basis = css_length_to_taffy_dim(b, viewport_w, viewport_h)
  }
  if resolved.align_items is Some(a) {
    st.align_items = tw_align_items_to_taffy(a)
  }
  if resolved.align_self is Some(a) {
    st.align_self = tw_align_self_to_taffy(a)
  }
  if resolved.align_content is Some(a) {
    st.align_content = tw_align_content_to_taffy(a)
  }
  if resolved.justify_content is Some(j) {
    st.justify_content = tw_justify_to_taffy(j)
  }
  if resolved.width is Some(w) {
    st.width = css_length_to_taffy_dim(w, viewport_w, viewport_h)
  }
  if resolved.height is Some(h) {
    st.height = css_length_to_taffy_dim(h, viewport_w, viewport_h)
  }
  if resolved.min_width is Some(w) {
    st.min_width = css_length_to_taffy_dim(w, viewport_w, viewport_h)
  }
  if resolved.max_width is Some(w) {
    st.max_width = css_length_to_taffy_dim(w, viewport_w, viewport_h)
  }
  if resolved.min_height is Some(h) {
    st.min_height = css_length_to_taffy_dim(h, viewport_w, viewport_h)
  }
  if resolved.max_height is Some(h) {
    st.max_height = css_length_to_taffy_dim(h, viewport_w, viewport_h)
  }
  if resolved.aspect_ratio is Some(ar) {
    st.aspect_ratio = Some(ar)
  }
  // Padding (with logical start/end).
  let p_left_len = if rtl {
    match resolved.padding_end {
      Some(_) => resolved.padding_end
      None => resolved.padding_left
    }
  } else {
    match resolved.padding_start {
      Some(_) => resolved.padding_start
      None => resolved.padding_left
    }
  }
  let p_right_len = if rtl {
    match resolved.padding_start {
      Some(_) => resolved.padding_start
      None => resolved.padding_right
    }
  } else {
    match resolved.padding_end {
      Some(_) => resolved.padding_end
      None => resolved.padding_right
    }
  }
  let pad_has_pct = resolved.padding_top is Some(Percent(_)) ||
    p_right_len is Some(Percent(_)) ||
    resolved.padding_bottom is Some(Percent(_)) ||
    p_left_len is Some(Percent(_))
  let cur_pad = st.padding
  if resolved.padding_top is Some(_) ||
    p_right_len is Some(_) ||
    resolved.padding_bottom is Some(_) ||
    p_left_len is Some(_) {
    st.padding = {
      top: css_length_to_edge_px(resolved.padding_top, cur_pad.top),
      right: css_length_to_edge_px(p_right_len, cur_pad.right),
      bottom: css_length_to_edge_px(resolved.padding_bottom, cur_pad.bottom),
      left: css_length_to_edge_px(p_left_len, cur_pad.left),
    }
  }
  if pad_has_pct {
    st.padding_dim = Some({
      top: css_length_to_edge_dim(
        resolved.padding_top,
        @Taffy.Dimension::length(cur_pad.top),
      ),
      right: css_length_to_edge_dim(
        p_right_len,
        @Taffy.Dimension::length(cur_pad.right),
      ),
      bottom: css_length_to_edge_dim(
        resolved.padding_bottom,
        @Taffy.Dimension::length(cur_pad.bottom),
      ),
      left: css_length_to_edge_dim(
        p_left_len,
        @Taffy.Dimension::length(cur_pad.left),
      ),
    })
  }
  // Additive safe-area padding insets (`p-safe`, `px-safe`, `py-safe`, `pt-safe`, `pr-safe`, `pb-safe`, `pl-safe`).
  if resolved.has_safe_area_padding() && safe_area != (0.0, 0.0, 0.0, 0.0) {
    let sa_t = if resolved.safe_area_top && safe_area.0 > 0.0 {
      safe_area.0
    } else {
      0.0
    }
    let sa_r = if resolved.safe_area_right && safe_area.1 > 0.0 {
      safe_area.1
    } else {
      0.0
    }
    let sa_b = if resolved.safe_area_bottom && safe_area.2 > 0.0 {
      safe_area.2
    } else {
      0.0
    }
    let sa_l = if resolved.safe_area_left && safe_area.3 > 0.0 {
      safe_area.3
    } else {
      0.0
    }
    if sa_t > 0.0 || sa_r > 0.0 || sa_b > 0.0 || sa_l > 0.0 {
      let next_pad : @Taffy.Edges = {
        top: st.padding.top + sa_t,
        right: st.padding.right + sa_r,
        bottom: st.padding.bottom + sa_b,
        left: st.padding.left + sa_l,
      }
      st.padding = next_pad
      match st.padding_dim {
        Some(pd) =>
          st.padding_dim = Some({
            top: if sa_t > 0.0 && !(resolved.padding_top is Some(Percent(_))) {
              @Taffy.Dimension::length(next_pad.top)
            } else {
              pd.top
            },
            right: if sa_r > 0.0 && !(p_right_len is Some(Percent(_))) {
              @Taffy.Dimension::length(next_pad.right)
            } else {
              pd.right
            },
            bottom: if sa_b > 0.0 &&
              !(resolved.padding_bottom is Some(Percent(_))) {
              @Taffy.Dimension::length(next_pad.bottom)
            } else {
              pd.bottom
            },
            left: if sa_l > 0.0 && !(p_left_len is Some(Percent(_))) {
              @Taffy.Dimension::length(next_pad.left)
            } else {
              pd.left
            },
          })
        None => ()
      }
    }
  }
  // Margin (with logical start/end and auto).
  let m_left_len = if rtl {
    match resolved.margin_end {
      Some(_) => resolved.margin_end
      None => resolved.margin_left
    }
  } else {
    match resolved.margin_start {
      Some(_) => resolved.margin_start
      None => resolved.margin_left
    }
  }
  let m_right_len = if rtl {
    match resolved.margin_start {
      Some(_) => resolved.margin_start
      None => resolved.margin_right
    }
  } else {
    match resolved.margin_end {
      Some(_) => resolved.margin_end
      None => resolved.margin_right
    }
  }
  if resolved.margin_top is Some(_) ||
    m_right_len is Some(_) ||
    resolved.margin_bottom is Some(_) ||
    m_left_len is Some(_) {
    let cur_mar = st.margin
    st.margin = {
      top: css_length_to_edge_px(resolved.margin_top, cur_mar.top),
      right: css_length_to_edge_px(m_right_len, cur_mar.right),
      bottom: css_length_to_edge_px(resolved.margin_bottom, cur_mar.bottom),
      left: css_length_to_edge_px(m_left_len, cur_mar.left),
    }
    st.margin_auto = {
      top: resolved.margin_top == Some(Auto),
      right: m_right_len == Some(Auto),
      bottom: resolved.margin_bottom == Some(Auto),
      left: m_left_len == Some(Auto),
    }
  }
  // Gaps.
  match resolved.row_gap {
    Some(Points(px)) => {
      st.row_gap = px
      st.row_gap_dim = None
    }
    Some(Percent(pct)) =>
      st.row_gap_dim = Some(@Taffy.Dimension::percent(pct / 100.0))
    _ => ()
  }
  match resolved.column_gap {
    Some(Points(px)) => {
      st.column_gap = px
      st.column_gap_dim = None
    }
    Some(Percent(pct)) =>
      st.column_gap_dim = Some(@Taffy.Dimension::percent(pct / 100.0))
    _ => ()
  }
  // Insets.
  let ins_left = if rtl {
    match resolved.inset_end {
      Some(_) => resolved.inset_end
      None => resolved.left
    }
  } else {
    match resolved.inset_start {
      Some(_) => resolved.inset_start
      None => resolved.left
    }
  }
  let ins_right = if rtl {
    match resolved.inset_start {
      Some(_) => resolved.inset_start
      None => resolved.right
    }
  } else {
    match resolved.inset_end {
      Some(_) => resolved.inset_end
      None => resolved.right
    }
  }
  if resolved.top is Some(_) ||
    ins_right is Some(_) ||
    resolved.bottom is Some(_) ||
    ins_left is Some(_) {
    let cur_ins = st.inset
    st.inset = {
      top: match resolved.top {
        Some(v) => css_length_to_taffy_dim(v, viewport_w, viewport_h)
        None => cur_ins.top
      },
      right: match ins_right {
        Some(v) => css_length_to_taffy_dim(v, viewport_w, viewport_h)
        None => cur_ins.right
      },
      bottom: match resolved.bottom {
        Some(v) => css_length_to_taffy_dim(v, viewport_w, viewport_h)
        None => cur_ins.bottom
      },
      left: match ins_left {
        Some(v) => css_length_to_taffy_dim(v, viewport_w, viewport_h)
        None => cur_ins.left
      },
    }
  }
  // Border box thickness.
  match resolved.border_sides {
    Some(bs) =>
      st.border = {
        top: bs.top_width,
        right: bs.right_width,
        bottom: bs.bottom_width,
        left: bs.left_width,
      }
    None =>
      if resolved.border_width > 0.0 {
        st.border = @Taffy.Edges::all(resolved.border_width)
      }
  }
  // Grid tracks & placement.
  match resolved.grid_col_tracks {
    Some(tracks) => {
      let arr : Array[@Taffy.GridTrackSize] = []
      for t in tracks {
        arr.push(tw_track_to_taffy(t))
      }
      st.grid_template_columns = arr
    }
    None =>
      if resolved.grid_cols is Some(n) && n > 0 {
        let arr : Array[@Taffy.GridTrackSize] = []
        for _ in 0..<n {
          arr.push(@Taffy.GridTrackSize::fr(1.0))
        }
        st.grid_template_columns = arr
      }
  }
  match resolved.grid_row_tracks {
    Some(tracks) => {
      let arr : Array[@Taffy.GridTrackSize] = []
      for t in tracks {
        arr.push(tw_track_to_taffy(t))
      }
      st.grid_template_rows = arr
    }
    None =>
      if resolved.grid_rows is Some(n) && n > 0 {
        let arr : Array[@Taffy.GridTrackSize] = []
        for _ in 0..<n {
          arr.push(@Taffy.GridTrackSize::fr(1.0))
        }
        st.grid_template_rows = arr
      }
  }
  if resolved.grid_auto_flow is Some(f) {
    st.grid_auto_flow = tw_grid_flow_to_taffy(f)
  }
  if resolved.grid_col_start is Some(n) {
    st.grid_column_start = @Taffy.GridLine::line(n)
  }
  match resolved.grid_col_end {
    Some(n) => st.grid_column_end = @Taffy.GridLine::line(n)
    None =>
      if resolved.col_span is Some(span) && span > 0 {
        st.grid_column_end = @Taffy.GridLine::span(span)
      }
  }
  if resolved.grid_row_start is Some(n) {
    st.grid_row_start = @Taffy.GridLine::line(n)
  }
  match resolved.grid_row_end {
    Some(n) => st.grid_row_end = @Taffy.GridLine::line(n)
    None =>
      if resolved.row_span is Some(span) && span > 0 {
        st.grid_row_end = @Taffy.GridLine::span(span)
      }
  }
  // Overflow & stacking.
  match resolved.overflow_x {
    Some(o) => st.overflow_x = tw_overflow_to_taffy(o)
    None =>
      if resolved.overflow_hidden {
        st.overflow_x = @Taffy.LayoutOverflow::Hidden
      }
  }
  match resolved.overflow_y {
    Some(o) => st.overflow_y = tw_overflow_to_taffy(o)
    None =>
      if resolved.overflow_hidden {
        st.overflow_y = @Taffy.LayoutOverflow::Hidden
      }
  }
  st.z_index = resolved.z_index
  st.opacity = resolved.opacity
  st.has_transform = !resolved.transforms.is_empty()
  st.has_filter = resolved.filter is Some(_) ||
    resolved.backdrop_filter is Some(_)
  // 4. Highest-priority inline overrides.
  if inline_patch is Some(ip) {
    st.apply_patch(ip, viewport_w, viewport_h)
  }
  st.finish(base)
}
