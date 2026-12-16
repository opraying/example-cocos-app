///| Multi-space color interpolation, hue path policies, and multi-stop gradients.

///|
/// Hue interpolation policy for polar spaces (`Hsl`, `Lch`, `Oklch`).
#derive(Eq, Debug)
pub(all) enum HueInterpolation {
  Shorter
  Longer
  Increasing
  Decreasing
}

///|
/// Interpolation color space for `mix` and `Gradient`.
#derive(Eq, Debug)
pub(all) enum MixSpace {
  Srgb
  LinearSrgb
  Oklab
  Oklch
  Hsl
  Lab
  Lch
}

///|
fn wrap360(h : Double) -> Double {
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
/// Interpolate hue angles (degrees) according to CSS Color 4 `HueInterpolation`.
pub fn interpolate_hue(
  h1_in : Double,
  h2_in : Double,
  t : Double,
  policy~ : HueInterpolation = Shorter,
) -> Double {
  let mut h1 = wrap360(h1_in)
  let mut h2 = wrap360(h2_in)
  let diff = h2 - h1
  match policy {
    Shorter =>
      if diff > 180.0 {
        h1 = h1 + 360.0
      } else if diff < -180.0 {
        h2 = h2 + 360.0
      }
    Longer =>
      if diff > 0.0 && diff < 180.0 {
        h1 = h1 + 360.0
      } else if diff > -180.0 && diff <= 0.0 {
        h2 = h2 + 360.0
      }
    Increasing => if h2 < h1 { h2 = h2 + 360.0 }
    Decreasing => if h1 < h2 { h1 = h1 + 360.0 }
  }
  wrap360(h1 + (h2 - h1) * t)
}

///|
/// Premultiplied interpolation between two `Rgba` colors in the chosen `MixSpace`.
pub fn mix(
  a : @Colors.Rgba,
  b : @Colors.Rgba,
  t : Double,
  space~ : MixSpace = Oklab,
  hue~ : HueInterpolation = Shorter,
) -> @Colors.Rgba {
  let u = clamp01(t)
  let w1 = 1.0 - u
  let w2 = u
  let al = clamp01(a.a * w1 + b.a * w2)
  if al <= 1.0e-6 {
    return @Colors.Rgba::transparent()
  }
  let p1 = a.a * w1 / al
  let p2 = b.a * w2 / al
  match space {
    Srgb =>
      @Colors.Rgba::new(
        a.r * p1 + b.r * p2,
        a.g * p1 + b.g * p2,
        a.b * p1 + b.b * p2,
        a=al,
      )
    LinearSrgb => {
      let r = @Colors.linear_to_srgb(
        @Colors.srgb_to_linear(clamp01(a.r)) * p1 +
        @Colors.srgb_to_linear(clamp01(b.r)) * p2,
      )
      let g = @Colors.linear_to_srgb(
        @Colors.srgb_to_linear(clamp01(a.g)) * p1 +
        @Colors.srgb_to_linear(clamp01(b.g)) * p2,
      )
      let bl = @Colors.linear_to_srgb(
        @Colors.srgb_to_linear(clamp01(a.b)) * p1 +
        @Colors.srgb_to_linear(clamp01(b.b)) * p2,
      )
      @Colors.Rgba::new(r, g, bl, a=al)
    }
    Oklab => {
      let o1 = a.to_oklab()
      let o2 = b.to_oklab()
      @Colors.oklab_to_rgba({
        l: o1.l * p1 + o2.l * p2,
        a: o1.a * p1 + o2.a * p2,
        b: o1.b * p1 + o2.b * p2,
        alpha: al,
      })
    }
    Oklch => {
      let o1 = a.to_oklch()
      let o2 = b.to_oklch()
      let h = if o1.c < 2.0e-4 {
        o2.h
      } else if o2.c < 2.0e-4 {
        o1.h
      } else {
        interpolate_hue(o1.h, o2.h, u, policy=hue)
      }
      to_srgb_gamut(
        @Colors.WideColor::from_oklch({
          l: o1.l * p1 + o2.l * p2,
          c: o1.c * p1 + o2.c * p2,
          h,
          a: al,
        }),
      )
    }
    Hsl => {
      let h1 = a.to_hsl()
      let h2 = b.to_hsl()
      let h = if h1.s < 1.0e-4 {
        h2.h
      } else if h2.s < 1.0e-4 {
        h1.h
      } else {
        interpolate_hue(h1.h, h2.h, u, policy=hue)
      }
      @Colors.hsl_to_rgba({
        h,
        s: h1.s * p1 + h2.s * p2,
        l: h1.l * p1 + h2.l * p2,
        a: al,
      })
    }
    Lab => {
      let l1 = a.to_lab()
      let l2 = b.to_lab()
      @Colors.lab_to_rgba({
        l: l1.l * p1 + l2.l * p2,
        a: l1.a * p1 + l2.a * p2,
        b: l1.b * p1 + l2.b * p2,
        alpha: al,
      })
    }
    Lch => {
      let l1 = a.to_lch()
      let l2 = b.to_lch()
      let h = if l1.c < 1.0e-3 {
        l2.h
      } else if l2.c < 1.0e-3 {
        l1.h
      } else {
        interpolate_hue(l1.h, l2.h, u, policy=hue)
      }
      @Colors.lch_to_rgba({
        l: l1.l * p1 + l2.l * p2,
        c: l1.c * p1 + l2.c * p2,
        h,
        alpha: al,
      })
    }
  }
}

///|
/// A single stop on a `Gradient` (`position` in `[0.0, 1.0]`).
#valtype
#derive(Eq, Debug)
pub(all) struct GradientStop {
  position : Double
  color : @Colors.Rgba
}

///|
/// Multi-stop color gradient with configurable interpolation space & hue path.
/// Acyclic: holds only a flat value array of `GradientStop` and scalar enums.
#unsafe_cycle_free
pub struct Gradient {
  stops : Array[GradientStop]
  space : MixSpace
  hue : HueInterpolation
}

///|
pub fn Gradient::new(
  stops : Array[GradientStop],
  space~ : MixSpace = Oklab,
  hue~ : HueInterpolation = Shorter,
) -> Gradient {
  let sorted = stops.copy()
  sorted.sort_by(fn(x, y) { x.position.compare(y.position) })
  { stops: sorted, space, hue, }
}

///|
/// Build an evenly spaced gradient from a list of colors.
pub fn Gradient::even(
  colors : Array[@Colors.Rgba],
  space~ : MixSpace = Oklab,
  hue~ : HueInterpolation = Shorter,
) -> Gradient {
  let n = colors.length()
  let stops : Array[GradientStop] = Array(capacity=n)
  if n == 1 {
    stops.push({ position: 0.0, color: colors[0], })
  } else if n > 1 {
    let denom = (n - 1).to_double()
    for i in 0..<n {
      stops.push({ position: i.to_double() / denom, color: colors[i], })
    }
  }
  { stops, space, hue, }
}

///|
/// Sample the gradient at `t` (`[0.0, 1.0]`).
pub fn Gradient::sample(self : Gradient, t : Double) -> @Colors.Rgba {
  let n = self.stops.length()
  if n == 0 {
    return @Colors.Rgba::transparent()
  }
  if n == 1 || t <= self.stops[0].position {
    return self.stops[0].color
  }
  if t >= self.stops[n - 1].position {
    return self.stops[n - 1].color
  }
  for i in 0..<(n - 1) {
    let s0 = self.stops[i]
    let s1 = self.stops[i + 1]
    if t >= s0.position && t <= s1.position {
      let span = s1.position - s0.position
      let local_t = if span <= 1.0e-9 { 0.0 } else { (t - s0.position) / span }
      return mix(s0.color, s1.color, local_t, space=self.space, hue=self.hue)
    }
  }
  self.stops[n - 1].color
}

///|
/// Sample `count` evenly spaced colors across `[0.0, 1.0]`.
pub fn Gradient::steps(self : Gradient, count : Int32) -> Array[@Colors.Rgba] {
  if count <= 0 {
    return []
  }
  let out : Array[@Colors.Rgba] = Array(capacity=count)
  if count == 1 {
    out.push(self.sample(0.5))
    return out
  }
  let denom = (count - 1).to_double()
  for i in 0..<count {
    out.push(self.sample(i.to_double() / denom))
  }
  out
}
