/// - **Overlay**: builder-values — Formally verified responsive breakpoint/container scales and lexicographic cascade rank ordering for `Tailwind` `VariantRank` and `TailwindTokens` breakpoint tables.

///|
/// Breakpoint width in milli-pixels by code (`0=none, 1=sm, 2=md, 3=lg, 4=xl, 5=2xl`), matching `TailwindTokens.breakpoint_px` (`640..1536px`).
#inline
pub fn breakpoint_milli(
  code : Int32,
) -> Int32 where {
  proof_require: 0 <= code,
  proof_require: code <= 5,
  proof_ensure: r => r == breakpoint_milli_logic(code),
  proof_ensure: r => 0 <= r,
} {
  if code == 1 {
    640000
  } else if code == 2 {
    768000
  } else if code == 3 {
    1024000
  } else if code == 4 {
    1280000
  } else if code == 5 {
    1536000
  } else {
    0
  }
}

///|
/// Container width in milli-pixels by code (`0=none, 1=3xs .. 13=7xl`), matching `TailwindTokens.container_px` (`256..1280px`).
#inline
pub fn container_milli(
  code : Int32,
) -> Int32 where {
  proof_require: 0 <= code,
  proof_require: code <= 13,
  proof_ensure: r => r == container_milli_logic(code),
  proof_ensure: r => 0 <= r,
} {
  if code == 1 {
    256000
  } else if code == 2 {
    288000
  } else if code == 3 {
    320000
  } else if code == 4 {
    384000
  } else if code == 5 {
    448000
  } else if code == 6 {
    512000
  } else if code == 7 {
    576000
  } else if code == 8 {
    672000
  } else if code == 9 {
    768000
  } else if code == 10 {
    896000
  } else if code == 11 {
    1024000
  } else if code == 12 {
    1152000
  } else if code == 13 {
    1280000
  } else {
    0
  }
}

///|
/// Verify the breakpoint scale is strictly increasing in code (`sm < md < lg < xl < 2xl`).
pub fn breakpoint_order_check(
  lo : Int32,
  hi : Int32,
) -> Bool where {
  proof_require: 0 <= lo,
  proof_require: lo < hi,
  proof_require: hi <= 5,
  proof_ensure: r => r == true,
} {
  breakpoint_milli(lo) < breakpoint_milli(hi)
}

///|
/// Verify the container scale is strictly increasing in code (`3xs < 2xs < ... < 7xl`).
pub fn container_order_check(
  lo : Int32,
  hi : Int32,
) -> Bool where {
  proof_require: 0 <= lo,
  proof_require: lo < hi,
  proof_require: hi <= 13,
  proof_ensure: r => r == true,
} {
  container_milli(lo) < container_milli(hi)
}

///|
/// Signed breakpoint rank milli-value: `+milli` for min/regular breakpoints and `-milli` for `max-*`, matching `Tailwind/variants.mbt` order-50/51 values.
#inline
pub fn breakpoint_rank_milli(
  code : Int32,
  is_max : Bool,
) -> Int32 where {
  proof_require: 0 <= code,
  proof_require: code <= 5,
  proof_ensure: r => is_max || r == breakpoint_milli_logic(code),
  proof_ensure: r => !is_max || r == -breakpoint_milli_logic(code),
} {
  let m = breakpoint_milli(code)
  if is_max {
    -m
  } else {
    m
  }
}

///|
/// Verify signed breakpoint ranks order correctly: min ranks strictly increase with code while `max-*` ranks strictly decrease (narrowest `max-*` wins the cascade).
pub fn breakpoint_rank_order_check(
  lo : Int32,
  hi : Int32,
) -> Bool where {
  proof_require: 0 <= lo,
  proof_require: lo < hi,
  proof_require: hi <= 5,
  proof_ensure: r => r == true,
} {
  let min_lo = breakpoint_rank_milli(lo, false)
  let min_hi = breakpoint_rank_milli(hi, false)
  let max_lo = breakpoint_rank_milli(lo, true)
  let max_hi = breakpoint_rank_milli(hi, true)
  min_lo < min_hi && max_hi < max_lo
}

///|
/// Lexicographic cascade rank comparison (`order`, then `unit`, then signed `value`, then name code) returning `-1`, `0`, or `1`, matching `Tailwind` `RankKey::compare`.
#inline
pub fn rank_cmp(
  o1 : Int32,
  u1 : Int32,
  v1 : Int64,
  n1 : Int32,
  o2 : Int32,
  u2 : Int32,
  v2 : Int64,
  n2 : Int32,
) -> Int32 where {
  proof_ensure: r => r == rank_cmp_logic(o1, u1, v1, n1, o2, u2, v2, n2),
  proof_ensure: r => -1 <= r,
  proof_ensure: r => r <= 1,
} {
  if o1 < o2 {
    -1
  } else if o2 < o1 {
    1
  } else if u1 < u2 {
    -1
  } else if u2 < u1 {
    1
  } else if v1 < v2 {
    -1
  } else if v2 < v1 {
    1
  } else if n1 < n2 {
    -1
  } else if n2 < n1 {
    1
  } else {
    0
  }
}

///|
/// Verify rank comparison is antisymmetric and reflexive (`cmp(a, b) == -cmp(b, a)`, `cmp(a, a) == 0`): a strict total order with deterministic tie-breaking.
pub fn rank_cmp_antisym_check(
  o1 : Int32,
  u1 : Int32,
  v1 : Int64,
  n1 : Int32,
  o2 : Int32,
  u2 : Int32,
  v2 : Int64,
  n2 : Int32,
) -> Bool where {
  proof_ensure: r => r == true,
} {
  let ab = rank_cmp(o1, u1, v1, n1, o2, u2, v2, n2)
  let ba = rank_cmp(o2, u2, v2, n2, o1, u1, v1, n1)
  let aa = rank_cmp(o1, u1, v1, n1, o1, u1, v1, n1)
  ab == -ba && aa == 0
}

///|
/// Verify rank comparison is transitive for both `<=` and `<` (strict total order).
pub fn rank_cmp_trans_check(
  o1 : Int32,
  u1 : Int32,
  v1 : Int64,
  n1 : Int32,
  o2 : Int32,
  u2 : Int32,
  v2 : Int64,
  n2 : Int32,
  o3 : Int32,
  u3 : Int32,
  v3 : Int64,
  n3 : Int32,
) -> Bool where {
  proof_ensure: r => r == true,
} {
  let ab = rank_cmp(o1, u1, v1, n1, o2, u2, v2, n2)
  let bc = rank_cmp(o2, u2, v2, n2, o3, u3, v3, n3)
  let ac = rank_cmp(o1, u1, v1, n1, o3, u3, v3, n3)
  (!(ab <= 0 && bc <= 0) || ac <= 0) && (!(ab < 0 && bc < 0) || ac < 0)
}
