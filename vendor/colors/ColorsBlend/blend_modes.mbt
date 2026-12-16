///| Porter-Duff alpha compositing and W3C CSS Compositing & Blending Level 1
/// (all 16 standard blend modes).

///|
#derive(Eq, Debug)
pub(all) enum PorterDuff {
  Clear
  Copy
  SourceOver
  DestinationOver
  SourceIn
  DestinationIn
  SourceOut
  DestinationOut
  SourceAtop
  DestinationAtop
  Xor
}

///|
#derive(Eq, Debug)
pub(all) enum BlendMode {
  Normal
  Multiply
  Screen
  Overlay
  Darken
  Lighten
  ColorDodge
  ColorBurn
  HardLight
  SoftLight
  Difference
  Exclusion
  Hue
  Saturation
  Color
  Luminosity
}

///|
/// Porter-Duff compositing of `src` over `dst` (straight alpha).
pub fn composite(
  src : @Colors.Rgba,
  dst : @Colors.Rgba,
  op~ : PorterDuff = SourceOver,
) -> @Colors.Rgba {
  let sa = clamp01(src.a)
  let da = clamp01(dst.a)
  let (fa, fb) = match op {
    Clear => (0.0, 0.0)
    Copy => (1.0, 0.0)
    SourceOver => (1.0, 1.0 - sa)
    DestinationOver => (1.0 - da, 1.0)
    SourceIn => (da, 0.0)
    DestinationIn => (0.0, sa)
    SourceOut => (1.0 - da, 0.0)
    DestinationOut => (0.0, 1.0 - sa)
    SourceAtop => (da, 1.0 - sa)
    DestinationAtop => (1.0 - da, sa)
    Xor => (1.0 - da, 1.0 - sa)
  }
  let out_a = clamp01(sa * fa + da * fb)
  if out_a <= 1.0e-6 {
    return @Colors.Rgba::transparent()
  }
  let r = (src.r * sa * fa + dst.r * da * fb) / out_a
  let g = (src.g * sa * fa + dst.g * da * fb) / out_a
  let b = (src.b * sa * fa + dst.b * da * fb) / out_a
  @Colors.Rgba::new(r, g, b, a=out_a)
}

///|
/// Convenience `src` over `dst` (`PorterDuff::SourceOver`).
pub fn alpha_over(src : @Colors.Rgba, dst : @Colors.Rgba) -> @Colors.Rgba {
  composite(src, dst, op=SourceOver)
}

///|
fn blend_channel(b : Double, s : Double, mode : BlendMode) -> Double {
  match mode {
    Normal => s
    Multiply => b * s
    Screen => b + s - b * s
    Overlay =>
      if b <= 0.5 {
        2.0 * b * s
      } else {
        1.0 - 2.0 * (1.0 - b) * (1.0 - s)
      }
    Darken => b.min(s)
    Lighten => b.max(s)
    ColorDodge =>
      if b <= 0.0 {
        0.0
      } else if s >= 1.0 {
        1.0
      } else {
        (b / (1.0 - s)).min(1.0)
      }
    ColorBurn =>
      if b >= 1.0 {
        1.0
      } else if s <= 0.0 {
        0.0
      } else {
        1.0 - ((1.0 - b) / s).min(1.0)
      }
    HardLight =>
      if s <= 0.5 {
        2.0 * b * s
      } else {
        1.0 - 2.0 * (1.0 - b) * (1.0 - s)
      }
    SoftLight =>
      if s <= 0.5 {
        b - (1.0 - 2.0 * s) * b * (1.0 - b)
      } else {
        let d = if b <= 0.25 {
          ((16.0 * b - 12.0) * b + 4.0) * b
        } else {
          b.sqrt()
        }
        b + (2.0 * s - 1.0) * (d - b)
      }
    Difference => (b - s).abs()
    Exclusion => b + s - 2.0 * b * s
    _ => s
  }
}

///|
fn lum(r : Double, g : Double, b : Double) -> Double {
  0.3 * r + 0.59 * g + 0.11 * b
}

///|
fn sat(r : Double, g : Double, b : Double) -> Double {
  r.max(g).max(b) - r.min(g).min(b)
}

///|
fn clip_color(r : Double, g : Double, b : Double) -> (Double, Double, Double) {
  let l = lum(r, g, b)
  let n = r.min(g).min(b)
  let x = r.max(g).max(b)
  let mut cr = r
  let mut cg = g
  let mut cb = b
  if n < 0.0 {
    let d = l - n
    if d > 1.0e-9 {
      cr = l + (cr - l) * l / d
      cg = l + (cg - l) * l / d
      cb = l + (cb - l) * l / d
    }
  }
  if x > 1.0 {
    let d = x - l
    if d > 1.0e-9 {
      cr = l + (cr - l) * (1.0 - l) / d
      cg = l + (cg - l) * (1.0 - l) / d
      cb = l + (cb - l) * (1.0 - l) / d
    }
  }
  (clamp01(cr), clamp01(cg), clamp01(cb))
}

///|
fn set_lum(
  r : Double,
  g : Double,
  b : Double,
  l : Double,
) -> (Double, Double, Double) {
  let d = l - lum(r, g, b)
  clip_color(r + d, g + d, b + d)
}

///|
fn set_sat(
  r : Double,
  g : Double,
  b : Double,
  s : Double,
) -> (Double, Double, Double) {
  let mn = r.min(g).min(b)
  let mx = r.max(g).max(b)
  if mx <= mn + 1.0e-9 {
    return (0.0, 0.0, 0.0)
  }
  let scale = s / (mx - mn)
  ((r - mn) * scale, (g - mn) * scale, (b - mn) * scale)
}

///|
fn blend_rgb(
  cb : @Colors.Rgba,
  cs : @Colors.Rgba,
  mode : BlendMode,
) -> (Double, Double, Double) {
  match mode {
    Hue => {
      let (sr, sg, sb) = set_sat(cs.r, cs.g, cs.b, sat(cb.r, cb.g, cb.b))
      set_lum(sr, sg, sb, lum(cb.r, cb.g, cb.b))
    }
    Saturation => {
      let (sr, sg, sb) = set_sat(cb.r, cb.g, cb.b, sat(cs.r, cs.g, cs.b))
      set_lum(sr, sg, sb, lum(cb.r, cb.g, cb.b))
    }
    Color => set_lum(cs.r, cs.g, cs.b, lum(cb.r, cb.g, cb.b))
    Luminosity => set_lum(cb.r, cb.g, cb.b, lum(cs.r, cs.g, cs.b))
    _ =>
      (
        blend_channel(cb.r, cs.r, mode),
        blend_channel(cb.g, cs.g, mode),
        blend_channel(cb.b, cs.b, mode),
      )
  }
}

///|
/// Apply a W3C CSS blend mode with `src` over `backdrop` (using source-over alpha compositing).
pub fn blend_mode(
  backdrop : @Colors.Rgba,
  src : @Colors.Rgba,
  mode : BlendMode,
) -> @Colors.Rgba {
  let ab = clamp01(backdrop.a)
  let as_ = clamp01(src.a)
  let ao = clamp01(as_ + ab * (1.0 - as_))
  if ao <= 1.0e-6 {
    return @Colors.Rgba::transparent()
  }
  let (br, bg, bb) = blend_rgb(backdrop, src, mode)
  let cr = (1.0 - ab) * src.r + ab * br
  let cg = (1.0 - ab) * src.g + ab * bg
  let cb = (1.0 - ab) * src.b + ab * bb
  let r = (as_ * cr + ab * (1.0 - as_) * backdrop.r) / ao
  let g = (as_ * cg + ab * (1.0 - as_) * backdrop.g) / ao
  let b = (as_ * cb + ab * (1.0 - as_) * backdrop.b) / ao
  @Colors.Rgba::new(r, g, b, a=ao)
}
