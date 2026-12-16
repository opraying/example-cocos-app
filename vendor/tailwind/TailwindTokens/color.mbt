/// - **Overlay**: builder-values — Unboxed `RgbaColor` (`0xRRGGBBAA`) value type and CSS Color 4 parser/formatter backed by `opraying/colors/Colors`.

///|
/// Unboxed 32-bit packed RGBA color (`0xRRGGBBAA`).
#derive(Eq, Debug)
pub struct RgbaColor(UInt32)

///|
/// Pack RGBA channels (`0..255`, clamped) into `0xRRGGBBAA` `UInt32` via the formally verified `TailwindKernel.pack_rgba32`.
pub fn rgba_u32(r : Int32, g : Int32, b : Int32, a~ : Int32 = 255) -> UInt32 {
  @TailwindKernel.pack_rgba32(
    r.to_int64(),
    g.to_int64(),
    b.to_int64(),
    a.to_int64(),
  ).to_uint()
}

///|
/// Convert `0xRRGGBB` RGB + alpha (`0..255`, clamped) to `0xRRGGBBAA` via the formally verified `TailwindKernel.pack_rgb32`.
pub fn rgb_u32(rgb : UInt32, a~ : Int32 = 255) -> UInt32 {
  @TailwindKernel.pack_rgb32(rgb.to_int64(), a.to_int64()).to_uint()
}

///|
/// Scale a `0xRRGGBBAA` color's alpha channel by `factor` (`0.0..=1.0`).
pub fn rgba_u32_with_alpha(rgba : UInt32, factor : Double) -> UInt32 {
  @Colors.rgba_u32_with_alpha(rgba, factor)
}

///|
/// Format `0xRRGGBBAA` `UInt32` as a CSS color string (`rgb(...)` or `rgba(...)`).
pub fn rgba_u32_to_css(rgba : UInt32) -> String {
  @Colors.rgba_u32_to_css(rgba)
}

///|
/// Format `0xRRGGBBAA` `UInt32` as `#rrggbb` (when opaque) or `#rrggbbaa`.
pub fn rgba_u32_to_hex(rgba : UInt32) -> String {
  @Colors.rgba_u32_to_hex(rgba)
}

///|
/// Construct an `RgbaColor` from 8-bit channels (`0..255`).
pub fn RgbaColor::rgba(
  r : Int32,
  g : Int32,
  b : Int32,
  a~ : Int32 = 255,
) -> RgbaColor {
  RgbaColor(rgba_u32(r, g, b, a~))
}

///|
/// Construct an `RgbaColor` from a `0xRRGGBB` value and optional alpha (`0..255`).
pub fn RgbaColor::from_rgb(rgb : UInt32, a~ : Int32 = 255) -> RgbaColor {
  RgbaColor(rgb_u32(rgb, a~))
}

///|
/// Construct an `RgbaColor` from a packed `0xRRGGBBAA` `UInt32`.
#inline
pub fn RgbaColor::from_u32(rgba : UInt32) -> RgbaColor {
  RgbaColor(rgba)
}

///|
/// Return the underlying packed `0xRRGGBBAA` `UInt32`.
#inline
pub fn RgbaColor::to_u32(self : RgbaColor) -> UInt32 {
  self.0
}

///|
/// Convert to `@Colors.Color`.
pub fn RgbaColor::to_color(self : RgbaColor) -> @Colors.Color {
  @Colors.Color::from_packed(self.0)
}

///|
/// Construct from `@Colors.Color`.
pub fn RgbaColor::from_color(c : @Colors.Color) -> RgbaColor {
  RgbaColor(c.packed)
}

///|
/// Return the red channel (`0..255`).
#inline
pub fn RgbaColor::r(self : RgbaColor) -> Int32 {
  (self.0 >> 24).reinterpret_as_int()
}

///|
/// Return the green channel (`0..255`).
#inline
pub fn RgbaColor::g(self : RgbaColor) -> Int32 {
  ((self.0 >> 16) & 0xFFU).reinterpret_as_int()
}

///|
/// Return the blue channel (`0..255`).
#inline
pub fn RgbaColor::b(self : RgbaColor) -> Int32 {
  ((self.0 >> 8) & 0xFFU).reinterpret_as_int()
}

///|
/// Return the alpha channel (`0..255`).
#inline
pub fn RgbaColor::a(self : RgbaColor) -> Int32 {
  (self.0 & 0xFFU).reinterpret_as_int()
}

///|
/// Return transparent black (`0x00000000`).
pub fn RgbaColor::transparent() -> RgbaColor {
  RgbaColor(0x00000000U)
}

///|
/// Return opaque black (`0x000000FF`).
pub fn RgbaColor::black() -> RgbaColor {
  RgbaColor(0x000000FFU)
}

///|
/// Return opaque white (`0xFFFFFFFF`).
pub fn RgbaColor::white() -> RgbaColor {
  RgbaColor(0xFFFFFFFFU)
}

///|
/// Return a copy of this color with alpha scaled by `factor` (`0.0..=1.0`).
pub fn RgbaColor::with_alpha(self : RgbaColor, factor : Double) -> RgbaColor {
  RgbaColor(@Colors.rgba_u32_with_alpha(self.0, factor))
}

///|
/// Format this color as CSS `rgb(...)` or `rgba(...)`.
pub fn RgbaColor::to_css(self : RgbaColor) -> String {
  @Colors.rgba_u32_to_css(self.0)
}

///|
/// Format this color as `#rrggbb` or `#rrggbbaa`.
pub fn RgbaColor::to_hex(self : RgbaColor) -> String {
  @Colors.rgba_u32_to_hex(self.0)
}

///|
/// Parse a CSS Color 4 string (`#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb(...)`,
/// `rgba(...)`, `hsl(...)`, `hsla(...)`, `oklch(...)`, `oklab(...)`, `lab(...)`,
/// `lch(...)`, `hwb(...)`, `color(...)`, `color-mix(...)`, and CSS named colors)
/// into `0xRRGGBBAA`.
pub fn parse_css_color(s : StringView) -> UInt32? {
  @Colors.parse_css_color(s)
}

///|
/// Parse a CSS color string into an `RgbaColor`.
pub fn RgbaColor::parse(s : StringView) -> RgbaColor? {
  @Colors.parse_css_color(s).map(fn(u) { RgbaColor(u) })
}
