/// - **Overlay**: c-procedural — CSS Grid §11.5.1 water-filling extra-space distribution, §11.7.1 `fr` solver, and §11.5.1 item baseline shimming.

///|
fn grid_flush_planned_base(tracks : Array[GridTrack]) -> Unit {
  for trk in tracks {
    trk.base_size = trk.base_size + trk.base_size_planned_increase
    trk.base_size_planned_increase = 0.0
  }
}

///|
fn grid_flush_planned_growth(
  tracks : Array[GridTrack],
  set_inf_growable : Bool,
) -> Unit {
  for trk in tracks {
    if trk.growth_limit_planned_increase > 0.0 {
      if grid_is_inf(trk.growth_limit) {
        trk.growth_limit = trk.base_size + trk.growth_limit_planned_increase
      } else {
        trk.growth_limit = trk.growth_limit + trk.growth_limit_planned_increase
      }
      trk.infinitely_growable = set_inf_growable
    } else {
      trk.infinitely_growable = false
    }
    trk.growth_limit_planned_increase = 0.0
  }
}

///|
#inline
fn grid_track_base_affected(
  t : GridTrack,
  aff_kind : Int32,
  is_flex : Bool,
  axis_inner : OptF64,
) -> Bool {
  let raw = match aff_kind {
    0 => grid_dim_definite_opt(t.min_fn, axis_inner).is_none()
    1 => grid_dim_is_min_content(t.min_fn) || grid_dim_is_max_content(t.min_fn)
    2 => grid_dim_is_max_content(t.min_fn)
    _ => grid_dim_is_auto(t.min_fn) && !grid_dim_is_min_content(t.max_fn)
  }
  if is_flex {
    t.is_flexible() && raw
  } else {
    raw
  }
}

///|
#inline
fn grid_track_base_limit(t : GridTrack, limit_kind : Int32) -> Double {
  match limit_kind {
    0 => t.fit_content_limited_growth_limit()
    1 => t.growth_limit
    _ => GRID_INF
  }
}

///|
#inline
fn grid_track_growth_affected(
  t : GridTrack,
  aff_kind : Int32,
  axis_inner : OptF64,
) -> Bool {
  if aff_kind == 0 {
    grid_dim_definite_opt(t.max_fn, axis_inner).is_none()
  } else {
    grid_dim_is_max_content_alike(t.max_fn) ||
    (grid_dim_uses_percentage(t.max_fn) && axis_inner.is_none())
  }
}

///|
/// CSS Grid §11.5.1 core water-filling space distributor (`distribute_space_up_to_limits`).
/// `dist_mode`:
/// - `0`: maximise tracks (§11.6: all tracks, weight 1, prop=base_size, lim=fit_content_limited_growth_limit)
/// - `1`: base-size pass (uses `is_flex`/`flex_sum`/`aff_kind`/`limit_kind`/`axis_inner`)
/// - `2`: base-size overflow pass (same, limited to intrinsic/max-or-fit tracks when `filter_beyond=true`, lim=fit_content_limit)
/// - `3`: growth-limit pass 1 (infinitely_growable || is_inf(growth_limit), weight 1, prop=gl_or_base, lim=fit_content_limit)
/// - `4`: growth-limit pass 2 (all growth-affected tracks, weight 1, prop=gl_or_base, lim=fit_content_limit)
fn grid_distribute_up_to_limits(
  space_in : Double,
  tracks : Array[GridTrack],
  range_s : Int32,
  range_e : Int32,
  dist_mode : Int32,
  is_flex : Bool,
  use_flex_prop : Bool,
  aff_kind : Int32,
  limit_kind : Int32,
  axis_inner : OptF64,
  filter_beyond : Bool,
  is_minimum_contrib : Bool,
) -> Double {
  let threshold = 0.001
  let mut space = space_in
  let count = range_e - range_s
  if count <= 0 || space <= threshold {
    return space
  }
  let max_iter = count + 1
  for _ in 0..<max_iter {
    if space <= threshold {
      break
    }
    let mut prop_sum = 0.0
    let mut min_inc = GRID_INF
    let mut i = range_s
    while i < range_e && i < tracks.length() {
      let trk = tracks[i]
      let affected = match dist_mode {
        0 => true
        1 => grid_track_base_affected(trk, aff_kind, is_flex, axis_inner)
        2 =>
          grid_track_base_affected(trk, aff_kind, is_flex, axis_inner) &&
          (
            !filter_beyond ||
            (if is_minimum_contrib {
              grid_dim_is_intrinsic(trk.max_fn)
            } else {
              grid_dim_is_max_or_fit_content(trk.max_fn)
            })
          )
        3 =>
          grid_track_growth_affected(trk, aff_kind, axis_inner) &&
          (trk.infinitely_growable || grid_is_inf(trk.growth_limit))
        _ => grid_track_growth_affected(trk, aff_kind, axis_inner)
      }
      if affected {
        let base_val = if dist_mode >= 3 {
          if grid_is_inf(trk.growth_limit) {
            trk.base_size
          } else {
            trk.growth_limit
          }
        } else {
          trk.base_size
        }
        let cur = base_val + trk.item_incurred_increase
        let lim = match dist_mode {
          0 => trk.fit_content_limited_growth_limit()
          1 => grid_track_base_limit(trk, limit_kind)
          _ => trk.fit_content_limit
        }
        if cur < lim {
          let w = if use_flex_prop { trk.flex_factor() } else { 1.0 }
          if w > 0.0 {
            prop_sum = prop_sum + w
            let room = (lim - cur) / w
            if room < min_inc {
              min_inc = room
            }
          }
        }
      }
      i = i + 1
    }
    if prop_sum <= 0.0 {
      break
    }
    let share = space / prop_sum
    let step = if min_inc < share { min_inc } else { share }
    if step <= 0.0 {
      break
    }
    let mut j = range_s
    while j < range_e && j < tracks.length() {
      let trk = tracks[j]
      let affected = match dist_mode {
        0 => true
        1 => grid_track_base_affected(trk, aff_kind, is_flex, axis_inner)
        2 =>
          grid_track_base_affected(trk, aff_kind, is_flex, axis_inner) &&
          (
            !filter_beyond ||
            (if is_minimum_contrib {
              grid_dim_is_intrinsic(trk.max_fn)
            } else {
              grid_dim_is_max_or_fit_content(trk.max_fn)
            })
          )
        3 =>
          grid_track_growth_affected(trk, aff_kind, axis_inner) &&
          (trk.infinitely_growable || grid_is_inf(trk.growth_limit))
        _ => grid_track_growth_affected(trk, aff_kind, axis_inner)
      }
      if affected {
        let w = if use_flex_prop { trk.flex_factor() } else { 1.0 }
        let inc = step * w
        if inc > 0.0 {
          let base_val = if dist_mode >= 3 {
            if grid_is_inf(trk.growth_limit) {
              trk.base_size
            } else {
              trk.growth_limit
            }
          } else {
            trk.base_size
          }
          let lim = match dist_mode {
            0 => trk.fit_content_limited_growth_limit()
            1 => grid_track_base_limit(trk, limit_kind)
            _ => trk.fit_content_limit
          }
          if base_val + trk.item_incurred_increase + inc <= lim + threshold {
            trk.item_incurred_increase = trk.item_incurred_increase + inc
            space = space - inc
          }
        }
      }
      j = j + 1
    }
  }
  space
}

///|
/// Distribute extra space across spanned tracks to `base_size_planned_increase`.
fn grid_distribute_to_base_size(
  is_flex : Bool,
  space : Double,
  tracks : Array[GridTrack],
  range_s : Int32,
  range_e : Int32,
  aff_kind : Int32,
  limit_kind : Int32,
  axis_inner : OptF64,
  is_minimum_contrib : Bool,
) -> Unit {
  if space <= 0.0 {
    return
  }
  let mut any_aff = false
  let mut flex_sum = 0.0
  let mut base_sum = 0.0
  let mut i = range_s
  while i < range_e && i < tracks.length() {
    let t = tracks[i]
    base_sum = base_sum + t.base_size
    if grid_track_base_affected(t, aff_kind, is_flex, axis_inner) {
      any_aff = true
      if is_flex {
        flex_sum = flex_sum + t.flex_factor()
      }
    }
    i = i + 1
  }
  if !any_aff {
    return
  }
  let extra = space - base_sum
  if extra <= 0.0 {
    return
  }
  let use_flex_prop = is_flex && flex_sum > 0.0
  let rem = grid_distribute_up_to_limits(
    extra, tracks, range_s, range_e, 1, is_flex, use_flex_prop, aff_kind, limit_kind,
    axis_inner, false, is_minimum_contrib,
  )
  if rem > 0.000001 {
    let mut beyond_count = 0
    let mut j = range_s
    while j < range_e && j < tracks.length() {
      let t = tracks[j]
      if grid_track_base_affected(t, aff_kind, is_flex, axis_inner) {
        let ok = if is_minimum_contrib {
          grid_dim_is_intrinsic(t.max_fn)
        } else {
          grid_dim_is_max_or_fit_content(t.max_fn)
        }
        if ok {
          beyond_count = beyond_count + 1
        }
      }
      j = j + 1
    }
    ignore(
      grid_distribute_up_to_limits(
        rem,
        tracks,
        range_s,
        range_e,
        2,
        is_flex,
        use_flex_prop,
        aff_kind,
        limit_kind,
        axis_inner,
        beyond_count != 0,
        is_minimum_contrib,
      ),
    )
  }
  let mut k = range_s
  while k < range_e && k < tracks.length() {
    let t = tracks[k]
    if t.item_incurred_increase > t.base_size_planned_increase {
      t.base_size_planned_increase = t.item_incurred_increase
    }
    t.item_incurred_increase = 0.0
    k = k + 1
  }
}

///|
/// Distribute extra space across spanned tracks to `growth_limit_planned_increase`.
fn grid_distribute_to_growth_limit(
  space : Double,
  tracks : Array[GridTrack],
  range_s : Int32,
  range_e : Int32,
  aff_kind : Int32,
  axis_inner : OptF64,
) -> Unit {
  if space <= 0.0 {
    return
  }
  let mut any_aff = false
  let mut cur_sum = 0.0
  let mut i = range_s
  while i < range_e && i < tracks.length() {
    let t = tracks[i]
    cur_sum = cur_sum +
      (if grid_is_inf(t.growth_limit) { t.base_size } else { t.growth_limit })
    if grid_track_growth_affected(t, aff_kind, axis_inner) {
      any_aff = true
    }
    i = i + 1
  }
  if !any_aff {
    return
  }
  let extra = space - cur_sum
  if extra <= 0.0 {
    return
  }
  let rem = grid_distribute_up_to_limits(
    extra, tracks, range_s, range_e, 3, false, false, aff_kind, 0, axis_inner, false,
    false,
  )
  if rem > 0.0 {
    ignore(
      grid_distribute_up_to_limits(
        rem, tracks, range_s, range_e, 4, false, false, aff_kind, 0, axis_inner,
        false, false,
      ),
    )
  }
  let mut k = range_s
  while k < range_e && k < tracks.length() {
    let t = tracks[k]
    if t.item_incurred_increase > t.growth_limit_planned_increase {
      t.growth_limit_planned_increase = t.item_incurred_increase
    }
    t.item_incurred_increase = 0.0
    k = k + 1
  }
}

///|
/// CSS Grid §11.7.1 Find the Size of an `fr` across `tracks[range_s..range_e]`.
fn grid_find_size_of_fr(
  tracks : Array[GridTrack],
  range_s : Int32,
  range_e : Int32,
  space_to_fill : Double,
) -> Double {
  if space_to_fill <= 0.0 {
    return 0.0
  }
  let mut hyp_fr = GRID_INF
  let mut prev_fr = GRID_INF
  let max_iter = range_e - range_s + 1
  for _ in 0..<max_iter {
    let mut used = 0.0
    let mut fr_sum = 0.0
    let mut i = range_s
    while i < range_e && i < tracks.length() {
      let t = tracks[i]
      if t.is_flexible() && t.flex_factor() * hyp_fr >= t.base_size {
        fr_sum = fr_sum + t.flex_factor()
      } else {
        used = used + t.base_size
      }
      i = i + 1
    }
    let leftover = space_to_fill - used
    let denom = if fr_sum < 1.0 { 1.0 } else { fr_sum }
    prev_fr = hyp_fr
    hyp_fr = leftover / denom
    let mut valid = true
    let mut j = range_s
    while j < range_e && j < tracks.length() {
      let t = tracks[j]
      if t.is_flexible() {
        let f = t.flex_factor()
        if !(f * hyp_fr >= t.base_size || f * prev_fr < t.base_size) {
          valid = false
          break
        }
      }
      j = j + 1
    }
    if valid {
      break
    }
  }
  if hyp_fr < 0.0 {
    0.0
  } else {
    hyp_fr
  }
}

///|
#inline(never)
fn grid_item_margin_top(
  st : LayoutStyle,
  inner_w : OptF64,
  calc_resolver : ((Int32, Double) -> Double)?,
) -> Double {
  let m = resolve_style_margin_opt(st, inner_w, calc_resolver)
  if st.margin_auto.top {
    0.0
  } else {
    m.top
  }
}

///|
/// CSS Grid §11.5.1 Shim baseline-aligned items in rows with >= 2 baseline participants.
fn grid_resolve_item_baselines(
  tree : LayoutTree,
  items : Array[GridItemState],
  inner_w : OptF64,
  inner_h : OptF64,
  row_ids : Array[Int32],
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  // Group items by `row_start`.
  row_ids.clear()
  for item in items {
    let st = tree.style(item.node)
    if item.participates_in_baseline(st) {
      let mut seen = false
      for r in row_ids {
        if r == item.row_start {
          seen = true
          break
        }
      }
      if !seen {
        row_ids.push(item.row_start)
      }
    }
  }
  for row_id in row_ids {
    let mut count = 0
    for item in items {
      let st = tree.style(item.node)
      if item.row_start == row_id && item.participates_in_baseline(st) {
        count = count + 1
      }
    }
    if count <= 1 {
      continue
    }
    let mut max_bl = 0.0
    for item in items {
      let st = tree.style(item.node)
      if item.row_start == row_id && item.participates_in_baseline(st) {
        let out = tree.compute_child_layout_fast(
          item.node,
          PerformLayout,
          InherentSize,
          Both,
          OptF64::none(),
          OptF64::none(),
          inner_w,
          inner_h,
          CompactAvail::min_content(),
          CompactAvail::min_content(),
          false,
          false,
          measure,
        )
        let bl_raw = match out.first_baseline {
          Some(b) => b
          None => out.height
        }
        // Scroll containers clamp their baseline to their border box
        // (upstream `child_first_baseline`).
        let bl = if st.overflow_y.is_scroll_container() {
          let clamped = if bl_raw > out.height { out.height } else { bl_raw }
          if clamped < 0.0 {
            0.0
          } else {
            clamped
          }
        } else {
          bl_raw
        }
        item.baseline = OptF64::some(bl)
        let mt = grid_item_margin_top(st, inner_w, tree.calc_resolver)
        let mbl = bl + mt
        if mbl > max_bl {
          max_bl = mbl
        }
      }
    }
    for item in items {
      let st = tree.style(item.node)
      if item.row_start == row_id && item.participates_in_baseline(st) {
        let bl = item.baseline.unwrap_or(0.0)
        let mt = grid_item_margin_top(st, inner_w, tree.calc_resolver)
        item.baseline_shim = max_bl - (bl + mt)
      }
    }
  }
}

///|
