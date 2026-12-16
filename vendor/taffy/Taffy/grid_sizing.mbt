/// - **Overlay**: c-procedural — Full CSS Grid Track Sizing Algorithm (§11.4–11.8: intrinsic sizing across span=1 & span>1 items, flex expansion, auto stretch).

///|
/// Run one span/flex batch of §11.5 Intrinsic Track Sizing (6 sub-steps).
/// Top-level function so batch execution allocates zero closures.
fn grid_track_sizing_run_batch(
  tree : LayoutTree,
  is_inline : Bool,
  avail_axis : CompactAvail,
  inner_w : OptF64,
  inner_h : OptF64,
  axis_inner : OptF64,
  axis_tracks : Array[GridTrack],
  other_tracks : Array[GridTrack],
  items : Array[GridItemState],
  use_base_size : Bool,
  batch_indices : Array[Int32],
  is_flex : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  if batch_indices.length() == 0 {
    return
  }
  // 1. Intrinsic minimums.
  for bi in batch_indices {
    let item = items[bi]
    if !item.crosses_intrinsic(is_inline) {
      continue
    }
    let style = tree.style(item.node)
    let ov_sc = (if is_inline { style.overflow_x } else { style.overflow_y }).is_scroll_container()
    let rs = item.idx_start(is_inline)
    let re = item.idx_end(is_inline)
    let space = if !avail_axis.is_definite() && !ov_sc {
      let min_c = grid_item_minimum_contrib(
        tree, item, is_inline, axis_tracks, other_tracks, inner_w, inner_h, use_base_size,
        measure,
      )
      let mc = grid_item_min_content_contrib(
        tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size, measure,
      )
      let lim_opt = grid_spanned_track_limit(
        item, is_inline, axis_tracks, axis_inner,
      )
      let lim_mc = if lim_opt.is_some() && mc > lim_opt.0 {
        lim_opt.0
      } else {
        mc
      }
      let lim_min = if lim_mc > min_c { lim_mc } else { min_c }
      if is_flex {
        let mut inflex_sum = 0.0
        let mut fr_sum = 0.0
        let mut k = rs
        while k < re && k < axis_tracks.length() {
          if axis_tracks[k].is_flexible() {
            fr_sum = fr_sum + axis_tracks[k].flex_factor()
          } else {
            inflex_sum = inflex_sum + axis_tracks[k].base_size
          }
          k = k + 1
        }
        let scale = if fr_sum < 1.0 { fr_sum } else { 1.0 }
        let excess = if lim_min > inflex_sum {
          lim_min - inflex_sum
        } else {
          0.0
        }
        let scaled = inflex_sum + excess * scale
        if scaled > min_c {
          scaled
        } else {
          min_c
        }
      } else {
        lim_min
      }
    } else {
      grid_item_minimum_contrib(
        tree, item, is_inline, axis_tracks, other_tracks, inner_w, inner_h, use_base_size,
        measure,
      )
    }
    if re - rs == 1 && rs >= 0 && rs < axis_tracks.length() {
      let t = axis_tracks[rs]
      if (!is_flex || t.is_flexible()) &&
        grid_dim_definite_opt(t.min_fn, axis_inner).is_none() {
        let extra = space - t.base_size
        if extra > 0.0 {
          let lim = if ov_sc {
            t.fit_content_limited_growth_limit()
          } else {
            t.growth_limit
          }
          let capped = if !grid_is_inf(lim) && t.base_size + extra > lim {
            let room = lim - t.base_size
            if room > 0.0 {
              room
            } else {
              0.0
            }
          } else {
            extra
          }
          if capped > t.base_size_planned_increase {
            t.base_size_planned_increase = capped
          }
        }
      }
    } else {
      grid_distribute_to_base_size(
        is_flex,
        space,
        axis_tracks,
        rs,
        re,
        0,
        if ov_sc {
          0
        } else {
          1
        },
        axis_inner,
        true,
      )
    }
  }
  grid_flush_planned_base(axis_tracks)
  // 2. Content-based minimums (min-content or max-content min track sizing).
  for bi in batch_indices {
    let item = items[bi]
    let rs = item.idx_start(is_inline)
    let re = item.idx_end(is_inline)
    let mut any_mc = false
    let mut k = rs
    while k < re && k < axis_tracks.length() {
      if grid_dim_is_min_content(axis_tracks[k].min_fn) ||
        grid_dim_is_max_content(axis_tracks[k].min_fn) {
        any_mc = true
        break
      }
      k = k + 1
    }
    if !any_mc {
      continue
    }
    let style = tree.style(item.node)
    let ov_sc = (if is_inline { style.overflow_x } else { style.overflow_y }).is_scroll_container()
    let space = grid_item_min_content_contrib(
      tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size, measure,
    )
    grid_distribute_to_base_size(
      is_flex,
      space,
      axis_tracks,
      rs,
      re,
      1,
      if ov_sc {
        0
      } else {
        1
      },
      axis_inner,
      true,
    )
  }
  grid_flush_planned_base(axis_tracks)
  // 3a. Max-content minimums under MaxContent constraint.
  if avail_axis.is_max_content() {
    for bi in batch_indices {
      let item = items[bi]
      let rs = item.idx_start(is_inline)
      let re = item.idx_end(is_inline)
      let mut has_max = false
      let mut has_auto = false
      let mut k = rs
      while k < re && k < axis_tracks.length() {
        let tk = axis_tracks[k]
        if grid_dim_is_max_content(tk.min_fn) {
          has_max = true
        }
        if grid_dim_is_auto(tk.min_fn) && !grid_dim_is_min_content(tk.max_fn) {
          has_auto = true
        }
        k = k + 1
      }
      if !has_max && !has_auto {
        continue
      }
      let max_c = grid_item_max_content_contrib(
        tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size, measure,
      )
      let lim_opt = grid_spanned_track_limit(
        item, is_inline, axis_tracks, axis_inner,
      )
      let mut space = if lim_opt.is_some() && max_c > lim_opt.0 {
        lim_opt.0
      } else {
        max_c
      }
      if is_flex {
        let mut inflex_sum = 0.0
        let mut fr_sum = 0.0
        let mut m = rs
        while m < re && m < axis_tracks.length() {
          if axis_tracks[m].is_flexible() {
            fr_sum = fr_sum + axis_tracks[m].flex_factor()
          } else {
            inflex_sum = inflex_sum + axis_tracks[m].base_size
          }
          m = m + 1
        }
        let scale = if fr_sum < 1.0 { fr_sum } else { 1.0 }
        let excess = if space > inflex_sum { space - inflex_sum } else { 0.0 }
        space = inflex_sum + excess * scale
      }
      if has_max {
        grid_distribute_to_base_size(
          is_flex, space, axis_tracks, rs, re, 2, 2, axis_inner, false,
        )
      } else {
        grid_distribute_to_base_size(
          is_flex, space, axis_tracks, rs, re, 3, 0, axis_inner, false,
        )
      }
    }
    grid_flush_planned_base(axis_tracks)
  }
  // 3b. Unconditional max-content minimums for max-content min tracks.
  for bi in batch_indices {
    let item = items[bi]
    let rs = item.idx_start(is_inline)
    let re = item.idx_end(is_inline)
    let mut has_max = false
    let mut k = rs
    while k < re && k < axis_tracks.length() {
      if grid_dim_is_max_content(axis_tracks[k].min_fn) {
        has_max = true
        break
      }
      k = k + 1
    }
    if !has_max {
      continue
    }
    let space = grid_item_max_content_contrib(
      tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size, measure,
    )
    grid_distribute_to_base_size(
      is_flex, space, axis_tracks, rs, re, 2, 1, axis_inner, false,
    )
  }
  grid_flush_planned_base(axis_tracks)
  // 4. Floor growth_limit >= base_size.
  for trk in axis_tracks {
    if trk.growth_limit < trk.base_size {
      trk.growth_limit = trk.base_size
    }
  }
  // 5 & 6. Intrinsic & max-content growth limits (non-flex only).
  if !is_flex {
    for bi in batch_indices {
      let item = items[bi]
      let rs = item.idx_start(is_inline)
      let re = item.idx_end(is_inline)
      let mut any_im = false
      let mut k = rs
      while k < re && k < axis_tracks.length() {
        if grid_dim_definite_opt(axis_tracks[k].max_fn, axis_inner).is_none() {
          any_im = true
          break
        }
        k = k + 1
      }
      if !any_im {
        continue
      }
      let space = grid_item_min_content_contrib(
        tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size, measure,
      )
      grid_distribute_to_growth_limit(space, axis_tracks, rs, re, 0, axis_inner)
    }
    grid_flush_planned_growth(axis_tracks, true)
    for bi in batch_indices {
      let item = items[bi]
      let rs = item.idx_start(is_inline)
      let re = item.idx_end(is_inline)
      let mut any_mm = false
      let mut k = rs
      while k < re && k < axis_tracks.length() {
        let t = axis_tracks[k]
        if grid_dim_is_max_content_alike(t.max_fn) ||
          (grid_dim_uses_percentage(t.max_fn) && axis_inner.is_none()) {
          any_mm = true
          break
        }
        k = k + 1
      }
      if !any_mm {
        continue
      }
      let space = grid_item_max_content_contrib(
        tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size, measure,
      )
      grid_distribute_to_growth_limit(space, axis_tracks, rs, re, 1, axis_inner)
    }
    grid_flush_planned_growth(axis_tracks, false)
  }
}

///|
/// Full CSS Grid Track Sizing Algorithm (§11.4–11.8) for one axis (`is_inline = true` for columns,
/// `false` for rows). Mutates `axis_tracks` in place.
fn grid_track_sizing_algorithm(
  tree : LayoutTree,
  is_inline : Bool,
  axis_min : OptF64,
  axis_max : OptF64,
  axis_alignment : AlignContent,
  avail_axis : CompactAvail,
  inner_w : OptF64,
  inner_h : OptF64,
  axis_tracks : Array[GridTrack],
  other_tracks : Array[GridTrack],
  items : Array[GridItemState],
  use_base_size : Bool,
  has_baseline_item : Bool,
  scratch : GridScratch,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  let axis_inner = if is_inline { inner_w } else { inner_h }
  let pct_basis = if axis_inner.is_some() { axis_inner } else { axis_min }
  // §11.4 Initialize Track Sizes.
  let mut all_fixed = true
  for trk in axis_tracks {
    let min_v = grid_dim_definite_opt(trk.min_fn, pct_basis)
    trk.base_size = if min_v.is_some() { min_v.0 } else { 0.0 }
    let max_v = grid_dim_definite_opt(trk.max_fn, pct_basis)
    trk.growth_limit = if max_v.is_some() { max_v.0 } else { GRID_INF }
    if trk.growth_limit < trk.base_size {
      trk.growth_limit = trk.base_size
    }
    trk.resolve_fit_content_limit_opt(axis_inner)
    if !(trk.base_size == trk.growth_limit && min_v.is_some()) {
      all_fixed = false
    }
  }
  if has_baseline_item && is_inline {
    grid_resolve_item_baselines(
      tree,
      items,
      inner_w,
      inner_h,
      scratch.baseline_row_ids,
      measure,
    )
  }
  if all_fixed {
    return
  }
  // §11.5 Resolve Intrinsic Track Sizes: partition non-flex items (sorted by ascending span) + flex items.
  let non_flex_idx = scratch.non_flex_idx
  let flex_idx = scratch.flex_idx
  non_flex_idx.clear()
  flex_idx.clear()
  for idx in 0..<items.length() {
    if items[idx].crosses_flex(is_inline) {
      flex_idx.push(idx)
    } else {
      non_flex_idx.push(idx)
    }
  }
  // Insertion sort non_flex_idx by ascending span.
  let mut a = 1
  while a < non_flex_idx.length() {
    let mut b = a
    while b > 0 &&
          items[non_flex_idx[b]].span(is_inline) <
          items[non_flex_idx[b - 1]].span(is_inline) {
      let tmp = non_flex_idx[b - 1]
      non_flex_idx[b - 1] = non_flex_idx[b]
      non_flex_idx[b] = tmp
      b = b - 1
    }
    a = a + 1
  }
  // Process span == 1 non-flex items fast path, then each distinct span > 1 batch, then flex batch.
  let mut nf_pos = 0
  // Span == 1 non-flex fast path.
  if nf_pos < non_flex_idx.length() &&
    items[non_flex_idx[nf_pos]].span(is_inline) == 1 {
    while nf_pos < non_flex_idx.length() &&
          items[non_flex_idx[nf_pos]].span(is_inline) == 1 {
      let item = items[non_flex_idx[nf_pos]]
      let ts = item.idx_start(is_inline)
      if ts >= 0 && ts < axis_tracks.length() {
        let trk = axis_tracks[ts]
        let style = tree.style(item.node)
        let ov_sc = (if is_inline {
          style.overflow_x
        } else {
          style.overflow_y
        }).is_scroll_container()
        // Base size increase.
        if grid_dim_is_min_content(trk.min_fn) {
          let c = grid_item_min_content_contrib(
            tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
            measure,
          )
          if c > trk.base_size {
            trk.base_size = c
          }
        } else if grid_dim_is_max_content(trk.min_fn) {
          let c = grid_item_max_content_contrib(
            tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
            measure,
          )
          if c > trk.base_size {
            trk.base_size = c
          }
        } else if grid_dim_behaves_as_auto_opt(trk.min_fn, axis_inner) {
          let space = if !avail_axis.is_definite() && !ov_sc {
            let min_c = grid_item_minimum_contrib(
              tree, item, is_inline, axis_tracks, other_tracks, inner_w, inner_h,
              use_base_size, measure,
            )
            let mc = grid_item_min_content_contrib(
              tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
              measure,
            )
            let lim_opt = grid_dim_definite_limit_opt(trk.max_fn, axis_inner)
            let lim_mc = if lim_opt.is_some() && mc > lim_opt.0 {
              lim_opt.0
            } else {
              mc
            }
            if lim_mc > min_c {
              lim_mc
            } else {
              min_c
            }
          } else {
            grid_item_minimum_contrib(
              tree, item, is_inline, axis_tracks, other_tracks, inner_w, inner_h,
              use_base_size, measure,
            )
          }
          if space > trk.base_size {
            trk.base_size = space
          }
        }
        // Growth limit planned increase.
        let planned : OptF64 = if grid_dim_is_fit_content(trk.max_fn) {
          let max_c = grid_item_max_content_contrib(
            tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
            measure,
          )
          let lim_max = if max_c > trk.fit_content_limit {
            trk.fit_content_limit
          } else {
            max_c
          }
          if !ov_sc && trk.has_intrinsic_sizing() {
            let mc = grid_item_min_content_contrib(
              tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
              measure,
            )
            OptF64::some(if mc > lim_max { mc } else { lim_max })
          } else {
            OptF64::some(lim_max)
          }
        } else if grid_dim_is_max_content_alike(trk.max_fn) ||
          (grid_dim_uses_percentage(trk.max_fn) && axis_inner.is_none()) {
          OptF64::some(
            grid_item_max_content_contrib(
              tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
              measure,
            ),
          )
        } else if grid_dim_is_intrinsic(trk.max_fn) &&
          trk.has_intrinsic_sizing() {
          OptF64::some(
            grid_item_min_content_contrib(
              tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
              measure,
            ),
          )
        } else {
          OptF64::none()
        }
        if planned.is_some() && planned.0 > trk.growth_limit_planned_increase {
          trk.growth_limit_planned_increase = planned.0
        }
      }
      nf_pos = nf_pos + 1
    }
    for trk in axis_tracks {
      if trk.growth_limit_planned_increase > 0.0 {
        if grid_is_inf(trk.growth_limit) {
          trk.growth_limit = trk.growth_limit_planned_increase
        } else if trk.growth_limit_planned_increase > trk.growth_limit {
          trk.growth_limit = trk.growth_limit_planned_increase
        }
      }
      trk.infinitely_growable = false
      trk.growth_limit_planned_increase = 0.0
      if trk.growth_limit < trk.base_size {
        trk.growth_limit = trk.base_size
      }
    }
  }
  let batch = scratch.batch_idx
  while nf_pos < non_flex_idx.length() {
    let sp = items[non_flex_idx[nf_pos]].span(is_inline)
    batch.clear()
    while nf_pos < non_flex_idx.length() &&
          items[non_flex_idx[nf_pos]].span(is_inline) == sp {
      batch.push(non_flex_idx[nf_pos])
      nf_pos = nf_pos + 1
    }
    grid_track_sizing_run_batch(
      tree, is_inline, avail_axis, inner_w, inner_h, axis_inner, axis_tracks, other_tracks,
      items, use_base_size, batch, false, measure,
    )
  }
  grid_track_sizing_run_batch(
    tree, is_inline, avail_axis, inner_w, inner_h, axis_inner, axis_tracks, other_tracks,
    items, use_base_size, flex_idx, true, measure,
  )
  // Step 5 of §11.5: finite-ize remaining infinite growth limits to base_size.
  for trk in axis_tracks {
    if grid_is_inf(trk.growth_limit) {
      trk.growth_limit = trk.base_size
    }
  }
  // §11.6 Maximise Tracks.
  let mut used_11_6 = 0.0
  for trk in axis_tracks {
    used_11_6 = used_11_6 + trk.base_size
  }
  if avail_axis.is_max_content() {
    for trk in axis_tracks {
      trk.base_size = trk.growth_limit
    }
  } else if avail_axis.is_definite() {
    let free = avail_axis.val - used_11_6
    if free > 0.0 {
      ignore(
        grid_distribute_up_to_limits(
          free,
          axis_tracks,
          0,
          axis_tracks.length(),
          0,
          false,
          false,
          0,
          0,
          axis_inner,
          false,
          false,
        ),
      )
      for trk in axis_tracks {
        trk.base_size = trk.base_size + trk.item_incurred_increase
        trk.item_incurred_increase = 0.0
      }
    }
  }
  // §11.7 Expand Flexible Tracks.
  let avail_for_exp : CompactAvail = if axis_inner.is_some() {
    CompactAvail::definite(axis_inner.0)
  } else if avail_axis.is_min_content() && is_inline {
    CompactAvail::min_content()
  } else {
    CompactAvail::max_content()
  }
  let mut any_flex_track = false
  for trk in axis_tracks {
    if trk.is_flexible() {
      any_flex_track = true
      break
    }
  }
  if any_flex_track {
    let flex_fraction = if avail_for_exp.is_definite() {
      let space_v = avail_for_exp.val
      let mut u = 0.0
      for trk in axis_tracks {
        u = u + trk.base_size
      }
      if space_v - u <= 0.0 {
        0.0
      } else {
        grid_find_size_of_fr(axis_tracks, 0, axis_tracks.length(), space_v)
      }
    } else if avail_for_exp.is_min_content() {
      0.0
    } else {
      let mut best_fr = 0.0
      for trk in axis_tracks {
        if trk.is_flexible() {
          let f = trk.flex_factor()
          let cand = if f > 1.0 { trk.base_size / f } else { trk.base_size }
          if cand > best_fr {
            best_fr = cand
          }
        }
      }
      for item in items {
        if item.crosses_flex(is_inline) {
          let max_c = grid_item_max_content_contrib(
            tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
            measure,
          )
          let rs = item.idx_start(is_inline)
          let re = item.idx_end(is_inline)
          let cand = grid_find_size_of_fr(axis_tracks, rs, re, max_c)
          if cand > best_fr {
            best_fr = cand
          }
        }
      }
      let mut hyp_sum = 0.0
      for trk in axis_tracks {
        if trk.is_flexible() {
          let prod = trk.flex_factor() * best_fr
          hyp_sum = hyp_sum +
            (if prod > trk.base_size { prod } else { trk.base_size })
        } else {
          hyp_sum = hyp_sum + trk.base_size
        }
      }
      let mn = axis_min.unwrap_or(0.0)
      let mx = axis_max.unwrap_or(GRID_INF)
      if hyp_sum < mn {
        grid_find_size_of_fr(axis_tracks, 0, axis_tracks.length(), mn)
      } else if hyp_sum > mx {
        grid_find_size_of_fr(axis_tracks, 0, axis_tracks.length(), mx)
      } else {
        best_fr
      }
    }
    for trk in axis_tracks {
      if trk.is_flexible() {
        let prod = trk.flex_factor() * flex_fraction
        if prod > trk.base_size {
          trk.base_size = prod
        }
      }
    }
  }
  // §11.8 Stretch auto Tracks (only tracks with `Auto` max sizing function!).
  // Upstream resolves `normal` to `stretch` for grid containers
  // (`grid_align_content`), so the default alignment must stretch too.
  if axis_alignment == Stretch || axis_alignment == Normal {
    let mut auto_count = 0
    let mut used = 0.0
    for trk in axis_tracks {
      used = used + trk.base_size
      if trk.kind is Track && !trk.is_collapsed && grid_dim_is_auto(trk.max_fn) {
        auto_count = auto_count + 1
      }
    }
    if auto_count > 0 {
      let free = if avail_for_exp.is_definite() {
        avail_for_exp.val - used
      } else if axis_min.is_some() {
        axis_min.0 - used
      } else {
        0.0
      }
      if free > 0.0 {
        let add = free / auto_count.to_double()
        for trk in axis_tracks {
          if trk.kind is Track &&
            !trk.is_collapsed &&
            grid_dim_is_auto(trk.max_fn) {
            trk.base_size = trk.base_size + add
          }
        }
      }
    }
  }
}
