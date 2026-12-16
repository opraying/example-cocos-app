/// - **Overlay**: c-procedural — Formally verified exact 1/64th-device-pixel cumulative rounding, zero-seam telescoping, `same_snap` shift-invariance, and text-ceiling coverage theorems matching `Taffy/round_layout.mbt`.

///|
/// Exact mathematical floor division by 64 (`floor(q / 64)`) for all signed integers `q`.
#inline
pub fn floor_div64(
  q : Int32,
) -> Int32 where {
  proof_ensure: r => r == floor64_logic(q),
  proof_ensure: r => r * 64 <= q,
  proof_ensure: r => q < (r + 1) * 64,
} {
  if q >= 0 {
    q / 64
  } else {
    -((-q + 63) / 64)
  }
}

///|
/// Exact mathematical ceiling division by 64 (`ceil(q / 64)`) for all signed integers `q`.
#inline
pub fn ceil_div64(
  q : Int32,
) -> Int32 where {
  proof_ensure: r => (r - 1) * 64 < q,
  proof_ensure: r => q <= r * 64,
} {
  -floor_div64(-q)
}

///|
/// Exact 1/64-px half-up pixel snapping (`floor((q + 32) / 64)`), matching `Taffy.snap_pixel`.
#inline
pub fn snap_pixel64(
  q : Int32,
) -> Int32 where {
  proof_ensure: r => r == snap64_logic(q),
  proof_ensure: r => r * 64 - 32 <= q,
  proof_ensure: r => q < r * 64 + 32,
} {
  floor_div64(q + 32)
}

///|
/// Exact cumulative snapped pixel span `snap_pixel64(to_q) - snap_pixel64(from_q)`,
/// matching `Taffy.span` in device pixels.
#inline
pub fn span64(
  from_q : Int32,
  to_q : Int32,
) -> Int32 where {
  proof_ensure: r => r == snap64_logic(to_q) - snap64_logic(from_q),
} {
  snap_pixel64(to_q) - snap_pixel64(from_q)
}

///|
/// Non-negative 1/64-px fractional residue `q mod 64` in `[0, 64)`, matching `Taffy.frac64`.
#inline
pub fn frac64_int(
  q : Int32,
) -> Int32 where {
  proof_ensure: r => r == frac64_logic(q),
  proof_ensure: r => 0 <= r,
  proof_ensure: r => r < 64,
  proof_ensure: r => floor64_logic(q) * 64 + r == q,
} {
  q - floor_div64(q) * 64
}

///|
/// Exact Yoga-style text pixel span `ceil((from_q + size_q) / 64) - floor(from_q / 64)`:
/// proves zero glyph clipping (`r * 64 >= size_q`) and tight upper slack (`r * 64 < size_q + 128`).
#inline
pub fn text_span64(
  from_q : Int32,
  size_q : Int32,
) -> Int32 where {
  proof_require: size_q >= 0,
  proof_ensure: r => r >= 0,
  proof_ensure: r => r * 64 >= size_q,
  proof_ensure: r => r * 64 < size_q + 128,
} {
  ceil_div64(from_q + size_q) - floor_div64(from_q)
}

///|
/// Prove zero-seam telescoping (`span64(a, b) + span64(b, c) == span64(a, c)`)
/// and monotonicity (`a <= b -> span64(a, b) >= 0`) for all 1/64-px coordinates.
pub fn rounding_zero_seam_and_monotone_check(
  a : Int32,
  b : Int32,
  c : Int32,
) -> Bool where {
  proof_require: a <= b,
  proof_ensure: r => r == true,
} {
  let sa = snap_pixel64(a)
  let sb = snap_pixel64(b)
  let _ = snap_pixel64(c)
  let ab = span64(a, b)
  let bc = span64(b, c)
  let ac = span64(a, c)
  ab >= 0 && sa <= sb && ab + bc == ac
}

///|
/// Prove exact integer preservation (`snap_pixel64(k * 64) == k`),
/// idempotence (`snap_pixel64(snap_pixel64(q) * 64) == snap_pixel64(q)`),
/// and whole-pixel shift-invariance (`snap_pixel64(q + k * 64) == snap_pixel64(q) + k`).
pub fn rounding_idempotence_and_shift_check(
  q : Int32,
  k : Int32,
) -> Bool where {
  proof_ensure: r => r == true,
} {
  let sk = snap_pixel64(k * 64)
  let sq = snap_pixel64(q)
  let sq2 = snap_pixel64(sq * 64)
  let shifted = snap_pixel64(q + k * 64)
  sk == k && sq2 == sq && shifted == sq + k
}

///|
/// Prove `same_snap` soundness: whenever two cumulative origins `a` and `b` share
/// the same 1/64-px fractional residue (`frac64_int(a) == frac64_int(b)`), any
/// child extent `d` snaps to the exact same pixel span (`span64(a, a + d) == span64(b, b + d)`).
pub fn same_snap_soundness_check(
  a : Int32,
  b : Int32,
  d : Int32,
) -> Bool where {
  proof_require: frac64_logic(a) == frac64_logic(b),
  proof_ensure: r => r == true,
} {
  let fa = floor_div64(a)
  let fb = floor_div64(b)
  let delta_px = fb - fa
  proof_assert b == a + delta_px * 64
  let sa = snap_pixel64(a)
  let sad = snap_pixel64(a + d)
  let sb = snap_pixel64(b)
  let sbd = snap_pixel64(b + d)
  proof_assert sb == sa + delta_px
  proof_assert sbd == sad + delta_px
  span64(a, a + d) == span64(b, b + d)
}
