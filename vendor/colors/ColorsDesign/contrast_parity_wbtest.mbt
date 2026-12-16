///|
/// Whitebox parity tests for the contrast solvers: cached background
/// luminance, memoized bisection candidates, 8-bit APCA lookups and derived
/// WCAG levels are compared against verbatim copies of the previous
/// implementations (`ref_*`).

///|
fn parity_bits(a : Double, b : Double) -> Bool {
  a.reinterpret_as_uint64() == b.reinterpret_as_uint64() ||
  (a.is_nan() && b.is_nan())
}

///|
fn parity_colors() -> Array[@Colors.Rgba] {
  let out : Array[@Colors.Rgba] = []
  for i in 0..<160 {
    let u = i.reinterpret_as_uint() * 2654435761U
    let c = @Colors.Color::from_packed(
      u | (if i % 7 == 0 { 0x80U } else { 0xFFU }),
    )
    out.push(c.to_rgba())
  }
  // Off-grid (non 8-bit) channels, out-of-range values and translucency.
  for i in 0..<40 {
    let t = i.to_double() / 39.0
    out.push(@Colors.Rgba::new(t * 0.731, 1.0 - t * 0.377, t * t, a=1.0))
    out.push(@Colors.Rgba::new(t - 0.1, t * 1.2, 0.5, a=0.25 + t * 0.5))
  }
  out.push(@Colors.Rgba::white())
  out.push(@Colors.Rgba::black())
  out.push(@Colors.Rgba::new(0.07, 0.07, 0.09))
  out
}

///|
/// WCAG 2.1 contrast ratio in `[1.0, 21.0]`.
fn ref_wcag_contrast(fg : @Colors.Rgba, bg : @Colors.Rgba) -> Double {
  let over = if fg.a < 1.0 { @ColorsBlend.alpha_over(fg, bg) } else { fg }
  let l1 = relative_luminance(over)
  let l2 = relative_luminance(bg)
  let (hi, lo) = if l1 >= l2 { (l1, l2) } else { (l2, l1) }
  (hi + 0.05) / (lo + 0.05)
}

///|
/// Classify WCAG 2.1 conformance level for normal text (`AA >= 4.5`, `AAA >= 7.0`, `AaLarge >= 3.0`).
fn ref_wcag_level(fg : @Colors.Rgba, bg : @Colors.Rgba) -> WcagLevel {
  let r = ref_wcag_contrast(fg, bg)
  if r >= 7.0 {
    Aaa
  } else if r >= 4.5 {
    Aa
  } else if r >= 3.0 {
    AaLarge
  } else {
    Fail
  }
}

///|
/// APCA-W3 (0.0.98G-4g) perceptual lightness contrast `Lc` in `[-108, +106]`.
/// Positive `Lc` = dark text on light background; negative `Lc` = light text on dark background.
fn ref_contrast_apca(text~ : @Colors.Rgba, bg~ : @Colors.Rgba) -> Double {
  let fg = if text.a < 1.0 { @ColorsBlend.alpha_over(text, bg) } else { text }
  let apca_y = fn(c : @Colors.Rgba) -> Double {
    let r = @math.pow(c.r.max(0.0).min(1.0), 2.4)
    let g = @math.pow(c.g.max(0.0).min(1.0), 2.4)
    let b = @math.pow(c.b.max(0.0).min(1.0), 2.4)
    let y = 0.2126729 * r + 0.7151522 * g + 0.0721750 * b
    if y < 0.022 {
      y + @math.pow(0.022 - y, 1.414)
    } else {
      y
    }
  }
  let yt = apca_y(fg)
  let yb = apca_y(bg)
  if (yb - yt).abs() < 0.0005 {
    return 0.0
  }
  let sapc = if yb > yt {
    (@math.pow(yb, 0.56) - @math.pow(yt, 0.57)) * 1.14
  } else {
    (@math.pow(yb, 0.65) - @math.pow(yt, 0.62)) * 1.14
  }
  if sapc.abs() < 0.1 {
    0.0
  } else if sapc > 0.0 {
    (sapc - 0.027) * 100.0
  } else {
    (sapc + 0.027) * 100.0
  }
}

///|
/// Adjust `fg` lightness in OKLCH (preserving hue & chroma as much as possible)
/// until WCAG 2.1 contrast against `bg` reaches at least `min_ratio` (default `4.5`).
fn ref_ensure_contrast(
  fg : @Colors.Rgba,
  bg : @Colors.Rgba,
  min_ratio~ : Double = 4.5,
) -> @Colors.Rgba {
  if ref_wcag_contrast(fg, bg) >= min_ratio {
    return fg
  }
  let ok = fg.to_oklch()
  let bg_lum = relative_luminance(bg)
  // Search toward dark (L=0) on light bg, or toward light (L=100) on dark bg.
  let go_darker = bg_lum > 0.179
  let mut lo = if go_darker { 0.0 } else { ok.l }
  let mut hi = if go_darker { ok.l } else { 100.0 }
  let mut best = if go_darker {
    @Colors.Rgba::black().with_alpha(fg.a)
  } else {
    @Colors.Rgba::white().with_alpha(fg.a)
  }
  for _ in 0..<20 {
    let mid = (lo + hi) * 0.5
    let cand = @ColorsBlend.to_srgb_gamut(
      @Colors.WideColor::from_oklch({ ..ok, l: mid, }),
    )
    if ref_wcag_contrast(cand, bg) >= min_ratio {
      best = cand
      if go_darker {
        lo = mid
      } else {
        hi = mid
      }
    } else if go_darker {
      hi = mid
    } else {
      lo = mid
    }
  }
  best
}

// ============================================================================
// Color Vision Deficiency (CVD) Simulation (Viénot 1999 / Linear sRGB matrices)
// ============================================================================

///|
/// Solve an OKLCH lightness `L` (with sRGB gamut mapping) so that the resulting
/// color achieves `target_ratio` WCAG contrast against `background`, preserving
/// the seed's hue and chroma as closely as possible.
///
/// When `prefer_darker` is omitted, the solver automatically moves darker on
/// light backgrounds (`bg_lum >= 0.1791287847`) and lighter on dark backgrounds.
fn ref_solve_for_contrast(
  seed : @Colors.Rgba,
  background : @Colors.Rgba,
  target_ratio : Double,
  prefer_darker? : Bool,
) -> @Colors.Rgba {
  let target = if target_ratio < 1.0 { 1.0 } else { target_ratio }
  let ok = seed.to_oklch()
  let bg_lum = relative_luminance(background)
  let go_darker = match prefer_darker {
    Some(d) => d
    None => bg_lum >= 0.1791287847477921
  }
  let bg_ok = background.to_oklch()
  // Chroma gently tapers at extreme lightnesses so very light/dark steps stay clean.
  let eval = fn(l : Double) -> (@Colors.Rgba, Double) {
    let dist_edge = if l < 50.0 { l / 50.0 } else { (100.0 - l) / 50.0 }
    let taper = if dist_edge < 0.25 {
      0.30 + 0.70 * (dist_edge / 0.25)
    } else {
      1.0
    }
    let candidate = @ColorsBlend.to_srgb_gamut(
      @Colors.WideColor::from_oklch({ l, c: ok.c * taper, h: ok.h, a: 1.0, }),
    )
    let ratio = ref_wcag_contrast(candidate, background)
    (candidate, ratio)
  }
  // Search interval [l_near_bg, l_far_from_bg]
  let mut lo = bg_ok.l
  let mut hi = if go_darker { 0.0 } else { 100.0 }
  let (far_c, far_r) = eval(hi)
  if far_r <= target {
    return far_c
  }
  let mut best_c = far_c
  let mut best_err = (far_r - target).abs()
  for _ in 0..<18 {
    let mid = 0.5 * (lo + hi)
    let (c, r) = eval(mid)
    let err = (r - target).abs()
    if err < best_err ||
      (r >= target && ref_wcag_contrast(best_c, background) < target) {
      best_c = c
      best_err = err
    }
    if r < target {
      lo = mid
    } else {
      hi = mid
    }
  }
  // Prefer the upper side (`hi`) when `best_c` is slightly below target by rounding.
  if ref_wcag_contrast(best_c, background) < target {
    let (hi_c, hi_r) = eval(hi)
    if hi_r >= target {
      return hi_c
    }
  }
  best_c
}

///|
/// Generate a Stripe-style perceptually uniform, WCAG-contrast-targeted scale
/// from `seed` against `background`.
fn ref_generate_accessible_scale(
  seed : @Colors.Rgba,
  background : @Colors.Rgba,
  targets? : Array[(String, Double)],
  name~ : String = "scale",
) -> AccessibleScale {
  let pairs = match targets {
    Some(t) => t
    None => default_accessible_targets()
  }
  let steps : Array[AccessibleScaleStep] = []
  for pair in pairs {
    let (step_name, target_contrast) = pair
    let solved = ref_solve_for_contrast(seed, background, target_contrast)
    let col = solved.to_color()
    let solved_rgba = col.to_rgba()
    let ok = solved_rgba.to_oklch()
    let lab = solved_rgba.to_lab()
    let wcag = ref_wcag_contrast(solved_rgba, background)
    let apca = ref_contrast_apca(text=solved_rgba, bg=background)
    let level = ref_wcag_level(solved_rgba, background)
    steps.push({
      name: step_name,
      target_contrast,
      color: col,
      oklch_l: ok.l,
      oklch_c: ok.c,
      oklch_h: ok.h,
      lab_l: lab.l,
      wcag_vs_bg: wcag,
      apca_vs_bg: apca,
      level,
    })
  }
  { name, seed: seed.to_color(), background: background.to_color(), steps, }
}

///|
fn ref_ensure_or_keep(
  fg : @Colors.Color,
  bg : @Colors.Color,
  min_ratio : Double,
  enforce : Bool,
) -> @Colors.Color {
  if !enforce {
    return fg
  }
  let fg_rgba = fg.to_rgba()
  let bg_rgba = bg.to_rgba()
  if ref_wcag_contrast(fg_rgba, bg_rgba) >= min_ratio {
    return fg
  }
  // The bisection can settle a hair below the floor and 8-bit quantization
  // (`to_color`) can shave a little more, so verify the quantized color and
  // aim progressively higher.
  for bump in [0.0, 0.02, 0.06, 0.15, 0.3] {
    let solved = ref_solve_for_contrast(fg_rgba, bg_rgba, min_ratio + bump).to_color()
    if ref_wcag_contrast(solved.to_rgba(), bg_rgba) >= min_ratio {
      return solved
    }
  }
  ref_ensure_contrast(fg_rgba, bg_rgba, min_ratio=min_ratio + 0.05).to_color()
}

///|
fn ref_make_audit(
  pair : String,
  fg : @Colors.Color,
  bg : @Colors.Color,
  required : Double,
) -> ContrastAuditEntry {
  let fg_rgba = fg.to_rgba()
  let bg_rgba = bg.to_rgba()
  let wcag = ref_wcag_contrast(fg_rgba, bg_rgba)
  let apca = ref_contrast_apca(text=fg_rgba, bg=bg_rgba)
  let level = ref_wcag_level(fg_rgba, bg_rgba)
  { pair, fg, bg, wcag, apca, level, required, passed: wcag >= required, }
}

///|
test "parity: contrast metrics equal the previous implementation bit-for-bit" {
  let colors = parity_colors()
  for a in colors {
    for b in colors {
      assert_true(parity_bits(wcag_contrast(a, b), ref_wcag_contrast(a, b)))
      assert_true(
        parity_bits(
          contrast_apca(text=a, bg=b),
          ref_contrast_apca(text=a, bg=b),
        ),
      )
      assert_eq(wcag_level(a, b), ref_wcag_level(a, b))
      assert_eq(
        wcag_level_of_ratio(ref_wcag_contrast(a, b)),
        ref_wcag_level(a, b),
      )
      assert_true(
        parity_bits(
          wcag_contrast_lum(a, b, relative_luminance(b)),
          ref_wcag_contrast(a, b),
        ),
      )
    }
  }
}

///|
test "parity: APCA 8-bit pow table equals pow(c, 2.4)" {
  for k in 0..<256 {
    let v = k.to_double() / 255.0
    assert_true(parity_bits(apca_pow24(v), @math.pow(v, 2.4)))
  }
  for i in 0..<50000 {
    let x = (i.to_double() - 5000.0) / 40000.0
    assert_true(parity_bits(apca_pow24(x), @math.pow(x.max(0.0).min(1.0), 2.4)))
  }
}

///|
test "parity: contrast solvers equal the previous implementation" {
  let colors = parity_colors()
  let bgs = [
    @Colors.Rgba::white(),
    @Colors.Rgba::black(),
    @Colors.Rgba::new(0.07, 0.07, 0.09),
    colors[3],
    colors[170],
  ]
  let mut i = 0
  while i < colors.length() {
    let seed = colors[i]
    for bg in bgs {
      for t in [0.5, 1.0, 1.06, 1.5, 3.0, 4.5, 7.0, 11.0, 21.0, 25.0] {
        assert_eq(
          solve_for_contrast(seed, bg, t),
          ref_solve_for_contrast(seed, bg, t),
        )
        assert_eq(
          solve_for_contrast(seed, bg, t, prefer_darker=true),
          ref_solve_for_contrast(seed, bg, t, prefer_darker=true),
        )
        assert_eq(
          solve_for_contrast(seed, bg, t, prefer_darker=false),
          ref_solve_for_contrast(seed, bg, t, prefer_darker=false),
        )
        assert_eq(
          ensure_contrast(seed, bg, min_ratio=t),
          ref_ensure_contrast(seed, bg, min_ratio=t),
        )
      }
      // One memo shared by all ten targets (and custom ones) of a scale.
      assert_eq(
        generate_accessible_scale(seed, bg),
        ref_generate_accessible_scale(seed, bg),
      )
      let custom = [("a", 21.0), ("b", 1.0), ("c", 4.5), ("d", 4.5), ("e", 2.2)]
      assert_eq(
        generate_accessible_scale(seed, bg, targets=custom, name="x"),
        ref_generate_accessible_scale(seed, bg, targets=custom, name="x"),
      )
      for enforce in [true, false] {
        for r in [3.0, 4.5, 7.0] {
          assert_eq(
            ensure_or_keep(seed.to_color(), bg.to_color(), r, enforce),
            ref_ensure_or_keep(seed.to_color(), bg.to_color(), r, enforce),
          )
        }
      }
      assert_eq(
        make_audit("p", seed.to_color(), bg.to_color(), 4.5),
        ref_make_audit("p", seed.to_color(), bg.to_color(), 4.5),
      )
    }
    i = i + 9
  }
}
