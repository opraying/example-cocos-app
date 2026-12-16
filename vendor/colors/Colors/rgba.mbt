///| Straight normalized `[0.0, 1.0]` `Rgba`, perceptual spaces (`Hsv`, `Hsl`, `Oklab`, `Oklch`),
/// and hue-preserving `ColorModel`.
///
/// Unified from `holt/ui/base/state/color_model.mbt`, `opraying/fabric/Fabric::ColorRGBA`,
/// and `opraying/motion/MotionCore::Color`.

///|
const COLOR_EPS : Double = 1.0e-6

///|
const COLOR_ACHROMATIC : Double = 2.0e-4

///|
/// Straight (non-premultiplied) sRGB color with components in `[0.0, 1.0]`.
#derive(Eq, Debug)
#valtype
pub(all) struct Rgba {
  r : Double
  g : Double
  b : Double
  a : Double
}

///|
/// HSV color (`h` in `[0, 360)`, `s`/`v` in `[0, 100]`, `a` in `[0, 1]`).
#derive(Eq, Debug)
#valtype
pub(all) struct Hsv {
  h : Double
  s : Double
  v : Double
  a : Double
}

///|
/// HSL color (`h` in `[0, 360)`, `s`/`l` in `[0, 100]`, `a` in `[0, 1]`).
#derive(Eq, Debug)
#valtype
pub(all) struct Hsl {
  h : Double
  s : Double
  l : Double
  a : Double
}

///|
/// OKLab color (`l` in `[0, 1]`, `a`/`b` chromaticity, `alpha` in `[0, 1]`).
#derive(Eq, Debug)
#valtype
pub(all) struct Oklab {
  l : Double
  a : Double
  b : Double
  alpha : Double
}

///|
/// OKLCH color (`l` in `[0, 100]`, `c` >= 0, `h` in `[0, 360)`, `a` in `[0, 1]`).
#derive(Eq, Debug)
#valtype
pub(all) struct Oklch {
  l : Double
  c : Double
  h : Double
  a : Double
}

///|
fn wrap_deg(h : Double) -> Double {
  let m = h - (h / 360.0).floor() * 360.0
  if m < 0.0 {
    m + 360.0
  } else if m >= 360.0 {
    0.0
  } else {
    m
  }
}

///|
pub fn Rgba::new(r : Double, g : Double, b : Double, a~ : Double = 1.0) -> Rgba {
  { r: clamp01(r), g: clamp01(g), b: clamp01(b), a: clamp01(a), }
}

///|
/// Construct from `0xRRGGBB` `Int32` (as in design tools / MotionCore).
pub fn Rgba::from_hex(rgb : Int32, alpha~ : Double = 1.0) -> Rgba {
  let ch = fn(x : Int32) -> Double { (x & 0xff).to_double() / 255.0 }
  { r: ch(rgb >> 16), g: ch(rgb >> 8), b: ch(rgb), a: clamp01(alpha), }
}

///|
/// Construct from `0xRRGGBB` `UInt32` + alpha `[0.0, 1.0]`.
pub fn Rgba::from_u24(rgb : UInt32, alpha~ : Double = 1.0) -> Rgba {
  let r = ((rgb >> 16) & 0xFFU).to_double() / 255.0
  let g = ((rgb >> 8) & 0xFFU).to_double() / 255.0
  let b = (rgb & 0xFFU).to_double() / 255.0
  { r, g, b, a: clamp01(alpha), }
}

///|
/// Construct from packed `0xRRGGBBAA` `UInt32`.
pub fn Rgba::from_packed(packed : UInt32) -> Rgba {
  Color::from_packed(packed).to_rgba()
}

///|
/// Construct from packed `Color`.
pub fn Rgba::from_color(c : Color) -> Rgba {
  c.to_rgba()
}

///|
/// Parse a CSS Color 4 string into normalized `Rgba`.
pub fn Rgba::parse(s : StringView) -> Rgba? {
  parse_css_color(s).map(Rgba::from_packed)
}

///|
pub let rgba_clear : Rgba = { r: 0.0, g: 0.0, b: 0.0, a: 0.0, }

///|
pub let rgba_black : Rgba = { r: 0.0, g: 0.0, b: 0.0, a: 1.0, }

///|
pub let rgba_white : Rgba = { r: 1.0, g: 1.0, b: 1.0, a: 1.0, }

///|
pub fn Rgba::transparent() -> Rgba {
  rgba_clear
}

///|
pub fn Rgba::black() -> Rgba {
  rgba_black
}

///|
pub fn Rgba::white() -> Rgba {
  rgba_white
}

///|
/// Return a copy with alpha replaced by `a` (clamped to `[0.0, 1.0]`).
pub fn Rgba::with_alpha(self : Rgba, a : Double) -> Rgba {
  { ..self, a: clamp01(a), }
}

///|
/// Pack to `0xRRGGBB` `UInt32` (dropping alpha).
pub fn Rgba::to_u24(self : Rgba) -> UInt32 {
  let r = (clamp01(self.r) * 255.0).round().to_int().reinterpret_as_uint() &
    0xFFU
  let g = (clamp01(self.g) * 255.0).round().to_int().reinterpret_as_uint() &
    0xFFU
  let b = (clamp01(self.b) * 255.0).round().to_int().reinterpret_as_uint() &
    0xFFU
  (r << 16) | (g << 8) | b
}

///|
/// Pack to `0xRRGGBBAA` `UInt32`.
pub fn Rgba::to_packed(self : Rgba) -> UInt32 {
  let r = (clamp01(self.r) * 255.0).round().to_int()
  let g = (clamp01(self.g) * 255.0).round().to_int()
  let b = (clamp01(self.b) * 255.0).round().to_int()
  let a = (clamp01(self.a) * 255.0).round().to_int()
  rgba_u32(r, g, b, a~)
}

///|
/// Convert to packed `Color`.
pub fn Rgba::to_color(self : Rgba) -> Color {
  { packed: self.to_packed(), }
}

///|
/// Format as lowercase `#rrggbb` (ignoring alpha, matching `color_model.mbt`).
pub fn Rgba::to_hex_rgb(self : Rgba) -> String {
  let u = self.to_u24()
  let r = ((u >> 16) & 0xFFU).reinterpret_as_int()
  let g = ((u >> 8) & 0xFFU).reinterpret_as_int()
  let b = (u & 0xFFU).reinterpret_as_int()
  let buf = StringBuilder(capacity=7)
  buf.write_char('#')
  // SAFETY: r, g, b are masked to 0..255 < hex_pair_lower_lut.length() (256)
  buf.write_string(hex_pair_lower_lut.unsafe_get(r))
  buf.write_string(hex_pair_lower_lut.unsafe_get(g))
  buf.write_string(hex_pair_lower_lut.unsafe_get(b))
  buf.to_string()
}

///|
/// Format as `#rrggbb` (when opaque) or `#rrggbbaa`.
pub fn Rgba::to_hex(self : Rgba) -> String {
  rgba_u32_to_hex(self.to_packed())
}

///|
/// Format as CSS `rgb(...)` or `rgba(...)`.
pub fn Rgba::to_css(self : Rgba) -> String {
  rgba_u32_to_css(self.to_packed())
}

///|
/// Format as CSS `hsl(h s% l% [/ alpha])`.
pub fn Rgba::to_css_hsl(self : Rgba) -> String {
  let hsl = self.to_hsl()
  let r2 = fn(v : Double) -> Double { (v * 100.0).round() / 100.0 }
  let a = (clamp01(self.a) * 1000.0).round() / 1000.0
  if a >= 1.0 {
    "hsl(\{r2(hsl.h)} \{r2(hsl.s)}% \{r2(hsl.l)}%)"
  } else {
    "hsl(\{r2(hsl.h)} \{r2(hsl.s)}% \{r2(hsl.l)}% / \{a})"
  }
}

///|
/// Format as CSS `oklch(l c h [/ alpha])`.
pub fn Rgba::to_css_oklch(self : Rgba) -> String {
  let ok = self.to_oklch()
  let r4 = fn(v : Double) -> Double { (v * 10000.0).round() / 10000.0 }
  let r2 = fn(v : Double) -> Double { (v * 100.0).round() / 100.0 }
  let a = (clamp01(self.a) * 1000.0).round() / 1000.0
  if a >= 1.0 {
    "oklch(\{r4(ok.l / 100.0)} \{r4(ok.c)} \{r2(ok.h)})"
  } else {
    "oklch(\{r4(ok.l / 100.0)} \{r4(ok.c)} \{r2(ok.h)} / \{a})"
  }
}

///|
/// Format as CSS `oklab(l a b [/ alpha])`.
pub fn Rgba::to_css_oklab(self : Rgba) -> String {
  let ok = self.to_oklab()
  let r4 = fn(v : Double) -> Double { (v * 10000.0).round() / 10000.0 }
  let a = (clamp01(self.a) * 1000.0).round() / 1000.0
  if a >= 1.0 {
    "oklab(\{r4(ok.l)} \{r4(ok.a)} \{r4(ok.b)})"
  } else {
    "oklab(\{r4(ok.l)} \{r4(ok.a)} \{r4(ok.b)} / \{a})"
  }
}

///|
/// Format as CSS `lab(l a b [/ alpha])`.
pub fn Rgba::to_css_lab(self : Rgba) -> String {
  let lab = self.to_lab()
  let r2 = fn(v : Double) -> Double { (v * 100.0).round() / 100.0 }
  let a = (clamp01(self.a) * 1000.0).round() / 1000.0
  if a >= 1.0 {
    "lab(\{r2(lab.l)} \{r2(lab.a)} \{r2(lab.b)})"
  } else {
    "lab(\{r2(lab.l)} \{r2(lab.a)} \{r2(lab.b)} / \{a})"
  }
}

///|
/// Format as CSS `lch(l c h [/ alpha])`.
pub fn Rgba::to_css_lch(self : Rgba) -> String {
  let lch = self.to_lch()
  let r2 = fn(v : Double) -> Double { (v * 100.0).round() / 100.0 }
  let a = (clamp01(self.a) * 1000.0).round() / 1000.0
  if a >= 1.0 {
    "lch(\{r2(lch.l)} \{r2(lch.c)} \{r2(lch.h)})"
  } else {
    "lch(\{r2(lch.l)} \{r2(lch.c)} \{r2(lch.h)} / \{a})"
  }
}

///|
/// Format as CSS `hwb(h w% b% [/ alpha])`.
pub fn Rgba::to_css_hwb(self : Rgba) -> String {
  let hwb = self.to_hwb()
  let r2 = fn(v : Double) -> Double { (v * 100.0).round() / 100.0 }
  let a = (clamp01(self.a) * 1000.0).round() / 1000.0
  if a >= 1.0 {
    "hwb(\{r2(hwb.h)} \{r2(hwb.w)}% \{r2(hwb.b)}%)"
  } else {
    "hwb(\{r2(hwb.h)} \{r2(hwb.w)}% \{r2(hwb.b)}% / \{a})"
  }
}

///|
/// Linearly interpolate two `Rgba` colors in sRGB space.
pub fn Rgba::lerp(self : Rgba, other : Rgba, t : Double) -> Rgba {
  let u = clamp01(t)
  Rgba::new(
    self.r + (other.r - self.r) * u,
    self.g + (other.g - self.g) * u,
    self.b + (other.b - self.b) * u,
    a=self.a + (other.a - self.a) * u,
  )
}

///|
/// Physically-based linear-light interpolation with alpha.
pub fn Rgba::lerp_linear(self : Rgba, other : Rgba, t : Double) -> Rgba {
  let u = clamp01(t)
  let r = linear_to_srgb(
    srgb_to_linear(clamp01(self.r)) * (1.0 - u) +
    srgb_to_linear(clamp01(other.r)) * u,
  )
  let g = linear_to_srgb(
    srgb_to_linear(clamp01(self.g)) * (1.0 - u) +
    srgb_to_linear(clamp01(other.g)) * u,
  )
  let b = linear_to_srgb(
    srgb_to_linear(clamp01(self.b)) * (1.0 - u) +
    srgb_to_linear(clamp01(other.b)) * u,
  )
  let a = clamp01(self.a) * (1.0 - u) + clamp01(other.a) * u
  Rgba::new(r, g, b, a~)
}

///|
/// Perceptually smooth interpolation in OKLab space (premultiplied alpha).
pub fn Rgba::lerp_oklab(self : Rgba, other : Rgba, t : Double) -> Rgba {
  let u = clamp01(t)
  let w1 = 1.0 - u
  let w2 = u
  let o1 = rgba_to_oklab(self)
  let o2 = rgba_to_oklab(other)
  let al = o1.alpha * w1 + o2.alpha * w2
  if al <= 0.0001 {
    return rgba_clear
  }
  let l = (o1.l * o1.alpha * w1 + o2.l * o2.alpha * w2) / al
  let a = (o1.a * o1.alpha * w1 + o2.a * o2.alpha * w2) / al
  let b = (o1.b * o1.alpha * w1 + o2.b * o2.alpha * w2) / al
  oklab_to_rgba({ l, a, b, alpha: clamp01(al), })
}

// ============================================================================
// Space Conversions: HSV, HSL, OKLab, OKLCH
// ============================================================================

///|
pub fn rgba_to_hsv(rgb : Rgba) -> Hsv {
  let r = clamp01(rgb.r)
  let g = clamp01(rgb.g)
  let b = clamp01(rgb.b)
  let mx = r.max(g).max(b)
  let mn = r.min(g).min(b)
  let d = mx - mn
  let h = if d < COLOR_EPS {
    0.0
  } else if mx == r {
    wrap_deg(60.0 * ((g - b) / d))
  } else if mx == g {
    wrap_deg(60.0 * ((b - r) / d + 2.0))
  } else {
    wrap_deg(60.0 * ((r - g) / d + 4.0))
  }
  let s = if mx < COLOR_EPS { 0.0 } else { d / mx * 100.0 }
  { h, s, v: mx * 100.0, a: clamp01(rgb.a), }
}

///|
pub fn hsv_to_rgba(hsv : Hsv) -> Rgba {
  let h = wrap_deg(hsv.h)
  let s = clamp01(hsv.s / 100.0)
  let v = clamp01(hsv.v / 100.0)
  let c = v * s
  let hp = h / 60.0
  let rem = hp - (hp / 2.0).floor() * 2.0
  let x = c * (1.0 - (rem - 1.0).abs())
  let m = v - c
  let (r1, g1, b1) = if hp < 1.0 {
    (c, x, 0.0)
  } else if hp < 2.0 {
    (x, c, 0.0)
  } else if hp < 3.0 {
    (0.0, c, x)
  } else if hp < 4.0 {
    (0.0, x, c)
  } else if hp < 5.0 {
    (x, 0.0, c)
  } else {
    (c, 0.0, x)
  }
  Rgba::new(r1 + m, g1 + m, b1 + m, a=hsv.a)
}

///|
pub fn rgba_to_hsl(rgb : Rgba) -> Hsl {
  let r = clamp01(rgb.r)
  let g = clamp01(rgb.g)
  let b = clamp01(rgb.b)
  let mx = r.max(g).max(b)
  let mn = r.min(g).min(b)
  let d = mx - mn
  let l = (mx + mn) / 2.0
  let h = if d < COLOR_EPS {
    0.0
  } else if mx == r {
    wrap_deg(60.0 * ((g - b) / d))
  } else if mx == g {
    wrap_deg(60.0 * ((b - r) / d + 2.0))
  } else {
    wrap_deg(60.0 * ((r - g) / d + 4.0))
  }
  let s = if d < COLOR_EPS {
    0.0
  } else {
    d / (1.0 - (2.0 * l - 1.0).abs()).max(COLOR_EPS) * 100.0
  }
  { h, s, l: l * 100.0, a: clamp01(rgb.a), }
}

///|
pub fn hsl_to_rgba(hsl : Hsl) -> Rgba {
  let h = wrap_deg(hsl.h)
  let s = clamp01(hsl.s / 100.0)
  let l = clamp01(hsl.l / 100.0)
  let c = (1.0 - (2.0 * l - 1.0).abs()) * s
  let hp = h / 60.0
  let rem = hp - (hp / 2.0).floor() * 2.0
  let x = c * (1.0 - (rem - 1.0).abs())
  let m = l - c / 2.0
  let (r1, g1, b1) = if hp < 1.0 {
    (c, x, 0.0)
  } else if hp < 2.0 {
    (x, c, 0.0)
  } else if hp < 3.0 {
    (0.0, c, x)
  } else if hp < 4.0 {
    (0.0, x, c)
  } else if hp < 5.0 {
    (x, 0.0, c)
  } else {
    (c, 0.0, x)
  }
  Rgba::new(r1 + m, g1 + m, b1 + m, a=hsl.a)
}

///|
pub fn rgba_to_oklab(rgb : Rgba) -> Oklab {
  let r = srgb_to_linear_fast(clamp01(rgb.r))
  let g = srgb_to_linear_fast(clamp01(rgb.g))
  let b = srgb_to_linear_fast(clamp01(rgb.b))
  let l_ = cbrt_fast_01(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
  let m_ = cbrt_fast_01(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
  let s_ = cbrt_fast_01(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
  let l = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
  let a = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
  let b_ok = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
  { l, a, b: b_ok, alpha: clamp01(rgb.a), }
}

///|
pub fn oklab_to_rgba(ok : Oklab) -> Rgba {
  let l_ = ok.l + 0.3963377774 * ok.a + 0.2158037573 * ok.b
  let m_ = ok.l - 0.1055613458 * ok.a - 0.0638541728 * ok.b
  let s_ = ok.l - 0.0894841775 * ok.a - 1.2914855480 * ok.b
  let l = l_ * l_ * l_
  let m = m_ * m_ * m_
  let s = s_ * s_ * s_
  let r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
  let g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
  let b = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
  Rgba::new(
    linear_to_srgb_fast(clamp01(r)),
    linear_to_srgb_fast(clamp01(g)),
    linear_to_srgb_fast(clamp01(b)),
    a=ok.alpha,
  )
}

///|
pub fn rgba_to_oklch(rgb : Rgba) -> Oklch {
  let ok = rgba_to_oklab(rgb)
  let c = (ok.a * ok.a + ok.b * ok.b).sqrt()
  let h = if c < COLOR_ACHROMATIC {
    0.0
  } else {
    wrap_deg(@math.atan2(ok.b, ok.a) * 180.0 / @math.PI)
  }
  { l: clamp01(ok.l) * 100.0, c, h, a: ok.alpha, }
}

///|
pub fn oklch_to_rgba(ok : Oklch) -> Rgba {
  let l = clamp01(ok.l / 100.0)
  let c = ok.c.max(0.0)
  let rad = wrap_deg(ok.h) * @math.PI / 180.0
  oklab_to_rgba({
    l,
    a: c * @math.cos(rad),
    b: c * @math.sin(rad),
    alpha: ok.a,
  })
}

///|
pub fn Rgba::to_hsv(self : Rgba) -> Hsv {
  rgba_to_hsv(self)
}

///|
pub fn Rgba::to_hsl(self : Rgba) -> Hsl {
  rgba_to_hsl(self)
}

///|
pub fn Rgba::to_oklab(self : Rgba) -> Oklab {
  rgba_to_oklab(self)
}

///|
pub fn Rgba::to_oklch(self : Rgba) -> Oklch {
  rgba_to_oklch(self)
}

///|
pub fn Hsv::to_rgba(self : Hsv) -> Rgba {
  hsv_to_rgba(self)
}

///|
pub fn Hsl::to_rgba(self : Hsl) -> Rgba {
  hsl_to_rgba(self)
}

///|
pub fn Oklab::to_rgba(self : Oklab) -> Rgba {
  oklab_to_rgba(self)
}

///|
pub fn Oklch::to_rgba(self : Oklch) -> Rgba {
  oklch_to_rgba(self)
}

// ============================================================================
// Synchronized Hue-Preserving ColorModel (for Color Pickers)
// ============================================================================

///|
/// Synchronized multi-space color model preserving hue/saturation across achromatic grays.
#derive(Eq, Debug)
pub struct ColorModel {
  rgb : Rgba
  hsv : Hsv
  hsl : Hsl
  oklch : Oklch
}

///|
fn derive_model(rgb : Rgba, prev : ColorModel?) -> ColorModel {
  let mut hsv = rgba_to_hsv(rgb)
  let mut hsl = rgba_to_hsl(rgb)
  let mut oklch = rgba_to_oklch(rgb)
  match prev {
    Some(p) => {
      if hsv.s < COLOR_EPS || hsv.v < COLOR_EPS {
        hsv = { ..hsv, h: p.hsv.h, }
      }
      if hsv.v < COLOR_EPS {
        hsv = { ..hsv, s: p.hsv.s, }
      }
      if hsl.s < COLOR_EPS || hsl.l < COLOR_EPS || hsl.l > 100.0 - COLOR_EPS {
        hsl = { ..hsl, h: p.hsl.h, }
      }
      if hsl.l < COLOR_EPS || hsl.l > 100.0 - COLOR_EPS {
        hsl = { ..hsl, s: p.hsl.s, }
      }
      if oklch.c < COLOR_ACHROMATIC {
        oklch = { ..oklch, h: p.oklch.h, }
      }
    }
    None => ()
  }
  { rgb, hsv, hsl, oklch, }
}

///|
pub fn ColorModel::from_rgba(rgb : Rgba) -> ColorModel {
  derive_model(rgb, None)
}

///|
pub fn ColorModel::from_color(color : Color) -> ColorModel {
  derive_model(color.to_rgba(), None)
}

///|
pub fn ColorModel::from_u24(rgb : UInt32, alpha~ : Double = 1.0) -> ColorModel {
  derive_model(Rgba::from_u24(rgb, alpha~), None)
}

///|
pub fn ColorModel::follow_rgba(self : ColorModel, rgb : Rgba) -> ColorModel {
  derive_model(rgb, Some(self))
}

///|
pub fn ColorModel::with_hsv(self : ColorModel, hsv : Hsv) -> ColorModel {
  let norm : Hsv = {
    h: wrap_deg(hsv.h),
    s: hsv.s.max(0.0).min(100.0),
    v: hsv.v.max(0.0).min(100.0),
    a: clamp01(hsv.a),
  }
  let next_rgb = hsv_to_rgba(norm)
  let derived = derive_model(next_rgb, Some(self))
  { ..derived, hsv: norm, }
}

///|
pub fn ColorModel::with_hsl(self : ColorModel, hsl : Hsl) -> ColorModel {
  let norm : Hsl = {
    h: wrap_deg(hsl.h),
    s: hsl.s.max(0.0).min(100.0),
    l: hsl.l.max(0.0).min(100.0),
    a: clamp01(hsl.a),
  }
  let next_rgb = hsl_to_rgba(norm)
  let derived = derive_model(next_rgb, Some(self))
  { ..derived, hsl: norm, }
}

///|
pub fn ColorModel::with_oklch(self : ColorModel, ok : Oklch) -> ColorModel {
  let norm : Oklch = {
    l: ok.l.max(0.0).min(100.0),
    c: ok.c.max(0.0).min(0.4),
    h: wrap_deg(ok.h),
    a: clamp01(ok.a),
  }
  let next_rgb = oklch_to_rgba(norm)
  let derived = derive_model(next_rgb, Some(self))
  { ..derived, oklch: norm, }
}

// Trait implementations for Rgba

///|
pub impl ToRGB for Rgba with fn to_rgb(self) {
  rgb(
    (clamp01(self.r) * 255.0).round().to_int(),
    (clamp01(self.g) * 255.0).round().to_int(),
    (clamp01(self.b) * 255.0).round().to_int(),
  )
}

///|
pub impl ToLinearRGB for Rgba with fn to_linear_rgb(self) {
  linear_rgb(
    srgb_to_linear(clamp01(self.r)),
    srgb_to_linear(clamp01(self.g)),
    srgb_to_linear(clamp01(self.b)),
  )
}

///|
pub impl ToXYZ for Rgba with fn to_xyz(self) {
  linear_to_xyz(self.to_linear_rgb())
}

///|
pub impl ToLUV for Rgba with fn to_luv(self) {
  xyz_to_luv(linear_to_xyz(self.to_linear_rgb()))
}

///|
pub impl Blend for Rgba with fn blend(self, other, mix) {
  self.lerp(other, mix)
}

///|
pub impl Show for Rgba with fn output(self, logger) {
  logger.write_string(@debug.render(self.to_repr(), max_depth=2147483647))
}
