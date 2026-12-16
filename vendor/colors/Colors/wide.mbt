///| Wide-gamut color spaces (`ColorSpace`, `WideColor`), `Hwb`, `Cmyk`, `Lab`, `Lch`,
/// Bradford D50 <-> D65 chromatic adaptation, and CSS Color 4 `color(...)` formatting.
///
/// Supports Apple Display P3, Extended sRGB (HDR / unclamped components), Linear sRGB,
/// A98 RGB, ProPhoto RGB, Rec.2020, CIE XYZ-D65, and CIE XYZ-D50.

///|
/// Supported wide-gamut & device-independent color spaces.
#derive(Eq, Debug)
pub(all) enum ColorSpace {
  Srgb
  LinearSrgb
  ExtendedSrgb
  DisplayP3
  LinearDisplayP3
  A98Rgb
  ProPhotoRgb
  Rec2020
  XyzD65
  XyzD50
}

///|
/// Unclamped wide-gamut color with explicit `ColorSpace` tag and alpha `[0.0, 1.0]`.
/// Compatible with Apple `CGColor` (`kCGColorSpaceDisplayP3`, `kCGColorSpaceExtendedSRGB`),
/// CSS Color 4 `color(...)`, and HDR rendering pipelines.
#derive(Eq, Debug)
#valtype
pub(all) struct WideColor {
  space : ColorSpace
  c0 : Double
  c1 : Double
  c2 : Double
  alpha : Double
}

///|
/// HWB color (`h` in `[0, 360)`, `w` and `b` in `[0, 100]`, `a` in `[0, 1]`).
#derive(Eq, Debug)
#valtype
pub(all) struct Hwb {
  h : Double
  w : Double
  b : Double
  a : Double
}

///|
/// CMYK color (`c`, `m`, `y`, `k` in `[0, 1]`, `a` in `[0, 1]`).
#derive(Eq, Debug)
#valtype
pub(all) struct Cmyk {
  c : Double
  m : Double
  y : Double
  k : Double
  a : Double
}

///|
/// CIE Lab color (D50 white point, `l` in `[0, 100]`, `a`/`b` chromaticity, `alpha` in `[0, 1]`).
#derive(Eq, Debug)
#valtype
pub(all) struct Lab {
  l : Double
  a : Double
  b : Double
  alpha : Double
}

///|
/// CIE LCH color (D50 white point, `l` in `[0, 100]`, `c` >= 0, `h` in `[0, 360)`, `alpha` in `[0, 1]`).
#derive(Eq, Debug)
#valtype
pub(all) struct Lch {
  l : Double
  c : Double
  h : Double
  alpha : Double
}

// ============================================================================
// Transfer functions (extended-range safe for HDR / Extended sRGB)
// ============================================================================

///|
fn sign_d(x : Double) -> Double {
  if x < 0.0 {
    -1.0
  } else {
    1.0
  }
}

///|
/// 4097-entry smooth LUT for `srgb_to_linear_ext` on `[0, 1]` (max error < 3e-8).
let srgb_to_linear_lut_4097 : FixedArray[Double] = FixedArray::makei(4097, fn(
  i,
) {
  let x = i.to_double() / 4096.0
  @math.pow((x + 0.055) / 1.055, 2.4)
})

///|
/// 4097-entry sqrt-parameterized LUT for `linear_to_srgb_ext` on `[0, 1]`
/// (max error < 4e-8 across the entire curve above `0.0031308`).
let linear_to_srgb_sqrt_lut_4097 : FixedArray[Double] = FixedArray::makei(
  4097,
  fn(i) {
    let u = i.to_double() / 4096.0
    1.055 * @math.pow(u * u, 1.0 / 2.4) - 0.055
  },
)

///|
fn srgb_to_linear_ext(c : Double) -> Double {
  let abs_c = c.abs()
  let v = if abs_c <= 0.04045 {
    abs_c / 12.92
  } else if abs_c < 1.0 {
    let scaled = abs_c * 4096.0
    let idx = scaled.to_int()
    if idx >= 4096 {
      1.0
    } else {
      let frac = scaled - idx.to_double()
      // SAFETY: 0 <= idx < 4096 so idx + 1 <= 4096 < 4097.
      let y0 = srgb_to_linear_lut_4097.unsafe_get(idx)
      y0 + (srgb_to_linear_lut_4097.unsafe_get(idx + 1) - y0) * frac
    }
  } else if abs_c == 1.0 {
    1.0
  } else {
    @math.pow((abs_c + 0.055) / 1.055, 2.4)
  }
  sign_d(c) * v
}

///|
fn linear_to_srgb_ext(c : Double) -> Double {
  let abs_c = c.abs()
  let v = if abs_c <= 0.0031308 {
    abs_c * 12.92
  } else if abs_c < 1.0 {
    let scaled = abs_c.sqrt() * 4096.0
    let idx = scaled.to_int()
    if idx >= 4096 {
      1.0
    } else {
      let frac = scaled - idx.to_double()
      // SAFETY: 0 <= idx < 4096 so idx + 1 <= 4096 < 4097.
      let y0 = linear_to_srgb_sqrt_lut_4097.unsafe_get(idx)
      y0 + (linear_to_srgb_sqrt_lut_4097.unsafe_get(idx + 1) - y0) * frac
    }
  } else if abs_c == 1.0 {
    1.0
  } else {
    1.055 * @math.pow(abs_c, 1.0 / 2.4) - 0.055
  }
  sign_d(c) * v
}

///|
fn a98_to_linear(c : Double) -> Double {
  sign_d(c) * @math.pow(c.abs(), 563.0 / 256.0)
}

///|
fn linear_to_a98(c : Double) -> Double {
  sign_d(c) * @math.pow(c.abs(), 256.0 / 563.0)
}

///|
fn prophoto_to_linear(c : Double) -> Double {
  let abs_c = c.abs()
  let v = if abs_c <= 16.0 / 512.0 {
    abs_c / 16.0
  } else {
    @math.pow(abs_c, 1.8)
  }
  sign_d(c) * v
}

///|
fn linear_to_prophoto(c : Double) -> Double {
  let abs_c = c.abs()
  let v = if abs_c >= 1.0 / 512.0 {
    @math.pow(abs_c, 1.0 / 1.8)
  } else {
    16.0 * abs_c
  }
  sign_d(c) * v
}

///|
fn rec2020_to_linear(c : Double) -> Double {
  let alpha = 1.09929682680944
  let beta = 0.018053968510807
  let abs_c = c.abs()
  let v = if abs_c < beta * 4.5 {
    abs_c / 4.5
  } else {
    @math.pow((abs_c + alpha - 1.0) / alpha, 1.0 / 0.45)
  }
  sign_d(c) * v
}

///|
fn linear_to_rec2020(c : Double) -> Double {
  let alpha = 1.09929682680944
  let beta = 0.018053968510807
  let abs_c = c.abs()
  let v = if abs_c > beta {
    alpha * @math.pow(abs_c, 0.45) - (alpha - 1.0)
  } else {
    4.5 * abs_c
  }
  sign_d(c) * v
}

// ============================================================================
// Standard CSS Color 4 3x3 Matrices (D65 <-> D50 Bradford & Wide RGB Spaces)
// ============================================================================

///|
#valtype
priv struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
#inline
fn mat3_mul_v(
  m00 : Double,
  m01 : Double,
  m02 : Double,
  m10 : Double,
  m11 : Double,
  m12 : Double,
  m20 : Double,
  m21 : Double,
  m22 : Double,
  x : Double,
  y : Double,
  z : Double,
) -> Vec3 {
  {
    x: m00 * x + m01 * y + m02 * z,
    y: m10 * x + m11 * y + m12 * z,
    z: m20 * x + m21 * y + m22 * z,
  }
}

///|
#inline
fn xyz_d65_to_d50_v(x : Double, y : Double, z : Double) -> Vec3 {
  mat3_mul_v(
    1.0479298208405488, 0.022946793341019088, -0.05019222954313557, 0.029627815688159344,
    0.990434484573249, -0.01707382502938514, -0.009243058152591178, 0.015055144896577895,
    0.7518742899580008, x, y, z,
  )
}

///|
#inline
fn xyz_d50_to_d65_v(x : Double, y : Double, z : Double) -> Vec3 {
  mat3_mul_v(
    0.9554734527042182, -0.023098536874261423, 0.0632593086610217, -0.028369706963208136,
    1.0099954580058226, 0.021041398966943008, 0.012314001688319899, -0.020507696433477912,
    1.3303659366080753, x, y, z,
  )
}

///|
/// Bradford chromatic adaptation: XYZ-D65 -> XYZ-D50.
#inline
pub fn xyz_d65_to_d50(
  x : Double,
  y : Double,
  z : Double,
) -> (Double, Double, Double) {
  let v = xyz_d65_to_d50_v(x, y, z)
  (v.x, v.y, v.z)
}

///|
/// Bradford chromatic adaptation: XYZ-D50 -> XYZ-D65.
#inline
pub fn xyz_d50_to_d65(
  x : Double,
  y : Double,
  z : Double,
) -> (Double, Double, Double) {
  let v = xyz_d50_to_d65_v(x, y, z)
  (v.x, v.y, v.z)
}

///|
#inline
fn lin_srgb_to_xyz_d65_v(r : Double, g : Double, b : Double) -> Vec3 {
  mat3_mul_v(
    0.4123907992659595, 0.357584339383878, 0.1804807884018343, 0.21263900587151036,
    0.715168678767756, 0.07219231536073371, 0.01933081871559185, 0.11919477979462599,
    0.9505321522496607, r, g, b,
  )
}

///|
#inline
fn xyz_d65_to_lin_srgb_v(x : Double, y : Double, z : Double) -> Vec3 {
  mat3_mul_v(
    3.2409699419045213, -1.5373831775700935, -0.4986107602930033, -0.9692436362808798,
    1.8759675015077206, 0.04155505740717561, 0.05563007969699361, -0.20397695888897657,
    1.0569715142428786, x, y, z,
  )
}

///|
#inline
fn lin_p3_to_xyz_d65_v(r : Double, g : Double, b : Double) -> Vec3 {
  mat3_mul_v(
    0.4865709486482162, 0.26566769316909306, 0.1982172852343625, 0.2289745640697488,
    0.6917385218365064, 0.079286914093745, 0.0, 0.04511338185890264, 1.043944368900976,
    r, g, b,
  )
}

///|
#inline
fn xyz_d65_to_lin_p3_v(x : Double, y : Double, z : Double) -> Vec3 {
  mat3_mul_v(
    2.493496911941425, -0.9313836179191239, -0.40271078445071684, -0.8294889695615747,
    1.7626640603183463, 0.023624685841943577, 0.03584583024378447, -0.07617238926804182,
    0.9568845240076872, x, y, z,
  )
}

///|
#inline
fn lin_a98_to_xyz_d65_v(r : Double, g : Double, b : Double) -> Vec3 {
  mat3_mul_v(
    0.5766690429101305, 0.1855582379065463, 0.1882286462349947, 0.29734497525053605,
    0.6273635662554661, 0.07529145849399788, 0.02703136138641234, 0.07068885253582723,
    0.9913375368376388, r, g, b,
  )
}

///|
#inline
fn xyz_d65_to_lin_a98_v(x : Double, y : Double, z : Double) -> Vec3 {
  mat3_mul_v(
    2.0415879038107465, -0.5650069742788596, -0.34473135077832956, -0.9692436362808795,
    1.8759675015077202, 0.04155505740717557, 0.013444280632031142, -0.11836239223101838,
    1.0151749943912054, x, y, z,
  )
}

///|
#inline
fn lin_prophoto_to_xyz_d50_v(r : Double, g : Double, b : Double) -> Vec3 {
  mat3_mul_v(
    0.7977604896723027, 0.13518583717574031, 0.0313493495815248, 0.2880711282292934,
    0.7118432178101014, 0.00008565396060525902, 0.0, 0.0, 0.8251046025104601, r,
    g, b,
  )
}

///|
#inline
fn xyz_d50_to_lin_prophoto_v(x : Double, y : Double, z : Double) -> Vec3 {
  mat3_mul_v(
    1.3457989731028281, -0.25558010007997534, -0.05110628506753401, -0.5446224939028347,
    1.5082327413132781, 0.02053603239147973, 0.0, 0.0, 1.2119675456389454, x, y,
    z,
  )
}

///|
#inline
fn lin_rec2020_to_xyz_d65_v(r : Double, g : Double, b : Double) -> Vec3 {
  mat3_mul_v(
    0.6369580483012914, 0.14461690358620832, 0.1688809751641721, 0.2627002120112671,
    0.6779980715188708, 0.05930171646986196, 0.0, 0.028072693049087428, 1.060985057710791,
    r, g, b,
  )
}

///|
#inline
fn xyz_d65_to_lin_rec2020_v(x : Double, y : Double, z : Double) -> Vec3 {
  mat3_mul_v(
    1.7166511879712674, -0.35567078377639233, -0.25336628137365974, -0.6666843518324892,
    1.6164812366349395, 0.01576854581391113, 0.017639857445310783, -0.042770613257808524,
    0.9421031212354738, x, y, z,
  )
}

// ============================================================================
// WideColor Constructors & Conversions
// ============================================================================

///|
pub fn WideColor::new(
  space : ColorSpace,
  c0 : Double,
  c1 : Double,
  c2 : Double,
  alpha~ : Double = 1.0,
) -> WideColor {
  { space, c0, c1, c2, alpha: clamp01(alpha), }
}

///|
/// Construct a Display P3 color (Apple wide-gamut default).
pub fn WideColor::display_p3(
  r : Double,
  g : Double,
  b : Double,
  alpha~ : Double = 1.0,
) -> WideColor {
  WideColor::new(DisplayP3, r, g, b, alpha~)
}

///|
/// Construct an Extended sRGB color (unclamped components, HDR-safe).
pub fn WideColor::extended_srgb(
  r : Double,
  g : Double,
  b : Double,
  alpha~ : Double = 1.0,
) -> WideColor {
  WideColor::new(ExtendedSrgb, r, g, b, alpha~)
}

///|
pub fn WideColor::from_rgba(c : Rgba) -> WideColor {
  WideColor::new(Srgb, c.r, c.g, c.b, alpha=c.a)
}

///|
pub fn WideColor::from_color(c : Color) -> WideColor {
  WideColor::from_rgba(c.to_rgba())
}

///|
#inline
fn wide_to_xyz_d65_v(w : WideColor) -> Vec3 {
  match w.space {
    Srgb | ExtendedSrgb =>
      lin_srgb_to_xyz_d65_v(
        srgb_to_linear_ext(w.c0),
        srgb_to_linear_ext(w.c1),
        srgb_to_linear_ext(w.c2),
      )
    LinearSrgb => lin_srgb_to_xyz_d65_v(w.c0, w.c1, w.c2)
    DisplayP3 =>
      lin_p3_to_xyz_d65_v(
        srgb_to_linear_ext(w.c0),
        srgb_to_linear_ext(w.c1),
        srgb_to_linear_ext(w.c2),
      )
    LinearDisplayP3 => lin_p3_to_xyz_d65_v(w.c0, w.c1, w.c2)
    A98Rgb =>
      lin_a98_to_xyz_d65_v(
        a98_to_linear(w.c0),
        a98_to_linear(w.c1),
        a98_to_linear(w.c2),
      )
    ProPhotoRgb => {
      let d50 = lin_prophoto_to_xyz_d50_v(
        prophoto_to_linear(w.c0),
        prophoto_to_linear(w.c1),
        prophoto_to_linear(w.c2),
      )
      xyz_d50_to_d65_v(d50.x, d50.y, d50.z)
    }
    Rec2020 =>
      lin_rec2020_to_xyz_d65_v(
        rec2020_to_linear(w.c0),
        rec2020_to_linear(w.c1),
        rec2020_to_linear(w.c2),
      )
    XyzD65 => { x: w.c0, y: w.c1, z: w.c2, }
    XyzD50 => xyz_d50_to_d65_v(w.c0, w.c1, w.c2)
  }
}

///|
/// Convert any `WideColor` into CIE XYZ-D65 `(x, y, z)` (Y in `[0, 1]` for SDR).
#inline
pub fn WideColor::to_xyz_d65(self : WideColor) -> (Double, Double, Double) {
  let v = wide_to_xyz_d65_v(self)
  (v.x, v.y, v.z)
}

///|
/// Convert a `WideColor` into `target` color space without clipping out-of-gamut values.
pub fn WideColor::to_space(self : WideColor, target : ColorSpace) -> WideColor {
  if self.space == target {
    return self
  }
  match (self.space, target) {
    (Srgb, ExtendedSrgb) | (ExtendedSrgb, Srgb) =>
      return { ..self, space: target, }
    _ => ()
  }
  let xyz = wide_to_xyz_d65_v(self)
  let x = xyz.x
  let y = xyz.y
  let z = xyz.z
  let out : Vec3 = match target {
    Srgb | ExtendedSrgb => {
      let lin = xyz_d65_to_lin_srgb_v(x, y, z)
      {
        x: linear_to_srgb_ext(lin.x),
        y: linear_to_srgb_ext(lin.y),
        z: linear_to_srgb_ext(lin.z),
      }
    }
    LinearSrgb => xyz_d65_to_lin_srgb_v(x, y, z)
    DisplayP3 => {
      let lin = xyz_d65_to_lin_p3_v(x, y, z)
      {
        x: linear_to_srgb_ext(lin.x),
        y: linear_to_srgb_ext(lin.y),
        z: linear_to_srgb_ext(lin.z),
      }
    }
    LinearDisplayP3 => xyz_d65_to_lin_p3_v(x, y, z)
    A98Rgb => {
      let lin = xyz_d65_to_lin_a98_v(x, y, z)
      {
        x: linear_to_a98(lin.x),
        y: linear_to_a98(lin.y),
        z: linear_to_a98(lin.z),
      }
    }
    ProPhotoRgb => {
      let d50 = xyz_d65_to_d50_v(x, y, z)
      let lin = xyz_d50_to_lin_prophoto_v(d50.x, d50.y, d50.z)
      {
        x: linear_to_prophoto(lin.x),
        y: linear_to_prophoto(lin.y),
        z: linear_to_prophoto(lin.z),
      }
    }
    Rec2020 => {
      let lin = xyz_d65_to_lin_rec2020_v(x, y, z)
      {
        x: linear_to_rec2020(lin.x),
        y: linear_to_rec2020(lin.y),
        z: linear_to_rec2020(lin.z),
      }
    }
    XyzD65 => xyz
    XyzD50 => xyz_d65_to_d50_v(x, y, z)
  }
  { space: target, c0: out.x, c1: out.y, c2: out.z, alpha: self.alpha, }
}

///|
/// True if all 3 channels lie within `[0.0, 1.0]` (with tolerance `eps`) in `self.space`.
pub fn WideColor::in_gamut(self : WideColor, eps~ : Double = 1.0e-5) -> Bool {
  match self.space {
    XyzD65 | XyzD50 | ExtendedSrgb => true
    _ =>
      self.c0 >= -eps &&
      self.c0 <= 1.0 + eps &&
      self.c1 >= -eps &&
      self.c1 <= 1.0 + eps &&
      self.c2 >= -eps &&
      self.c2 <= 1.0 + eps
  }
}

///|
/// Convert to clamped `[0.0, 1.0]` sRGB `Rgba`.
/// For perceptual gamut mapping instead of clipping, use `@ColorsBlend.to_gamut`.
pub fn WideColor::to_rgba_clipped(self : WideColor) -> Rgba {
  let s = self.to_space(Srgb)
  Rgba::new(s.c0, s.c1, s.c2, a=s.alpha)
}

///|
/// Convert to clamped packed `0xRRGGBBAA` `Color`.
pub fn WideColor::to_color_clipped(self : WideColor) -> Color {
  self.to_rgba_clipped().to_color()
}

///|
/// Convert to OKLab via XYZ-D65 (preserving wide-gamut coordinates!).
pub fn WideColor::to_oklab(self : WideColor) -> Oklab {
  let xyz = wide_to_xyz_d65_v(self)
  let x = xyz.x
  let y = xyz.y
  let z = xyz.z
  let l_ = @math.cbrt(
    0.8190224379967030 * x + 0.3619062600528904 * y - 0.1288737815209879 * z,
  )
  let m_ = @math.cbrt(
    0.0329836539323885 * x + 0.9292868615863434 * y + 0.0361446663506424 * z,
  )
  let s_ = @math.cbrt(
    0.0481771893596242 * x + 0.2642395317527308 * y + 0.6335478284694309 * z,
  )
  let l = 0.2104542683093140 * l_ +
    0.7936177747023054 * m_ -
    0.0040720430116193 * s_
  let a = 1.9779985324311684 * l_ -
    2.4285922420485799 * m_ +
    0.4505937096174110 * s_
  let b = 0.0259040424655478 * l_ +
    0.7827717124575296 * m_ -
    0.8086757549230774 * s_
  { l, a, b, alpha: self.alpha, }
}

///|
/// Construct a `WideColor` in `target` space from an `Oklab` color (unclamped).
pub fn WideColor::from_oklab(
  ok : Oklab,
  target~ : ColorSpace = Srgb,
) -> WideColor {
  let l_ = ok.l + 0.3963377773761749 * ok.a + 0.2158037573099136 * ok.b
  let m_ = ok.l - 0.1055613458156586 * ok.a - 0.0638541728258133 * ok.b
  let s_ = ok.l - 0.0894841775298119 * ok.a - 1.2914855480194092 * ok.b
  let l = l_ * l_ * l_
  let m = m_ * m_ * m_
  let s = s_ * s_ * s_
  let x = 1.2268798758459243 * l -
    0.5578149944602171 * m +
    0.2813910456659647 * s
  let y = -0.0405757452148008 * l +
    1.1122868032803170 * m -
    0.0717110580655164 * s
  let z = -0.0763729366746601 * l -
    0.4214933324022432 * m +
    1.5869240198367816 * s
  WideColor::new(XyzD65, x, y, z, alpha=ok.alpha).to_space(target)
}

///|
/// Convert to OKLCH via XYZ-D65 (preserving wide-gamut coordinates!).
pub fn WideColor::to_oklch(self : WideColor) -> Oklch {
  let ok = self.to_oklab()
  let c = (ok.a * ok.a + ok.b * ok.b).sqrt()
  let h = if c < COLOR_ACHROMATIC {
    0.0
  } else {
    wrap_deg(@math.atan2(ok.b, ok.a) * 180.0 / @math.PI)
  }
  { l: ok.l * 100.0, c, h, a: ok.alpha, }
}

///|
/// Construct a `WideColor` in `target` space from an `Oklch` color.
pub fn WideColor::from_oklch(
  ok : Oklch,
  target~ : ColorSpace = Srgb,
) -> WideColor {
  let l = ok.l / 100.0
  let c = ok.c.max(0.0)
  let rad = wrap_deg(ok.h) * @math.PI / 180.0
  WideColor::from_oklab(
    { l, a: c * @math.cos(rad), b: c * @math.sin(rad), alpha: ok.a, },
    target~,
  )
}

///|
/// Format as a CSS Color 4 `color(<space> c0 c1 c2 [/ alpha])` string.
pub fn WideColor::to_css(self : WideColor) -> String {
  let space_name = match self.space {
    Srgb | ExtendedSrgb => "srgb"
    LinearSrgb => "srgb-linear"
    DisplayP3 => "display-p3"
    LinearDisplayP3 => "display-p3-linear"
    A98Rgb => "a98-rgb"
    ProPhotoRgb => "prophoto-rgb"
    Rec2020 => "rec2020"
    XyzD65 => "xyz-d65"
    XyzD50 => "xyz-d50"
  }
  let r4 = fn(v : Double) -> Double { (v * 10000.0).round() / 10000.0 }
  let a = r4(self.alpha)
  if a >= 1.0 {
    "color(\{space_name} \{r4(self.c0)} \{r4(self.c1)} \{r4(self.c2)})"
  } else {
    "color(\{space_name} \{r4(self.c0)} \{r4(self.c1)} \{r4(self.c2)} / \{a})"
  }
}

// ============================================================================
// HWB, CMYK, CIE Lab, CIE LCH Conversions
// ============================================================================

///|
pub fn rgba_to_hwb(rgb : Rgba) -> Hwb {
  let hsv = rgba_to_hsv(rgb)
  let r = clamp01(rgb.r)
  let g = clamp01(rgb.g)
  let b = clamp01(rgb.b)
  let w = r.min(g).min(b) * 100.0
  let bl = (1.0 - r.max(g).max(b)) * 100.0
  { h: hsv.h, w, b: bl, a: clamp01(rgb.a), }
}

///|
pub fn hwb_to_rgba(hwb : Hwb) -> Rgba {
  let w = clamp01(hwb.w / 100.0)
  let bl = clamp01(hwb.b / 100.0)
  if w + bl >= 1.0 {
    let g = w / (w + bl)
    return Rgba::new(g, g, g, a=hwb.a)
  }
  let base = hsl_to_rgba({ h: hwb.h, s: 100.0, l: 50.0, a: 1.0, })
  let scale = 1.0 - w - bl
  Rgba::new(base.r * scale + w, base.g * scale + w, base.b * scale + w, a=hwb.a)
}

///|
pub fn rgba_to_cmyk(rgb : Rgba) -> Cmyk {
  let r = clamp01(rgb.r)
  let g = clamp01(rgb.g)
  let b = clamp01(rgb.b)
  let k = 1.0 - r.max(g).max(b)
  if k >= 1.0 - COLOR_EPS {
    return { c: 0.0, m: 0.0, y: 0.0, k: 1.0, a: clamp01(rgb.a), }
  }
  let denom = 1.0 - k
  {
    c: (1.0 - r - k) / denom,
    m: (1.0 - g - k) / denom,
    y: (1.0 - b - k) / denom,
    k,
    a: clamp01(rgb.a),
  }
}

///|
pub fn cmyk_to_rgba(cmyk : Cmyk) -> Rgba {
  let k = clamp01(cmyk.k)
  let inv = 1.0 - k
  Rgba::new(
    (1.0 - clamp01(cmyk.c)) * inv,
    (1.0 - clamp01(cmyk.m)) * inv,
    (1.0 - clamp01(cmyk.y)) * inv,
    a=cmyk.a,
  )
}

///|
/// Direct linear sRGB -> CIE Lab (D50) using pre-multiplied Bradford D65->D50 matrix
/// (saves a full 3x3 matrix multiply + WideColor struct round-trip per `to_lab()` call).
pub fn rgba_to_lab(rgb : Rgba) -> Lab {
  let r = srgb_to_linear_fast(clamp01(rgb.r))
  let g = srgb_to_linear_fast(clamp01(rgb.g))
  let b = srgb_to_linear_fast(clamp01(rgb.b))
  let x50 = 0.436065742824811 * r +
    0.3851514688337912 * g +
    0.14307845442264197 * b
  let y50 = 0.22249319175623702 * r +
    0.7168870538238823 * g +
    0.06061979053616537 * b
  let z50 = 0.013923904500943465 * r +
    0.09708128566574634 * g +
    0.7140993584005155 * b
  let xr = x50 / 0.96422
  let yr = y50
  let zr = z50 / 0.82521
  let eps = 216.0 / 24389.0
  let kappa = 24389.0 / 27.0
  let fx = if xr > eps { cbrt_fast_01(xr) } else { (kappa * xr + 16.0) / 116.0 }
  let fy = if yr > eps { cbrt_fast_01(yr) } else { (kappa * yr + 16.0) / 116.0 }
  let fz = if zr > eps { cbrt_fast_01(zr) } else { (kappa * zr + 16.0) / 116.0 }
  {
    l: 116.0 * fy - 16.0,
    a: 500.0 * (fx - fy),
    b: 200.0 * (fy - fz),
    alpha: clamp01(rgb.a),
  }
}

///|
pub fn lab_to_rgba(lab : Lab) -> Rgba {
  let fy = (lab.l + 16.0) / 116.0
  let fx = lab.a / 500.0 + fy
  let fz = fy - lab.b / 200.0
  let eps = 216.0 / 24389.0
  let kappa = 24389.0 / 27.0
  let xr = if fx * fx * fx > eps {
    fx * fx * fx
  } else {
    (116.0 * fx - 16.0) / kappa
  }
  let yr = if lab.l > kappa * eps {
    let t = (lab.l + 16.0) / 116.0
    t * t * t
  } else {
    lab.l / kappa
  }
  let zr = if fz * fz * fz > eps {
    fz * fz * fz
  } else {
    (116.0 * fz - 16.0) / kappa
  }
  let x50 = xr * 0.96422
  let y50 = yr * 1.0
  let z50 = zr * 0.82521
  let d65 = xyz_d50_to_d65_v(x50, y50, z50)
  let lin = xyz_d65_to_lin_srgb_v(d65.x, d65.y, d65.z)
  Rgba::new(
    linear_to_srgb_ext(lin.x),
    linear_to_srgb_ext(lin.y),
    linear_to_srgb_ext(lin.z),
    a=clamp01(lab.alpha),
  )
}

///|
pub fn rgba_to_lch(rgb : Rgba) -> Lch {
  let lab = rgba_to_lab(rgb)
  let c = (lab.a * lab.a + lab.b * lab.b).sqrt()
  let h = if c < COLOR_ACHROMATIC {
    0.0
  } else {
    wrap_deg(@math.atan2(lab.b, lab.a) * 180.0 / @math.PI)
  }
  { l: lab.l, c, h, alpha: lab.alpha, }
}

///|
pub fn lch_to_rgba(lch : Lch) -> Rgba {
  let c = lch.c.max(0.0)
  let rad = wrap_deg(lch.h) * @math.PI / 180.0
  lab_to_rgba({
    l: lch.l,
    a: c * @math.cos(rad),
    b: c * @math.sin(rad),
    alpha: lch.alpha,
  })
}

///|
pub fn Rgba::to_hwb(self : Rgba) -> Hwb {
  rgba_to_hwb(self)
}

///|
pub fn Rgba::to_cmyk(self : Rgba) -> Cmyk {
  rgba_to_cmyk(self)
}

///|
pub fn Rgba::to_lab(self : Rgba) -> Lab {
  rgba_to_lab(self)
}

///|
pub fn Rgba::to_lch(self : Rgba) -> Lch {
  rgba_to_lch(self)
}

///|
pub fn Hwb::to_rgba(self : Hwb) -> Rgba {
  hwb_to_rgba(self)
}

///|
pub fn Cmyk::to_rgba(self : Cmyk) -> Rgba {
  cmyk_to_rgba(self)
}

///|
pub fn Lab::to_rgba(self : Lab) -> Rgba {
  lab_to_rgba(self)
}

///|
pub fn Lch::to_rgba(self : Lch) -> Rgba {
  lch_to_rgba(self)
}
