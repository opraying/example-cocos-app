/// - **Overlay**: c-procedural — CSS Grid track alignment (`grid_align_tracks`), item alignment (`justify-items`/`align-items`/`margin:auto`), and final item placement.

///|
/// Internal in-place track alignment helper for public `grid_align_tracks` / `grid_align_tracks_with_sizes`.
fn grid_align_tracks_in_place(
  sizes : Array[Double],
  origin : Double,
  content_box : Double,
  gap : Double,
  alignment : AlignContent,
) -> Array[Double] {
  let n = sizes.length()
  let offsets : Array[Double] = Array::make(n, 0.0)
  if n == 0 {
    return offsets
  }
  let mut used = 0.0
  for i in 0..<n {
    used = used + sizes[i]
  }
  let gap_total = flex_sum_axis_gaps(gap, n)
  let free_raw = content_box - used - gap_total
  let free = match alignment.keyword() {
    Stretch | Normal =>
      if free_raw > 0.0 {
        let add = free_raw / n.to_double()
        for i in 0..<n {
          sizes[i] = sizes[i] + add
        }
        0.0
      } else {
        0.0
      }
    _ => if free_raw > 0.0 { free_raw } else { 0.0 }
  }
  let mut cursor = origin
  for i in 0..<n {
    let spacing = flex_compute_alignment_offset(
      free,
      n,
      0.0,
      alignment,
      false,
      i == 0,
    )
    if i == 0 {
      offsets[i] = cursor + spacing
    } else {
      offsets[i] = cursor + gap + spacing
    }
    cursor = offsets[i] + sizes[i]
  }
  offsets
}

///|
/// Align grid tracks along an axis inside `content_box` according to `AlignContent`,
/// returning `(offsets, aligned_sizes)` where `aligned_sizes` reflects `Stretch` growth.
pub fn grid_align_tracks_with_sizes(
  sizes : ArrayView[Double],
  origin : Double,
  content_box : Double,
  gap : Double,
  alignment : AlignContent,
) -> (Array[Double], Array[Double]) {
  let copy = sizes.to_owned()
  let offsets = grid_align_tracks_in_place(
    copy, origin, content_box, gap, alignment,
  )
  (offsets, copy)
}

///|
/// Align grid tracks along an axis inside `content_box` according to `AlignContent`.
pub fn grid_align_tracks(
  sizes : ArrayView[Double],
  origin : Double,
  content_box : Double,
  gap : Double,
  alignment : AlignContent,
) -> Array[Double] {
  let (offsets, _) = grid_align_tracks_with_sizes(
    sizes, origin, content_box, gap, alignment,
  )
  offsets
}

///|
/// Align an item inside `[area_start, area_start + area_size)` along one axis.
pub fn grid_align_item_within_area(
  area_start : Double,
  area_size : Double,
  alignment : AlignItems,
  resolved_size : Double,
  margin_start : Double,
  margin_end : Double,
) -> Double {
  let non_auto = margin_start + margin_end
  let free = area_size - resolved_size - non_auto
  let eff = if alignment.is_safe() && free < 0.0 {
    AlignItems::Start
  } else {
    alignment.keyword()
  }
  let offset = match eff {
    Stretch | FlexStart | Start | SelfStart | Normal | Baseline => margin_start
    FlexEnd | End | SelfEnd => margin_start + free
    Center => margin_start + free / 2.0
    _ => margin_start
  }
  area_start + offset
}

///|
/// Align interleaved `[Gutter, Track, ...]` tracks inside `content_box_size` per `AlignContent`,
/// supporting RTL reversal and skipping collapsed `auto-fit` tracks (Taffy `alignment.rs`).
fn grid_align_interleaved_tracks(
  content_box_size : Double,
  origin : Double,
  tracks : Array[GridTrack],
  alignment : AlignContent,
  is_rtl : Bool,
) -> Unit {
  let mut used = 0.0
  let mut num_tracks = 0
  for i in 0..<tracks.length() {
    used = used + tracks[i].base_size
    if i % 2 == 1 && !tracks[i].is_collapsed {
      num_tracks = num_tracks + 1
    }
  }
  let free_space = content_box_size - used
  // Upstream `align_tracks`: `apply_alignment_fallback` first (Normal->Stretch,
  // single-track/overflow distributed fallbacks, safe->Start on overflow), then
  // `keyword.reversed()` for RTL (Start<->End, FlexStart<->FlexEnd, Stretch->End;
  // Normal/Center/Space* unchanged). Reversing before the fallback (or not at all
  // for Normal) loses the End offset for default `normal` RTL grids.
  let eff_align : AlignContent = if is_rtl {
    match flex_apply_alignment_fallback(free_space, num_tracks, alignment) {
      Start | Stretch => End
      End => Start
      FlexStart => FlexEnd
      FlexEnd => FlexStart
      SafeStart => SafeEnd
      SafeEnd => SafeStart
      SafeFlexStart => SafeFlexEnd
      SafeFlexEnd => SafeFlexStart
      other => other
    }
  } else {
    alignment
  }
  let empty_off = if num_tracks == 0 {
    flex_compute_alignment_offset(free_space, 0, 0.0, eff_align, false, true)
  } else {
    0.0
  }
  let mut cursor = origin + empty_off
  let mut seen = false
  let n = tracks.length()
  for step in 0..<n {
    let idx = if is_rtl { n - 1 - step } else { step }
    let trk = tracks[idx]
    let is_gutter = idx % 2 == 0
    let is_non_collapsed = !is_gutter && !trk.is_collapsed
    let is_first = is_non_collapsed && !seen
    let off = if is_non_collapsed {
      flex_compute_alignment_offset(
        free_space, num_tracks, 0.0, eff_align, false, is_first,
      )
    } else {
      0.0
    }
    trk.offset = cursor + off
    cursor = cursor + off + trk.base_size
    if is_non_collapsed {
      seen = true
    }
  }
}

///|
/// Resolve `margin: auto` along one grid item axis (handles both horizontal & vertical).
fn grid_resolve_axis_auto_margins(
  area_size : Double,
  box_size : Double,
  m_start : Double,
  m_end : Double,
  start_auto : Bool,
  end_auto : Bool,
) -> (Double, Double) {
  let ms0 = if start_auto { 0.0 } else { m_start }
  let me0 = if end_auto { 0.0 } else { m_end }
  if !(start_auto || end_auto) {
    return (m_start, m_end)
  }
  let free = area_size - box_size - ms0 - me0
  if free <= 0.0 {
    return (ms0, me0)
  }
  match (start_auto, end_auto) {
    (true, true) => (free / 2.0, free / 2.0)
    (true, false) => (free, me0)
    (false, true) => (ms0, free)
    (false, false) => (ms0, me0)
  }
}

///|
/// Align, size, perform final layout, and position one placed grid item inside its grid area.
fn grid_align_and_position_item_full(
  tree : LayoutTree,
  item : GridItemState,
  area_left : Double,
  area_top : Double,
  area_w : Double,
  area_h : Double,
  is_rtl : Bool,
  padding_box_inset_left : Double,
  padding_box_inset_top : Double,
  overflow_container : OvContainerFast,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> OverflowRect {
  let style = tree.style(item.node)
  let area_w_opt = OptF64::some(area_w)
  let area_h_opt = OptF64::some(area_h)
  let pb = resolve_padding_border_axes_opt(
    style,
    area_w_opt,
    tree.calc_resolver,
  )
  let pb_w = pb.a
  let pb_h = pb.b
  let adj = resolve_box_sizing_adjustment_opt(
    style,
    area_w_opt,
    tree.calc_resolver,
  )
  let adj_w = adj.a
  let adj_h = adj.b
  let sw0 = flex_resolve_dim_opt(style.width, area_w_opt)
  let sh0 = flex_resolve_dim_opt(style.height, area_h_opt)
  let s1 = size_apply_aspect_ratio_opt(
    if sw0.is_some() {
      sw0
    } else {
      OptF64::from_opt(style.intrinsic_width)
    },
    if sh0.is_some() {
      sh0
    } else {
      OptF64::from_opt(style.intrinsic_height)
    },
    style.aspect_ratio,
  )
  let inherent_w = if sw0.is_some() ||
    (style.intrinsic_width is None && s1.a.is_some()) {
    s1.a.add(adj_w)
  } else {
    s1.a
  }
  let inherent_h = if sh0.is_some() ||
    (style.intrinsic_height is None && s1.b.is_some()) {
    s1.b.add(adj_h)
  } else {
    s1.b
  }
  let min_w_raw = flex_resolve_dim_opt(style.min_width, area_w_opt)
    .add(adj_w)
    .max_floor(pb_w)
  let min_w_raw = if min_w_raw.is_some() {
    min_w_raw
  } else {
    OptF64::some(pb_w)
  }
  let min_h_raw = flex_resolve_dim_opt(style.min_height, area_h_opt)
    .add(adj_h)
    .max_floor(pb_h)
  let min_h_raw = if min_h_raw.is_some() {
    min_h_raw
  } else {
    OptF64::some(pb_h)
  }
  let min_pair = size_apply_aspect_ratio_opt(
    min_w_raw,
    min_h_raw,
    style.aspect_ratio,
  )
  let min_w = min_pair.a
  let min_h = min_pair.b
  let max_ar = size_apply_aspect_ratio_opt(
    flex_resolve_dim_opt(style.max_width, area_w_opt),
    flex_resolve_dim_opt(style.max_height, area_h_opt),
    style.aspect_ratio,
  )
  let max_w = max_ar.a.add(adj_w)
  let max_h = max_ar.b.add(adj_h)
  let is_replaced = style.item_is_replaced ||
    style.intrinsic_width is Some(_) ||
    style.intrinsic_height is Some(_)
  let justify : AlignItems = match item.justify_self {
    Normal =>
      if inherent_w.is_some() || style.width.is_sizing_keyword() || is_replaced {
        AlignItems::FlexStart
      } else {
        AlignItems::Stretch
      }
    other => other
  }
  let align : AlignItems = match item.align_self {
    Normal =>
      if inherent_h.is_some() ||
        style.height.is_sizing_keyword() ||
        style.aspect_ratio is Some(_) ||
        is_replaced {
        AlignItems::FlexStart
      } else {
        AlignItems::Stretch
      }
    other => other
  }
  let m = resolve_style_margin_opt(style, area_w_opt, tree.calc_resolver)
  let ma = style.margin_auto
  let non_auto_ml = if ma.left { 0.0 } else { m.left }
  let non_auto_mr = if ma.right { 0.0 } else { m.right }
  let non_auto_mt = if ma.top { 0.0 } else { m.top }
  let non_auto_mb = if ma.bottom { 0.0 } else { m.bottom }
  let avail_w_inner = if area_w - non_auto_ml - non_auto_mr > 0.0 {
    area_w - non_auto_ml - non_auto_mr
  } else {
    0.0
  }
  let avail_h_inner = if area_h - non_auto_mt - non_auto_mb - item.baseline_shim >
    0.0 {
    area_h - non_auto_mt - non_auto_mb - item.baseline_shim
  } else {
    0.0
  }
  // Resolve sizing keywords on grid item (`min-content`, `max-content`, `fit-content`, `stretch`).
  let kw_w = if inherent_w.is_none() {
    resolve_sizing_keyword_fast(
      style.width,
      OptF64::some(avail_w_inner),
      area_w_opt,
    )
  } else {
    SizingKeywordFast::none()
  }
  let kw_h = if inherent_h.is_none() {
    resolve_sizing_keyword_fast(
      style.height,
      OptF64::some(avail_h_inner),
      area_h_opt,
    )
  } else {
    SizingKeywordFast::none()
  }
  let mut w_opt : OptF64 = if inherent_w.is_some() {
    inherent_w
  } else if kw_w.tag == 1 {
    OptF64::some(kw_w.val)
  } else if kw_w.tag >= 2 {
    let out = tree.measure_child_size_fast(
      item.node,
      InherentSize,
      Horizontal,
      OptF64::none(),
      OptF64::none(),
      area_w_opt,
      area_h_opt,
      kw_w.measure_avail(),
      CompactAvail::definite(avail_h_inner),
      false,
      false,
      measure,
    )
    OptF64::some(out.width)
  } else if justify == Stretch && !ma.left && !ma.right {
    OptF64::some(avail_w_inner)
  } else {
    OptF64::none()
  }
  let mut height_is_definite = true
  let mut h_opt : OptF64 = if inherent_h.is_some() {
    inherent_h
  } else if kw_h.tag == 1 {
    OptF64::some(kw_h.val)
  } else if kw_h.tag >= 2 {
    height_is_definite = false
    let av_w = if w_opt.is_some() { w_opt.0 } else { avail_w_inner }
    let out = tree.measure_child_size_fast(
      item.node,
      InherentSize,
      Vertical,
      w_opt,
      OptF64::none(),
      area_w_opt,
      area_h_opt,
      CompactAvail::definite(av_w),
      kw_h.measure_avail(),
      false,
      false,
      measure,
    )
    OptF64::some(out.height)
  } else if align == Stretch && !ma.top && !ma.bottom {
    OptF64::some(avail_h_inner)
  } else {
    OptF64::none()
  }
  let ar_pair = size_apply_aspect_ratio_opt(w_opt, h_opt, style.aspect_ratio)
  w_opt = flex_clamp_opt(ar_pair.a, min_w, max_w)
  h_opt = flex_clamp_opt(ar_pair.b, min_h, max_h)
  let child_known_h = if height_is_definite { h_opt } else { OptF64::none() }
  let child_out = tree.compute_child_layout_fast(
    item.node,
    PerformLayout,
    InherentSize,
    Both,
    w_opt,
    child_known_h,
    area_w_opt,
    area_h_opt,
    CompactAvail::definite(
      if w_opt.is_some() {
        w_opt.0
      } else {
        avail_w_inner
      },
    ),
    CompactAvail::definite(
      if h_opt.is_some() {
        h_opt.0
      } else {
        avail_h_inner
      },
    ),
    false,
    false,
    measure,
  )
  let final_w = if w_opt.is_some() {
    w_opt.0
  } else {
    flex_clamp_f64_opt(child_out.width, min_w, max_w)
  }
  let final_h = if h_opt.is_some() {
    h_opt.0
  } else {
    flex_clamp_f64_opt(child_out.height, min_h, max_h)
  }
  let (ml, mr) = grid_resolve_axis_auto_margins(
    area_w,
    final_w,
    m.left,
    m.right,
    ma.left,
    ma.right,
  )
  let (mt0, mb) = grid_resolve_axis_auto_margins(
    area_h - item.baseline_shim,
    final_h,
    m.top,
    m.bottom,
    ma.top,
    ma.bottom,
  )
  let mt = mt0 + item.baseline_shim
  let eff_justify : AlignItems = if ma.left || ma.right {
    FlexStart
  } else {
    let j_safe = justify.is_safe()
    let item_rtl = style.writing_direction.is_rtl()
    let j_base = match justify.keyword() {
      SelfStart => if item_rtl != is_rtl { AlignItems::End } else { Start }
      SelfEnd => if item_rtl != is_rtl { AlignItems::Start } else { End }
      other => other
    }
    // `safe` overflow falls back to logical Start (upstream
    // `resolve_self_alignment_safety`), which is the physical right edge in
    // RTL. Resolve it here, before converting to physical keywords for
    // `grid_align_item_within_area` (whose own safe fallback is LTR Start).
    let j_logical = if j_safe && final_w + ml + mr > area_w {
      AlignItems::Start
    } else {
      j_base
    }
    if is_rtl {
      match j_logical {
        Start | FlexStart | Stretch | Normal | Baseline => AlignItems::End
        End | FlexEnd => Start
        other => other
      }
    } else {
      j_logical
    }
  }
  let eff_align : AlignItems = if ma.top || ma.bottom {
    FlexStart
  } else {
    align
  }
  let x0 = grid_align_item_within_area(
    area_left, area_w, eff_justify, final_w, ml, mr,
  )
  let y0 = grid_align_item_within_area(
    area_top, area_h, eff_align, final_h, mt, mb,
  )
  let rel = if style.position.is_relative() {
    // Relative inset precedence follows the container writing direction:
    // `right` wins over `left` in RTL (`resolve_relative_inset`).
    flex_relative_offset_opt(
      style.inset,
      OptF64::some(area_w),
      OptF64::some(area_h),
      is_rtl,
    )
  } else {
    { a: 0.0, b: 0.0, }
  }
  let x = x0 + rel.a
  let y = y0 + rel.b
  item.y_position = y0
  item.baseline = {
    let raw_base = match child_out.first_baseline {
      Some(b) => b
      None => final_h
    }
    // Scroll containers clamp their first baseline to their border box
    // (upstream `child_first_baseline`).
    if style.overflow_y.is_scroll_container() {
      let clamped = if raw_base > final_h { final_h } else { raw_base }
      OptF64::some(if clamped < 0.0 { 0.0 } else { clamped })
    } else {
      OptF64::some(raw_base)
    }
  }
  // Translate bubbled OOF candidates from child-local to grid-container coordinates.
  if child_out.oof_candidates.length() > 0 {
    let translated : Array[OofCandidate] = []
    for c in child_out.oof_candidates {
      if c.position is Absolute {
        translated.push(oof_candidate_translate(c, x, y))
      } else {
        translated.push(c)
      }
    }
    item.oof_candidates = translated
  }
  let iclip : ClipRect? = if layout_style_clips(style) {
    Some({ x: 0.0, y: 0.0, w: final_w, h: final_h, })
  } else {
    None
  }
  let bdr = resolve_style_border(style, Some(area_w), tree.calc_resolver)
  // A scroll container's reported content size of zero is legitimate
  // (scrollbar gutter can exceed the box); only fall back for non-scroll
  // items whose leaf measure reports no content size.
  let item_is_scroll = style.overflow_x.is_scroll_container() ||
    style.overflow_y.is_scroll_container()
  let child_cw = if child_out.content_width > 0.0 || item_is_scroll {
    child_out.content_width
  } else {
    let cw0 = final_w - bdr.horizontal()
    if cw0 > 0.0 {
      cw0
    } else {
      0.0
    }
  }
  let child_ch = if child_out.content_height > 0.0 || item_is_scroll {
    child_out.content_height
  } else {
    let ch0 = final_h - bdr.vertical()
    if ch0 > 0.0 {
      ch0
    } else {
      0.0
    }
  }
  tree.set_unrounded_layout(item.node, {
    order: item.source_order,
    z_index: style.z_index,
    x,
    y,
    width: final_w,
    height: final_h,
    content_width: child_cw,
    content_height: child_ch,
    clip: iclip,
  })
  compute_scrollable_overflow_contribution_fast(
    x - padding_box_inset_left,
    y - padding_box_inset_top,
    final_w,
    final_h,
    child_out.overflow_left,
    child_out.overflow_top,
    child_out.overflow_right,
    child_out.overflow_bottom,
    bdr,
    style.overflow_x,
    style.overflow_y,
    overflow_container,
    ml,
    mt0,
    mr,
    mb,
  )
}
