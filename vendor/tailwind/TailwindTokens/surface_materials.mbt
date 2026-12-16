/// - **Overlay**: builder-values — Platform surface styles: HCT tonal containers, translucent glass materials, and layered mica neutrals (schemes, material tokens, and elevation).

///|
fn token_layer(
  dy : Double,
  blur : Double,
  spread : Double,
  token : String,
  inset~ : Bool = false,
) -> BoxShadowSpec {
  BoxShadowSpec::new(dy~, blur~, spread~, color=EDGE_FALLBACK, inset~, token~)
}

///|
fn ThemeShape::tonal_shadows(
  self : ThemeShape,
) -> Map[String, Array[BoxShadowSpec]] {
  let a = self.shadow_strength
  // Key shadow (30% black) plus a spread ambient one (15% black).
  let level = fn(
    key_dy : Double,
    key_blur : Double,
    amb_dy : Double,
    amb_blur : Double,
    amb_spread : Double,
  ) -> Array[BoxShadowSpec] {
    ambient_layer(key_dy, key_blur, 0.0, 0.3 * a) +
    ambient_layer(amb_dy, amb_blur, amb_spread, 0.15 * a)
  }
  let tinted = fn(
    amb_dy : Double,
    amb_blur : Double,
    amb_spread : Double,
  ) -> Array[BoxShadowSpec] {
    [
      token_layer(1.0, 2.0, 0.0, "edge"),
      token_layer(amb_dy, amb_blur, amb_spread, "edge-accent"),
    ]
  }
  Map([
    ("2xs", ambient_layer(1.0, 2.0, 0.0, 0.2 * a)),
    ("xs", level(1.0, 2.0, 1.0, 3.0, 1.0)),
    ("sm", level(1.0, 2.0, 1.0, 3.0, 1.0)),
    ("md", level(1.0, 2.0, 2.0, 6.0, 2.0)),
    ("lg", level(1.0, 3.0, 4.0, 8.0, 3.0)),
    ("xl", level(2.0, 3.0, 6.0, 10.0, 4.0)),
    ("2xl", level(4.0, 4.0, 8.0, 12.0, 6.0)),
    ("control", []),
    ("control-hover", tinted(1.0, 3.0, 1.0)),
    ("control-pressed", []),
    ("card", tinted(1.0, 3.0, 1.0)),
    ("card-hover", tinted(2.0, 6.0, 2.0)),
    ("field", []),
    ("field-focus", [token_layer(0.0, 0.0, 1.0, "primary", inset=true)]),
  ])
}

///|
fn ThemeShape::glass_shadows(
  self : ThemeShape,
) -> Map[String, Array[BoxShadowSpec]] {
  let highlight = token_layer(1.0, 0.0, 0.0, "highlight", inset=true)
  // Specular top edge, a tight contact shadow, and a wide ambient one.
  let lit = fn(
    contact_dy : Double,
    contact_blur : Double,
    amb_dy : Double,
    amb_blur : Double,
    amb_spread : Double,
  ) -> Array[BoxShadowSpec] {
    [
      highlight,
      token_layer(contact_dy, contact_blur, 0.0, "edge"),
      token_layer(amb_dy, amb_blur, amb_spread, "edge"),
    ]
  }
  Map([
    ("2xs", [token_layer(0.5, 1.0, 0.0, "edge")]),
    ("xs", [token_layer(1.0, 2.0, 0.0, "edge")]),
    ("sm", lit(1.0, 2.0, 2.0, 6.0, -1.0)),
    ("md", lit(2.0, 4.0, 8.0, 20.0, -6.0)),
    ("lg", lit(4.0, 8.0, 16.0, 36.0, -10.0)),
    ("xl", lit(6.0, 12.0, 24.0, 56.0, -14.0)),
    (
      "2xl",
      lit(10.0, 20.0, 36.0, 80.0, -18.0) +
      ambient_layer(12.0, 32.0, -8.0, 0.14 * self.shadow_strength),
    ),
    ("control", lit(1.0, 1.5, 3.0, 8.0, -2.0)),
    ("control-hover", lit(1.0, 2.0, 5.0, 14.0, -3.0)),
    ("control-pressed", [token_layer(1.0, 2.0, 0.0, "lowlight", inset=true)]),
    ("card", lit(1.0, 2.0, 10.0, 28.0, -10.0)),
    ("card-hover", lit(2.0, 4.0, 18.0, 44.0, -14.0)),
    ("field", [token_layer(1.0, 1.5, 0.0, "lowlight", inset=true)]),
    ("field-focus", [token_layer(0.0, 0.0, 3.5, "focus-halo")]),
  ])
}

///|
fn ThemeShape::mica_shadows(
  self : ThemeShape,
) -> Map[String, Array[BoxShadowSpec]] {
  let a = self.shadow_strength
  let highlight = token_layer(1.0, 0.0, 0.0, "highlight", inset=true)
  let lip = token_layer(1.0, 0.0, 0.0, "edge")
  // Directional key shadow plus a tight ambient halo.
  let elevation = fn(
    dy : Double,
    blur : Double,
    key : Double,
    halo_blur : Double,
    halo : Double,
  ) -> Array[BoxShadowSpec] {
    ambient_layer(dy, blur, 0.0, key * a) +
    ambient_layer(0.0, halo_blur, 0.0, halo * a)
  }
  Map([
    ("2xs", [lip]),
    ("xs", ambient_layer(1.0, 2.0, 0.0, 0.1 * a)),
    ("sm", elevation(1.0, 2.0, 0.14, 2.0, 0.12)),
    ("md", elevation(2.0, 4.0, 0.14, 2.0, 0.12)),
    ("lg", elevation(4.0, 8.0, 0.14, 2.0, 0.12)),
    ("xl", elevation(8.0, 16.0, 0.14, 2.0, 0.12)),
    ("2xl", elevation(14.0, 28.0, 0.24, 8.0, 0.2)),
    ("control", [highlight, lip]),
    ("control-hover", [highlight, lip]),
    ("control-pressed", []),
    ("card", ambient_layer(1.0, 2.0, 0.0, 0.05 * a)),
    ("card-hover", elevation(2.0, 4.0, 0.1, 2.0, 0.08)),
    ("field", [token_layer(-1.0, 0.0, 0.0, "field-edge", inset=true)]),
    ("field-focus", [token_layer(-2.0, 0.0, 0.0, "primary", inset=true)]),
  ])
}

// ============================================================================
// Tonal: HCT (CAM16 hue + chroma, L* tone) palettes and roles
// ============================================================================

///|
/// The five key tonal palettes one seed color expands into. Every palette
/// keeps a fixed CAM16 hue and chroma, so a tone (CIE L*) picked from any of
/// them has a known contrast against any other tone.
#derive(Eq, Debug)
pub(all) struct TonalPalettes {
  /// Seed hue at the seed's chroma (lifted to at least 48).
  primary : @ColorsDesign.TonalPalette
  /// Seed hue at chroma 16.
  secondary : @ColorsDesign.TonalPalette
  /// Seed hue rotated 60 degrees, chroma 24.
  tertiary : @ColorsDesign.TonalPalette
  /// Seed hue at chroma 6: surfaces and text.
  neutral : @ColorsDesign.TonalPalette
  /// Seed hue at chroma 8: outlines and secondary text.
  neutral_variant : @ColorsDesign.TonalPalette
}

///|
/// Expand `seed` into its key palettes by measuring it in HCT.
pub fn TonalPalettes::from_seed(seed : @Colors.Color) -> TonalPalettes {
  let hct = @ColorsDesign.Hct::from_color(seed)
  let source = @ColorsDesign.TonalPalette::from_color(seed)
  let at = fn(hue : Double, chroma : Double) -> @ColorsDesign.TonalPalette {
    @ColorsDesign.TonalPalette::from_hue_and_chroma(hue, chroma)
  }
  {
    primary: if hct.chroma >= 48.0 {
      source
    } else {
      at(hct.hue, 48.0)
    },
    secondary: at(hct.hue, 16.0),
    tertiary: at(hct.hue + 60.0, 24.0),
    neutral: at(hct.hue, 6.0),
    neutral_variant: at(hct.hue, 8.0),
  }
}

///|
/// The tonal color roles of `seed` for one appearance, each a fixed tone of
/// one key palette: `surface` and the five `surface-container-*` steps,
/// `on-surface`, `on-surface-variant`, `outline`, `outline-variant`, and
/// the `primary` / `secondary` / `tertiary` families with their `on-*`,
/// `*-container`, and `on-*-container` partners.
pub fn tonal_role_tokens(
  seed : @Colors.Color,
  dark~ : Bool = false,
) -> Map[String, UInt32] {
  let p = TonalPalettes::from_seed(seed)
  let out : Map[String, UInt32] = Map([])
  let put = fn(
    name : String,
    palette : @ColorsDesign.TonalPalette,
    light : Double,
    night : Double,
  ) {
    out[name] = color_to_u32(palette.tone(if dark { night } else { light }))
  }
  for
    family in [
      ("primary", p.primary),
      ("secondary", p.secondary),
      ("tertiary", p.tertiary),
    ] {
    let (name, palette) = family
    put(name, palette, 40.0, 80.0)
    put("on-\{name}", palette, 100.0, 20.0)
    put("\{name}-container", palette, 90.0, 30.0)
    put("on-\{name}-container", palette, 10.0, 90.0)
  }
  put("surface", p.neutral, 98.0, 6.0)
  put("surface-dim", p.neutral, 87.0, 6.0)
  put("surface-bright", p.neutral, 98.0, 24.0)
  put("surface-container-lowest", p.neutral, 100.0, 4.0)
  put("surface-container-low", p.neutral, 96.0, 10.0)
  put("surface-container", p.neutral, 94.0, 12.0)
  put("surface-container-high", p.neutral, 92.0, 17.0)
  put("surface-container-highest", p.neutral, 90.0, 22.0)
  put("on-surface", p.neutral, 10.0, 90.0)
  put("inverse-surface", p.neutral, 20.0, 90.0)
  put("inverse-on-surface", p.neutral, 95.0, 20.0)
  put("inverse-primary", p.primary, 80.0, 40.0)
  put("on-surface-variant", p.neutral_variant, 30.0, 80.0)
  put("outline", p.neutral_variant, 50.0, 60.0)
  put("outline-variant", p.neutral_variant, 80.0, 30.0)
  out
}

///|
/// Solve a whole `SurfaceScheme` from the seed's accent alone, in HCT.
///
/// `seed.surface` and `seed.ink` are replaced by neutral tones of the
/// accent's hue (returned in the scheme's `seed`), every surface is a
/// container tone, and each fill sits a fixed tone distance from its
/// foreground, so contrast holds for any accent without a search: fills are
/// tone 40 under tone 100 (80 under 20 at night), and `High` widens that to
/// 30 under 100 (90 under 10). The semantic seeds keep their own hue and
/// chroma and take the same tones.
pub fn tonal_surface_scheme(
  seed : @ColorsDesign.ThemeSeed,
  target~ : ContrastTarget = Standard,
) -> @ColorsDesign.SurfaceScheme {
  let p = TonalPalettes::from_seed(seed.accent)
  let dark = seed.is_dark
  let pick = fn(
    palette : @ColorsDesign.TonalPalette,
    light : Double,
    night : Double,
  ) -> @Colors.Color {
    palette.tone(if dark { night } else { light })
  }
  let (fill_light, fill_night, on_light, on_night, dim) = match target {
    High => (30.0, 90.0, 100.0, 10.0, 10.0)
    Soft | Standard => (40.0, 80.0, 100.0, 20.0, 0.0)
  }
  let surface = pick(p.neutral, 98.0, 6.0)
  let ink = pick(p.neutral, 10.0, 90.0)
  let tonal_seed = { ..seed, surface, ink, }
  let base = @ColorsDesign.generate_surface_scheme(tonal_seed)
  let fill = fn(
    c : @Colors.Color,
  ) -> (@Colors.Color, @Colors.Color, @Colors.Color) {
    let palette = @ColorsDesign.TonalPalette::from_color(c)
    (
      pick(palette, fill_light, fill_night),
      pick(palette, on_light, on_night),
      pick(palette, 90.0, 30.0),
    )
  }
  let accent = pick(p.primary, fill_light, fill_night)
  let on_accent = pick(p.primary, on_light, on_night)
  let (success, on_success, success_soft) = fill(seed.success)
  let (warning, on_warning, warning_soft) = fill(seed.warning)
  let (danger, on_danger, danger_soft) = fill(seed.danger)
  let (info, on_info, info_soft) = fill(seed.info)
  let text_secondary = pick(p.neutral_variant, 30.0 - dim, 80.0 + dim)
  let text_tertiary = pick(p.neutral_variant, 50.0 - dim, 60.0 + dim)
  let container = pick(p.secondary, 90.0, 30.0)
  let on_container = pick(p.secondary, 10.0, 90.0)
  {
    ..base,
    seed: tonal_seed,
    surface,
    surface_under: pick(p.neutral, 96.0, 10.0),
    panel: pick(p.neutral, 94.0, 12.0),
    elevated_primary: pick(p.neutral, 92.0, 17.0),
    elevated_secondary: pick(p.neutral, 92.0, 17.0),
    control: pick(p.neutral, 90.0, 22.0),
    editor: pick(p.neutral, 100.0, 4.0),
    text_primary: ink,
    text_secondary,
    text_tertiary,
    text_accent: accent,
    icon_primary: ink,
    icon_secondary: text_secondary,
    icon_tertiary: text_tertiary,
    icon_accent: accent,
    border_light: pick(p.neutral_variant, 90.0, 20.0),
    border: pick(p.neutral_variant, 86.0, 26.0),
    border_heavy: pick(p.neutral_variant, 50.0, 60.0),
    border_focus: accent,
    accent,
    on_accent,
    accent_bg: container,
    accent_bg_hover: pick(p.neutral_variant, 90.0, 24.0),
    accent_bg_active: pick(p.secondary, 80.0, 40.0),
    button_primary: accent,
    on_button_primary: on_accent,
    button_secondary: container,
    on_button_secondary: on_container,
    success,
    on_success,
    success_soft,
    warning,
    on_warning,
    warning_soft,
    danger,
    on_danger,
    danger_soft,
    info,
    on_info,
    info_soft,
    selection: pick(p.primary, 90.0, 30.0),
  }
}

// ============================================================================
// Glass and Mica: materials layered over the seed surface
// ============================================================================

///|
/// Composite a possibly translucent packed color over an opaque backdrop.
fn composite_over(top : UInt32, backdrop : @Colors.Color) -> @Colors.Color {
  let alpha = (top & 0xFFU).reinterpret_as_int().to_double() / 255.0
  backdrop.lerp(@Colors.Color::from_packed(top | 0xFFU), alpha)
}

///|
/// Re-fit the text roles after a style replaced the surfaces under them.
fn refit_text(
  s : @ColorsDesign.SurfaceScheme,
  target : ContrastTarget,
) -> @ColorsDesign.SurfaceScheme {
  if !s.seed.enforce_wcag {
    return s
  }
  let t = target.thresholds()
  let text_primary = fit_contrast(
    fit_contrast(s.text_primary, s.surface, t.body),
    s.panel,
    t.secondary,
  )
  let text_secondary = fit_contrast(s.text_secondary, s.surface, t.secondary)
  {
    ..s,
    text_primary,
    icon_primary: text_primary,
    text_secondary,
    icon_secondary: text_secondary,
    on_button_secondary: fit_contrast(
      s.on_button_secondary,
      s.button_secondary,
      t.secondary,
    ),
  }
}

///|
/// Translucent glass materials for a canvas: tinted fills, hairline borders,
/// and the frosted card, popover, sidebar, and window layers.
fn glass_tokens(
  surface : @Colors.Color,
  accent : @Colors.Color,
  dark : Bool,
) -> Map[String, UInt32] {
  let white = @Colors.Color::rgb(r=255, g=255, b=255)
  let black = @Colors.Color::rgb(r=0, g=0, b=0)
  let fill = @Colors.Color::rgb(r=120, g=120, b=128)
  let line = if dark { white } else { black }
  let mat = fn(c : @Colors.Color, light : Double, night : Double) -> UInt32 {
    u32_alpha(c, if dark { night } else { light })
  }
  let quiet = mat(fill, 0.10, 0.18)
  Map([
    ("window", mat(surface, 0.74, 0.72)),
    ("card", mat(white, 0.72, 0.07)),
    (
      "popover",
      if dark {
        u32_alpha(surface.lerp(white, 0.1), 0.84)
      } else {
        u32_alpha(white, 0.86)
      },
    ),
    (
      "sidebar",
      if dark {
        u32_alpha(black, 0.16)
      } else {
        u32_alpha(white, 0.36)
      },
    ),
    ("field", mat(white, 0.85, 0.06)),
    ("control", mat(fill, 0.12, 0.24)),
    ("secondary", mat(fill, 0.16, 0.32)),
    ("muted", quiet),
    ("panel", quiet),
    ("elevated", quiet),
    ("code", quiet),
    ("hover", mat(fill, 0.24, 0.42)),
    ("accent", mat(accent, 0.14, 0.24)),
    ("sidebar-accent", mat(fill, 0.18, 0.30)),
    ("raised", mat(fill, 0.28, 0.40)),
    ("border", mat(line, 0.10, 0.12)),
    ("line", mat(line, 0.10, 0.12)),
    ("border-soft", mat(line, 0.06, 0.07)),
    ("sidebar-border", mat(line, 0.06, 0.07)),
    ("input", mat(line, 0.12, 0.16)),
    ("border-heavy", mat(line, 0.22, 0.28)),
  ])
}

///|
fn glass_surface_scheme(
  base : @ColorsDesign.SurfaceScheme,
  target : ContrastTarget,
) -> @ColorsDesign.SurfaceScheme {
  let surface = base.surface
  let tokens = glass_tokens(surface, base.accent, base.seed.is_dark)
  let solid = fn(key : String, fallback : @Colors.Color) -> @Colors.Color {
    match tokens.get(key) {
      Some(v) => composite_over(v, surface)
      None => fallback
    }
  }
  refit_text(
    {
      ..base,
      surface_under: solid("sidebar", base.surface_under),
      panel: solid("card", base.panel),
      elevated_primary: solid("popover", base.elevated_primary),
      elevated_secondary: solid("muted", base.elevated_secondary),
      control: solid("field", base.control),
      border_light: solid("border-soft", base.border_light),
      border: solid("border", base.border),
      border_heavy: solid("border-heavy", base.border_heavy),
      accent_bg: solid("accent", base.accent_bg),
      accent_bg_hover: solid("hover", base.accent_bg_hover),
      button_secondary: solid("secondary", base.button_secondary),
    },
    target,
  )
}

///|
fn mica_surface_scheme(
  base : @ColorsDesign.SurfaceScheme,
  target : ContrastTarget,
) -> @ColorsDesign.SurfaceScheme {
  let surface = base.surface
  let dark = base.seed.is_dark
  let white = @Colors.Color::rgb(r=255, g=255, b=255)
  let black = @Colors.Color::rgb(r=0, g=0, b=0)
  // Layers are white veils over the canvas; subtle fills darken it by day.
  let lift = fn(light : Double, night : Double) -> @Colors.Color {
    surface.lerp(white, if dark { night } else { light })
  }
  let sink = fn(light : Double, night : Double) -> @Colors.Color {
    if dark {
      surface.lerp(white, night)
    } else {
      surface.lerp(black, light)
    }
  }
  let card = lift(0.7, 0.054)
  refit_text(
    {
      ..base,
      surface_under: surface,
      panel: card,
      elevated_primary: lift(1.0, 0.081),
      elevated_secondary: sink(0.028, 0.035),
      control: lift(0.9, 0.06),
      border_light: sink(0.03, 0.05),
      border: sink(0.058, 0.09),
      border_heavy: surface.lerp(
        base.text_primary,
        if dark {
          0.54
        } else {
          0.45
        },
      ),
      accent_bg: card.lerp(base.accent, if dark { 0.18 } else { 0.10 }),
      accent_bg_hover: sink(0.045, 0.12),
      accent_bg_active: sink(0.07, 0.16),
      button_secondary: lift(0.95, 0.09),
      on_button_secondary: base.text_primary,
    },
    target,
  )
}

///|
/// Solve the `SurfaceScheme` of `seed` for a surface style.
///
/// - `Soft`, `Tactile`, `Pixel`: the contrast solver under `target`
///   (`apply_contrast_target`).
/// - `Tonal`: `tonal_surface_scheme` — everything derives from the accent
///   in HCT; `seed.surface` and `seed.ink` are not read.
/// - `Glass`: the solver result with its surfaces replaced by the opaque
///   equivalents of the translucent materials over `seed.surface`.
/// - `Mica`: the solver result with its surfaces replaced by neutral layers
///   lifted from `seed.surface` (70% and 100% white veils by day, 5% and 8%
///   at night).
pub fn solve_surface_scheme(
  seed : @ColorsDesign.ThemeSeed,
  target~ : ContrastTarget = Standard,
  surface~ : SurfaceStyle = Soft,
) -> @ColorsDesign.SurfaceScheme {
  match surface {
    Tonal => tonal_surface_scheme(seed, target~)
    Soft | Tactile | Pixel | Glass | Mica => {
      let solved = apply_contrast_target(
        @ColorsDesign.generate_surface_scheme(seed),
        target,
      )
      match surface {
        Glass => glass_surface_scheme(solved, target)
        Mica => mica_surface_scheme(solved, target)
        _ => solved
      }
    }
  }
}

///|
/// Color tokens a surface style layers over `surface_scheme_to_token_map`
/// (empty for `Soft`, `Tactile`, and `Pixel`):
///
/// - `Tonal`: every `tonal_role_tokens` role that does not collide with a
///   token of another meaning (`secondary` and `on-secondary` stay the
///   button pair, which becomes the secondary container), `input` as the
///   outline, `raised` as the outline variant, and container-tinted sidebar
///   selection.
/// - `Glass`: translucent `card`, `popover`, `sidebar`, `window`, fills,
///   and hairline borders, meant to sit under a `surface-backdrop` blur.
/// - `Mica`: the lifted secondary button, a translucent `popover` and
///   `window`, a stronger `raised` step, and the subtle sidebar selection.
pub fn surface_material_tokens(
  scheme : @ColorsDesign.SurfaceScheme,
  shape : ThemeShape,
) -> Map[String, UInt32] {
  let dark = scheme.seed.is_dark
  match shape.surface {
    Soft | Tactile | Pixel => Map([])
    Tonal => {
      let out = tonal_role_tokens(scheme.seed.accent, dark~)
      let container = out.get("secondary-container")
      let on_container = out.get("on-secondary-container")
      // `surface` stays whatever the base map calls it (the same tone here).
      out.remove("surface")
      out.remove("secondary")
      out.remove("on-secondary")
      // Under a high-contrast target the scheme moves its fills.
      out["primary"] = color_to_u32(scheme.accent)
      out["on-primary"] = color_to_u32(scheme.on_accent)
      for
        pair in [
          ("secondary", container),
          ("sidebar-accent", container),
          ("secondary-foreground", on_container),
          ("accent-foreground", on_container),
          ("sidebar-accent-foreground", on_container),
        ] {
        match pair.1 {
          Some(v) => out[pair.0] = v
          None => ()
        }
      }
      out["input"] = color_to_u32(scheme.border_heavy)
      match out.get("outline-variant") {
        Some(v) => out["raised"] = v
        None => ()
      }
      out
    }
    Glass => glass_tokens(scheme.seed.surface, scheme.accent, dark)
    Mica => {
      let white = @Colors.Color::rgb(r=255, g=255, b=255)
      let black = @Colors.Color::rgb(r=0, g=0, b=0)
      let surface = scheme.surface
      Map([
        ("secondary", color_to_u32(scheme.button_secondary)),
        ("secondary-foreground", color_to_u32(scheme.on_button_secondary)),
        ("popover", u32_alpha(scheme.elevated_primary, 0.86)),
        ("window", u32_alpha(surface, 0.86)),
        (
          "raised",
          color_to_u32(
            if dark {
              surface.lerp(white, 0.2)
            } else {
              surface.lerp(black, 0.16)
            },
          ),
        ),
        (
          "sidebar-accent",
          color_to_u32(
            if dark {
              surface.lerp(white, 0.09)
            } else {
              surface.lerp(black, 0.06)
            },
          ),
        ),
      ])
    }
  }
}
