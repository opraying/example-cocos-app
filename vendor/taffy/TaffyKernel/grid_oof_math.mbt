/// - **Overlay**: c-procedural — Formally verified CSS Grid OriginZero line clamping, span normalization, and Out-of-Flow containing-block claim algebra.

///|
/// Maximum explicit/implicit grid track bound matching CSS Grid / Taffy v0.16 (`±10000`).
pub const GRID_MAX_TRACKS : Int32 = 10000

///|
/// Clamp an OriginZero grid line coordinate into `[-GRID_MAX_TRACKS, GRID_MAX_TRACKS]`.
#inline
pub fn grid_clamp_oz_line(
  v : Int32,
) -> Int32 where {
  proof_ensure: r => -10000 <= r,
  proof_ensure: r => r <= 10000,
  proof_ensure: r => v < -10000 || v > 10000 || r == v,
  proof_ensure: r => v >= -10000 || r == -10000,
  proof_ensure: r => v <= 10000 || r == 10000,
} {
  if v > GRID_MAX_TRACKS {
    GRID_MAX_TRACKS
  } else if v < -GRID_MAX_TRACKS {
    -GRID_MAX_TRACKS
  } else {
    v
  }
}

///|
/// Verify idempotence and monotonicity of `grid_clamp_oz_line`.
pub fn grid_clamp_oz_line_laws_check(
  a : Int32,
  b : Int32,
) -> Bool where {
  proof_require: a <= b,
  proof_ensure: r => r == true,
} {
  let ca = grid_clamp_oz_line(a)
  let cb = grid_clamp_oz_line(b)
  let cca = grid_clamp_oz_line(ca)
  cca == ca && ca <= cb
}

///|
/// Normalize a CSS Grid span count so it is always strictly positive (`>= 1`).
#inline
pub fn grid_normalize_span(
  count : Int32,
) -> Int32 where {
  proof_ensure: r => r >= 1,
  proof_ensure: r => count < 1 || r == count,
  proof_ensure: r => count >= 1 || r == 1,
} {
  if count < 1 {
    1
  } else {
    count
  }
}

///|
/// Resolve a non-zero 1-based CSS Grid explicit line index (`idx > 0` from start,
/// `idx < 0` from end of `explicit_tracks`) into a clamped OriginZero line in `[-10000, 10000]`.
#inline
pub fn grid_resolve_explicit_index(
  idx : Int32,
  explicit_tracks : Int32,
) -> Int32 where {
  proof_require: idx != 0,
  proof_require: explicit_tracks >= 0,
  proof_ensure: r => -10000 <= r,
  proof_ensure: r => r <= 10000,
} {
  let raw = if idx > 0 { idx - 1 } else { explicit_tracks + 1 + idx }
  grid_clamp_oz_line(raw)
}

///|
/// Resolve two definite OriginZero lines `(s, e)` into a strictly non-empty `[first, last)` interval
/// (`first < last`, swapping inverted lines and expanding equal lines to span 1).
#inline
pub fn grid_resolve_line_pair(
  s : Int32,
  e : Int32,
) -> IntRange where {
  proof_ensure: r => r.first < r.last,
  proof_ensure: r => s != e || (r.first == s && r.last == s + 1),
  proof_ensure: r => !(s < e) || (r.first == s && r.last == e),
  proof_ensure: r => !(s > e) || (r.first == e && r.last == s),
} {
  if s == e {
    { first: s, last: s + 1, }
  } else if s < e {
    { first: s, last: e, }
  } else {
    { first: e, last: s, }
  }
}

///|
/// Resolve a definite start line plus span `(s, sp)` into `[s, s + max(sp, 1))`.
#inline
pub fn grid_resolve_line_span_forward(
  s : Int32,
  sp : Int32,
) -> IntRange where {
  proof_ensure: r => r.first == s,
  proof_ensure: r => r.first < r.last,
  proof_ensure: r => r.last - r.first >= 1,
} {
  let n = grid_normalize_span(sp)
  { first: s, last: s + n, }
}

///|
/// Resolve a span plus definite end line `(sp, e)` into `[e - max(sp, 1), e)`.
#inline
pub fn grid_resolve_line_span_backward(
  sp : Int32,
  e : Int32,
) -> IntRange where {
  proof_ensure: r => r.last == e,
  proof_ensure: r => r.first < r.last,
  proof_ensure: r => r.last - r.first >= 1,
} {
  let n = grid_normalize_span(sp)
  { first: e - n, last: e, }
}

///|
/// Verified CSS Out-of-Flow containing-block claim acceptance check.
/// `pos_code`: `0=Static`, `1=Relative`, `2=Sticky`, `3=Absolute`, `4=Fixed`.
#inline
pub fn oof_cb_claims_accepts(
  claims_absolute : Bool,
  claims_fixed : Bool,
  pos_code : Int32,
) -> Bool where {
  proof_require: 0 <= pos_code,
  proof_require: pos_code <= 4,
  proof_ensure: r => pos_code > 2 || r == false,
  proof_ensure: r => pos_code != 3 || r == claims_absolute,
  proof_ensure: r => pos_code != 4 || r == claims_fixed,
} {
  if pos_code == 3 {
    claims_absolute
  } else if pos_code == 4 {
    claims_fixed
  } else {
    false
  }
}

///|
/// Verify CSS containing-block claim hierarchy invariants:
/// - In-flow positions (`0..=2`) are never claimed.
/// - Fixed containing blocks (`is_root || establishes_fixed`) claim both Absolute (`3`) and Fixed (`4`).
/// - Positioned non-fixed blocks claim Absolute (`3`) only and never claim Fixed (`4`).
/// - Static non-fixed non-root blocks claim neither.
pub fn oof_cb_hierarchy_check(
  is_root : Bool,
  establishes_fixed : Bool,
  is_positioned : Bool,
  pos_code : Int32,
) -> Bool where {
  proof_require: 0 <= pos_code,
  proof_require: pos_code <= 4,
  proof_ensure: r => r == true,
} {
  let claims_fixed = is_root || establishes_fixed
  let claims_absolute = claims_fixed || is_positioned
  let accepted = oof_cb_claims_accepts(claims_absolute, claims_fixed, pos_code)
  if pos_code <= 2 {
    !accepted
  } else if pos_code == 3 {
    if claims_absolute {
      accepted
    } else {
      !accepted
    }
  } else if claims_fixed {
    accepted
  } else {
    !accepted
  }
}
