/// - **Overlay**: c-procedural — Formally verified CSS Grid track-count / OriginZero-to-matrix index arithmetic, overlarge-span clamping, table slot keys, sticky travel, and flex relayout-boundary eligibility matching `Taffy/grid_place.mbt`, `Taffy/table_plan.mbt`, `Taffy/sticky.mbt`, and `Taffy/layout_tree.mbt`.

///|
/// Total track count `negative_implicit + explicit + positive_implicit`
/// for one grid axis (`GridTrackCounts::len`).
#inline
pub fn grid_track_total(
  negative_implicit : Int32,
  explicit : Int32,
  positive_implicit : Int32,
) -> Int32 where {
  proof_require: negative_implicit >= 0,
  proof_require: explicit >= 0,
  proof_require: positive_implicit >= 0,
  proof_ensure: r => r == negative_implicit + explicit + positive_implicit,
  proof_ensure: r => r >= explicit,
} {
  negative_implicit + explicit + positive_implicit
}

///|
/// Map an OriginZero line/track coordinate to its matrix index
/// (`oz + negative_implicit`, `CellOccupancyMatrix` indexing).
#inline
pub fn grid_oz_to_matrix_index(
  oz : Int32,
  negative_implicit : Int32,
) -> Int32 where {
  proof_require: negative_implicit >= 0,
  proof_ensure: r => r == oz + negative_implicit,
  proof_ensure: r => oz < -negative_implicit || r >= 0,
  proof_ensure: r => !(oz >= -negative_implicit) || r >= 0,
} {
  oz + negative_implicit
}

///|
/// Verify that an OriginZero track `oz` in `[-negative_implicit, explicit +
/// positive_implicit)` maps to a matrix index in `[0, total)` (bounds safety
/// for `row_tracks` / `col_tracks` indexing).
pub fn grid_matrix_index_in_bounds_check(
  oz : Int32,
  negative_implicit : Int32,
  explicit : Int32,
  positive_implicit : Int32,
) -> Bool where {
  proof_require: negative_implicit >= 0,
  proof_require: explicit >= 0,
  proof_require: positive_implicit >= 0,
  proof_require: oz >= -negative_implicit,
  proof_require: oz < explicit + positive_implicit,
  proof_ensure: r => r == true,
} {
  let idx = grid_oz_to_matrix_index(oz, negative_implicit)
  let total = grid_track_total(negative_implicit, explicit, positive_implicit)
  idx >= 0 && idx < total
}

///|
/// Verify negative-implicit expansion coordinate preservation: growing
/// `negative_implicit` by `delta` shifts every matrix index by exactly
/// `delta` while the OriginZero coordinate itself is unchanged, and the
/// total track count grows by exactly `delta`.
pub fn grid_expand_negative_preserves_check(
  oz : Int32,
  old_negative : Int32,
  delta : Int32,
  explicit : Int32,
  positive_implicit : Int32,
) -> Bool where {
  proof_require: old_negative >= 0,
  proof_require: delta >= 0,
  proof_require: explicit >= 0,
  proof_require: positive_implicit >= 0,
  proof_ensure: r => r == true,
} {
  let old_idx = grid_oz_to_matrix_index(oz, old_negative)
  let new_negative = old_negative + delta
  let new_idx = grid_oz_to_matrix_index(oz, new_negative)
  let old_total = grid_track_total(old_negative, explicit, positive_implicit)
  let new_total = grid_track_total(new_negative, explicit, positive_implicit)
  new_idx == old_idx + delta &&
  new_total == old_total + delta &&
  new_idx - delta == old_idx
}

///|
/// Flat matrix index `row * cols + col` (`CellOccupancyMatrix` cell keying);
/// decode by division/modulo recovers `(row, col)` exactly (bijection onto
/// `[0, rows * cols)` for `row < rows`).
#inline
pub fn matrix_flat_index(
  row : Int32,
  col : Int32,
  cols : Int32,
) -> Int32 where {
  proof_require: cols >= 1,
  proof_require: row >= 0,
  proof_require: col >= 0,
  proof_require: col < cols,
  proof_ensure: r => r == row * cols + col,
  proof_ensure: r => r >= 0,
  proof_ensure: r => r / cols == row,
  proof_ensure: r => r % cols == col,
} {
  row * cols + col
}

///|
/// Verify flat-index row monotonicity: a strictly later row's cells all
/// start strictly after an earlier row's cells (collision-jump ordering).
pub fn matrix_flat_index_row_order_check(
  row1 : Int32,
  row2 : Int32,
  col : Int32,
  cols : Int32,
) -> Bool where {
  proof_require: cols >= 1,
  proof_require: 0 <= row1,
  proof_require: row1 < row2,
  proof_require: col >= 0,
  proof_require: col < cols,
  proof_ensure: r => r == true,
} {
  let a = matrix_flat_index(row1, col, cols)
  let b = matrix_flat_index(row2, col, cols)
  if a >= b {
    proof_assert b >= a + 1
    proof_assert (row2 - row1) * cols >= cols
  }
  a < b
}

///|
/// Clamp an OriginZero `[s, e)` span into `[-10000, 10000]` preserving the
/// span (capped at `20000`), shifting back from the violated edge
/// (`grid_clamp_oz_span` in `Taffy/grid_place.mbt`).
#inline
pub fn grid_clamp_oz_span_range(
  s : Int32,
  e : Int32,
) -> IntRange where {
  proof_require: s < e,
  proof_ensure: r => r.first < r.last,
  proof_ensure: r => -10000 <= r.first,
  proof_ensure: r => r.last <= 10000,
  proof_ensure: r => {
    !(s >= -10000 && e <= 10000 && s < e) || (r.first == s && r.last == e)
  },
} {
  let raw = e - s
  let span = if raw < 1 { 1 } else if raw > 20000 { 20000 } else { raw }
  let mut end_line = e
  let mut start_line = s
  if end_line > 10000 {
    end_line = 10000
    start_line = end_line - span
  }
  if start_line < -10000 {
    start_line = -10000
    end_line = start_line + span
  }
  { first: start_line, last: end_line, }
}

///|
/// Injective table occupancy slot key `row * 2^32 + col` as `Int64`
/// (`table_occ_key` in `Taffy/table_plan.mbt`); unlike a 4096-stride
/// `Int32` key it cannot alias across rows for any `Int32` coordinates.
#inline
pub fn table_slot_key(
  ri : Int64,
  ci : Int64,
) -> Int64 where {
  proof_require: ri >= 0,
  proof_require: ci >= 0,
  proof_require: ci < 4294967296L,
  proof_ensure: r => r >= 0,
  proof_ensure: r => r / 4294967296L == ri,
  proof_ensure: r => r % 4294967296L == ci,
} {
  ri * 4294967296L + ci
}

///|
/// Verify `table_slot_key` injectivity on non-negative coordinates:
/// equal keys imply equal `(row, col)` slots.
pub fn table_slot_key_injective_check(
  ri1 : Int64,
  ci1 : Int64,
  ri2 : Int64,
  ci2 : Int64,
) -> Bool where {
  proof_require: ri1 >= 0,
  proof_require: ci1 >= 0,
  proof_require: ci1 < 4294967296L,
  proof_require: ri2 >= 0,
  proof_require: ci2 >= 0,
  proof_require: ci2 < 4294967296L,
  proof_require: ri1 * 4294967296L + ci1 == ri2 * 4294967296L + ci2,
  proof_ensure: r => r == true,
} {
  let k1 = ri1 * 4294967296L + ci1
  let k2 = ri2 * 4294967296L + ci2
  let same = ri1 == ri2 && ci1 == ci2
  if k1 == k2 {
    proof_assert k1 / 4294967296L == ri1
    proof_assert k1 % 4294967296L == ci1
    proof_assert k2 / 4294967296L == ri2
    proof_assert k2 % 4294967296L == ci2
    same
  } else {
    true
  }
}

///|
/// Integer core of sticky travel (`sticky_compute_range`): travel is the
/// remaining `bound - at - size`, floored at `0`.
#inline
pub fn sticky_travel_int(
  at_pos : Int32,
  bound : Int32,
  size : Int32,
) -> Int32 where {
  proof_ensure: r => r >= 0,
  proof_ensure: r => bound - at_pos - size < 0 || r == bound - at_pos - size,
  proof_ensure: r => bound - at_pos - size >= 0 || r == 0,
} {
  let travel = bound - at_pos - size
  if travel < 0 {
    0
  } else {
    travel
  }
}

///|
/// Flex relayout-boundary eligibility (`LayoutTree::is_boundary` flex
/// branch): the item's size must be fixed by its own style alone —
/// definite width/height, no grow, no shrink, `flex-basis: auto`,
/// min/max sizes independent of the container (`Auto`/`Length` only),
/// no aspect-ratio transfer, and neither axis baseline-aligned against
/// a baseline-aligning container.
#inline
pub fn flex_boundary_eligible(
  parent_is_flex : Bool,
  display_none : Bool,
  is_relative : Bool,
  width_fixed : Bool,
  height_fixed : Bool,
  grow_zero : Bool,
  shrink_zero : Bool,
  basis_auto : Bool,
  parent_baseline : Bool,
  self_baseline : Bool,
  minmax_container_independent : Bool,
  aspect_none : Bool,
) -> Bool where {
  proof_ensure: r => {
    r ==
    (
      parent_is_flex &&
      !display_none &&
      is_relative &&
      width_fixed &&
      height_fixed &&
      grow_zero &&
      shrink_zero &&
      basis_auto &&
      !parent_baseline &&
      !self_baseline &&
      minmax_container_independent &&
      aspect_none
    )
  },
} {
  parent_is_flex &&
  !display_none &&
  is_relative &&
  width_fixed &&
  height_fixed &&
  grow_zero &&
  shrink_zero &&
  basis_auto &&
  !parent_baseline &&
  !self_baseline &&
  minmax_container_independent &&
  aspect_none
}
