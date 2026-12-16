///| Packed `0xRRGGBBAA` sRGB `Color` and zero-allocation `UInt32` color helpers.
///
/// Unified from `holt/core/color` and `opraying/tailwind/TailwindTokens`.

///|
/// An sRGB color packed as `0xRRGGBBAA`.
/// Used by style ops, layout/mount patches, Tailwind tokens, and native bridges.
#derive(Eq, Hash, Debug)
#valtype
pub(all) struct Color {
  packed : UInt32
}

///|
/// Pack RGBA channels (`0..255`, clamped) into `0xRRGGBBAA` `UInt32`.
#inline
pub fn rgba_u32(r : Int32, g : Int32, b : Int32, a~ : Int32 = 255) -> UInt32 {
  let rc = r.clamp(min=0, max=255).reinterpret_as_uint()
  let gc = g.clamp(min=0, max=255).reinterpret_as_uint()
  let bc = b.clamp(min=0, max=255).reinterpret_as_uint()
  let ac = a.clamp(min=0, max=255).reinterpret_as_uint()
  (rc << 24) | (gc << 16) | (bc << 8) | ac
}

///|
/// Convert `0xRRGGBB` RGB + alpha (`0..255`) to `0xRRGGBBAA`.
#inline
pub fn rgb_u32(rgb : UInt32, a~ : Int32 = 255) -> UInt32 {
  let ac = a.clamp(min=0, max=255).reinterpret_as_uint()
  ((rgb & 0xFFFFFFU) << 8) | ac
}

///|
/// Scale a `0xRRGGBBAA` color's alpha channel by `factor` (`0.0..=1.0`).
pub fn rgba_u32_with_alpha(rgba : UInt32, factor : Double) -> UInt32 {
  let a = (rgba & 0xFFU).reinterpret_as_int().to_double()
  let next_a = (a * clamp01(factor)).round().to_int().clamp(min=0, max=255)
  (rgba & 0xFFFFFF00U) | next_a.reinterpret_as_uint()
}

///|
/// Format `0xRRGGBBAA` `UInt32` as a CSS color string (`rgb(...)` or `rgba(...)`).
pub fn rgba_u32_to_css(rgba : UInt32) -> String {
  let r = ((rgba >> 24) & 0xFFU).reinterpret_as_int()
  let g = ((rgba >> 16) & 0xFFU).reinterpret_as_int()
  let b = ((rgba >> 8) & 0xFFU).reinterpret_as_int()
  let a = (rgba & 0xFFU).reinterpret_as_int()
  if a >= 255 {
    "rgb(\{r}, \{g}, \{b})"
  } else {
    let alpha = (a.to_double() / 255.0 * 1000.0).round() / 1000.0
    "rgba(\{r}, \{g}, \{b}, \{alpha})"
  }
}

///|
fn write_hex_byte(buf : StringBuilder, n : UInt32, upper : Bool) -> Unit {
  let base = if upper { 55 } else { 87 }
  let hi = (n >> 4) & 0xFU
  let lo = n & 0xFU
  buf.write_char(
    Int32::unsafe_to_char(
      if hi < 10U {
        48 + hi.reinterpret_as_int()
      } else {
        base + hi.reinterpret_as_int()
      },
    ),
  )
  buf.write_char(
    Int32::unsafe_to_char(
      if lo < 10U {
        48 + lo.reinterpret_as_int()
      } else {
        base + lo.reinterpret_as_int()
      },
    ),
  )
}

///|
/// 256-entry precomputed uppercase hex byte strings `"00".."FF"` (eliminates StringBuilder + 7× write_char).
let hex_pair_upper_lut : FixedArray[String] = FixedArray::makei(256, fn(i) {
  let buf = StringBuilder(capacity=2)
  write_hex_byte(buf, i.reinterpret_as_uint(), true)
  buf.to_string()
})

///|
/// 256-entry precomputed lowercase hex byte strings `"00".."ff"`.
let hex_pair_lower_lut : FixedArray[String] = FixedArray::makei(256, fn(i) {
  let buf = StringBuilder(capacity=2)
  write_hex_byte(buf, i.reinterpret_as_uint(), false)
  buf.to_string()
})

///|
/// Format `0xRRGGBBAA` `UInt32` as lowercase `#rrggbb` (when opaque) or `#rrggbbaa`.
pub fn rgba_u32_to_hex(rgba : UInt32) -> String {
  let r = ((rgba >> 24) & 0xFFU).reinterpret_as_int()
  let g = ((rgba >> 16) & 0xFFU).reinterpret_as_int()
  let b = ((rgba >> 8) & 0xFFU).reinterpret_as_int()
  let a = (rgba & 0xFFU).reinterpret_as_int()
  let buf = StringBuilder(capacity=9)
  buf.write_char('#')
  // SAFETY: r, g, b, a are masked to 0..255 < hex_pair_lower_lut.length() (256)
  buf.write_string(hex_pair_lower_lut.unsafe_get(r))
  buf.write_string(hex_pair_lower_lut.unsafe_get(g))
  buf.write_string(hex_pair_lower_lut.unsafe_get(b))
  if a != 255 {
    buf.write_string(hex_pair_lower_lut.unsafe_get(a))
  }
  buf.to_string()
}

///|
/// Wrap a packed `0xRRGGBBAA` `UInt32`.
#inline
pub fn Color::from_packed(packed : UInt32) -> Color {
  { packed, }
}

///|
/// Construct from 8-bit channels (`0..255`).
pub fn Color::rgba(
  r~ : Int32,
  g~ : Int32,
  b~ : Int32,
  a~ : Int32 = 255,
) -> Color {
  { packed: rgba_u32(r, g, b, a~), }
}

///|
/// Opaque RGB from 8-bit channels (`a = 255`).
pub fn Color::rgb(r~ : Int32, g~ : Int32, b~ : Int32) -> Color {
  Color::rgba(r~, g~, b~, a=255)
}

///|
/// Opaque color from `0xRRGGBB`.
pub fn Color::from_rgb_hex(hex : UInt32) -> Color {
  { packed: rgb_u32(hex, a=255), }
}

///|
/// From `0xRRGGBBAA`.
pub fn Color::from_rgba_hex(hex : UInt32) -> Color {
  { packed: hex, }
}

///|
/// Construct from an `RGBColor` (`0..255`) and optional alpha (`0..255`).
pub fn Color::from_rgb_color(c : RGBColor, a~ : Int32 = 255) -> Color {
  Color::rgba(r=c.r, g=c.g, b=c.b, a~)
}

///|
/// Construct from normalized `[0.0, 1.0]` `Rgba`.
pub fn Color::from_rgba(c : Rgba) -> Color {
  c.to_color()
}

///|
/// Parse a CSS Color 4 string into a packed `Color`.
pub fn Color::parse(s : StringView) -> Color? {
  parse_css_color(s).map(fn(u) { { packed: u, } })
}

///|
pub fn Color::transparent() -> Color {
  { packed: 0x00000000U, }
}

///|
pub fn Color::black() -> Color {
  { packed: 0x000000FFU, }
}

///|
pub fn Color::white() -> Color {
  { packed: 0xFFFFFFFFU, }
}

///|
#inline
pub fn Color::is_transparent(self : Color) -> Bool {
  (self.packed & 0xFFU) == 0U
}

///|
#inline
pub fn Color::is_opaque(self : Color) -> Bool {
  (self.packed & 0xFFU) == 0xFFU
}

///|
#inline
pub fn Color::r(self : Color) -> Int32 {
  ((self.packed >> 24) & 0xFFU).reinterpret_as_int()
}

///|
#inline
pub fn Color::g(self : Color) -> Int32 {
  ((self.packed >> 16) & 0xFFU).reinterpret_as_int()
}

///|
#inline
pub fn Color::b(self : Color) -> Int32 {
  ((self.packed >> 8) & 0xFFU).reinterpret_as_int()
}

///|
#inline
pub fn Color::a(self : Color) -> Int32 {
  (self.packed & 0xFFU).reinterpret_as_int()
}

///|
/// Alpha channel normalized to `[0.0, 1.0]`.
pub fn Color::alpha_f(self : Color) -> Double {
  self.a().to_double() / 255.0
}

///|
/// Scale the packed alpha by `factor` (clamped to `0..=1`), preserving RGB.
pub fn Color::with_alpha(self : Color, factor : Double) -> Color {
  { packed: rgba_u32_with_alpha(self.packed, factor), }
}

///|
/// Replace the alpha channel with an explicit byte `0..255`.
pub fn Color::set_alpha(self : Color, a : Int32) -> Color {
  let ac = a.clamp(min=0, max=255).reinterpret_as_uint()
  { packed: (self.packed & 0xFFFFFF00U) | ac, }
}

///|
/// Uppercase `#RRGGBB`, or `#RRGGBBAA` when not opaque.
pub fn Color::to_hex(self : Color) -> String {
  let r = ((self.packed >> 24) & 0xFFU).reinterpret_as_int()
  let g = ((self.packed >> 16) & 0xFFU).reinterpret_as_int()
  let b = ((self.packed >> 8) & 0xFFU).reinterpret_as_int()
  let a = (self.packed & 0xFFU).reinterpret_as_int()
  let buf = StringBuilder(capacity=9)
  buf.write_char('#')
  // SAFETY: r, g, b, a are masked to 0..255 < hex_pair_upper_lut.length() (256)
  buf.write_string(hex_pair_upper_lut.unsafe_get(r))
  buf.write_string(hex_pair_upper_lut.unsafe_get(g))
  buf.write_string(hex_pair_upper_lut.unsafe_get(b))
  if a != 255 {
    buf.write_string(hex_pair_upper_lut.unsafe_get(a))
  }
  buf.to_string()
}

///|
/// Lowercase `#rrggbb`, or `#rrggbbaa` when not opaque.
pub fn Color::to_hex_lower(self : Color) -> String {
  rgba_u32_to_hex(self.packed)
}

///|
/// Format as CSS `rgb(...)` or `rgba(...)`.
pub fn Color::to_css(self : Color) -> String {
  rgba_u32_to_css(self.packed)
}

///|
/// Convert to normalized `[0.0, 1.0]` `Rgba`.
pub fn Color::to_rgba(self : Color) -> Rgba {
  {
    r: self.r().to_double() / 255.0,
    g: self.g().to_double() / 255.0,
    b: self.b().to_double() / 255.0,
    a: self.a().to_double() / 255.0,
  }
}

///|
/// Linearly interpolate two packed colors in sRGB space (including alpha).
pub fn Color::lerp(self : Color, other : Color, t : Double) -> Color {
  let u = clamp01(t)
  let r0 = self.r()
  let g0 = self.g()
  let b0 = self.b()
  let a0 = self.a()
  let r = (r0.to_double() + (other.r() - r0).to_double() * u + 0.5)
    .to_int()
    .reinterpret_as_uint()
  let g = (g0.to_double() + (other.g() - g0).to_double() * u + 0.5)
    .to_int()
    .reinterpret_as_uint()
  let b = (b0.to_double() + (other.b() - b0).to_double() * u + 0.5)
    .to_int()
    .reinterpret_as_uint()
  let a = (a0.to_double() + (other.a() - a0).to_double() * u + 0.5)
    .to_int()
    .reinterpret_as_uint()
  { packed: (r << 24) | (g << 16) | (b << 8) | a, }
}

///|
/// Perceptually smooth interpolation in OKLab space (premultiplied alpha).
/// Uses the 256-entry sRGB->linear LUT to avoid 6 `pow(x, 2.4)` calls.
pub fn Color::lerp_oklab(self : Color, other : Color, t : Double) -> Color {
  let u = clamp01(t)
  let w1 = 1.0 - u
  let al1 = self.a().to_double() / 255.0
  let al2 = other.a().to_double() / 255.0
  let al = al1 * w1 + al2 * u
  if al <= 0.0001 {
    return Color::transparent()
  }
  let p1 = al1 * w1 / al
  let p2 = al2 * u / al
  let r1 = srgb_u8_to_linear(self.r())
  let g1 = srgb_u8_to_linear(self.g())
  let b1 = srgb_u8_to_linear(self.b())
  let l1_ = cbrt_fast_01(
    0.4122214708 * r1 + 0.5363325363 * g1 + 0.0514459929 * b1,
  )
  let m1_ = cbrt_fast_01(
    0.2119034982 * r1 + 0.6806995451 * g1 + 0.1073969566 * b1,
  )
  let s1_ = cbrt_fast_01(
    0.0883024619 * r1 + 0.2817188376 * g1 + 0.6299787005 * b1,
  )
  let ol1 = 0.2104542553 * l1_ + 0.7936177850 * m1_ - 0.0040720468 * s1_
  let oa1 = 1.9779984951 * l1_ - 2.4285922050 * m1_ + 0.4505937099 * s1_
  let ob1 = 0.0259040371 * l1_ + 0.7827717662 * m1_ - 0.8086757660 * s1_

  let r2 = srgb_u8_to_linear(other.r())
  let g2 = srgb_u8_to_linear(other.g())
  let b2 = srgb_u8_to_linear(other.b())
  let l2_ = cbrt_fast_01(
    0.4122214708 * r2 + 0.5363325363 * g2 + 0.0514459929 * b2,
  )
  let m2_ = cbrt_fast_01(
    0.2119034982 * r2 + 0.6806995451 * g2 + 0.1073969566 * b2,
  )
  let s2_ = cbrt_fast_01(
    0.0883024619 * r2 + 0.2817188376 * g2 + 0.6299787005 * b2,
  )
  let ol2 = 0.2104542553 * l2_ + 0.7936177850 * m2_ - 0.0040720468 * s2_
  let oa2 = 1.9779984951 * l2_ - 2.4285922050 * m2_ + 0.4505937099 * s2_
  let ob2 = 0.0259040371 * l2_ + 0.7827717662 * m2_ - 0.8086757660 * s2_

  let ol = ol1 * p1 + ol2 * p2
  let oa = oa1 * p1 + oa2 * p2
  let ob = ob1 * p1 + ob2 * p2
  let l_ = ol + 0.3963377774 * oa + 0.2158037573 * ob
  let m_ = ol - 0.1055613458 * oa - 0.0638541728 * ob
  let s_ = ol - 0.0894841775 * oa - 1.2914855480 * ob
  let lc = l_ * l_ * l_
  let mc = m_ * m_ * m_
  let sc = s_ * s_ * s_
  let r = (linear_to_srgb_fast(
      clamp01(4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc),
    ) *
    255.0 +
    0.5)
    .to_int()
    .reinterpret_as_uint()
  let g = (linear_to_srgb_fast(
      clamp01(-1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc),
    ) *
    255.0 +
    0.5)
    .to_int()
    .reinterpret_as_uint()
  let b = (linear_to_srgb_fast(
      clamp01(-0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc),
    ) *
    255.0 +
    0.5)
    .to_int()
    .reinterpret_as_uint()
  let a = (clamp01(al) * 255.0 + 0.5).to_int().reinterpret_as_uint()
  { packed: (r << 24) | (g << 16) | (b << 8) | a, }
}

///|
/// WCAG 2.1 relative luminance in `[0.0, 1.0]`.
pub fn Color::relative_luminance(self : Color) -> Double {
  0.2126 * srgb_u8_to_linear(self.r()) +
  0.7152 * srgb_u8_to_linear(self.g()) +
  0.0722 * srgb_u8_to_linear(self.b())
}

///|
/// WCAG 2.1 contrast ratio in `[1.0, 21.0]`.
pub fn Color::contrast_ratio(self : Color, other : Color) -> Double {
  let l1 = self.relative_luminance()
  let l2 = other.relative_luminance()
  let (hi, lo) = if l1 >= l2 { (l1, l2) } else { (l2, l1) }
  (hi + 0.05) / (lo + 0.05)
}

// Trait implementations for Color

///|
pub impl ToRGB for Color with fn to_rgb(self) {
  rgb(self.r(), self.g(), self.b())
}

///|
pub impl ToLinearRGB for Color with fn to_linear_rgb(self) {
  rgb_to_linear(rgb(self.r(), self.g(), self.b()))
}

///|
pub impl ToXYZ for Color with fn to_xyz(self) {
  linear_to_xyz(rgb_to_linear(rgb(self.r(), self.g(), self.b())))
}

///|
pub impl ToLUV for Color with fn to_luv(self) {
  xyz_to_luv(linear_to_xyz(rgb_to_linear(rgb(self.r(), self.g(), self.b()))))
}

///|
pub impl Blend for Color with fn blend(self, other, mix) {
  self.lerp(other, mix)
}

///|
pub impl Show for Color with fn output(self, logger) {
  logger.write_string(@debug.render(self.to_repr(), max_depth=2147483647))
}
