/// - **Overlay**: c-procedural — CSS Grid explicit grid expansion (`repeat(auto-fill/auto-fit)`) and implicit track initialization (`grid-auto-rows/columns`).

///|
fn grid_track_has_fixed_component(ts : GridTrackSize) -> Bool {
  let (lo, hi) = grid_track_min_max_fns(ts)
  let lo_fixed = match lo {
    Length(_) | Percent(_) => true
    _ => false
  }
  let hi_fixed = match hi {
    Length(_) | Percent(_) => true
    _ => false
  }
  lo_fixed || hi_fixed
}

///|
#valtype
priv struct ExplicitSizePair {
  auto_reps : Int32
  total : Int32
}

///|
fn grid_track_definite_for_auto_repeat(
  ts : GridTrackSize,
  basis : OptF64,
) -> Double {
  let (lo, hi) = grid_track_min_max_fns(ts)
  let min_v = grid_dim_definite_opt(lo, basis)
  let max_v = grid_dim_definite_opt(hi, basis)
  if max_v.is_some() && min_v.is_some() {
    if max_v.0 < min_v.0 {
      min_v.0
    } else {
      max_v.0
    }
  } else if max_v.is_some() {
    max_v.0
  } else if min_v.is_some() {
    min_v.0
  } else {
    0.0
  }
}

///|
/// Compute `{ auto_reps, total }` per CSS Grid §7.2.3.2
/// (`taffy/compute/grid/explicit_grid.rs`).
fn grid_compute_explicit_size(
  template : Array[GridTrackSize],
  auto_fit_container_size : OptF64,
  max_reps_no_overflow : Bool,
  gap : Double,
) -> ExplicitSizePair {
  if template.length() == 0 {
    return { auto_reps: 0, total: 0, }
  }
  let mut non_auto_tracks = 0
  let mut auto_rep_defs = 0
  let mut all_fixed = true
  let mut auto_rep_tracks : Array[GridTrackSize] = []
  let mut auto_rep_insert_at = 0
  for comp in template {
    match comp {
      Simple(_) | MinMax(_, _) => {
        non_auto_tracks = non_auto_tracks + 1
        if auto_rep_defs == 0 {
          auto_rep_insert_at = auto_rep_insert_at + 1
        }
        if !grid_track_has_fixed_component(comp) {
          all_fixed = false
        }
      }
      Repeat(cnt, sub) => {
        if sub.length() == 0 {
          return { auto_reps: 0, total: 0, }
        }
        for s in sub {
          if !grid_track_has_fixed_component(s) {
            all_fixed = false
          }
        }
        match cnt {
          Count(k) => {
            let add = k * sub.length()
            non_auto_tracks = non_auto_tracks + add
            if auto_rep_defs == 0 {
              auto_rep_insert_at = auto_rep_insert_at + add
            }
          }
          AutoFill | AutoFit => {
            auto_rep_defs = auto_rep_defs + 1
            auto_rep_tracks = sub
          }
        }
      }
    }
  }
  if non_auto_tracks > MAX_GRID_TRACKS {
    non_auto_tracks = MAX_GRID_TRACKS
  }
  if auto_rep_defs > 1 || (auto_rep_defs == 1 && !all_fixed) {
    return { auto_reps: 0, total: 0, }
  }
  if auto_rep_defs == 0 {
    return { auto_reps: 0, total: non_auto_tracks, }
  }
  let rep_track_count = auto_rep_tracks.length()
  let num_reps_raw = if auto_fit_container_size.is_none() {
    1
  } else {
    let inner_size = auto_fit_container_size.0
    let basis = OptF64::some(inner_size)
    let mut non_rep_space = 0.0
    for comp in template {
      match comp {
        Simple(_) | MinMax(_, _) =>
          non_rep_space = non_rep_space +
            grid_track_definite_for_auto_repeat(comp, basis)
        Repeat(Count(k), sub) => {
          let mut sum = 0.0
          for s in sub {
            sum = sum + grid_track_definite_for_auto_repeat(s, basis)
          }
          non_rep_space = non_rep_space + sum * k.to_double()
        }
        Repeat(AutoFill | AutoFit, _) => ()
      }
    }
    let mut per_rep_space = 0.0
    for s in auto_rep_tracks {
      per_rep_space = per_rep_space +
        grid_track_definite_for_auto_repeat(s, basis)
    }
    let first_count = non_auto_tracks + rep_track_count
    let first_gaps = if first_count > 1 {
      (first_count - 1).to_double() * gap
    } else {
      0.0
    }
    let first_used = non_rep_space + per_rep_space + first_gaps
    if first_used > inner_size {
      1
    } else {
      let per_rep_total = per_rep_space + rep_track_count.to_double() * gap
      if per_rep_total <= 0.0 {
        MAX_GRID_TRACKS
      } else {
        let extra = (inner_size - first_used) / per_rep_total
        let n = if max_reps_no_overflow {
          extra.floor().to_int() + 1
        } else {
          extra.ceil().to_int() + 1
        }
        if n < 1 {
          1
        } else {
          n
        }
      }
    }
  }
  let remaining = MAX_GRID_TRACKS - auto_rep_insert_at
  let num_reps = if remaining <= 0 {
    0
  } else {
    let max_reps = (remaining + rep_track_count - 1) / rep_track_count
    if num_reps_raw < 1 {
      1
    } else if num_reps_raw > max_reps {
      max_reps
    } else {
      num_reps_raw
    }
  }
  let total_raw = non_auto_tracks + rep_track_count * num_reps
  let total = if total_raw > MAX_GRID_TRACKS {
    MAX_GRID_TRACKS
  } else {
    total_raw
  }
  { auto_reps: num_reps, total, }
}

///|
#inline
fn grid_push_pooled_track_def(
  pool : Array[GridTrack],
  tracks : Array[GridTrack],
  ts : GridTrackSize,
  gap : Dimension,
) -> Unit {
  let (lo, hi) = grid_track_min_max_fns(ts)
  ignore(grid_push_pooled_track(pool, tracks, lo, hi))
  ignore(grid_push_pooled_gutter(pool, tracks, gap))
}

///|
/// Initialize interleaved `[Gutter, Track, Gutter, ..., Gutter]` into `tracks` reusing `pool`,
/// handling negative/positive implicit track cycling (`grid_auto_*`) and `auto-fit` collapse.
fn grid_initialize_tracks_into(
  counts : GridTrackCounts,
  template : Array[GridTrackSize],
  auto_tracks : Array[GridTrackSize],
  gap : Dimension,
  auto_rep_count : Int32,
  occ_mat : CellOccupancyMatrix,
  is_col : Bool,
  pool : Array[GridTrack],
  tracks : Array[GridTrack],
) -> Unit {
  tracks.clear()
  ignore(grid_push_pooled_gutter(pool, tracks, gap))
  let auto_len = auto_tracks.length()
  // 1. Negative implicit tracks (cycled backwards from line 0).
  if counts.negative_implicit > 0 {
    if auto_len == 0 {
      for _ in 0..<counts.negative_implicit {
        ignore(grid_push_pooled_track(pool, tracks, Auto, Auto))
        ignore(grid_push_pooled_gutter(pool, tracks, gap))
      }
    } else {
      let rem = counts.negative_implicit % auto_len
      let mut idx = if rem == 0 { 0 } else { auto_len - rem }
      for _ in 0..<counts.negative_implicit {
        grid_push_pooled_track_def(pool, tracks, auto_tracks[idx], gap)
        idx = idx + 1
        if idx >= auto_len {
          idx = 0
        }
      }
    }
  }
  // 2. Explicit tracks.
  let mut cur_idx = counts.negative_implicit
  let explicit_limit = counts.negative_implicit + counts.explicit
  if counts.explicit > 0 {
    for comp in template {
      match comp {
        Simple(_) | MinMax(_, _) =>
          if cur_idx < explicit_limit {
            grid_push_pooled_track_def(pool, tracks, comp, gap)
            cur_idx = cur_idx + 1
          }
        Repeat(Count(k), sub) => {
          let sub_len = sub.length()
          if sub_len > 0 {
            let mut want = k * sub_len
            let avail = explicit_limit - cur_idx
            if want > avail {
              want = avail
            }
            for j in 0..<want {
              grid_push_pooled_track_def(pool, tracks, sub[j % sub_len], gap)
              cur_idx = cur_idx + 1
            }
          }
        }
        Repeat(AutoFill, sub) => {
          let sub_len = sub.length()
          if sub_len > 0 {
            let mut want = auto_rep_count * sub_len
            let avail = explicit_limit - cur_idx
            if want > avail {
              want = avail
            }
            for j in 0..<want {
              grid_push_pooled_track_def(pool, tracks, sub[j % sub_len], gap)
              cur_idx = cur_idx + 1
            }
          }
        }
        Repeat(AutoFit, sub) => {
          let sub_len = sub.length()
          if sub_len > 0 {
            let mut want = auto_rep_count * sub_len
            let avail = explicit_limit - cur_idx
            if want > avail {
              want = avail
            }
            for j in 0..<want {
              let (lo, hi) = grid_track_min_max_fns(sub[j % sub_len])
              let trk = grid_push_pooled_track(pool, tracks, lo, hi)
              let gut = grid_push_pooled_gutter(pool, tracks, gap)
              let has_items = if is_col {
                occ_mat.column_is_occupied(cur_idx)
              } else {
                occ_mat.row_is_occupied(cur_idx)
              }
              if !has_items {
                trk.collapse()
                gut.collapse()
              }
              cur_idx = cur_idx + 1
            }
            // If auto-fit is at the very end of the track list, collapse trailing gutters
            // back to the last non-collapsed track (taffy explicit_grid.rs lines 340-347).
            if cur_idx == counts.len() {
              let mut k = tracks.length() - 1
              while k >= 0 {
                if tracks[k].kind is Track && !tracks[k].is_collapsed {
                  break
                }
                tracks[k].collapse()
                k = k - 1
              }
            }
          }
        }
      }
    }
  }
  // 3. Remaining explicit area tracks + positive implicit tracks.
  let area_extra = if explicit_limit > cur_idx {
    explicit_limit - cur_idx
  } else {
    0
  }
  let pos_count = counts.positive_implicit + area_extra
  if pos_count > 0 {
    if auto_len == 0 {
      for _ in 0..<pos_count {
        ignore(grid_push_pooled_track(pool, tracks, Auto, Auto))
        ignore(grid_push_pooled_gutter(pool, tracks, gap))
      }
    } else {
      for j in 0..<pos_count {
        grid_push_pooled_track_def(pool, tracks, auto_tracks[j % auto_len], gap)
      }
    }
  }
  // Collapse outer boundary gutters.
  if tracks.length() > 0 {
    tracks[0].collapse()
    tracks[tracks.length() - 1].collapse()
  }
}

///|
/// Skip DisplayNone / OOF / floated children during grid item collection.
fn grid_child_skips_auto_place(style : LayoutStyle) -> Bool {
  let skip_float = match style.css_float {
    FloatNone => false
    FloatLeft | FloatRight => true
  }
  style.display == DisplayNone || style.position.is_out_of_flow() || skip_float
}
