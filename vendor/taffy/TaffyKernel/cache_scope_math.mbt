/// - **Overlay**: c-procedural — Formally verified `LayoutCache` 9-slot packing/indexing/axis invariants and sorted-array binary search for `layout_scope`.

///|
/// Number of `ComputeSize` measure slots per node in `LayoutCache`.
pub const CACHE_MEASURE_SLOT_COUNT : Int32 = 8

///|
/// Pack `(inherent, collapse_top, collapse_bottom)` into a 3-bit mode code in `[0, 8)`.
#inline
pub fn cache_pack_mode(
  inherent : Bool,
  collapse_top : Bool,
  collapse_bottom : Bool,
) -> Int32 where {
  proof_ensure: r => 0 <= r,
  proof_ensure: r => r < 8,
  proof_ensure: r => (r % 2 == 1) == inherent,
  proof_ensure: r => (r / 2 % 2 == 1) == collapse_top,
  proof_ensure: r => (r / 4 % 2 == 1) == collapse_bottom,
} {
  let b0 = if inherent { 1 } else { 0 }
  let b1 = if collapse_top { 2 } else { 0 }
  let b2 = if collapse_bottom { 4 } else { 0 }
  b0 + b1 + b2
}

///|
/// Verify injectivity of `cache_pack_mode` across all 8 boolean combinations.
pub fn cache_pack_mode_injective_check(
  i1 : Bool,
  t1 : Bool,
  b1 : Bool,
  i2 : Bool,
  t2 : Bool,
  b2 : Bool,
) -> Bool where {
  proof_require: cache_pack_mode_eq_helper(i1, t1, b1, i2, t2, b2),
  proof_ensure: r => r == true,
} {
  let m1 = cache_pack_mode(i1, t1, b1)
  let m2 = cache_pack_mode(i2, t2, b2)
  if m1 == m2 {
    let same_i = if i1 { i2 } else { !i2 }
    let same_t = if t1 { t2 } else { !t2 }
    let same_b = if b1 { b2 } else { !b2 }
    same_i && same_t && same_b
  } else {
    true
  }
}

///|
/// Check whether a cached `RequestedAxis` entry satisfies a query axis.
/// Axis codes: `1 = Horizontal`, `2 = Vertical`, `3 = Both`.
#inline
pub fn cache_axis_compatible(
  entry_axis : Int32,
  query_axis : Int32,
) -> Bool where {
  proof_require: 1 <= entry_axis,
  proof_require: entry_axis <= 3,
  proof_require: 1 <= query_axis,
  proof_require: query_axis <= 3,
  proof_ensure: r => r == (entry_axis == 3 || entry_axis == query_axis),
} {
  entry_axis == 3 || entry_axis == query_axis
}

///|
/// Verify reflexivity, transitivity, and top-element (`Both=3`) laws of `cache_axis_compatible`.
pub fn cache_axis_preorder_check(
  a : Int32,
  b : Int32,
  c : Int32,
) -> Bool where {
  proof_require: 1 <= a,
  proof_require: a <= 3,
  proof_require: 1 <= b,
  proof_require: b <= 3,
  proof_require: 1 <= c,
  proof_require: c <= 3,
  proof_ensure: r => r == true,
} {
  let refl = cache_axis_compatible(a, a)
  let top_ok = cache_axis_compatible(3, a)
  let ab = cache_axis_compatible(a, b)
  let bc = cache_axis_compatible(b, c)
  let ac = cache_axis_compatible(a, c)
  let trans = !(ab && bc) || ac
  refl && top_ok && trans
}

///|
/// Base offset `(slot - 1) * 2` into the 14-element `overflow_keys` buffer for overflow slot `1..7`.
#inline
pub fn cache_overflow_key_offset(
  slot : Int32,
) -> Int32 where {
  proof_require: 1 <= slot,
  proof_require: slot < 8,
  proof_ensure: ko => 0 <= ko,
  proof_ensure: ko => ko + 1 < 14,
} {
  (slot - 1) * 2
}

///|
/// Base offset `(slot - 1) * 3` into the 21-element `overflow_vals` buffer for overflow slot `1..7`.
#inline
pub fn cache_overflow_val_offset(
  slot : Int32,
) -> Int32 where {
  proof_require: 1 <= slot,
  proof_require: slot < 8,
  proof_ensure: vo => 0 <= vo,
  proof_ensure: vo => vo + 2 < 21,
} {
  (slot - 1) * 3
}

///|
/// Non-overlapping 3-bit lane shift `slot * 3` in the 24-bit `measure_modes` word for slot `0..7`.
#inline
pub fn cache_mode_shift(
  slot : Int32,
) -> Int32 where {
  proof_require: 0 <= slot,
  proof_require: slot < 8,
  proof_ensure: sh => 0 <= sh,
  proof_ensure: sh => sh + 3 <= 24,
} {
  slot * 3
}

///|
/// Advance the second-chance clock eviction cursor modulo 8 (`CACHE_MEASURE_SLOT_COUNT`).
#inline
pub fn cache_clock_advance(
  cursor : Int32,
) -> Int32 where {
  proof_require: 0 <= cursor,
  proof_require: cursor < 8,
  proof_ensure: next => 0 <= next,
  proof_ensure: next => next < 8,
  proof_ensure: next => cursor >= 7 || next == cursor + 1,
  proof_ensure: next => cursor < 7 || next == 0,
} {
  let next = cursor + 1
  if next >= CACHE_MEASURE_SLOT_COUNT {
    0
  } else {
    next
  }
}

///|
/// Formally verified binary search over an ascending-sorted `ReadOnlyArray[Int32]`:
/// proves both soundness (`true -> target in arr`) and completeness (`false -> target not in arr`),
/// plus in-bounds indexing and loop termination.
pub fn sorted_binary_search(
  arr : ReadOnlyArray[Int32],
  target : Int32,
) -> Bool where {
  proof_require: sorted_asc(arr),
  proof_ensure: found => found == true || !array_contains(arr, target),
  proof_ensure: found => found == false || array_contains(arr, target),
} {
  let n = arr.length()
  for lo = 0, hi = n; lo < hi; {
    let mid = lo + (hi - lo) / 2
    let x = arr[mid]
    if x == target {
      break true
    } else if x < target {
      continue mid + 1, hi
    } else {
      continue lo, mid
    }
  } nobreak {
    false
  } where {
    proof_invariant: 0 <= lo && lo <= hi && hi <= n,
    proof_invariant: not_in_range(arr, 0, lo, target),
    proof_invariant: not_in_range(arr, hi, n, target),
    proof_yield: found => {
      (found == true || !array_contains(arr, target)) &&
      (found == false || array_contains(arr, target))
    },
    proof_reasoning: (
      #| hi - lo strictly decreases each step while excluding target from [0, lo) and [hi, n)
    ),
  }
}
