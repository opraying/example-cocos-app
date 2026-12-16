/// - **Overlay**: c-procedural — Formally verified discrete math kernels for `TaffyVirtual` (multi-column row/column indexing, window bounds, Fenwick index clamping, and lower-bound offset search).

///|
/// Inclusive integer range `[first, last]` returned by verified window bounds.
#valtype
#derive(Eq, Debug)
pub(all) struct IntRange {
  first : Int32
  last : Int32
}

///|
/// Return the opposite side code (`0=Top <-> 1=Bottom`, `2=Left <-> 3=Right`).
#inline
pub fn overlay_side_opposite_code(
  side : Int32,
) -> Int32 where {
  proof_require: 0 <= side,
  proof_require: side < 4,
  proof_ensure: r => 0 <= r,
  proof_ensure: r => r < 4,
  proof_ensure: r => r != side,
  proof_ensure: r => {
    (side == 0 && r == 1) ||
    (side == 1 && r == 0) ||
    (side == 2 && r == 3) ||
    (side == 3 && r == 2)
  },
} {
  if side == 0 {
    1
  } else if side == 1 {
    0
  } else if side == 2 {
    3
  } else {
    2
  }
}

///|
/// Return `true` when side code is horizontal (`2=Left` or `3=Right`).
#inline
pub fn overlay_side_is_horizontal_code(
  side : Int32,
) -> Bool where {
  proof_require: 0 <= side,
  proof_require: side < 4,
  proof_ensure: r => r == (side == 2 || side == 3),
} {
  side == 2 || side == 3
}

///|
/// Verify involution and axis preservation of `overlay_side_opposite_code` & `overlay_side_is_horizontal_code`.
pub fn overlay_side_laws_check(
  side : Int32,
) -> Bool where {
  proof_require: 0 <= side,
  proof_require: side < 4,
  proof_ensure: r => r == true,
} {
  let opp = overlay_side_opposite_code(side)
  let opp2 = overlay_side_opposite_code(opp)
  let h1 = overlay_side_is_horizontal_code(opp)
  let h2 = overlay_side_is_horizontal_code(side)
  let same_axis = if h1 { h2 } else { !h2 }
  opp != side && opp2 == side && same_axis
}

///|
/// Ceiling row count for `count` items laid out across `cols` columns (`0` when `count <= 0` or `cols <= 0`).
#inline
pub fn list_row_count(
  count : Int32,
  cols : Int32,
) -> Int32 where {
  proof_require: count >= 0,
  proof_require: cols >= 0,
  proof_ensure: r => r >= 0,
  proof_ensure: r => count == 0 || cols == 0 || r >= 1,
  proof_ensure: r => count == 0 || cols == 0 || (r - 1) * cols < count,
  proof_ensure: r => count == 0 || cols == 0 || count <= r * cols,
} {
  if count == 0 || cols == 0 {
    0
  } else {
    (count + cols - 1) / cols
  }
}

///|
/// Row index `index / cols` for item `index` in a `cols`-column virtualized list.
#inline
pub fn list_row_of(
  index : Int32,
  cols : Int32,
) -> Int32 where {
  proof_require: index >= 0,
  proof_require: cols >= 1,
  proof_ensure: r => r == index / cols,
  proof_ensure: r => r >= 0,
  proof_ensure: r => r * cols <= index,
  proof_ensure: r => index < (r + 1) * cols,
} {
  index / cols
}

///|
/// Column index `index % cols` for item `index` in a `cols`-column virtualized list.
#inline
pub fn list_col_of(
  index : Int32,
  cols : Int32,
) -> Int32 where {
  proof_require: index >= 0,
  proof_require: cols >= 1,
  proof_ensure: r => 0 <= r,
  proof_ensure: r => r < cols,
  proof_ensure: r => index / cols * cols + r == index,
} {
  index % cols
}

///|
/// Verify row/column bijection & monotonicity for item indices in a `cols`-column list.
pub fn list_row_col_invariants_check(
  i : Int32,
  j : Int32,
  count : Int32,
  cols : Int32,
) -> Bool where {
  proof_require: count > 0,
  proof_require: cols >= 1,
  proof_require: 0 <= i,
  proof_require: i <= j,
  proof_require: j < count,
  proof_ensure: r => r == true,
} {
  let rc = list_row_count(count, cols)
  let ri = list_row_of(i, cols)
  let ci = list_col_of(i, cols)
  let rj = list_row_of(j, cols)
  if ri > rj {
    proof_assert ri >= rj + 1
    proof_assert (rj + 1) * cols <= ri * cols
  }
  if ri >= rc {
    proof_assert ri >= rc
    proof_assert rc * cols <= ri * cols
  }
  if rj >= rc {
    proof_assert rj >= rc
    proof_assert rc * cols <= rj * cols
  }
  ri >= 0 && ri < rc && ri <= rj && rj < rc && ri * cols + ci == i
}

///|
/// Clamp a 0-based Fenwick prefix query index into `[0, len]`.
#inline
pub fn fenwick_clamp_index(
  i : Int32,
  len : Int32,
) -> Int32 where {
  proof_require: len >= 0,
  proof_ensure: r => 0 <= r,
  proof_ensure: r => r <= len,
} {
  if i < 0 {
    0
  } else if i > len {
    len
  } else {
    i
  }
}

///|
/// Inclusive item range `{ first, last }` for row range `[first_row, last_row]`
/// within a `count`-item, `cols`-column virtualized list.
#inline
pub fn list_window_item_bounds(
  first_row : Int32,
  last_row : Int32,
  count : Int32,
  cols : Int32,
) -> IntRange where {
  proof_require: count > 0,
  proof_require: cols >= 1,
  proof_require: 0 <= first_row,
  proof_require: first_row <= last_row,
  proof_require: last_row * cols < count,
  proof_ensure: r => 0 <= r.first && r.first <= r.last && r.last < count,
} {
  let first = first_row * cols
  let raw_last = (last_row + 1) * cols - 1
  let last = if raw_last < count - 1 { raw_last } else { count - 1 }
  { first, last, }
}

///|
/// Verified O(log N) lower-bound offset search over a non-decreasing prefix-sum
/// array `ps` (`is_prefix_sums(sizes, ps)`): returns the unique index `idx` in
/// `[0, sizes.length()]` such that `ps[idx] <= target` and
/// (`idx < n -> ps[idx + 1] > target`).
pub fn fenwick_lower_bound_int(
  sizes : ReadOnlyArray[Int32],
  ps : ReadOnlyArray[Int32],
  target : Int32,
) -> Int32 where {
  proof_require: array_all_nonneg(sizes),
  proof_require: is_prefix_sums(sizes, ps),
  proof_require: target >= 0,
  proof_ensure: idx => 0 <= idx,
  proof_ensure: idx => idx <= sizes.length(),
  proof_ensure: idx => ps[idx] <= target,
  proof_ensure: idx => is_lower_bound_upper(ps, sizes.length(), target, idx),
} {
  let n = sizes.length()
  for lo = 0, hi = n; lo < hi; {
    let mid = lo + (hi - lo) / 2
    if ps[mid + 1] <= target {
      continue mid + 1, hi
    } else {
      continue lo, mid
    }
  } nobreak {
    lo
  } where {
    proof_invariant: 0 <= lo && lo <= hi && hi <= n,
    proof_invariant: ps[lo] <= target,
    proof_invariant: is_lower_bound_upper(ps, n, target, hi),
    proof_reasoning: (
      #| hi - lo strictly decreases each step while maintaining ps[lo] <= target and (hi < n -> ps[hi + 1] > target)
    ),
  }
}
