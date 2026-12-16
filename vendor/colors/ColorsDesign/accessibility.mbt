///| Accessibility metrics (WCAG 2.1, APCA-W3 0.0.98G-4g, contrast auto-remediation)
/// and Color Vision Deficiency (CVD) simulation.

///|
#derive(Eq, Debug)
pub(all) enum WcagLevel {
  Fail
  AaLarge
  Aa
  Aaa
}

///|
/// WCAG 2.1 relative luminance in `[0.0, 1.0]`.
pub fn relative_luminance(c : @Colors.Rgba) -> Double {
  let r = @Colors.srgb_to_linear(c.r.max(0.0).min(1.0))
  let g = @Colors.srgb_to_linear(c.g.max(0.0).min(1.0))
  let b = @Colors.srgb_to_linear(c.b.max(0.0).min(1.0))
  0.2126 * r + 0.7152 * g + 0.0722 * b
}

///|
/// WCAG 2.1 contrast ratio in `[1.0, 21.0]`.
pub fn wcag_contrast(fg : @Colors.Rgba, bg : @Colors.Rgba) -> Double {
  wcag_contrast_lum(fg, bg, relative_luminance(bg))
}

///|
/// `wcag_contrast(fg, bg)` given `bg_lum == relative_luminance(bg)`, so
/// solvers comparing many candidates against one background compute its
/// luminance once (identical result).
fn wcag_contrast_lum(
  fg : @Colors.Rgba,
  bg : @Colors.Rgba,
  bg_lum : Double,
) -> Double {
  let over = if fg.a < 1.0 { @ColorsBlend.alpha_over(fg, bg) } else { fg }
  let l1 = relative_luminance(over)
  if l1 >= bg_lum {
    (l1 + 0.05) / (bg_lum + 0.05)
  } else {
    (bg_lum + 0.05) / (l1 + 0.05)
  }
}

///|
/// Classify WCAG 2.1 conformance level for normal text (`AA >= 4.5`, `AAA >= 7.0`, `AaLarge >= 3.0`).
pub fn wcag_level(fg : @Colors.Rgba, bg : @Colors.Rgba) -> WcagLevel {
  wcag_level_of_ratio(wcag_contrast(fg, bg))
}

///|
/// WCAG level for an already computed contrast ratio.
fn wcag_level_of_ratio(r : Double) -> WcagLevel {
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
pub fn meets_wcag_aa(
  fg : @Colors.Rgba,
  bg : @Colors.Rgba,
  large_text~ : Bool = false,
) -> Bool {
  let threshold = if large_text { 3.0 } else { 4.5 }
  wcag_contrast(fg, bg) >= threshold
}

///|
pub fn meets_wcag_aaa(
  fg : @Colors.Rgba,
  bg : @Colors.Rgba,
  large_text~ : Bool = false,
) -> Bool {
  let threshold = if large_text { 4.5 } else { 7.0 }
  wcag_contrast(fg, bg) >= threshold
}

///|
/// APCA-W3 (0.0.98G-4g) perceptual lightness contrast `Lc` in `[-108, +106]`.
/// Positive `Lc` = dark text on light background; negative `Lc` = light text on dark background.
pub fn contrast_apca(text~ : @Colors.Rgba, bg~ : @Colors.Rgba) -> Double {
  let fg = if text.a < 1.0 { @ColorsBlend.alpha_over(text, bg) } else { text }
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
/// `pow(k / 255, 2.4)` for every 8-bit channel value (same expression as
/// the APCA formula, so lookups are bit-identical).
let apca_u8_pow24_lut : FixedArray[Double] = FixedArray::makei(256, fn(i) {
  @math.pow(i.to_double() / 255.0, 2.4)
})

///|
/// APCA `pow(c, 2.4)` on a channel clamped to `[0, 1]`; exact 8-bit values
/// (`c == k / 255.0`) are looked up instead of calling `pow`.
fn apca_pow24(c : Double) -> Double {
  let v = c.max(0.0).min(1.0)
  if v > 0.0 {
    let k = (v * 255.0 + 0.5).to_int()
    if k.to_double() / 255.0 == v {
      return apca_u8_pow24_lut.unsafe_get(k)
    }
  }
  @math.pow(v, 2.4)
}

///|
/// APCA screen luminance `Y` with the soft black clamp.
fn apca_y(c : @Colors.Rgba) -> Double {
  let r = apca_pow24(c.r)
  let g = apca_pow24(c.g)
  let b = apca_pow24(c.b)
  let y = 0.2126729 * r + 0.7151522 * g + 0.0721750 * b
  if y < 0.022 {
    y + @math.pow(0.022 - y, 1.414)
  } else {
    y
  }
}

///|
/// Adjust `fg` lightness in OKLCH (preserving hue & chroma as much as possible)
/// until WCAG 2.1 contrast against `bg` reaches at least `min_ratio` (default `4.5`).
pub fn ensure_contrast(
  fg : @Colors.Rgba,
  bg : @Colors.Rgba,
  min_ratio~ : Double = 4.5,
) -> @Colors.Rgba {
  let bg_lum = relative_luminance(bg)
  if wcag_contrast_lum(fg, bg, bg_lum) >= min_ratio {
    return fg
  }
  let ok = fg.to_oklch()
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
    if wcag_contrast_lum(cand, bg, bg_lum) >= min_ratio {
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
#derive(Eq, Debug)
pub(all) enum ColorVisionDeficiency {
  Protanopia
  Deuteranopia
  Tritanopia
  Achromatopsia
}

///|
/// Simulate how `c` appears under a color vision deficiency (`severity` in `[0.0, 1.0]`).
pub fn simulate_cvd(
  c : @Colors.Rgba,
  kind : ColorVisionDeficiency,
  severity~ : Double = 1.0,
) -> @Colors.Rgba {
  let s = severity.max(0.0).min(1.0)
  if s <= 0.0 {
    return c
  }
  let r = @Colors.srgb_to_linear(c.r.max(0.0).min(1.0))
  let g = @Colors.srgb_to_linear(c.g.max(0.0).min(1.0))
  let b = @Colors.srgb_to_linear(c.b.max(0.0).min(1.0))
  let (sr, sg, sb) = match kind {
    Protanopia =>
      (
        0.152286 * r + 1.052583 * g - 0.204868 * b,
        0.114503 * r + 0.786281 * g + 0.099216 * b,
        -0.003882 * r - 0.048116 * g + 1.051998 * b,
      )
    Deuteranopia =>
      (
        0.367322 * r + 0.860646 * g - 0.227968 * b,
        0.280085 * r + 0.672501 * g + 0.047413 * b,
        -0.011820 * r + 0.042940 * g + 0.968881 * b,
      )
    Tritanopia =>
      (
        1.255528 * r - 0.076749 * g - 0.178779 * b,
        -0.078411 * r + 0.930809 * g + 0.147602 * b,
        0.004733 * r + 0.691367 * g + 0.303900 * b,
      )
    Achromatopsia => {
      let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
      (y, y, y)
    }
  }
  let mr = @Colors.linear_to_srgb((r + (sr - r) * s).max(0.0).min(1.0))
  let mg = @Colors.linear_to_srgb((g + (sg - g) * s).max(0.0).min(1.0))
  let mb = @Colors.linear_to_srgb((b + (sb - b) * s).max(0.0).min(1.0))
  @Colors.Rgba::new(mr, mg, mb, a=c.a)
}
