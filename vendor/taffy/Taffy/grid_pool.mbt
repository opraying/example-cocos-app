///|
/// Package-private zero-alloc scratch pools for CSS Grid layout (`GridScratch`),
/// indexed by nesting depth. Keeps all `pub` / `pub(all)` `.mbti` types
/// untouched while reusing `GridItemState`, `OzAxisPair`, `OzRect`,
/// `GridTrack`, `CellOccupancyMatrix`, `TrackIntervals`, and track-sizing
/// index buffers across nested/repeated grid layouts.

///|
const GRID_POOL_MAX_DEPTH : Int32 = 12

///|
const GRID_POOL_MAX_RETAIN : Int32 = 64

///|
const GRID_POOL_MAX_TRACK_RETAIN : Int32 = 132

///|
#unsafe_cycle_free
priv struct GridScratch {
  mut item_pool : Array[GridItemState]
  items : Array[GridItemState]
  oz_col : Array[OzAxisPair]
  oz_row : Array[OzAxisPair]
  placed_rects : Array[OzRect]
  mut col_pool : Array[GridTrack]
  columns : Array[GridTrack]
  mut row_pool : Array[GridTrack]
  rows : Array[GridTrack]
  mut occ_row_pool : Array[TrackIntervals]
  mut occ_col_pool : Array[TrackIntervals]
  occ_mat : CellOccupancyMatrix
  est_col_counts : GridTrackCounts
  est_row_counts : GridTrackCounts
  final_col_counts : GridTrackCounts
  final_row_counts : GridTrackCounts
  non_flex_idx : Array[Int32]
  flex_idx : Array[Int32]
  batch_idx : Array[Int32]
  baseline_row_ids : Array[Int32]
}

///|
fn GridScratch::blank() -> GridScratch {
  {
    item_pool: [],
    items: [],
    oz_col: [],
    oz_row: [],
    placed_rects: [],
    col_pool: [],
    columns: [],
    row_pool: [],
    rows: [],
    occ_row_pool: [],
    occ_col_pool: [],
    occ_mat: CellOccupancyMatrix::blank(),
    est_col_counts: { negative_implicit: 0, explicit: 0, positive_implicit: 0, },
    est_row_counts: { negative_implicit: 0, explicit: 0, positive_implicit: 0, },
    final_col_counts: {
      negative_implicit: 0,
      explicit: 0,
      positive_implicit: 0,
    },
    final_row_counts: {
      negative_implicit: 0,
      explicit: 0,
      positive_implicit: 0,
    },
    non_flex_idx: [],
    flex_idx: [],
    batch_idx: [],
    baseline_row_ids: [],
  }
}

///|
let grid_scratch_pools : Array[GridScratch] = []

///|
let grid_pool_depth : Ref[Int32] = Ref(0)

///|
fn acquire_grid_scratch(depth : Int32) -> GridScratch {
  if depth < GRID_POOL_MAX_DEPTH {
    while grid_scratch_pools.length() <= depth {
      grid_scratch_pools.push(GridScratch::blank())
    }
    let s = grid_scratch_pools[depth]
    s.items.clear()
    s.oz_col.clear()
    s.oz_row.clear()
    s.placed_rects.clear()
    s.columns.clear()
    s.rows.clear()
    s.non_flex_idx.clear()
    s.flex_idx.clear()
    s.batch_idx.clear()
    s.baseline_row_ids.clear()
    s
  } else {
    GridScratch::blank()
  }
}

///|
fn release_grid_scratch(depth : Int32) -> Unit {
  if depth < GRID_POOL_MAX_DEPTH && depth < grid_scratch_pools.length() {
    let s = grid_scratch_pools[depth]
    for it in s.item_pool {
      it.oof_candidates = empty_oof_candidates
    }
    s.items.clear()
    s.oz_col.clear()
    s.oz_row.clear()
    s.placed_rects.clear()
    s.columns.clear()
    s.rows.clear()
    s.non_flex_idx.clear()
    s.flex_idx.clear()
    s.batch_idx.clear()
    s.baseline_row_ids.clear()
    for ti in s.occ_mat.row_tracks {
      ti.reset()
    }
    for ti in s.occ_mat.col_tracks {
      ti.reset()
    }
    s.occ_mat.row_tracks.clear()
    s.occ_mat.col_tracks.clear()
    if s.item_pool.length() > GRID_POOL_MAX_RETAIN {
      s.item_pool = []
    }
    if s.col_pool.length() > GRID_POOL_MAX_TRACK_RETAIN {
      s.col_pool = []
    }
    if s.row_pool.length() > GRID_POOL_MAX_TRACK_RETAIN {
      s.row_pool = []
    }
    if s.occ_row_pool.length() > GRID_POOL_MAX_RETAIN {
      s.occ_row_pool = []
    }
    if s.occ_col_pool.length() > GRID_POOL_MAX_RETAIN {
      s.occ_col_pool = []
    }
  }
}

///|
#inline
fn GridScratch::push_item(
  self : GridScratch,
  node : NodeId,
  source_order : UInt32,
  align_self : AlignItems,
  justify_self : AlignItems,
) -> Unit {
  let idx = self.items.length()
  let item = if idx < self.item_pool.length() {
    let existing = self.item_pool[idx]
    existing.reset(node, source_order, align_self, justify_self)
    existing
  } else {
    let fresh = GridItemState::blank()
    fresh.reset(node, source_order, align_self, justify_self)
    self.item_pool.push(fresh)
    fresh
  }
  self.items.push(item)
}

///|
#inline
fn grid_push_pooled_track(
  pool : Array[GridTrack],
  tracks : Array[GridTrack],
  min_fn : Dimension,
  max_fn : Dimension,
) -> GridTrack {
  let idx = tracks.length()
  let trk = if idx < pool.length() {
    let existing = pool[idx]
    existing.reset_track(min_fn, max_fn)
    existing
  } else {
    let fresh = GridTrack::blank()
    fresh.reset_track(min_fn, max_fn)
    pool.push(fresh)
    fresh
  }
  tracks.push(trk)
  trk
}

///|
#inline
fn grid_push_pooled_gutter(
  pool : Array[GridTrack],
  tracks : Array[GridTrack],
  dim : Dimension,
) -> GridTrack {
  let idx = tracks.length()
  let gut = if idx < pool.length() {
    let existing = pool[idx]
    existing.reset_gutter(dim)
    existing
  } else {
    let fresh = GridTrack::blank()
    fresh.reset_gutter(dim)
    pool.push(fresh)
    fresh
  }
  tracks.push(gut)
  gut
}
