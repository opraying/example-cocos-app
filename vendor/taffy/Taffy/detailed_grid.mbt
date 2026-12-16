/// - **Overlay**: builder-values — Computed CSS Grid track positions (`DetailedGridInfo`, `DetailedGridTracksInfo`) and W3C CSS Grid §9.1 absolute grid-area containing-block resolution.

///|
/// Physical start and end coordinates of a single computed grid track relative to the grid container's border box.
#valtype
#derive(Eq, Debug)
pub(all) struct DetailedGridTrackPos {
  start : Double
  end : Double
}

///|
/// Format `DetailedGridTrackPos` using its debug representation.
pub impl Show for DetailedGridTrackPos with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Computed track counts and positions along one grid axis (columns or rows).
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct DetailedGridTracksInfo {
  negative_implicit : Int32
  explicit : Int32
  positive_implicit : Int32
  positions : Array[DetailedGridTrackPos]
  /// Sorted disjoint ranges `[start, end)` of collapsed tracks (indices
  /// into `positions`) whose adjacent gutters overlap when resolving
  /// absolute grid-area edges (upstream `absolute_track_edge`).
  collapsed_tracks : Array[(Int32, Int32)]
  empty_axis_line : Double?
  line_names : Array[Array[String]]
}

///|
/// Format `DetailedGridTracksInfo` using its debug representation.
pub impl Show for DetailedGridTracksInfo with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Detailed computed grid layout metadata attached to Grid containers via `DetailedLayoutInfo::DetailedGrid`.
#unsafe_cycle_free
#derive(Eq, Debug)
pub(all) struct DetailedGridInfo {
  columns : DetailedGridTracksInfo
  rows : DetailedGridTracksInfo
  areas : Array[GridTemplateArea]
}

///|
/// Format `DetailedGridInfo` using its debug representation.
pub impl Show for DetailedGridInfo with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
let empty_collapsed_tracks : Array[(Int32, Int32)] = []

///|
fn detailed_tracks_from_grid_tracks(
  counts : GridTrackCounts,
  tracks : Array[GridTrack],
  line_names : Array[Array[String]],
) -> DetailedGridTracksInfo {
  let est = (tracks.length() - 1) / 2
  let positions : Array[DetailedGridTrackPos] = Array(
    capacity=if est > 0 { est } else { 0 },
  )
  let mut collapsed_opt : Array[(Int32, Int32)]? = None
  let mut i = 1
  while i < tracks.length() {
    let t = tracks[i]
    if t.is_collapsed {
      let idx = positions.length()
      match collapsed_opt {
        None => collapsed_opt = Some([(idx, idx + 1)])
        Some(ct) => {
          let last_idx = ct.length() - 1
          let (rs, re) = ct[last_idx]
          if re == idx {
            ct[last_idx] = (rs, idx + 1)
          } else {
            ct.push((idx, idx + 1))
          }
        }
      }
    }
    positions.push({ start: t.offset, end: t.offset + t.base_size, })
    i = i + 2
  }
  let collapsed_tracks = match collapsed_opt {
    Some(ct) => ct
    None => empty_collapsed_tracks
  }
  let empty_axis_line : Double? = if positions.is_empty() && tracks.length() > 0 {
    Some(tracks[0].offset)
  } else {
    None
  }
  {
    negative_implicit: counts.negative_implicit,
    explicit: counts.explicit,
    positive_implicit: counts.positive_implicit,
    positions,
    collapsed_tracks,
    empty_axis_line,
    line_names,
  }
}

///|
/// Collapsed run containing track `t`, if any (upstream
/// `absolute_track_edge` run lookup).
fn DetailedGridTracksInfo::collapsed_run_of(
  self : DetailedGridTracksInfo,
  t : Int32,
) -> (Int32, Int32)? {
  for (rs, re) in self.collapsed_tracks {
    if t >= rs && t < re {
      return Some((rs, re))
    }
  }
  None
}

///|
/// Absolute start edge for the track following a line (track index `l`,
/// must be in range), excluding gutters overlapped by collapsed runs:
/// within a collapsed run the edge is the start (or, when reversed, the
/// end) of the first track after the run.
fn DetailedGridTracksInfo::abs_start_edge(
  self : DetailedGridTracksInfo,
  l : Int32,
  reversed : Bool,
) -> Double {
  let target = match self.collapsed_run_of(l) {
    Some((_, re)) => if re < self.positions.length() { re } else { l }
    None => l
  }
  if reversed {
    self.positions[target].end
  } else {
    self.positions[target].start
  }
}

///|
/// Absolute end edge for the track preceding a line (track index `t`,
/// must be in range), excluding overlapped collapsed gutters: within a
/// collapsed run the edge is the end (or, when reversed, the start) of
/// the last track before the run.
fn DetailedGridTracksInfo::abs_end_edge(
  self : DetailedGridTracksInfo,
  t : Int32,
  reversed : Bool,
) -> Double {
  let target = match self.collapsed_run_of(t) {
    Some((rs, _)) => if rs > 0 { rs - 1 } else { t }
    None => t
  }
  if reversed {
    self.positions[target].start
  } else {
    self.positions[target].end
  }
}

///|
fn DetailedGridTracksInfo::resolve_absolute_axis(
  self : DetailedGridTracksInfo,
  start_line : GridLine,
  end_line : GridLine,
  pad_start : Double,
  pad_end : Double,
  reversed : Bool,
  areas : Array[GridTemplateArea],
  is_col : Bool,
) -> (Double, Double) {
  let total_tracks = self.positions.length()
  // Upstream `resolve_absolute_grid_axis`: resolve both lines to OriginZero,
  // absolutize the pair (sort swapped lines, equal lines span 1, spans
  // resolve against the definite edge), then filter lines outside the final
  // implicit grid to `auto`.
  let pair = grid_resolve_pair_to_oz(
    start_line,
    end_line,
    self.explicit,
    self.line_names,
    areas,
    is_col,
  )
  let (s_oz, e_oz) = pair.resolve_abs_bounds()
  let min_line = -self.negative_implicit
  let max_line = self.explicit + self.positive_implicit
  let filt = fn(v : Int32?) -> Int32? {
    match v {
      Some(x) => if x >= min_line && x <= max_line { Some(x) } else { None }
      None => None
    }
  }
  let s_idx = match filt(s_oz) {
    Some(x) => Some(x + self.negative_implicit)
    None => None
  }
  let e_idx = match filt(e_oz) {
    Some(x) => Some(x + self.negative_implicit)
    None => None
  }
  if total_tracks == 0 {
    let line_pos = match self.empty_axis_line {
      Some(v) => v
      None => pad_start
    }
    let lo = match s_idx {
      Some(_) => line_pos
      None => pad_start
    }
    let hi = match e_idx {
      Some(_) => line_pos
      None => pad_end
    }
    return if hi < lo { (lo, lo) } else { (lo, hi) }
  }
  if !reversed {
    let left = match s_idx {
      Some(l) =>
        if l < total_tracks {
          self.abs_start_edge(l, false)
        } else {
          self.positions[total_tracks - 1].end
        }
      None => pad_start
    }
    let right = match e_idx {
      Some(l) =>
        if l > 0 {
          self.abs_end_edge(l - 1, false)
        } else {
          self.positions[0].start
        }
      None => pad_end
    }
    if right < left {
      (left, left)
    } else {
      (left, right)
    }
  } else {
    // RTL: track 0 is at physical right; logical start -> physical right, logical end -> physical left.
    let phys_right = match s_idx {
      Some(l) =>
        if l < total_tracks {
          self.abs_start_edge(l, true)
        } else {
          self.positions[total_tracks - 1].start
        }
      None => pad_end
    }
    let phys_left = match e_idx {
      Some(l) =>
        if l > 0 {
          self.abs_end_edge(l - 1, true)
        } else {
          self.positions[0].end
        }
      None => pad_start
    }
    if phys_right < phys_left {
      (phys_right, phys_right)
    } else {
      (phys_left, phys_right)
    }
  }
}

///|
/// Resolve the physical `(left, right, top, bottom)` containing-block rectangle for an
/// absolutely positioned direct child of a Grid container (W3C CSS Grid §9.1), relative
/// to the grid container's border box.
pub fn DetailedGridInfo::resolve_absolute_grid_area(
  self : DetailedGridInfo,
  grid_row_start : GridLine,
  grid_row_end : GridLine,
  grid_column_start : GridLine,
  grid_column_end : GridLine,
  grid_area : String?,
  is_rtl : Bool,
  pad_left : Double,
  pad_right : Double,
  pad_top : Double,
  pad_bottom : Double,
) -> (Double, Double, Double, Double) {
  let mut cs = grid_column_start
  let mut ce = grid_column_end
  let mut rs = grid_row_start
  let mut re = grid_row_end
  match grid_area {
    Some(name) =>
      for area in self.areas {
        if area.name == name {
          if cs == GridLineAuto {
            cs = GridLineIndex(area.column_start + 1)
          }
          if ce == GridLineAuto {
            ce = GridLineIndex(area.column_end + 1)
          }
          if rs == GridLineAuto {
            rs = GridLineIndex(area.row_start + 1)
          }
          if re == GridLineAuto {
            re = GridLineIndex(area.row_end + 1)
          }
          break
        }
      }
    None => ()
  }
  let (left, right) = self.columns.resolve_absolute_axis(
    cs,
    ce,
    pad_left,
    pad_right,
    is_rtl,
    self.areas,
    true,
  )
  let (top, bottom) = self.rows.resolve_absolute_axis(
    rs,
    re,
    pad_top,
    pad_bottom,
    false,
    self.areas,
    false,
  )
  (left, right, top, bottom)
}
