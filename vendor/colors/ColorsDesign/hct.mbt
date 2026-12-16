///| Material 3 CAM16 Color Appearance Model and HCT (Hue, Chroma, Tone) solver.
///
/// Ported from Google `material-color-utilities` (Apache-2.0):
/// - `ViewingConditions`: CAM16 viewing environment parameters (default sRGB D65)
/// - `Cam16`: full CAM16 forward & inverse model + CAM16-UCS (`jstar`, `astar`, `bstar`, `distance`)
/// - `Hct`: perceptually accurate Hue (CAM16), Chroma (CAM16), Tone (CIE L*)
/// - `TonalPalette`: Material 3 tonal palette generator with guaranteed contrast by tone delta

///|
#valtype
priv struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
#valtype
priv struct SolvedJ {
  ok : Bool
  r : Double
  g : Double
  b : Double
  j : Double
}

///|
/// CAM16 viewing conditions (default corresponds to standard sRGB D65 viewing).
#unsafe_cycle_free
#derive(Eq, Debug)
pub struct ViewingConditions {
  n : Double
  aw : Double
  nbb : Double
  ncb : Double
  c : Double
  nc : Double
  rgb_d : (Double, Double, Double)
  fl : Double
  fl_root : Double
  z : Double
}

///|
/// CIE L* from relative luminance Y (`0..100`).
pub fn lstar_from_y(y : Double) -> Double {
  let y_norm = y / 100.0
  let e = 216.0 / 24389.0
  let fy = if y_norm <= e {
    (24389.0 / 27.0 * y_norm + 16.0) / 116.0
  } else {
    @math.cbrt(y_norm)
  }
  116.0 * fy - 16.0
}

///|
/// Relative luminance Y (`0..100`) from CIE L* (`0..100`).
pub fn y_from_lstar(lstar : Double) -> Double {
  let fy = (lstar + 16.0) / 116.0
  let delta = 6.0 / 29.0
  let y = if fy > delta {
    fy * fy * fy
  } else {
    (fy - 16.0 / 116.0) * 3.0 * delta * delta
  }
  y * 100.0
}

///|
fn sanitize_deg(deg : Double) -> Double {
  let m = deg - (deg / 360.0).floor() * 360.0
  if m < 0.0 {
    m + 360.0
  } else if m >= 360.0 {
    0.0
  } else {
    m
  }
}

///|
/// Cached standard sRGB D65 CAM16 viewing conditions (allocated once, zero per-call cost).
let default_viewing_conditions : ViewingConditions = ViewingConditions::make(
  white_point=(95.047, 100.0, 108.883),
  adapting_luminance=200.0 / @math.PI * y_from_lstar(50.0) / 100.0,
  background_lstar=50.0,
  surround=2.0,
  discounting_illuminant=false,
)

///|
/// Return standard sRGB D65 CAM16 viewing conditions (matching Material 3 defaults).
pub fn ViewingConditions::default() -> ViewingConditions {
  default_viewing_conditions
}

///|
pub fn ViewingConditions::make(
  white_point~ : (Double, Double, Double),
  adapting_luminance~ : Double,
  background_lstar~ : Double,
  surround~ : Double,
  discounting_illuminant~ : Bool,
) -> ViewingConditions {
  let (wx, wy, wz) = white_point
  let r_w = 0.401288 * wx + 0.650173 * wy - 0.051461 * wz
  let g_w = -0.250268 * wx + 1.204414 * wy + 0.045854 * wz
  let b_w = -0.002079 * wx + 0.048952 * wy + 0.953127 * wz
  let f = 0.8 + surround / 10.0
  let c = if f >= 0.9 {
    0.59 + (0.69 - 0.59) * ((f - 0.9) * 10.0)
  } else {
    0.525 + (0.59 - 0.525) * ((f - 0.8) * 10.0)
  }
  let mut d = if discounting_illuminant {
    1.0
  } else {
    f * (1.0 - 1.0 / 3.6 * @math.exp((-adapting_luminance - 42.0) / 92.0))
  }
  d = d.max(0.0).min(1.0)
  let nc = f
  let rgb_d = (
    d * (100.0 / r_w) + 1.0 - d,
    d * (100.0 / g_w) + 1.0 - d,
    d * (100.0 / b_w) + 1.0 - d,
  )
  let k = 1.0 / (5.0 * adapting_luminance + 1.0)
  let k4 = k * k * k * k
  let k4f = 1.0 - k4
  let fl = k4 * adapting_luminance +
    0.1 * k4f * k4f * @math.cbrt(5.0 * adapting_luminance)
  let n = y_from_lstar(background_lstar) / wy
  let z = 1.48 + n.sqrt()
  let nbb = 0.725 / @math.pow(n, 0.2)
  let ncb = nbb
  let rgb_af0 = @math.pow(fl * rgb_d.0 * r_w / 100.0, 0.42)
  let rgb_af1 = @math.pow(fl * rgb_d.1 * g_w / 100.0, 0.42)
  let rgb_af2 = @math.pow(fl * rgb_d.2 * b_w / 100.0, 0.42)
  let rgb_a0 = 400.0 * rgb_af0 / (rgb_af0 + 27.13)
  let rgb_a1 = 400.0 * rgb_af1 / (rgb_af1 + 27.13)
  let rgb_a2 = 400.0 * rgb_af2 / (rgb_af2 + 27.13)
  let aw = (2.0 * rgb_a0 + rgb_a1 + 0.05 * rgb_a2) * nbb
  { n, aw, nbb, ncb, c, nc, rgb_d, fl, fl_root: @math.pow(fl, 0.25), z, }
}

///|
/// CAM16 color appearance attributes + CAM16-UCS (`jstar`, `astar`, `bstar`).
#derive(Eq, Debug)
pub(all) struct Cam16 {
  hue : Double
  chroma : Double
  j : Double
  q : Double
  m : Double
  s : Double
  jstar : Double
  astar : Double
  bstar : Double
}

///|
#inline
fn srgb_to_xyz100(c : @Colors.Rgba) -> Vec3 {
  let r = @Colors.srgb_to_linear(c.r.max(0.0).min(1.0)) * 100.0
  let g = @Colors.srgb_to_linear(c.g.max(0.0).min(1.0)) * 100.0
  let b = @Colors.srgb_to_linear(c.b.max(0.0).min(1.0)) * 100.0
  let x = 0.41233895 * r + 0.35762064 * g + 0.18051042 * b
  let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
  let z = 0.01932141 * r + 0.11916382 * g + 0.95034478 * b
  { x, y, z, }
}

///|
#inline
fn xyz100_to_lin_srgb(x : Double, y : Double, z : Double) -> Vec3 {
  let r = (
      3.2413774792388685 * x - 1.5376652402851851 * y - 0.49885366846268053 * z
    ) /
    100.0
  let g = (
      -0.9691452513005321 * x + 1.8758853451067872 * y + 0.04156585616912061 * z
    ) /
    100.0
  let b = (
      0.05562093689691305 * x - 0.20395524564742123 * y + 1.0571799111220335 * z
    ) /
    100.0
  { x: r, y: g, z: b, }
}

///|
/// Convert CIE XYZ (`0..100` scale) to `Cam16` under `vc`.
pub fn Cam16::from_xyz(
  x : Double,
  y : Double,
  z : Double,
  vc~ : ViewingConditions = ViewingConditions::default(),
) -> Cam16 {
  let r_t = 0.401288 * x + 0.650173 * y - 0.051461 * z
  let g_t = -0.250268 * x + 1.204414 * y + 0.045854 * z
  let b_t = -0.002079 * x + 0.048952 * y + 0.953127 * z
  let r_d = vc.rgb_d.0 * r_t
  let g_d = vc.rgb_d.1 * g_t
  let b_d = vc.rgb_d.2 * b_t
  let sign_d = fn(v : Double) -> Double { if v < 0.0 { -1.0 } else { 1.0 } }
  let r_af = @math.pow(vc.fl * r_d.abs() / 100.0, 0.42)
  let g_af = @math.pow(vc.fl * g_d.abs() / 100.0, 0.42)
  let b_af = @math.pow(vc.fl * b_d.abs() / 100.0, 0.42)
  let r_a = sign_d(r_d) * 400.0 * r_af / (r_af + 27.13)
  let g_a = sign_d(g_d) * 400.0 * g_af / (g_af + 27.13)
  let b_a = sign_d(b_d) * 400.0 * b_af / (b_af + 27.13)
  let a = (11.0 * r_a + -12.0 * g_a + b_a) / 11.0
  let b = (r_a + g_a - 2.0 * b_a) / 9.0
  let u = (20.0 * r_a + 20.0 * g_a + 21.0 * b_a) / 20.0
  let p2 = (40.0 * r_a + 20.0 * g_a + b_a) / 20.0
  let atan2_deg = @math.atan2(b, a) * 180.0 / @math.PI
  let hue = sanitize_deg(atan2_deg)
  let hue_rad = hue * @math.PI / 180.0
  let ac = p2 * vc.nbb
  let j = 100.0 * @math.pow(ac / vc.aw, vc.c * vc.z)
  let q = 4.0 / vc.c * (j / 100.0).sqrt() * (vc.aw + 4.0) * vc.fl_root
  let hue_prime = if hue < 20.14 { hue + 360.0 } else { hue }
  let e_hue = 0.25 * (@math.cos(hue_prime * @math.PI / 180.0 + 2.0) + 3.8)
  let p1 = 50000.0 / 13.0 * e_hue * vc.nc * vc.ncb
  let t = p1 * (a * a + b * b).sqrt() / (u + 0.305)
  let alpha = @math.pow(t, 0.9) * @math.pow(1.64 - @math.pow(0.29, vc.n), 0.73)
  let c = alpha * (j / 100.0).sqrt()
  let m = c * vc.fl_root
  let s = 50.0 * (alpha * vc.c / (vc.aw + 4.0)).sqrt()
  let jstar = (1.0 + 100.0 * 0.007) * j / (1.0 + 0.007 * j)
  let mstar = 1.0 / 0.0228 * @math.ln(1.0 + 0.0228 * m)
  let astar = mstar * @math.cos(hue_rad)
  let bstar = mstar * @math.sin(hue_rad)
  { hue, chroma: c, j, q, m, s, jstar, astar, bstar, }
}

///|
pub fn Cam16::from_rgba(
  c : @Colors.Rgba,
  vc~ : ViewingConditions = ViewingConditions::default(),
) -> Cam16 {
  let xyz = srgb_to_xyz100(c)
  Cam16::from_xyz(xyz.x, xyz.y, xyz.z, vc~)
}

///|
pub fn Cam16::from_color(
  c : @Colors.Color,
  vc~ : ViewingConditions = ViewingConditions::default(),
) -> Cam16 {
  Cam16::from_rgba(c.to_rgba(), vc~)
}

///|
/// Inverse CAM16: `(J, C, h)` -> CIE XYZ (`0..100` scale).
pub fn cam16_jch_to_xyz(
  j : Double,
  c : Double,
  h : Double,
  vc~ : ViewingConditions = ViewingConditions::default(),
) -> (Double, Double, Double) {
  let alpha = if c == 0.0 || j == 0.0 { 0.0 } else { c / (j / 100.0).sqrt() }
  let t = @math.pow(
    alpha / @math.pow(1.64 - @math.pow(0.29, vc.n), 0.73),
    1.0 / 0.9,
  )
  let h_rad = sanitize_deg(h) * @math.PI / 180.0
  let e_hue = 0.25 * (@math.cos(h_rad + 2.0) + 3.8)
  let ac = vc.aw * @math.pow(j / 100.0, 1.0 / vc.c / vc.z)
  let p1 = e_hue * (50000.0 / 13.0) * vc.nc * vc.ncb
  let p2 = ac / vc.nbb
  let h_sin = @math.sin(h_rad)
  let h_cos = @math.cos(h_rad)
  let gamma = 23.0 *
    (p2 + 0.305) *
    t /
    (23.0 * p1 + 11.0 * t * h_cos + 108.0 * t * h_sin)
  let a = gamma * h_cos
  let b = gamma * h_sin
  let r_a = (460.0 * p2 + 451.0 * a + 288.0 * b) / 1403.0
  let g_a = (460.0 * p2 - 891.0 * a - 261.0 * b) / 1403.0
  let b_a = (460.0 * p2 - 220.0 * a - 6300.0 * b) / 1403.0
  let inv_resp = fn(v : Double) -> Double {
    let base = (27.13 * v.abs() / (400.0 - v.abs())).max(0.0)
    let sign = if v < 0.0 { -1.0 } else { 1.0 }
    sign * (100.0 / vc.fl) * @math.pow(base, 1.0 / 0.42)
  }
  let r_f = inv_resp(r_a) / vc.rgb_d.0
  let g_f = inv_resp(g_a) / vc.rgb_d.1
  let b_f = inv_resp(b_a) / vc.rgb_d.2
  let x = 1.86206786 * r_f - 1.01125463 * g_f + 0.14918677 * b_f
  let y = 0.38752654 * r_f + 0.62144744 * g_f - 0.00897398 * b_f
  let z = -0.01584150 * r_f - 0.03412294 * g_f + 1.04996444 * b_f
  (x, y, z)
}

///|
/// Perceptual distance between two CAM16 colors in CAM16-UCS.
pub fn Cam16::distance(self : Cam16, other : Cam16) -> Double {
  let dj = self.jstar - other.jstar
  let da = self.astar - other.astar
  let db = self.bstar - other.bstar
  let de = (dj * dj + da * da + db * db).sqrt()
  1.41 * @math.pow(de, 0.63)
}

// ============================================================================
// Material 3 HCT (Hue, Chroma, Tone) & Solver
// ============================================================================

///|
/// Material 3 HCT color (`hue` in `[0, 360)`, `chroma` >= 0, `tone` in `[0, 100]`).
#valtype
#derive(Eq, Debug)
pub(all) struct Hct {
  hue : Double
  chroma : Double
  tone : Double
}

///|
pub fn Hct::new(hue : Double, chroma : Double, tone : Double) -> Hct {
  {
    hue: sanitize_deg(hue),
    chroma: chroma.max(0.0),
    tone: tone.max(0.0).min(100.0),
  }
}

///|
/// Convert sRGB `Rgba` to Material 3 `Hct`.
pub fn Hct::from_rgba(c : @Colors.Rgba) -> Hct {
  let xyz = srgb_to_xyz100(c)
  let cam = Cam16::from_xyz(xyz.x, xyz.y, xyz.z)
  { hue: cam.hue, chroma: cam.chroma, tone: lstar_from_y(xyz.y), }
}

///|
pub fn Hct::from_color(c : @Colors.Color) -> Hct {
  Hct::from_rgba(c.to_rgba())
}

///|
#inline
fn inv_resp(v : Double, inv_fl100 : Double) -> Double {
  let av = v.abs()
  let base = (27.13 * av / (400.0 - av)).max(0.0)
  let sign = if v < 0.0 { -1.0 } else { 1.0 }
  sign * inv_fl100 * @math.pow(base, 1.0 / 0.42)
}

///|
/// Fast inverse CAM16 cone responses with precomputed hue trig & `vc_alpha_scale`.
#inline
fn cam16_jch_to_rgb_f_precomputed(
  j : Double,
  c : Double,
  h_sin : Double,
  h_cos : Double,
  p1 : Double,
  inv_alpha_scale : Double,
  inv_cz : Double,
  inv_fl100 : Double,
  vc : ViewingConditions,
) -> Vec3 {
  let alpha = if c == 0.0 || j == 0.0 { 0.0 } else { c / (j * 0.01).sqrt() }
  let t = @math.pow(alpha * inv_alpha_scale, 1.0 / 0.9)
  let ac = vc.aw * @math.pow(j * 0.01, inv_cz)
  let p2 = ac / vc.nbb
  let gamma = 23.0 *
    (p2 + 0.305) *
    t /
    (23.0 * p1 + 11.0 * t * h_cos + 108.0 * t * h_sin)
  let a = gamma * h_cos
  let b = gamma * h_sin
  let r_a = (460.0 * p2 + 451.0 * a + 288.0 * b) / 1403.0
  let g_a = (460.0 * p2 - 891.0 * a - 261.0 * b) / 1403.0
  let b_a = (460.0 * p2 - 220.0 * a - 6300.0 * b) / 1403.0
  let r_f = inv_resp(r_a, inv_fl100) / vc.rgb_d.0
  let g_f = inv_resp(g_a, inv_fl100) / vc.rgb_d.1
  let b_f = inv_resp(b_a, inv_fl100) / vc.rgb_d.2
  { x: r_f, y: g_f, z: b_f, }
}

///|
/// Solve `(hue, chroma, tone)` -> `(r, g, b, solved_j)` using warm-started
/// safeguarded secant interpolation on `y(J)` (~3 iterations with warm start).
fn solve_lin_srgb_for_j(
  chroma : Double,
  target_y : Double,
  j_guess : Double,
  h_sin : Double,
  h_cos : Double,
  p1 : Double,
  inv_alpha_scale : Double,
  inv_cz : Double,
  inv_fl100 : Double,
  vc : ViewingConditions,
) -> SolvedJ {
  let mut lo = 0.0
  let mut hi = 100.0
  let mut y_lo = 0.0
  let mut y_hi = 100.0
  let mut solved = false
  let mut best_r = 0.0
  let mut best_g = 0.0
  let mut best_b = 0.0
  let mut best_j = 0.0
  for iter in 0..<12 {
    let mid = if iter == 0 && j_guess > 0.5 && j_guess < 99.5 {
      j_guess
    } else if iter % 4 != 3 && y_hi - y_lo > 1.0e-6 {
      let sec = lo + (target_y - y_lo) * (hi - lo) / (y_hi - y_lo)
      let margin = (hi - lo) * 0.1
      if sec > lo + margin && sec < hi - margin {
        sec
      } else {
        (lo + hi) * 0.5
      }
    } else {
      (lo + hi) * 0.5
    }
    let f = cam16_jch_to_rgb_f_precomputed(
      mid, chroma, h_sin, h_cos, p1, inv_alpha_scale, inv_cz, inv_fl100, vc,
    )
    let y = 0.38752654 * f.x + 0.62144744 * f.y - 0.00897398 * f.z
    if (y - target_y).abs() < 0.015 {
      let x = 1.86206786 * f.x - 1.01125463 * f.y + 0.14918677 * f.z
      let z = -0.01584150 * f.x - 0.03412294 * f.y + 1.04996444 * f.z
      let lin = xyz100_to_lin_srgb(x, y, z)
      let eps = 1.0e-4
      if lin.x >= -eps &&
        lin.x <= 1.0 + eps &&
        lin.y >= -eps &&
        lin.y <= 1.0 + eps &&
        lin.z >= -eps &&
        lin.z <= 1.0 + eps {
        solved = true
        best_r = lin.x.max(0.0).min(1.0)
        best_g = lin.y.max(0.0).min(1.0)
        best_b = lin.z.max(0.0).min(1.0)
        best_j = mid
      }
      break
    }
    if y < target_y {
      lo = mid
      y_lo = y
    } else {
      hi = mid
      y_hi = y
    }
  }
  { ok: solved, r: best_r, g: best_g, b: best_b, j: best_j, }
}

///|
/// Solve Material 3 `Hct` into the closest in-gamut sRGB `Rgba` with exact `tone`
/// and `hue`, and maximum achievable chroma `<= self.chroma`.
pub fn Hct::to_rgba(self : Hct) -> @Colors.Rgba {
  let tone = self.tone.max(0.0).min(100.0)
  if tone <= 0.0001 {
    return @Colors.Rgba::black()
  }
  if tone >= 99.9999 {
    return @Colors.Rgba::white()
  }
  let target_y = y_from_lstar(tone)
  let vc = default_viewing_conditions
  let chroma = self.chroma.max(0.0)
  if chroma < 0.0001 {
    let g = @Colors.linear_to_srgb((target_y / 100.0).max(0.0).min(1.0))
    return @Colors.Rgba::new(g, g, g)
  }
  let h_rad = sanitize_deg(self.hue) * @math.PI / 180.0
  let h_sin = @math.sin(h_rad)
  let h_cos = @math.cos(h_rad)
  let e_hue = 0.25 * (@math.cos(h_rad + 2.0) + 3.8)
  let p1 = e_hue * (50000.0 / 13.0) * vc.nc * vc.ncb
  let inv_alpha_scale = 1.0 / @math.pow(1.64 - @math.pow(0.29, vc.n), 0.73)
  let inv_cz = 1.0 / (vc.c * vc.z)
  let inv_fl100 = 100.0 / vc.fl
  // Fast path: requested chroma is already in gamut (warm-started at J ≈ tone).
  let fast = solve_lin_srgb_for_j(
    chroma, target_y, tone, h_sin, h_cos, p1, inv_alpha_scale, inv_cz, inv_fl100,
    vc,
  )
  if fast.ok {
    return @Colors.Rgba::new(
      @Colors.linear_to_srgb(fast.r),
      @Colors.linear_to_srgb(fast.g),
      @Colors.linear_to_srgb(fast.b),
    )
  }
  // Binary search maximum achievable chroma in [0, chroma] with warm-started J.
  let mut lo = 0.0
  let mut hi = chroma
  let mut j_guess = tone
  let gray_lin = (target_y / 100.0).max(0.0).min(1.0)
  let mut best_r = gray_lin
  let mut best_g = gray_lin
  let mut best_b = gray_lin
  for _ in 0..<12 {
    let mid = (lo + hi) * 0.5
    let sol = solve_lin_srgb_for_j(
      mid, target_y, j_guess, h_sin, h_cos, p1, inv_alpha_scale, inv_cz, inv_fl100,
      vc,
    )
    if sol.ok {
      best_r = sol.r
      best_g = sol.g
      best_b = sol.b
      j_guess = sol.j
      lo = mid
    } else {
      hi = mid
    }
  }
  @Colors.Rgba::new(
    @Colors.linear_to_srgb(best_r),
    @Colors.linear_to_srgb(best_g),
    @Colors.linear_to_srgb(best_b),
  )
}

///|
pub fn Hct::to_color(self : Hct) -> @Colors.Color {
  self.to_rgba().to_color()
}

///|
/// Material 3 `TonalPalette`: fixed `(hue, chroma)` generating any tone `0..100`.
#valtype
#derive(Eq, Debug)
pub struct TonalPalette {
  hue : Double
  chroma : Double
}

///|
pub fn TonalPalette::from_hue_and_chroma(
  hue : Double,
  chroma : Double,
) -> TonalPalette {
  { hue: sanitize_deg(hue), chroma: chroma.max(0.0), }
}

///|
pub fn TonalPalette::from_color(c : @Colors.Color) -> TonalPalette {
  let hct = Hct::from_color(c)
  { hue: hct.hue, chroma: hct.chroma, }
}

///|
/// Material 3 tone lookup (`0` = black, `100` = white; `|t1 - t2| >= 40` guarantees WCAG AA >= 3.0, `>= 50` guarantees AA >= 4.5).
pub fn TonalPalette::tone(self : TonalPalette, tone : Double) -> @Colors.Color {
  Hct::new(self.hue, self.chroma, tone).to_color()
}
