///| Ergonomic perceptual color adjustments (`lighten`, `darken`, `saturate`,
/// `desaturate`, `rotate_hue`, `tint`, `shade`, `tone`, `invert`, `grayscale`).

///|
/// Increase perceptual OKLCH lightness by `amount` (`0.0..=1.0`, e.g. `0.1` = +10%).
pub fn lighten(c : @Colors.Rgba, amount : Double) -> @Colors.Rgba {
  let ok = c.to_oklch()
  let next_l = (ok.l + amount * 100.0).max(0.0).min(100.0)
  to_srgb_gamut(@Colors.WideColor::from_oklch({ ..ok, l: next_l, }))
}

///|
/// Decrease perceptual OKLCH lightness by `amount` (`0.0..=1.0`).
pub fn darken(c : @Colors.Rgba, amount : Double) -> @Colors.Rgba {
  lighten(c, -amount)
}

///|
/// Increase HSL saturation by `amount` (`0.0..=1.0`).
pub fn saturate(c : @Colors.Rgba, amount : Double) -> @Colors.Rgba {
  let hsl = c.to_hsl()
  let next_s = (hsl.s + amount * 100.0).max(0.0).min(100.0)
  @Colors.hsl_to_rgba({ ..hsl, s: next_s, })
}

///|
/// Decrease HSL saturation by `amount` (`0.0..=1.0`).
pub fn desaturate(c : @Colors.Rgba, amount : Double) -> @Colors.Rgba {
  saturate(c, -amount)
}

///|
/// Rotate perceptual OKLCH hue by `degrees`.
pub fn rotate_hue(c : @Colors.Rgba, degrees : Double) -> @Colors.Rgba {
  let ok = c.to_oklch()
  to_srgb_gamut(
    @Colors.WideColor::from_oklch({ ..ok, h: wrap360(ok.h + degrees), }),
  )
}

///|
/// Mix toward white in OKLab (`weight` in `[0.0, 1.0]`).
pub fn tint(c : @Colors.Rgba, weight : Double) -> @Colors.Rgba {
  mix(c, @Colors.Rgba::white().with_alpha(c.a), weight, space=Oklab)
}

///|
/// Mix toward black in OKLab (`weight` in `[0.0, 1.0]`).
pub fn shade(c : @Colors.Rgba, weight : Double) -> @Colors.Rgba {
  mix(c, @Colors.Rgba::black().with_alpha(c.a), weight, space=Oklab)
}

///|
/// Mix toward neutral gray in OKLab (`weight` in `[0.0, 1.0]`).
pub fn tone(c : @Colors.Rgba, weight : Double) -> @Colors.Rgba {
  mix(c, @Colors.Rgba::new(0.5, 0.5, 0.5, a=c.a), weight, space=Oklab)
}

///|
/// Invert RGB channels while preserving alpha.
pub fn invert(c : @Colors.Rgba) -> @Colors.Rgba {
  @Colors.Rgba::new(1.0 - c.r, 1.0 - c.g, 1.0 - c.b, a=c.a)
}

///|
/// Convert to perceptually weighted grayscale (Rec. 709 luma) preserving alpha.
pub fn grayscale(c : @Colors.Rgba) -> @Colors.Rgba {
  let y = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
  @Colors.Rgba::new(y, y, y, a=c.a)
}
