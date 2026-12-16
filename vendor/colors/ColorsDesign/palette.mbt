///| Perceptually uniform OKLCH scales (50–950 & Tonal), color harmonies,
/// and cross-platform `DynamicColor` (Light / Dark / High-Contrast).

///|
/// Tailwind-style 11-step perceptual OKLCH scale (`50` .. `950`).
#derive(Eq, Debug)
pub(all) struct Scale50To950 {
  s50 : @Colors.Color
  s100 : @Colors.Color
  s200 : @Colors.Color
  s300 : @Colors.Color
  s400 : @Colors.Color
  s500 : @Colors.Color
  s600 : @Colors.Color
  s700 : @Colors.Color
  s800 : @Colors.Color
  s900 : @Colors.Color
  s950 : @Colors.Color
}

///|
/// Generate a perceptually uniform 11-step OKLCH palette (50–950) from any seed color.
/// Lightness & chroma curves taper smoothly at the very light (`50`) and very dark (`950`) ends.
pub fn generate_scale_50_950(seed : @Colors.Rgba) -> Scale50To950 {
  let ok = seed.to_oklch()
  let step = fn(l : Double, c_scale : Double) -> @Colors.Color {
    @ColorsBlend.to_srgb_gamut(
      @Colors.WideColor::from_oklch({ l, c: ok.c * c_scale, h: ok.h, a: ok.a, }),
    ).to_color()
  }
  {
    s50: step(97.0, 0.14),
    s100: step(93.0, 0.28),
    s200: step(86.0, 0.50),
    s300: step(77.0, 0.74),
    s400: step(67.0, 0.92),
    s500: step(58.0, 1.00),
    s600: step(49.0, 0.98),
    s700: step(41.0, 0.88),
    s800: step(33.0, 0.74),
    s900: step(26.0, 0.58),
    s950: step(18.0, 0.42),
  }
}

///|
/// Generate a Material-3-style tonal scale at arbitrary OKLCH lightness tones (`0..100`).
pub fn generate_tonal_scale(
  seed : @Colors.Rgba,
  tones : Array[Double],
) -> Array[@Colors.Color] {
  let ok = seed.to_oklch()
  let out : Array[@Colors.Color] = []
  for t in tones {
    let l = t.max(0.0).min(100.0)
    out.push(
      @ColorsBlend.to_srgb_gamut(@Colors.WideColor::from_oklch({ ..ok, l, })).to_color(),
    )
  }
  out
}

///|
#derive(Eq, Debug)
pub(all) enum Harmony {
  Complementary
  Analogous
  Triadic
  SplitComplementary
  Tetradic
  Square
  Monochromatic
}

///|
/// Generate a classic color harmony in perceptual OKLCH space.
pub fn harmony(seed : @Colors.Rgba, kind : Harmony) -> Array[@Colors.Rgba] {
  let rot = fn(deg : Double) -> @Colors.Rgba {
    @ColorsBlend.rotate_hue(seed, deg)
  }
  match kind {
    Complementary => [seed, rot(180.0)]
    Analogous => [rot(-30.0), seed, rot(30.0)]
    Triadic => [seed, rot(120.0), rot(240.0)]
    SplitComplementary => [seed, rot(150.0), rot(210.0)]
    Tetradic => [seed, rot(60.0), rot(180.0), rot(240.0)]
    Square => [seed, rot(90.0), rot(180.0), rot(270.0)]
    Monochromatic =>
      [
        @ColorsBlend.lighten(seed, 0.25),
        @ColorsBlend.lighten(seed, 0.12),
        seed,
        @ColorsBlend.darken(seed, 0.12),
        @ColorsBlend.darken(seed, 0.25),
      ]
  }
}

///|
/// Cross-platform dynamic semantic color (Light / Dark / High-Contrast),
/// modeled after Apple `UIColor`/`NSColor`/`SwiftUI.Color` adaptive colors
/// without any OS FFI dependency.
#derive(Eq, Debug)
pub(all) struct DynamicColor {
  light : @Colors.Color
  dark : @Colors.Color
  high_contrast_light : @Colors.Color?
  high_contrast_dark : @Colors.Color?
}

///|
pub fn DynamicColor::new(
  light~ : @Colors.Color,
  dark~ : @Colors.Color,
  high_contrast_light? : @Colors.Color,
  high_contrast_dark? : @Colors.Color,
) -> DynamicColor {
  { light, dark, high_contrast_light, high_contrast_dark, }
}

///|
/// Constant color that returns the same value in all appearances.
pub fn DynamicColor::fixed(c : @Colors.Color) -> DynamicColor {
  { light: c, dark: c, high_contrast_light: None, high_contrast_dark: None, }
}

///|
/// Resolve the concrete `Color` for the current appearance traits.
pub fn DynamicColor::resolve(
  self : DynamicColor,
  is_dark~ : Bool = false,
  high_contrast~ : Bool = false,
) -> @Colors.Color {
  if is_dark {
    if high_contrast {
      match self.high_contrast_dark {
        Some(c) => c
        None => self.dark
      }
    } else {
      self.dark
    }
  } else if high_contrast {
    match self.high_contrast_light {
      Some(c) => c
      None => self.light
    }
  } else {
    self.light
  }
}

///|
pub impl ToJson for DynamicColor with fn to_json(self) {
  let obj : Map[String, Json] = Map([])
  obj["light"] = Json::string(self.light.to_hex())
  obj["dark"] = Json::string(self.dark.to_hex())
  match self.high_contrast_light {
    Some(c) => obj["high_contrast_light"] = Json::string(c.to_hex())
    None => ()
  }
  match self.high_contrast_dark {
    Some(c) => obj["high_contrast_dark"] = Json::string(c.to_hex())
    None => ()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for DynamicColor with fn from_json(json, path) {
  match json {
    Object(m) => {
      let light : @Colors.Color = match m.get("light") {
        Some(v) => @json.from_json(v, path=path.add_key("light"))
        None => raise @json.JsonDecodeError((path, "missing field 'light'"))
      }
      let dark : @Colors.Color = match m.get("dark") {
        Some(v) => @json.from_json(v, path=path.add_key("dark"))
        None => raise @json.JsonDecodeError((path, "missing field 'dark'"))
      }
      let high_contrast_light : @Colors.Color? = match
        m.get("high_contrast_light") {
        Some(v) =>
          Some(@json.from_json(v, path=path.add_key("high_contrast_light")))
        None => None
      }
      let high_contrast_dark : @Colors.Color? = match
        m.get("high_contrast_dark") {
        Some(v) =>
          Some(@json.from_json(v, path=path.add_key("high_contrast_dark")))
        None => None
      }
      { light, dark, high_contrast_light, high_contrast_dark, }
    }
    _ => raise @json.JsonDecodeError((path, "expected DynamicColor object"))
  }
}
