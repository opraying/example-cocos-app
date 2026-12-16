/// - **Overlay**: builder-values — Formally verified RGBA color channel/alpha clamping, percent-to-byte quantization, and bijective `0xRRGGBBAA` packing for `TailwindTokens/RgbaColor`.

///|
/// Clamp a color channel into `[0, 255]`, matching `TailwindTokens.rgba_u32` channel semantics.
#inline
pub fn clamp_channel(
  x : Int32,
) -> Int32 where {
  proof_ensure: r => r == clamp_channel_logic(x),
  proof_ensure: r => 0 <= r,
  proof_ensure: r => r <= 255,
} {
  if x < 0 {
    0
  } else if x > 255 {
    255
  } else {
    x
  }
}

///|
/// Clamp an alpha percentage into `[0, 100]`, matching Tailwind `/NN` opacity modifiers.
#inline
pub fn clamp_alpha_pct(
  x : Int32,
) -> Int32 where {
  proof_ensure: r => r == clamp_pct_logic(x),
  proof_ensure: r => 0 <= r,
  proof_ensure: r => r <= 100,
} {
  if x < 0 {
    0
  } else if x > 100 {
    100
  } else {
    x
  }
}

///|
/// Convert an alpha percentage (`0..=100`) to a byte (`0..=255`) by `pct * 255 / 100`.
#inline
pub fn alpha_pct_to_byte(
  pct : Int32,
) -> Int32 where {
  proof_require: 0 <= pct,
  proof_require: pct <= 100,
  proof_ensure: r => r == alpha_byte_logic(pct),
  proof_ensure: r => 0 <= r,
  proof_ensure: r => r <= 255,
} {
  pct * 255 / 100
}

///|
/// Verify clamping is idempotent and the identity on already-valid channels and percentages.
pub fn clamp_idempotent_check(
  x : Int32,
) -> Bool where {
  proof_ensure: r => r == true,
} {
  let c = clamp_channel(x)
  let cc = clamp_channel(c)
  let p = clamp_alpha_pct(x)
  let pp = clamp_alpha_pct(p)
  cc == c &&
  pp == p &&
  (!(x >= 0 && x <= 255) || c == x) &&
  (!(x >= 0 && x <= 100) || p == x)
}

///|
/// Verify percent-to-byte alpha quantization is monotone non-decreasing in the percentage.
pub fn alpha_byte_monotone_check(
  lo : Int32,
  hi : Int32,
) -> Bool where {
  proof_require: 0 <= lo,
  proof_require: lo <= hi,
  proof_require: hi <= 100,
  proof_ensure: r => r == true,
} {
  alpha_pct_to_byte(lo) <= alpha_pct_to_byte(hi)
}

///|
/// Clamp a 64-bit color channel into `[0, 255]` (integer core of `pack_rgba32`).
#inline
pub fn clamp_channel64(
  x : Int64,
) -> Int64 where {
  proof_ensure: r => 0L <= r,
  proof_ensure: r => r <= 255L,
  proof_ensure: r => x >= 0L || r == 0L,
  proof_ensure: r => x <= 255L || r == 255L,
  proof_ensure: r => x < 0L || x > 255L || r == x,
} {
  if x < 0L {
    0L
  } else if x > 255L {
    255L
  } else {
    x
  }
}

///|
/// Pack RGBA channels (`0..255`, each clamped) into the integer value of `0xRRGGBBAA` (`0..=4294967295`), matching `TailwindTokens.rgba_u32`.
#inline
pub fn pack_rgba32(
  r : Int64,
  g : Int64,
  b : Int64,
  a : Int64,
) -> Int64 where {
  proof_ensure: p => p / 16777216L % 256L == clamp_channel64_logic(r),
  proof_ensure: p => p / 65536L % 256L == clamp_channel64_logic(g),
  proof_ensure: p => p / 256L % 256L == clamp_channel64_logic(b),
  proof_ensure: p => p % 256L == clamp_channel64_logic(a),
  proof_ensure: p => 0L <= p,
  proof_ensure: p => p <= 4294967295L,
} {
  let rc = clamp_channel64(r)
  let gc = clamp_channel64(g)
  let bc = clamp_channel64(b)
  let ac = clamp_channel64(a)
  ((rc * 256L + gc) * 256L + bc) * 256L + ac
}

///|
/// Convert `0xRRGGBB` RGB (low 24 bits of `rgb`, `0..=4294967295`) plus a clamped alpha byte into the integer value of `0xRRGGBBAA`, matching `TailwindTokens.rgb_u32`.
#inline
pub fn pack_rgb32(
  rgb : Int64,
  a : Int64,
) -> Int64 where {
  proof_require: 0L <= rgb,
  proof_require: rgb <= 4294967295L,
  proof_ensure: p => p / 256L == rgb % 16777216L,
  proof_ensure: p => p % 256L == clamp_channel64_logic(a),
  proof_ensure: p => 0L <= p,
  proof_ensure: p => p <= 4294967295L,
} {
  rgb % 16777216L * 256L + clamp_channel64(a)
}

///|
/// Extract the red channel (`0..255`) of a packed `0xRRGGBBAA` integer, matching `RgbaColor::r`.
#inline
pub fn red_channel(
  p : Int64,
) -> Int64 where {
  proof_require: 0L <= p,
  proof_require: p <= 4294967295L,
  proof_ensure: r => 0L <= r,
  proof_ensure: r => r <= 255L,
  proof_ensure: r => r == p / 16777216L % 256L,
} {
  p / 16777216L % 256L
}

///|
/// Extract the green channel (`0..255`) of a packed `0xRRGGBBAA` integer, matching `RgbaColor::g`.
#inline
pub fn green_channel(
  p : Int64,
) -> Int64 where {
  proof_require: 0L <= p,
  proof_require: p <= 4294967295L,
  proof_ensure: r => 0L <= r,
  proof_ensure: r => r <= 255L,
  proof_ensure: r => r == p / 65536L % 256L,
} {
  p / 65536L % 256L
}

///|
/// Extract the blue channel (`0..255`) of a packed `0xRRGGBBAA` integer, matching `RgbaColor::b`.
#inline
pub fn blue_channel(
  p : Int64,
) -> Int64 where {
  proof_require: 0L <= p,
  proof_require: p <= 4294967295L,
  proof_ensure: r => 0L <= r,
  proof_ensure: r => r <= 255L,
  proof_ensure: r => r == p / 256L % 256L,
} {
  p / 256L % 256L
}

///|
/// Extract the alpha channel (`0..255`) of a packed `0xRRGGBBAA` integer, matching `RgbaColor::a`.
#inline
pub fn alpha_channel(
  p : Int64,
) -> Int64 where {
  proof_require: 0L <= p,
  proof_require: p <= 4294967295L,
  proof_ensure: r => 0L <= r,
  proof_ensure: r => r <= 255L,
  proof_ensure: r => r == p % 256L,
} {
  p % 256L
}

///|
/// Verify RGBA32 packing is bijective on valid channels: extraction returns each input channel exactly (zero channel bleed).
pub fn pack_rgba32_roundtrip_check(
  r : Int64,
  g : Int64,
  b : Int64,
  a : Int64,
) -> Bool where {
  proof_require: 0L <= r,
  proof_require: r <= 255L,
  proof_require: 0L <= g,
  proof_require: g <= 255L,
  proof_require: 0L <= b,
  proof_require: b <= 255L,
  proof_require: 0L <= a,
  proof_require: a <= 255L,
  proof_ensure: res => res == true,
} {
  let p = pack_rgba32(r, g, b, a)
  red_channel(p) == r &&
  green_channel(p) == g &&
  blue_channel(p) == b &&
  alpha_channel(p) == a
}

///|
/// Verify RGB packing preserves the low 24 bits and the clamped alpha byte exactly (zero channel bleed).
pub fn pack_rgb32_roundtrip_check(
  rgb : Int64,
  a : Int64,
) -> Bool where {
  proof_require: 0L <= rgb,
  proof_require: rgb <= 4294967295L,
  proof_require: 0L <= a,
  proof_require: a <= 255L,
  proof_ensure: res => res == true,
} {
  let p = pack_rgb32(rgb, a)
  p / 256L == rgb % 16777216L && p % 256L == a
}
