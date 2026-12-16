/// - **Overlay**: c-procedural — CSS Grid OriginZero `CellOccupancyMatrix`, named-line/area resolution, negative implicit track expansion, and §8.5 `Row`/`Column`/`RowDense`/`ColumnDense` auto-placement.

///|
/// Resolved OriginZero placement for one edge (`tag: 0=Auto, 1=Line, 2=Span`).
#valtype
priv struct OzPlacement {
  tag : Int32
  val : Int32
}

///|
#inline
fn OzPlacement::auto() -> OzPlacement {
  { tag: 0, val: 0, }
}

///|
#inline
fn OzPlacement::line(v : Int32) -> OzPlacement {
  { tag: 1, val: v, }
}

///|
#inline
fn OzPlacement::span(n : Int32) -> OzPlacement {
  { tag: 2, val: n, }
}

///|
#valtype
priv struct OzSpanRange {
  s : Int32
  e : Int32
}

///|
#valtype
priv struct OzAxisPair {
  s_tag : Int32
  s_val : Int32
  e_tag : Int32
  e_val : Int32
}

///|
#inline
fn OzAxisPair::from_placements(s : OzPlacement, e : OzPlacement) -> OzAxisPair {
  { s_tag: s.tag, s_val: s.val, e_tag: e.tag, e_val: e.val, }
}

///|
#inline
fn OzAxisPair::is_definite(self : OzAxisPair) -> Bool {
  self.s_tag == 1 || self.e_tag == 1
}

///|
#inline
fn OzAxisPair::indefinite_span(self : OzAxisPair) -> Int32 {
  if self.s_tag == 2 {
    if self.s_val < 1 {
      1
    } else {
      self.s_val
    }
  } else if self.e_tag == 2 {
    if self.e_val < 1 {
      1
    } else {
      self.e_val
    }
  } else {
    1
  }
}

///|
/// Resolve a definite `OzAxisPair` (at least one Line) into OriginZero `[start, end)`.
#inline
fn OzAxisPair::resolve_definite_range(self : OzAxisPair) -> OzSpanRange {
  if self.s_tag == 1 && self.e_tag == 1 {
    let r = @TaffyKernel.grid_resolve_line_pair(self.s_val, self.e_val)
    { s: r.first, e: r.last, }
  } else if self.s_tag == 1 && self.e_tag == 2 {
    let r = @TaffyKernel.grid_resolve_line_span_forward(self.s_val, self.e_val)
    { s: r.first, e: r.last, }
  } else if self.s_tag == 1 {
    { s: self.s_val, e: self.s_val + 1, }
  } else if self.s_tag == 2 && self.e_tag == 1 {
    let r = @TaffyKernel.grid_resolve_line_span_backward(self.s_val, self.e_val)
    { s: r.first, e: r.last, }
  } else if self.e_tag == 1 {
    { s: self.e_val - 1, e: self.e_val, }
  } else {
    { s: 0, e: 1, }
  }
}

///|
fn OzAxisPair::resolve_abs_bounds(self : OzAxisPair) -> (Int32?, Int32?) {
  if self.s_tag == 1 && self.e_tag == 1 {
    let a = self.s_val
    let b = self.e_val
    if a == b {
      (Some(a), Some(a + 1))
    } else if a < b {
      (Some(a), Some(b))
    } else {
      (Some(b), Some(a))
    }
  } else if self.s_tag == 1 && self.e_tag == 2 {
    (Some(self.s_val), Some(self.s_val + self.e_val))
  } else if self.s_tag == 1 && self.e_tag == 0 {
    (Some(self.s_val), None)
  } else if self.s_tag == 2 && self.e_tag == 1 {
    (Some(self.e_val - self.s_val), Some(self.e_val))
  } else if self.s_tag == 0 && self.e_tag == 1 {
    (None, Some(self.e_val))
  } else {
    (None, None)
  }
}

///|
/// Clamp an OriginZero line into the limited grid (upstream
/// `OriginZeroLine::clamped`).
fn grid_clamp_oz_line(v : Int32) -> Int32 {
  @TaffyKernel.grid_clamp_oz_line(v)
}

///|
/// Split a line name of the form `<area>-start` / `<area>-end` into the area
/// name and the edge (upstream `split_area_edge_name`).
fn grid_split_area_edge_name(name : String) -> (String, Bool)? {
  if name.has_suffix("-start") {
    Some((name.clamped_view(end=name.length() - 6).to_owned(), false))
  } else if name.has_suffix("-end") {
    Some((name.clamped_view(end=name.length() - 4).to_owned(), true))
  } else {
    None
  }
}

///|
/// The first edge line of the named area `name` in this axis (upstream
/// `area_line`): the minimum of the `grid-template-areas` edge and the first
/// explicit line named `<name>-start` / `<name>-end`.
fn grid_area_edge_candidate(
  name : String,
  is_end : Bool,
  line_names : Array[Array[String]],
  areas : Array[GridTemplateArea],
  is_col : Bool,
) -> Int32? {
  let target = name + (if is_end { "-end" } else { "-start" })
  let mut best : Int32? = None
  for ln in 0..<line_names.length() {
    for nm in line_names[ln] {
      if nm == target {
        match best {
          Some(b) => if ln < b { best = Some(ln) }
          None => best = Some(ln)
        }
      }
    }
  }
  for area in areas {
    if area.name == name {
      let cand = if is_col {
        if is_end {
          area.column_end
        } else {
          area.column_start
        }
      } else if is_end {
        area.row_end
      } else {
        area.row_start
      }
      match best {
        Some(b) => if cand < b { best = Some(cand) }
        None => best = Some(cand)
      }
    }
  }
  best
}

///|
/// Explicit lines named `name`, in OriginZero coordinates, ascending.
fn grid_explicit_named_lines(
  name : String,
  explicit_tracks : Int32,
  line_names : Array[Array[String]],
) -> Array[Int32] {
  let max_line = if line_names.length() > explicit_tracks + 1 {
    line_names.length() - 1
  } else {
    explicit_tracks
  }
  let matches : Array[Int32] = []
  for ln in 0..<=max_line {
    if ln < line_names.length() {
      for nm in line_names[ln] {
        if nm == name {
          matches.push(ln)
          break
        }
      }
    }
  }
  matches
}

///|
/// Upstream `lines_named`: explicit lines named `name`, merged with the
/// area edge line when `name` is a `<area>-start` / `<area>-end` name. A
/// template-area name itself (without suffix) only matches literal lines.
fn grid_lines_named(
  name : String,
  explicit_tracks : Int32,
  line_names : Array[Array[String]],
  areas : Array[GridTemplateArea],
  is_col : Bool,
) -> Array[Int32] {
  let mut result = grid_explicit_named_lines(name, explicit_tracks, line_names)
  match grid_split_area_edge_name(name) {
    Some((base, is_end)) =>
      match grid_area_edge_candidate(base, is_end, line_names, areas, is_col) {
        Some(v) => {
          let mut present = false
          for x in result {
            if x == v {
              present = true
            }
          }
          if !present {
            let merged : Array[Int32] = []
            let mut inserted = false
            for x in result {
              if !inserted && v < x {
                merged.push(v)
                inserted = true
              }
              merged.push(x)
            }
            if !inserted {
              merged.push(v)
            }
            result = merged
          }
        }
        None => ()
      }
    None => ()
  }
  result
}

///|
/// Upstream `nth_line_forwards`: the `n`th line in `lines` not before
/// `first_line`; if there are not enough, implicit lines after the explicit
/// grid are assumed to also be in `lines` (CSS Grid §8.3).
fn grid_nth_line_forwards(
  lines : Array[Int32],
  first_line : Int32,
  n_in : Int32,
  explicit_tracks : Int32,
) -> Int32 {
  let n = if n_in < 1 { 1 } else { n_in }
  let first = if first_line < 0 { 0 } else { first_line }
  let mut eligible_len = 0
  let mut found : Int32? = None
  for ln in lines {
    if ln >= first {
      eligible_len = eligible_len + 1
      if eligible_len == n {
        found = Some(ln)
      }
    }
  }
  match found {
    Some(v) => grid_clamp_oz_line(v)
    None => {
      let base = if first > explicit_tracks + 1 {
        first
      } else {
        explicit_tracks + 1
      }
      grid_clamp_oz_line(base + (n - eligible_len) - 1)
    }
  }
}

///|
/// Upstream `nth_line_backwards`: the `n`th line in `lines` not after
/// `last_line`; if there are not enough, implicit lines before the explicit
/// grid are assumed to also be in `lines` (CSS Grid §8.3).
fn grid_nth_line_backwards(
  lines : Array[Int32],
  last_line : Int32,
  n_in : Int32,
  explicit_tracks : Int32,
) -> Int32 {
  let n = if n_in < 1 { 1 } else { n_in }
  let last = if last_line > explicit_tracks {
    explicit_tracks
  } else {
    last_line
  }
  let eligible : Array[Int32] = []
  for ln in lines {
    if ln <= last {
      eligible.push(ln)
    }
  }
  if eligible.length() >= n {
    grid_clamp_oz_line(eligible[eligible.length() - n])
  } else {
    let base = if last < -1 { last } else { -1 }
    grid_clamp_oz_line(base - (n - eligible.length()) + 1)
  }
}

///|
/// Upstream `find_named_line`: a bare custom-ident (`occ == 0`) first matches
/// the named-area edge (`<name>-start` for a start line, `<name>-end` for an
/// end line); otherwise the `occ`th literal named line (from the end for
/// negative occurrences), continuing into the implicit grid when there are
/// not enough matching lines.
fn grid_find_named_line(
  name : String,
  occ : Int32,
  is_end : Bool,
  explicit_tracks : Int32,
  line_names : Array[Array[String]],
  areas : Array[GridTemplateArea],
  is_col : Bool,
) -> OzPlacement {
  if occ == 0 {
    match grid_area_edge_candidate(name, is_end, line_names, areas, is_col) {
      Some(v) => return OzPlacement::line(grid_clamp_oz_line(v))
      None => ()
    }
  }
  let lines = grid_lines_named(name, explicit_tracks, line_names, areas, is_col)
  if occ >= 0 {
    OzPlacement::line(grid_nth_line_forwards(lines, 0, occ, explicit_tracks))
  } else {
    OzPlacement::line(
      grid_nth_line_backwards(lines, explicit_tracks, -occ, explicit_tracks),
    )
  }
}

///|
/// Resolve a single `GridLine` into an `OzPlacement` against `explicit_tracks`
/// (OriginZero: line `1` -> `0`, line `-1` -> `explicit_tracks`, line `-2` -> `explicit_tracks - 1`,
/// which may be negative when `-k` goes before the start of the explicit grid!).
/// A `GridLineNamedSpan` resolves to a placeholder span 1 here; the joint
/// pair resolution below turns it into a definite line against a definite
/// opposing edge (upstream `resolve_line_names`).
fn grid_resolve_line_to_oz(
  line : GridLine,
  explicit_tracks : Int32,
  line_names : Array[Array[String]],
  areas : Array[GridTemplateArea],
  is_col : Bool,
  is_end : Bool,
) -> OzPlacement {
  match line {
    GridLineAuto => OzPlacement::auto()
    GridLineSpan(n) => OzPlacement::span(if n < 1 { 1 } else { n })
    GridLineNamedSpan(_, _) => OzPlacement::span(1)
    GridLineIndex(idx) =>
      if idx > 0 {
        let v = idx - 1
        OzPlacement::line(if v > MAX_GRID_TRACKS { MAX_GRID_TRACKS } else { v })
      } else if idx < 0 {
        let v = explicit_tracks + 1 + idx
        OzPlacement::line(
          if v < -MAX_GRID_TRACKS {
            -MAX_GRID_TRACKS
          } else {
            v
          },
        )
      } else {
        OzPlacement::auto()
      }
    GridLineNamed(name, occ) =>
      grid_find_named_line(
        name, occ, is_end, explicit_tracks, line_names, areas, is_col,
      )
  }
}

///|
/// Jointly resolve a start/end placement pair (upstream
/// `NamedLineResolverAxis::resolve_line_names`): a named span against a
/// definite opposing line counts matching named lines forwards from the
/// start line or backwards from the end line, continuing into the implicit
/// grid when there are not enough matching lines. An unresolved named span
/// becomes span 1.
fn grid_resolve_pair_to_oz(
  start_line : GridLine,
  end_line : GridLine,
  explicit_tracks : Int32,
  line_names : Array[Array[String]],
  areas : Array[GridTemplateArea],
  is_col : Bool,
) -> OzAxisPair {
  let mut s = grid_resolve_line_to_oz(
    start_line, explicit_tracks, line_names, areas, is_col, false,
  )
  let mut e = grid_resolve_line_to_oz(
    end_line, explicit_tracks, line_names, areas, is_col, true,
  )
  match start_line {
    GridLineNamedSpan(name, count) =>
      if e.tag == 1 {
        s = OzPlacement::line(
          grid_nth_line_backwards(
            grid_lines_named(name, explicit_tracks, line_names, areas, is_col),
            e.val - 1,
            count,
            explicit_tracks,
          ),
        )
      }
    _ => ()
  }
  match end_line {
    GridLineNamedSpan(name, count) =>
      if s.tag == 1 {
        e = OzPlacement::line(
          grid_nth_line_forwards(
            grid_lines_named(name, explicit_tracks, line_names, areas, is_col),
            s.val + 1,
            count,
            explicit_tracks,
          ),
        )
      }
    _ => ()
  }
  OzAxisPair::from_placements(s, e)
}

///|
/// Resolve a child's `grid-column` or `grid-row` (including `grid-area` & `colspan`/`rowspan`)
/// into an OriginZero `OzAxisPair`.
fn grid_resolve_child_oz_axis(
  child_style : LayoutStyle,
  container_style : LayoutStyle,
  explicit_tracks : Int32,
  is_col : Bool,
) -> OzAxisPair {
  let areas = container_style.grid_template_areas
  match child_style.grid_area {
    Some(area_name) => {
      for a in areas {
        if a.name == area_name {
          let s = if is_col { a.column_start } else { a.row_start }
          let e = if is_col { a.column_end } else { a.row_end }
          return {
            s_tag: 1,
            s_val: s,
            e_tag: 1,
            e_val: if e > s {
              e
            } else {
              s + 1
            },
          }
        }
      }
      let names = if is_col {
        container_style.grid_template_column_names
      } else {
        container_style.grid_template_row_names
      }
      let s_oz = grid_resolve_line_to_oz(
        GridLineNamed(area_name + "-start", 1),
        explicit_tracks,
        names,
        areas,
        is_col,
        false,
      )
      let e_oz = grid_resolve_line_to_oz(
        GridLineNamed(area_name + "-end", 1),
        explicit_tracks,
        names,
        areas,
        is_col,
        true,
      )
      if s_oz.tag == 1 && e_oz.tag == 1 {
        return OzAxisPair::from_placements(s_oz, e_oz)
      }
    }
    None => ()
  }
  let start_line = if is_col {
    child_style.grid_column_start
  } else {
    child_style.grid_row_start
  }
  let end_line = if is_col {
    child_style.grid_column_end
  } else {
    child_style.grid_row_end
  }
  let line_names = if is_col {
    container_style.grid_template_column_names
  } else {
    container_style.grid_template_row_names
  }
  let pair = grid_resolve_pair_to_oz(
    start_line, end_line, explicit_tracks, line_names, areas, is_col,
  )
  let mut s_tag = pair.s_tag
  let mut s_val = pair.s_val
  let mut e_tag = pair.e_tag
  let mut e_val = pair.e_val
  // Support legacy colspan/rowspan when neither start nor end specifies a span.
  let legacy_span = if is_col {
    child_style.colspan
  } else {
    child_style.rowspan
  }
  if legacy_span > 1 {
    if s_tag == 0 && e_tag == 0 {
      e_tag = 2
      e_val = legacy_span
    } else if s_tag == 1 && e_tag == 0 {
      e_tag = 2
      e_val = legacy_span
    } else if s_tag == 0 && e_tag == 1 {
      s_tag = 2
      s_val = legacy_span
    }
  }
  // CSS Grid §8.3: if both start and end are spans, discard the end span.
  if s_tag == 2 && e_tag == 2 {
    e_tag = 0
    e_val = 0
  }
  { s_tag, s_val, e_tag, e_val, }
}

///|
/// One occupied OriginZero interval `[start, end)` along a single row or column track.
#valtype
priv struct OccupiedInterval {
  start : Int32
  end : Int32
}

///|
/// Sparse per-track occupied intervals + auto-placement cursor (taffy `TrackIntervals`).
#unsafe_cycle_free
priv struct TrackIntervals {
  intervals : Array[OccupiedInterval]
  mut cursor : Int32?
}

///|
fn TrackIntervals::new() -> TrackIntervals {
  { intervals: [], cursor: None, }
}

///|
#inline
fn TrackIntervals::reset(self : TrackIntervals) -> Unit {
  self.intervals.clear()
  self.cursor = None
}

///|
fn TrackIntervals::is_occupied(self : TrackIntervals) -> Bool {
  self.intervals.length() > 0
}

///|
/// Paint `[start, end)` as occupied, keeping intervals sorted and merged.
fn TrackIntervals::paint(
  self : TrackIntervals,
  start : Int32,
  end : Int32,
) -> Unit {
  if start >= end {
    return
  }
  let n = self.intervals.length()
  if n == 0 {
    self.intervals.push({ start, end, })
    return
  }
  let last = self.intervals[n - 1]
  if last.end <= start {
    if last.end == start {
      self.intervals[n - 1] = { start: last.start, end, }
    } else {
      self.intervals.push({ start, end, })
    }
    return
  }
  let mut first_i = 0
  while first_i < n && self.intervals[first_i].end < start {
    first_i = first_i + 1
  }
  if first_i < n && self.intervals[first_i].start > end {
    self.intervals.push(self.intervals[n - 1])
    let mut j = n - 1
    while j > first_i {
      self.intervals[j] = self.intervals[j - 1]
      j = j - 1
    }
    self.intervals[first_i] = { start, end, }
    return
  }
  let mut cur_s = start
  let mut cur_e = end
  let mut after_i = first_i
  while after_i < n && self.intervals[after_i].start <= cur_e {
    let iv = self.intervals[after_i]
    if iv.start < cur_s {
      cur_s = iv.start
    }
    if iv.end > cur_e {
      cur_e = iv.end
    }
    after_i = after_i + 1
  }
  self.intervals[first_i] = { start: cur_s, end: cur_e, }
  let removed = after_i - first_i - 1
  if removed > 0 {
    let tail = n - after_i
    for k = 0; k < tail; k = k + 1 {
      self.intervals[first_i + 1 + k] = self.intervals[after_i + k]
    }
    for _ in 0..<removed {
      ignore(self.intervals.pop())
    }
  }
}

///|
/// Return the exclusive end line of the last occupied interval overlapping `[start, end)`,
/// or `None` if `[start, end)` is completely free.
fn TrackIntervals::collision_next(
  self : TrackIntervals,
  start : Int32,
  end : Int32,
) -> Int32? {
  let mut i = self.intervals.length() - 1
  while i >= 0 {
    let iv = self.intervals[i]
    if iv.end <= start {
      break
    }
    if iv.start < end && iv.end > start {
      return Some(iv.end)
    }
    i = i - 1
  }
  None
}

///|
/// Sparse OriginZero `CellOccupancyMatrix` supporting negative and positive implicit
/// track expansion in all 4 directions (`taffy/compute/grid/types/cell_occupancy.rs`).
#unsafe_cycle_free
priv struct CellOccupancyMatrix {
  cols : GridTrackCounts
  rows : GridTrackCounts
  row_tracks : Array[TrackIntervals]
  col_tracks : Array[TrackIntervals]
  /// Fast-path uniform occupancy (used when all items are 1x1 auto-placed):
  /// if `fast_count >= 0`, `fast_cols` is explicit_cols (or -explicit_rows for col flow).
  mut fast_count : Int32
  mut fast_stride : Int32
  mut fast_col_major : Bool
}

///|
fn CellOccupancyMatrix::blank() -> CellOccupancyMatrix {
  {
    cols: { negative_implicit: 0, explicit: 0, positive_implicit: 0, },
    rows: { negative_implicit: 0, explicit: 0, positive_implicit: 0, },
    row_tracks: [],
    col_tracks: [],
    fast_count: -1,
    fast_stride: 0,
    fast_col_major: false,
  }
}

///|
fn acquire_track_intervals_into(
  pool : Array[TrackIntervals],
  out : Array[TrackIntervals],
  count : Int32,
) -> Unit {
  out.clear()
  for i = 0; i < count; i = i + 1 {
    if i < pool.length() {
      let ti = pool[i]
      ti.reset()
      out.push(ti)
    } else {
      let ti = TrackIntervals::new()
      pool.push(ti)
      out.push(ti)
    }
  }
}

///|
fn CellOccupancyMatrix::reset_fast(
  self : CellOccupancyMatrix,
  cols : GridTrackCounts,
  rows : GridTrackCounts,
  fast_count : Int32,
  fast_stride : Int32,
  fast_col_major : Bool,
) -> Unit {
  self.cols.negative_implicit = cols.negative_implicit
  self.cols.explicit = cols.explicit
  self.cols.positive_implicit = cols.positive_implicit
  self.rows.negative_implicit = rows.negative_implicit
  self.rows.explicit = rows.explicit
  self.rows.positive_implicit = rows.positive_implicit
  self.row_tracks.clear()
  self.col_tracks.clear()
  self.fast_count = fast_count
  self.fast_stride = fast_stride
  self.fast_col_major = fast_col_major
}

///|
fn CellOccupancyMatrix::reset_sparse(
  self : CellOccupancyMatrix,
  cols : GridTrackCounts,
  rows : GridTrackCounts,
  row_pool : Array[TrackIntervals],
  col_pool : Array[TrackIntervals],
) -> Unit {
  self.cols.negative_implicit = cols.negative_implicit
  self.cols.explicit = cols.explicit
  self.cols.positive_implicit = cols.positive_implicit
  self.rows.negative_implicit = rows.negative_implicit
  self.rows.explicit = rows.explicit
  self.rows.positive_implicit = rows.positive_implicit
  acquire_track_intervals_into(row_pool, self.row_tracks, rows.len())
  acquire_track_intervals_into(col_pool, self.col_tracks, cols.len())
  self.fast_count = -1
  self.fast_stride = 0
  self.fast_col_major = false
}

///|

///|
fn acquire_pooled_track_intervals(
  pool : Array[TrackIntervals],
  idx : Int32,
) -> TrackIntervals {
  if idx < pool.length() {
    let ti = pool[idx]
    ti.reset()
    ti
  } else {
    let ti = TrackIntervals::new()
    pool.push(ti)
    ti
  }
}

///|
fn CellOccupancyMatrix::expand_to_fit(
  self : CellOccupancyMatrix,
  col_s : Int32,
  col_e : Int32,
  row_s : Int32,
  row_e : Int32,
  row_pool : Array[TrackIntervals],
  col_pool : Array[TrackIntervals],
) -> Unit {
  let req_neg_c = -self.cols.negative_implicit - col_s
  let req_pos_c = col_e - self.cols.implicit_end_line()
  let req_neg_r = -self.rows.negative_implicit - row_s
  let req_pos_r = row_e - self.rows.implicit_end_line()
  if req_neg_c > 0 {
    let old_len = self.col_tracks.length()
    if old_len == 0 {
      for k in 0..<req_neg_c {
        self.col_tracks.push(acquire_pooled_track_intervals(col_pool, k))
      }
    } else {
      let filler = self.col_tracks[0]
      for _ in 0..<req_neg_c {
        self.col_tracks.push(filler)
      }
      let mut i = old_len - 1
      while i >= 0 {
        self.col_tracks[i + req_neg_c] = self.col_tracks[i]
        i = i - 1
      }
      for k in 0..<req_neg_c {
        self.col_tracks[k] = acquire_pooled_track_intervals(
          col_pool,
          old_len + k,
        )
      }
    }
    self.cols.negative_implicit = self.cols.negative_implicit + req_neg_c
  }
  if req_pos_c > 0 {
    let base = self.col_tracks.length()
    for k in 0..<req_pos_c {
      self.col_tracks.push(acquire_pooled_track_intervals(col_pool, base + k))
    }
    self.cols.positive_implicit = self.cols.positive_implicit + req_pos_c
  }
  if req_neg_r > 0 {
    let old_len = self.row_tracks.length()
    if old_len == 0 {
      for k in 0..<req_neg_r {
        self.row_tracks.push(acquire_pooled_track_intervals(row_pool, k))
      }
    } else {
      let filler = self.row_tracks[0]
      for _ in 0..<req_neg_r {
        self.row_tracks.push(filler)
      }
      let mut i = old_len - 1
      while i >= 0 {
        self.row_tracks[i + req_neg_r] = self.row_tracks[i]
        i = i - 1
      }
      for k in 0..<req_neg_r {
        self.row_tracks[k] = acquire_pooled_track_intervals(
          row_pool,
          old_len + k,
        )
      }
    }
    self.rows.negative_implicit = self.rows.negative_implicit + req_neg_r
  }
  if req_pos_r > 0 {
    let base = self.row_tracks.length()
    for k in 0..<req_pos_r {
      self.row_tracks.push(acquire_pooled_track_intervals(row_pool, base + k))
    }
    self.rows.positive_implicit = self.rows.positive_implicit + req_pos_r
  }
}

///|
fn CellOccupancyMatrix::mark_area(
  self : CellOccupancyMatrix,
  col_s : Int32,
  col_e : Int32,
  row_s : Int32,
  row_e : Int32,
  is_auto_placed : Bool,
  primary_is_col : Bool,
  row_pool : Array[TrackIntervals],
  col_pool : Array[TrackIntervals],
) -> Unit {
  self.expand_to_fit(col_s, col_e, row_s, row_e, row_pool, col_pool)
  for r in row_s..<row_e {
    let ri = r + self.rows.negative_implicit
    if ri >= 0 && ri < self.row_tracks.length() {
      self.row_tracks[ri].paint(col_s, col_e)
    }
  }
  for c in col_s..<col_e {
    let ci = c + self.cols.negative_implicit
    if ci >= 0 && ci < self.col_tracks.length() {
      self.col_tracks[ci].paint(row_s, row_e)
    }
  }
  if is_auto_placed {
    if !primary_is_col {
      // Row-major: secondary axis is rows, record cursor (col_e) on starting row.
      let ri = row_s + self.rows.negative_implicit
      if ri >= 0 && ri < self.row_tracks.length() {
        let prev = self.row_tracks[ri].cursor
        match prev {
          Some(v) => if col_e > v { self.row_tracks[ri].cursor = Some(col_e) }
          None => self.row_tracks[ri].cursor = Some(col_e)
        }
      }
    } else {
      // Column-major: secondary axis is cols, record cursor (row_e) on starting col.
      let ci = col_s + self.cols.negative_implicit
      if ci >= 0 && ci < self.col_tracks.length() {
        let prev = self.col_tracks[ci].cursor
        match prev {
          Some(v) => if row_e > v { self.col_tracks[ci].cursor = Some(row_e) }
          None => self.col_tracks[ci].cursor = Some(row_e)
        }
      }
    }
  }
}

///|
/// Check if rectangle `[col_s, col_e) x [row_s, row_e)` collides; if so, return the next
/// candidate start position along `scan_axis_is_col` past the collision.
fn CellOccupancyMatrix::collision_jump(
  self : CellOccupancyMatrix,
  scan_is_col : Bool,
  scan_s : Int32,
  scan_e : Int32,
  other_s : Int32,
  other_e : Int32,
) -> Int32? {
  let mut max_next : Int32? = None
  if scan_is_col {
    // Scanning across columns for rows in [other_s, other_e).
    for r in other_s..<other_e {
      let ri = r + self.rows.negative_implicit
      if ri >= 0 && ri < self.row_tracks.length() {
        match self.row_tracks[ri].collision_next(scan_s, scan_e) {
          Some(nx) =>
            match max_next {
              Some(cur) => if nx > cur { max_next = Some(nx) }
              None => max_next = Some(nx)
            }
          None => ()
        }
      }
    }
  } else {
    // Scanning down rows for columns in [other_s, other_e).
    for c in other_s..<other_e {
      let ci = c + self.cols.negative_implicit
      if ci >= 0 && ci < self.col_tracks.length() {
        match self.col_tracks[ci].collision_next(scan_s, scan_e) {
          Some(nx) =>
            match max_next {
              Some(cur) => if nx > cur { max_next = Some(nx) }
              None => max_next = Some(nx)
            }
          None => ()
        }
      }
    }
  }
  max_next
}

///|
fn CellOccupancyMatrix::column_is_occupied(
  self : CellOccupancyMatrix,
  col_idx : Int32,
) -> Bool {
  if self.fast_count >= 0 {
    if self.fast_col_major {
      col_idx >= 0 && col_idx * self.fast_stride < self.fast_count
    } else {
      col_idx >= 0 && col_idx < self.fast_stride && col_idx < self.fast_count
    }
  } else {
    col_idx >= 0 &&
    col_idx < self.col_tracks.length() &&
    self.col_tracks[col_idx].is_occupied()
  }
}

///|
fn CellOccupancyMatrix::row_is_occupied(
  self : CellOccupancyMatrix,
  row_idx : Int32,
) -> Bool {
  if self.fast_count >= 0 {
    if self.fast_col_major {
      row_idx >= 0 && row_idx < self.fast_stride && row_idx < self.fast_count
    } else {
      row_idx >= 0 && row_idx * self.fast_stride < self.fast_count
    }
  } else {
    row_idx >= 0 &&
    row_idx < self.row_tracks.length() &&
    self.row_tracks[row_idx].is_occupied()
  }
}

///|
/// Estimate initial implicit track counts from explicit counts + item placements
/// (CSS Grid §8.5 Step 3: accommodates definite placements and maximum indefinite span).
fn grid_estimate_track_counts_into(
  explicit_cols : Int32,
  explicit_rows : Int32,
  oz_col : Array[OzAxisPair],
  oz_row : Array[OzAxisPair],
  est_cols : GridTrackCounts,
  est_rows : GridTrackCounts,
) -> Unit {
  let mut neg_c = 0
  let mut pos_c = 0
  let mut neg_r = 0
  let mut pos_r = 0
  let mut max_span_c = 1
  let mut max_span_r = 1
  let n = oz_col.length()
  for i = 0; i < n; i = i + 1 {
    let cp = oz_col[i]
    let rp = oz_row[i]
    if cp.is_definite() {
      let r = cp.resolve_definite_range()
      if r.s < 0 && -r.s > neg_c {
        neg_c = -r.s
      }
      if r.e > explicit_cols && r.e - explicit_cols > pos_c {
        pos_c = r.e - explicit_cols
      }
    } else {
      let sp = cp.indefinite_span()
      if sp > max_span_c {
        max_span_c = sp
      }
    }
    if rp.is_definite() {
      let r = rp.resolve_definite_range()
      if r.s < 0 && -r.s > neg_r {
        neg_r = -r.s
      }
      if r.e > explicit_rows && r.e - explicit_rows > pos_r {
        pos_r = r.e - explicit_rows
      }
    } else {
      let sp = rp.indefinite_span()
      if sp > max_span_r {
        max_span_r = sp
      }
    }
  }
  let total_c = neg_c + explicit_cols + pos_c
  if max_span_c > total_c {
    pos_c = pos_c + (max_span_c - total_c)
  }
  let total_r = neg_r + explicit_rows + pos_r
  if max_span_r > total_r {
    pos_r = pos_r + (max_span_r - total_r)
  }
  est_cols.negative_implicit = neg_c
  est_cols.explicit = explicit_cols
  est_cols.positive_implicit = pos_c
  est_rows.negative_implicit = neg_r
  est_rows.explicit = explicit_rows
  est_rows.positive_implicit = pos_r
}

///|
/// Clamp an OriginZero `[start, end)` span into the limited grid
/// `[-MAX_GRID_TRACKS, MAX_GRID_TRACKS]` (CSS Grid §8.4 overlarge grids,
/// Chrome behaviour): spans that would extend past the limit are shifted
/// back so the end (or start) lands on the limit, preserving the span.
fn grid_clamp_oz_span_range(s : Int32, e : Int32) -> OzSpanRange {
  // Runtime-identical to the former local logic; the span/bounds invariants
  // (non-empty, within ±10000, in-limit spans preserved) are proved in
  // `@TaffyKernel.grid_clamp_oz_span_range` (Milestone 6).
  let r = @TaffyKernel.grid_clamp_oz_span_range(s, e)
  { s: r.first, e: r.last, }
}

///|
#valtype
priv struct OzRect {
  col_s : Int32
  col_e : Int32
  row_s : Int32
  row_e : Int32
}

///|
/// Full CSS Grid §8.5 Grid Item Placement Algorithm (`Row`, `Column`, `RowDense`, `ColumnDense`).
/// Writes placed rects into `scratch.placed_rects`, updates `scratch.final_col_counts` /
/// `scratch.final_row_counts`, and populates `scratch.occ_mat` in-place.
fn grid_place_items_oz_into(
  explicit_cols : Int32,
  explicit_rows : Int32,
  flow : GridAutoFlow,
  scratch : GridScratch,
) -> Unit {
  let oz_col = scratch.oz_col
  let oz_row = scratch.oz_row
  let result = scratch.placed_rects
  let n = oz_col.length()
  result.clear()
  let primary_is_col = flow.is_column()
  // Fast path: all items are 1x1 auto-placed with positive explicit primary tracks.
  let fast_stride = if primary_is_col { explicit_rows } else { explicit_cols }
  if fast_stride > 0 {
    let mut all_auto_1x1 = true
    for i in 0..<n {
      let cp = oz_col[i]
      let rp = oz_row[i]
      if cp.is_definite() ||
        rp.is_definite() ||
        cp.indefinite_span() != 1 ||
        rp.indefinite_span() != 1 {
        all_auto_1x1 = false
        break
      }
    }
    if all_auto_1x1 {
      for i in 0..<n {
        let p = i % fast_stride
        let s = i / fast_stride
        if primary_is_col {
          result.push({ col_s: s, col_e: s + 1, row_s: p, row_e: p + 1, })
        } else {
          result.push({ col_s: p, col_e: p + 1, row_s: s, row_e: s + 1, })
        }
      }
      let needed_sec = if n == 0 {
        0
      } else {
        (n + fast_stride - 1) / fast_stride
      }
      scratch.final_col_counts.negative_implicit = 0
      scratch.final_col_counts.explicit = explicit_cols
      scratch.final_col_counts.positive_implicit = if primary_is_col &&
        needed_sec > explicit_cols {
        needed_sec - explicit_cols
      } else {
        0
      }
      scratch.final_row_counts.negative_implicit = 0
      scratch.final_row_counts.explicit = explicit_rows
      scratch.final_row_counts.positive_implicit = if !primary_is_col &&
        needed_sec > explicit_rows {
        needed_sec - explicit_rows
      } else {
        0
      }
      scratch.occ_mat.reset_fast(
        scratch.final_col_counts,
        scratch.final_row_counts,
        n,
        fast_stride,
        primary_is_col,
      )
      return
    }
  }
  for _ in 0..<n {
    result.push({ col_s: 0, col_e: 1, row_s: 0, row_e: 1, })
  }
  grid_estimate_track_counts_into(
    explicit_cols,
    explicit_rows,
    oz_col,
    oz_row,
    scratch.est_col_counts,
    scratch.est_row_counts,
  )
  let mat = scratch.occ_mat
  mat.reset_sparse(
    scratch.est_col_counts,
    scratch.est_row_counts,
    scratch.occ_row_pool,
    scratch.occ_col_pool,
  )
  let is_dense = flow.is_dense()
  // Step 1: Place items with definite positions on BOTH axes.
  for i in 0..<n {
    let cp = oz_col[i]
    let rp = oz_row[i]
    if cp.is_definite() && rp.is_definite() {
      let cr = cp.resolve_definite_range()
      let rr = rp.resolve_definite_range()
      result[i] = { col_s: cr.s, col_e: cr.e, row_s: rr.s, row_e: rr.e, }
      mat.mark_area(
        cr.s,
        cr.e,
        rr.s,
        rr.e,
        false,
        primary_is_col,
        scratch.occ_row_pool,
        scratch.occ_col_pool,
      )
    }
  }
  // Step 2: Place items with definite SECONDARY axis only (row in Row flow, col in Column flow).
  for i in 0..<n {
    let cp = oz_col[i]
    let rp = oz_row[i]
    let (pri, sec) = if primary_is_col { (rp, cp) } else { (cp, rp) }
    if !sec.is_definite() || pri.is_definite() {
      continue
    }
    let sr = sec.resolve_definite_range()
    let sec_s = sr.s
    let sec_e = sr.e
    let pri_span = pri.indefinite_span()
    let pri_start_grid = if primary_is_col {
      mat.rows.implicit_start_line()
    } else {
      mat.cols.implicit_start_line()
    }
    let mut pos = if is_dense {
      pri_start_grid
    } else if !primary_is_col {
      let ri = sec_s + mat.rows.negative_implicit
      if ri >= 0 && ri < mat.row_tracks.length() {
        match mat.row_tracks[ri].cursor {
          Some(c) => c
          None => pri_start_grid
        }
      } else {
        pri_start_grid
      }
    } else {
      let ci = sec_s + mat.cols.negative_implicit
      if ci >= 0 && ci < mat.col_tracks.length() {
        match mat.col_tracks[ci].cursor {
          Some(c) => c
          None => pri_start_grid
        }
      } else {
        pri_start_grid
      }
    }
    while true {
      let jump = mat.collision_jump(
        !primary_is_col,
        pos,
        pos + pri_span,
        sec_s,
        sec_e,
      )
      match jump {
        None => {
          let (cs, ce, rs, re) = if primary_is_col {
            (sec_s, sec_e, pos, pos + pri_span)
          } else {
            (pos, pos + pri_span, sec_s, sec_e)
          }
          result[i] = { col_s: cs, col_e: ce, row_s: rs, row_e: re, }
          mat.mark_area(
            cs,
            ce,
            rs,
            re,
            true,
            primary_is_col,
            scratch.occ_row_pool,
            scratch.occ_col_pool,
          )
          break
        }
        Some(next_pos) => pos = next_pos
      }
    }
  }
  // Step 4: Place remaining items (indefinite secondary axis; definite or indefinite primary axis).
  let pri_grid_start = if primary_is_col {
    mat.rows.implicit_start_line()
  } else {
    mat.cols.implicit_start_line()
  }
  let sec_grid_start = if primary_is_col {
    mat.cols.implicit_start_line()
  } else {
    mat.rows.implicit_start_line()
  }
  let mut cur_pri = pri_grid_start
  let mut cur_sec = sec_grid_start
  for i in 0..<n {
    let cp = oz_col[i]
    let rp = oz_row[i]
    let (pri, sec) = if primary_is_col { (rp, cp) } else { (cp, rp) }
    if sec.is_definite() {
      continue
    }
    let sec_span = sec.indefinite_span()
    let pri_start_line = if primary_is_col {
      mat.rows.implicit_start_line()
    } else {
      mat.cols.implicit_start_line()
    }
    let pri_end_line = if primary_is_col {
      mat.rows.implicit_end_line()
    } else {
      mat.cols.implicit_end_line()
    }
    if pri.is_definite() {
      let pr = pri.resolve_definite_range()
      let pri_s = pr.s
      let pri_e = pr.e
      let mut s_pos = if is_dense {
        sec_grid_start
      } else if pri_s < cur_pri {
        cur_sec + 1
      } else {
        cur_sec
      }
      while true {
        let jump = mat.collision_jump(
          primary_is_col,
          s_pos,
          s_pos + sec_span,
          pri_s,
          pri_e,
        )
        match jump {
          None => {
            let (cs, ce, rs, re) = if primary_is_col {
              (s_pos, s_pos + sec_span, pri_s, pri_e)
            } else {
              (pri_s, pri_e, s_pos, s_pos + sec_span)
            }
            result[i] = { col_s: cs, col_e: ce, row_s: rs, row_e: re, }
            mat.mark_area(
              cs,
              ce,
              rs,
              re,
              true,
              primary_is_col,
              scratch.occ_row_pool,
              scratch.occ_col_pool,
            )
            if is_dense {
              cur_pri = pri_start_line
              cur_sec = sec_grid_start
            } else {
              cur_pri = pri_e
              cur_sec = s_pos
            }
            break
          }
          Some(next_s) => s_pos = next_s
        }
      }
    } else {
      let pri_span = pri.indefinite_span()
      let mut p_pos = if is_dense { pri_start_line } else { cur_pri }
      let mut s_pos = if is_dense { sec_grid_start } else { cur_sec }
      while true {
        if p_pos + pri_span > pri_end_line {
          if p_pos > pri_start_line {
            s_pos = s_pos + 1
            p_pos = pri_start_line
            continue
          }
        }
        let jump = mat.collision_jump(
          !primary_is_col,
          p_pos,
          p_pos + pri_span,
          s_pos,
          s_pos + sec_span,
        )
        match jump {
          None => {
            let (cs, ce, rs, re) = if primary_is_col {
              (s_pos, s_pos + sec_span, p_pos, p_pos + pri_span)
            } else {
              (p_pos, p_pos + pri_span, s_pos, s_pos + sec_span)
            }
            result[i] = { col_s: cs, col_e: ce, row_s: rs, row_e: re, }
            mat.mark_area(
              cs,
              ce,
              rs,
              re,
              true,
              primary_is_col,
              scratch.occ_row_pool,
              scratch.occ_col_pool,
            )
            if is_dense {
              cur_pri = pri_start_line
              cur_sec = sec_grid_start
            } else {
              cur_pri = p_pos + pri_span
              cur_sec = s_pos
            }
            break
          }
          Some(next_p) => {
            p_pos = next_p
            if p_pos + pri_span > pri_end_line {
              s_pos = s_pos + 1
              p_pos = pri_start_line
            }
          }
        }
      }
    }
  }
  // Clamp placements into the limited grid (overlarge grids): definite
  // lines past `MAX_GRID_TRACKS` resolve to the last in-limit tracks
  // instead of creating implicit tracks beyond the limit.
  scratch.final_col_counts.negative_implicit = mat.cols.negative_implicit
  scratch.final_col_counts.explicit = mat.cols.explicit
  scratch.final_col_counts.positive_implicit = mat.cols.positive_implicit
  scratch.final_row_counts.negative_implicit = mat.rows.negative_implicit
  scratch.final_row_counts.explicit = mat.rows.explicit
  scratch.final_row_counts.positive_implicit = mat.rows.positive_implicit
  let mut col_clamped_any = false
  let mut row_clamped_any = false
  for i in 0..<result.length() {
    let r = result[i]
    let nc = grid_clamp_oz_span_range(r.col_s, r.col_e)
    let nr = grid_clamp_oz_span_range(r.row_s, r.row_e)
    if nc.s != r.col_s || nc.e != r.col_e {
      col_clamped_any = true
    }
    if nr.s != r.row_s || nr.e != r.row_e {
      row_clamped_any = true
    }
    result[i] = { col_s: nc.s, col_e: nc.e, row_s: nr.s, row_e: nr.e, }
  }
  if col_clamped_any {
    let mut neg_c = 0
    let mut max_end_c = explicit_cols
    for i in 0..<result.length() {
      let r = result[i]
      if -r.col_s > neg_c {
        neg_c = -r.col_s
      }
      if r.col_e > max_end_c {
        max_end_c = r.col_e
      }
    }
    scratch.final_col_counts.negative_implicit = neg_c
    scratch.final_col_counts.explicit = explicit_cols
    scratch.final_col_counts.positive_implicit = if max_end_c > explicit_cols {
      max_end_c - explicit_cols
    } else {
      0
    }
  }
  if row_clamped_any {
    let mut neg_r = 0
    let mut max_end_r = explicit_rows
    for i in 0..<result.length() {
      let r = result[i]
      if -r.row_s > neg_r {
        neg_r = -r.row_s
      }
      if r.row_e > max_end_r {
        max_end_r = r.row_e
      }
    }
    scratch.final_row_counts.negative_implicit = neg_r
    scratch.final_row_counts.explicit = explicit_rows
    scratch.final_row_counts.positive_implicit = if max_end_r > explicit_rows {
      max_end_r - explicit_rows
    } else {
      0
    }
  }
}
