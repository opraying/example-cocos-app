/// - **Overlay**: builder-values — Stripe + Codex accessible theme mapper for Tailwind v4 / shadcn `DesignSystemSpec` and Codex CSS variables.

///|
fn color_to_u32(c : @Colors.Color) -> UInt32 {
  @Colors.rgba_u32(c.r(), c.g(), c.b(), a=c.a())
}

///|
fn u32_to_oklch_css(rgba : UInt32) -> String {
  @Colors.Color::from_packed(rgba).to_rgba().to_css_oklch()
}

///|
/// Map a `@ColorsDesign.SurfaceScheme` into the full Tailwind v4 / shadcn
/// semantic color token map (`Map[String, UInt32]`).
pub fn surface_scheme_to_token_map(
  scheme : @ColorsDesign.SurfaceScheme,
) -> Map[String, UInt32] {
  let chart5 = scheme.accent.lerp_oklab(
    scheme.text_primary,
    if scheme.seed.is_dark {
      0.24
    } else {
      0.32
    },
  )
  let code_hl = scheme.text_primary.lerp_oklab(
    scheme.elevated_secondary,
    if scheme.seed.is_dark {
      0.90
    } else {
      0.94
    },
  )
  Map([
    ("canvas", color_to_u32(scheme.surface)),
    ("background", color_to_u32(scheme.surface)),
    ("surface", color_to_u32(scheme.surface)),
    ("surface-under", color_to_u32(scheme.surface_under)),
    ("panel", color_to_u32(scheme.elevated_secondary)),
    ("card", color_to_u32(scheme.panel)),
    ("card-foreground", color_to_u32(scheme.text_primary)),
    ("popover", color_to_u32(scheme.elevated_primary)),
    ("popover-foreground", color_to_u32(scheme.text_primary)),
    ("elevated", color_to_u32(scheme.elevated_secondary)),
    ("hover", color_to_u32(scheme.accent_bg_hover)),
    ("control", color_to_u32(scheme.control)),
    ("label", color_to_u32(scheme.text_primary)),
    ("foreground", color_to_u32(scheme.text_primary)),
    ("primary", color_to_u32(scheme.accent)),
    ("primary-foreground", color_to_u32(scheme.on_accent)),
    ("accent", color_to_u32(scheme.accent_bg)),
    ("accent-foreground", color_to_u32(scheme.text_primary)),
    ("on-accent", color_to_u32(scheme.on_accent)),
    ("text-accent", color_to_u32(scheme.text_accent)),
    ("secondary", color_to_u32(scheme.surface_under)),
    ("secondary-foreground", color_to_u32(scheme.text_primary)),
    ("muted", color_to_u32(scheme.elevated_secondary)),
    ("muted-foreground", color_to_u32(scheme.text_secondary)),
    ("tertiary-foreground", color_to_u32(scheme.text_tertiary)),
    ("danger", color_to_u32(scheme.danger)),
    ("destructive", color_to_u32(scheme.danger)),
    ("destructive-foreground", color_to_u32(scheme.on_danger)),
    ("destructive-soft", color_to_u32(scheme.danger_soft)),
    ("success", color_to_u32(scheme.success)),
    ("success-foreground", color_to_u32(scheme.on_success)),
    ("success-soft", color_to_u32(scheme.success_soft)),
    ("warning", color_to_u32(scheme.warning)),
    ("warning-foreground", color_to_u32(scheme.on_warning)),
    ("warning-soft", color_to_u32(scheme.warning_soft)),
    ("info", color_to_u32(scheme.info)),
    ("info-foreground", color_to_u32(scheme.on_info)),
    ("info-soft", color_to_u32(scheme.info_soft)),
    ("line", color_to_u32(scheme.border)),
    ("border", color_to_u32(scheme.border)),
    ("border-soft", color_to_u32(scheme.border_light)),
    ("border-heavy", color_to_u32(scheme.border_heavy)),
    ("input", color_to_u32(scheme.border)),
    ("ring", color_to_u32(scheme.border_focus)),
    ("selection", color_to_u32(scheme.selection)),
    ("selection-foreground", color_to_u32(scheme.text_primary)),
    ("sidebar", color_to_u32(scheme.surface_under)),
    ("sidebar-foreground", color_to_u32(scheme.text_primary)),
    ("sidebar-primary", color_to_u32(scheme.accent)),
    ("sidebar-primary-foreground", color_to_u32(scheme.on_accent)),
    ("sidebar-accent", color_to_u32(scheme.elevated_secondary)),
    ("sidebar-accent-foreground", color_to_u32(scheme.text_primary)),
    ("sidebar-border", color_to_u32(scheme.border_light)),
    ("sidebar-ring", color_to_u32(scheme.border_focus)),
    ("chart-1", color_to_u32(scheme.accent)),
    ("chart-2", color_to_u32(scheme.info)),
    ("chart-3", color_to_u32(scheme.success)),
    ("chart-4", color_to_u32(scheme.danger)),
    ("chart-5", color_to_u32(chart5)),
    ("code", color_to_u32(scheme.elevated_secondary)),
    ("code-foreground", color_to_u32(scheme.text_primary)),
    ("code-highlight", color_to_u32(code_hl)),
    ("code-number", color_to_u32(scheme.text_secondary)),
    // App-shell surface ladder and window-inactive accent.
    (
      "raised",
      color_to_u32(
        if scheme.seed.is_dark {
          scheme.elevated_primary
        } else {
          scheme.border_light
        },
      ),
    ),
    ("inactive-accent", color_to_u32(scheme.text_tertiary)),
    ("field", color_to_u32(scheme.control)),
    // Backdrop of a whole app window (translucent under `Glass` / `Mica`).
    ("window", color_to_u32(scheme.surface)),
  ])
}

///|
/// Generate a complete multi-dimensional Tailwind v4 / shadcn `DesignSystemSpec`
/// from light and dark `@ColorsDesign.ThemeSeed`s (combining Codex surface
/// topology with Stripe OKLCH perceptual mixing and WCAG contrast guarantees).
///
/// Both schemes are solved by `solve_surface_scheme` for the shape's surface
/// style under `target` (the default `Standard` keeps the stock solver
/// output) and `shape`, when supplied, overrides spacing, radii, corner
/// curve, border widths, fonts, shadows, press offsets, and style vars. Both
/// palettes always carry the `surface_edge_tokens` and
/// `surface_material_tokens` of the shape (the default `Soft` shape when
/// none is given).
/// `tokens_patch` is applied last, for dimensions `ThemeShape` does not model
/// (type scale, durations, springs, individual radii or border widths).
pub fn generate_tailwind_theme(
  light_seed~ : @ColorsDesign.ThemeSeed,
  dark_seed~ : @ColorsDesign.ThemeSeed,
  name~ : String = "accessible-theme",
  target~ : ContrastTarget = Standard,
  shape? : ThemeShape,
  tokens_patch? : DesignTokensPatch,
) -> DesignSystemSpec {
  let edge_shape = match shape {
    Some(s) => s
    None => ThemeShape::new()
  }
  let surface = edge_shape.surface
  let light_scheme = solve_surface_scheme(light_seed, target~, surface~)
  let dark_scheme = solve_surface_scheme(dark_seed, target~, surface~)
  let base = shadcn_design_system()
  let light_map = surface_scheme_to_token_map(light_scheme)
  let dark_map = surface_scheme_to_token_map(dark_scheme)
  for pair in [(light_scheme, light_map), (dark_scheme, dark_map)] {
    let (scheme, map) = pair
    surface_edge_tokens(scheme, edge_shape).each(fn(k, v) { map[k] = v })
    surface_material_tokens(scheme, edge_shape).each(fn(k, v) { map[k] = v })
  }
  let colors = base.extend_spec(name~, tokens_patch={
    ..DesignTokensPatch::empty(),
    light: Some(light_map),
    dark: Some(dark_map),
  })
  let shaped = match shape {
    Some(s) => colors.extend_spec(name~, tokens_patch=s.to_patch())
    None => colors
  }
  match tokens_patch {
    Some(p) => shaped.extend_spec(name~, tokens_patch=p)
    None => shaped
  }
}

///|
/// Scale the default Tailwind v4 type ramp: every font size is multiplied by
/// `scale` (clamped to `0.5..2`) and every line height additionally by
/// `leading` (clamped to `0.7..1.6`), rounded to 0.1px. Feed the result to
/// `DesignTokensPatch.text_scale`.
pub fn scaled_text_scale(
  scale~ : Double = 1.0,
  leading~ : Double = 1.0,
) -> Map[String, TextScaleEntry] {
  let s = scale.max(0.5).min(2.0)
  let l = leading.max(0.7).min(1.6)
  let out : Map[String, TextScaleEntry] = Map([])
  for entry in text_scale_v4_defaults() {
    let (name, fs, lh) = entry
    out[name] = TextScaleEntry::new(round_px(fs * s), round_px(lh * s * l))
  }
  out
}

///|
/// Export a `@ColorsDesign.SurfaceScheme` into Codex-compatible CSS custom
/// properties (`--color-background-*`, `--color-text-*`, `--color-border-*`,
/// `--color-icon-*`) formatted in `oklch(...)`.
pub fn scheme_to_codex_css_vars(
  scheme : @ColorsDesign.SurfaceScheme,
) -> Map[String, String] {
  let ok = fn(c : @Colors.Color) -> String { c.to_rgba().to_css_oklch() }
  Map([
    ("--app-base-accent", scheme.seed.accent.to_hex()),
    ("--app-base-surface", scheme.seed.surface.to_hex()),
    ("--app-base-ink", scheme.seed.ink.to_hex()),
    ("--app-base-contrast", scheme.seed.contrast.to_string()),
    ("--color-background-surface", ok(scheme.surface)),
    ("--color-background-surface-under", ok(scheme.surface_under)),
    ("--color-background-panel", ok(scheme.panel)),
    ("--color-background-elevated-primary", ok(scheme.elevated_primary)),
    ("--color-background-elevated-secondary", ok(scheme.elevated_secondary)),
    ("--color-background-control", ok(scheme.control)),
    ("--color-background-editor", ok(scheme.editor)),
    ("--color-background-accent", ok(scheme.accent_bg)),
    ("--color-background-accent-hover", ok(scheme.accent_bg_hover)),
    ("--color-background-accent-active", ok(scheme.accent_bg_active)),
    ("--color-background-button-primary", ok(scheme.button_primary)),
    ("--color-background-button-secondary", ok(scheme.button_secondary)),
    ("--color-border-light", ok(scheme.border_light)),
    ("--color-border", ok(scheme.border)),
    ("--color-border-heavy", ok(scheme.border_heavy)),
    ("--color-border-focus", ok(scheme.border_focus)),
    ("--color-simple-scrim", ok(scheme.scrim)),
    ("--color-text-foreground", ok(scheme.text_primary)),
    ("--color-text-foreground-secondary", ok(scheme.text_secondary)),
    ("--color-text-foreground-tertiary", ok(scheme.text_tertiary)),
    ("--color-text-accent", ok(scheme.text_accent)),
    ("--color-text-button-primary", ok(scheme.on_button_primary)),
    ("--color-text-button-secondary", ok(scheme.on_button_secondary)),
    ("--color-icon-primary", ok(scheme.icon_primary)),
    ("--color-icon-secondary", ok(scheme.icon_secondary)),
    ("--color-icon-tertiary", ok(scheme.icon_tertiary)),
    ("--color-icon-accent", ok(scheme.icon_accent)),
    ("--color-semantic-success", ok(scheme.success)),
    ("--color-semantic-warning", ok(scheme.warning)),
    ("--color-semantic-danger", ok(scheme.danger)),
    ("--color-semantic-info", ok(scheme.info)),
  ])
}

///|
/// Emit Tailwind v4 `oklch(...)` CSS custom properties (`:root`, `.dark`,
/// `[data-theme="dark"]`, and `@media (prefers-color-scheme: dark)`).
pub fn DesignSystemSpec::to_oklch_css_variables_stylesheet(
  self : DesignSystemSpec,
) -> String {
  let out = StringBuilder(capacity=4096)
  out.write_string("/* DesignSystem (OKLCH): ")
  out.write_string(self.name)
  out.write_string(" */\n:root {\n")
  for k in sorted_map_keys(self.tokens.light) {
    let css_col = u32_to_oklch_css(self.tokens.light[k])
    out.write_string("  --color-")
    out.write_string(k)
    out.write_string(": ")
    out.write_string(css_col)
    out.write_string(";\n  --")
    out.write_string(k)
    out.write_string(": ")
    out.write_string(css_col)
    out.write_string(";\n")
  }
  out.write_string("}\n")
  let dark_keys = sorted_map_keys(self.tokens.dark)
  if dark_keys.length() > 0 {
    out.write_string(".dark, [data-theme=\"dark\"] {\n")
    for k in dark_keys {
      let css_col = u32_to_oklch_css(self.tokens.dark[k])
      out.write_string("  --color-")
      out.write_string(k)
      out.write_string(": ")
      out.write_string(css_col)
      out.write_string(";\n  --")
      out.write_string(k)
      out.write_string(": ")
      out.write_string(css_col)
      out.write_string(";\n")
    }
    out.write_string("}\n")
  }
  out.to_string()
}
// ============================================================================
// Contrast target profiles (Soft / Standard AA / High-Contrast AAA)
// ============================================================================

///|
/// WCAG contrast target profile applied on top of a generated
/// `@ColorsDesign.SurfaceScheme` (`Standard` reproduces the stock solver).
#derive(Eq, Debug)
pub(all) enum ContrastTarget {
  Soft
  Standard
  High
}

///|
/// Parse a contrast target keyword (`soft`, `aa`/`standard`, `aaa`/`high`);
/// unknown keywords fall back to `Standard`.
pub fn ContrastTarget::parse(s : StringView) -> ContrastTarget {
  match s.to_owned().trim().to_lower() {
    "soft" | "aa-large" | "low" => Soft
    "aaa" | "high" | "high-contrast" => High
    _ => Standard
  }
}

///|
/// Return the canonical keyword of this target (`soft`, `aa`, `aaa`).
pub fn ContrastTarget::name(self : ContrastTarget) -> String {
  match self {
    Soft => "soft"
    Standard => "aa"
    High => "aaa"
  }
}

///|
/// Minimum WCAG 2.1 ratios enforced for each semantic role under a `ContrastTarget`.
#derive(Eq, Debug)
pub(all) struct ContrastThresholds {
  /// `text_primary` on `surface`.
  body : Double
  /// Secondary text, accent text, text on panels and secondary buttons.
  secondary : Double
  /// Tertiary captions.
  tertiary : Double
  /// Foregrounds on filled accent / semantic backgrounds.
  on_fill : Double
  /// APCA `|Lc|` floor for the same filled pairs.
  on_fill_apca : Double
  /// Non-text UI such as the focus ring.
  ui : Double
}

///|
/// Return the per-role WCAG thresholds of this target.
pub fn ContrastTarget::thresholds(self : ContrastTarget) -> ContrastThresholds {
  match self {
    Soft =>
      {
        body: 4.5,
        secondary: 3.0,
        tertiary: 2.2,
        on_fill: 3.0,
        on_fill_apca: 45.0,
        ui: 2.0,
      }
    Standard =>
      {
        body: 7.0,
        secondary: 4.5,
        tertiary: 3.0,
        on_fill: 4.5,
        on_fill_apca: 60.0,
        ui: 3.0,
      }
    High =>
      {
        body: 7.0,
        secondary: 7.0,
        tertiary: 4.5,
        on_fill: 7.0,
        on_fill_apca: 75.0,
        ui: 4.5,
      }
  }
}

///|
fn fit_contrast(
  fg : @Colors.Color,
  bg : @Colors.Color,
  ratio : Double,
) -> @Colors.Color {
  let fg_rgba = fg.to_rgba()
  let bg_rgba = bg.to_rgba()
  if @ColorsDesign.wcag_contrast(fg_rgba, bg_rgba) >= ratio {
    return fg
  }
  // The bisection can settle a hair below the floor and 8-bit quantization
  // (`to_color`) can shave a little more, so verify the quantized color and
  // aim progressively higher before falling back to pure black / white.
  for bump in [0.02, 0.06, 0.15, 0.3] {
    let solved = @ColorsDesign.solve_for_contrast(
      fg_rgba,
      bg_rgba,
      ratio + bump,
    ).to_color()
    if @ColorsDesign.wcag_contrast(solved.to_rgba(), bg_rgba) >= ratio {
      return solved
    }
  }
  let ensured = @ColorsDesign.ensure_contrast(
    fg_rgba,
    bg_rgba,
    min_ratio=ratio + 0.05,
  ).to_color()
  if @ColorsDesign.wcag_contrast(ensured.to_rgba(), bg_rgba) >= ratio {
    return ensured
  }
  let white = @Colors.Color::rgb(r=255, g=255, b=255)
  let black = @Colors.Color::rgb(r=0, g=0, b=0)
  if @ColorsDesign.wcag_contrast(white.to_rgba(), bg_rgba) >=
    @ColorsDesign.wcag_contrast(black.to_rgba(), bg_rgba) {
    white
  } else {
    black
  }
}

///|
/// Re-solve a scheme's foreground / fill pairs so every audited pair meets
/// the thresholds of `target`.
///
/// Schemes whose seed disables `enforce_wcag` are returned untouched (raw
/// Codex mixing). `Standard` keeps the stock solver output and only floors
/// pairs that rounding left a hair below AA; `Soft` starts from the raw mix
/// and only floors pairs at the soft minimums. Solid fills (accent and the
/// semantic colors) are re-solved from the raw seed hues with
/// `@ColorsDesign.solve_fill_pair` at each target's `on_fill` /
/// `on_fill_apca` floors (3:1 / Lc 45, 4.5:1 / Lc 60, 7:1 / Lc 75).
pub fn apply_contrast_target(
  scheme : @ColorsDesign.SurfaceScheme,
  target : ContrastTarget,
) -> @ColorsDesign.SurfaceScheme {
  if !scheme.seed.enforce_wcag {
    return scheme
  }
  let t = target.thresholds()
  let base = match target {
    Standard => scheme
    Soft =>
      @ColorsDesign.generate_surface_scheme({
        ..scheme.seed,
        enforce_wcag: false,
      })
    High => scheme
  }
  let surface = base.surface
  let text_primary = fit_contrast(
    fit_contrast(base.text_primary, surface, t.body),
    base.panel,
    t.secondary,
  )
  let text_secondary = fit_contrast(base.text_secondary, surface, t.secondary)
  let text_tertiary = fit_contrast(base.text_tertiary, surface, t.tertiary)
  let text_accent = fit_contrast(base.text_accent, surface, t.secondary)
  let border_focus = fit_contrast(base.border_focus, surface, t.ui)
  let on_button_secondary = fit_contrast(
    base.on_button_secondary,
    base.button_secondary,
    t.secondary,
  )
  // Filled roles: the foreground is picked perceptually (white unless the
  // fill is genuinely light) and the fill itself moves in OKLCH lightness to
  // reach the target's WCAG + APCA floors. The text color is never swapped,
  // so a green button never ends up with black text.
  let solve_fill = fn(raw : @Colors.Color) -> (@Colors.Color, @Colors.Color) {
    let p = @ColorsDesign.solve_fill_pair(
      raw,
      min_ratio=t.on_fill,
      min_apca=t.on_fill_apca,
    )
    (p.fill, p.on)
  }
  let seed = scheme.seed
  let (accent, on_accent) = solve_fill(seed.accent)
  let (success, on_success) = solve_fill(seed.success)
  let (warning, on_warning) = solve_fill(seed.warning)
  let (danger, on_danger) = solve_fill(seed.danger)
  let (info, on_info) = solve_fill(seed.info)
  {
    ..base,
    text_primary,
    text_secondary,
    text_tertiary,
    text_accent,
    icon_primary: text_primary,
    icon_secondary: text_secondary,
    icon_tertiary: text_tertiary,
    icon_accent: text_accent,
    border_focus,
    accent,
    on_accent,
    button_primary: accent,
    on_button_primary: on_accent,
    on_button_secondary,
    success,
    on_success,
    warning,
    on_warning,
    danger,
    on_danger,
    info,
    on_info,
  }
}

///|
/// Audit `scheme` with the per-role thresholds of `target` (same pairs as
/// `SurfaceScheme::audit`, with `required` / `passed` re-evaluated).
pub fn audit_for_target(
  scheme : @ColorsDesign.SurfaceScheme,
  target : ContrastTarget,
) -> Array[@ColorsDesign.ContrastAuditEntry] {
  let t = target.thresholds()
  scheme
  .audit()
  .map(fn(e) {
    let required = match e.pair {
      "text_primary / surface" => t.body
      "text_tertiary / surface" => t.tertiary
      "border_focus / surface" => t.ui
      "on_accent / accent"
      | "on_success / success"
      | "on_warning / warning"
      | "on_danger / danger"
      | "on_info / info" => t.on_fill
      _ => t.secondary
    }
    { ..e, required, passed: e.wcag >= required, }
  })
}

// ============================================================================
// ThemeShape: non-color DesignSystemSpec dimensions
// ============================================================================

///|
/// Corner radius personality of a generated theme.
#derive(Eq, Debug)
pub(all) enum RadiusStyle {
  Sharp
  Default
  Rounded
  Pill
}

///|
/// Parse a radius style keyword (`sharp`, `default`, `rounded`, `pill`);
/// unknown keywords fall back to `Default`.
pub fn RadiusStyle::parse(s : StringView) -> RadiusStyle {
  match s.to_owned().trim().to_lower() {
    "sharp" | "none" | "square" => Sharp
    "rounded" | "soft" => Rounded
    "pill" | "full" => Pill
    _ => Default
  }
}

///|
/// Return the canonical keyword of this radius style.
pub fn RadiusStyle::name(self : RadiusStyle) -> String {
  match self {
    Sharp => "sharp"
    Default => "default"
    Rounded => "rounded"
    Pill => "pill"
  }
}

///|
/// Elevation and press personality of a generated theme.
#derive(Eq, Debug)
pub(all) enum SurfaceStyle {
  /// Blurred ambient shadows; controls scale down slightly when pressed.
  Soft
  /// Solid bottom lip under every raised surface: hover lifts it, press
  /// sinks the face onto its base.
  Tactile
  /// Zero-blur diagonal offset shadows with a contrasting second layer;
  /// press slides the face into its shadow.
  Pixel
  /// Tonal surface containers derived from the accent in HCT (CAM16 hue and
  /// chroma, L* tone) replace borders; two-layer key + ambient elevation,
  /// currentColor state layers on hover and press.
  Tonal
  /// Translucent materials over a blurred backdrop: hairline translucent
  /// borders, a specular top highlight, layered contact + ambient shadows,
  /// and controls that desaturate when their window is inactive.
  Glass
  /// Quiet neutral layers lifted from the canvas: a 1px top highlight and a
  /// darker bottom edge on every control, and a 2px accent indicator under
  /// focused fields.
  Mica
}

///|
/// Parse a surface style keyword (`soft`, `tactile`, `pixel`, `tonal`,
/// `glass`, `mica`); unknown keywords fall back to `Soft`.
pub fn SurfaceStyle::parse(s : StringView) -> SurfaceStyle {
  match s.to_owned().trim().to_lower() {
    "tactile" | "lip" | "raised" => Tactile
    "pixel" | "offset" | "hard" => Pixel
    "tonal" | "hct" => Tonal
    "glass" | "vibrancy" | "translucent" => Glass
    "mica" | "acrylic" | "layered" => Mica
    _ => Soft
  }
}

///|
/// Return the canonical keyword of this surface style.
pub fn SurfaceStyle::name(self : SurfaceStyle) -> String {
  match self {
    Soft => "soft"
    Tactile => "tactile"
    Pixel => "pixel"
    Tonal => "tonal"
    Glass => "glass"
    Mica => "mica"
  }
}

///|
/// Decorative overlay texture exposed through the `texture-*` style vars.
#derive(Eq, Debug)
pub(all) enum SurfaceTexture {
  Plain
  /// Fine dot screen, like printed card stock.
  Halftone
  /// Horizontal CRT scanlines.
  Scanlines
  /// Thin accent-colored grid.
  Grid
}

///|
/// Parse a texture keyword (`plain`, `halftone`, `scanlines`, `grid`);
/// unknown keywords fall back to `Plain`.
pub fn SurfaceTexture::parse(s : StringView) -> SurfaceTexture {
  match s.to_owned().trim().to_lower() {
    "halftone" | "dots" | "paper" => Halftone
    "scanlines" | "crt" => Scanlines
    "grid" => Grid
    _ => Plain
  }
}

///|
/// Return the canonical keyword of this texture.
pub fn SurfaceTexture::name(self : SurfaceTexture) -> String {
  match self {
    Plain => "plain"
    Halftone => "halftone"
    Scanlines => "scanlines"
    Grid => "grid"
  }
}

///|
/// Non-color design dimensions (spacing, radii, corner curve, borders, fonts,
/// elevation, press behavior, surface texture) layered onto a generated
/// `DesignSystemSpec`.
#derive(Eq, Debug)
pub(all) struct ThemeShape {
  spacing_unit : Double
  radius_style : RadiusStyle
  radius_scale : Double
  corner_curve : CornerCurve
  border_width : Double
  font_sans : String
  font_mono : String
  shadow_strength : Double
  surface : SurfaceStyle
  /// Hard-edge depth in px for `Tactile` lips and `Pixel` offsets.
  depth : Double
  texture : SurfaceTexture
  texture_strength : Double
}

///|
/// Default sans-serif font stack used by `ThemeShape::new`.
pub let default_font_sans : String = "system-ui, -apple-system, sans-serif"

///|
/// Default monospace font stack used by `ThemeShape::new`.
pub let default_font_mono : String = "ui-monospace, SFMono-Regular, monospace"

///|
/// Construct a `ThemeShape`, clamping every numeric dimension into its
/// supported range (`spacing_unit` 1–12px, `radius_scale` 0–3,
/// `border_width` 0–8px, `shadow_strength` 0–3, `depth` 0–12px,
/// `texture_strength` 0–3) and sanitizing font stacks.
pub fn ThemeShape::new(
  spacing_unit~ : Double = 4.0,
  radius_style~ : RadiusStyle = Default,
  radius_scale~ : Double = 1.0,
  corner_curve~ : CornerCurve = Circular,
  border_width~ : Double = 1.0,
  font_sans~ : String = default_font_sans,
  font_mono~ : String = default_font_mono,
  shadow_strength~ : Double = 1.0,
  surface~ : SurfaceStyle = Soft,
  depth~ : Double = 4.0,
  texture~ : SurfaceTexture = Plain,
  texture_strength~ : Double = 1.0,
) -> ThemeShape {
  {
    spacing_unit: spacing_unit.max(1.0).min(12.0),
    radius_style,
    radius_scale: radius_scale.max(0.0).min(3.0),
    corner_curve,
    border_width: border_width.max(0.0).min(8.0),
    font_sans: sanitize_font_stack(font_sans, default_font_sans),
    font_mono: sanitize_font_stack(font_mono, default_font_mono),
    shadow_strength: shadow_strength.max(0.0).min(3.0),
    surface,
    depth: round_px(depth.max(0.0).min(12.0)),
    texture,
    texture_strength: texture_strength.max(0.0).min(3.0),
  }
}

///|
/// Strip characters that could escape a CSS `font-family` declaration
/// (`;`, braces, angle brackets, backslashes, control characters).
fn sanitize_font_stack(s : String, fallback : String) -> String {
  let out = StringBuilder()
  for ch in s {
    match ch {
      ';' | '{' | '}' | '<' | '>' | '\\' | '@' => ()
      _ => if ch.to_int() >= 32 { out.write_char(ch) }
    }
  }
  let r = out.to_string().trim().to_owned()
  if r.length() == 0 {
    fallback
  } else {
    r
  }
}

///|
fn round_px(x : Double) -> Double {
  (x * 10.0).round() / 10.0
}

///|
/// Resolve the radius token table (`xs`..`4xl`, `control`, `card`, `panel`,
/// `none`, `full`) for this shape.
pub fn ThemeShape::radii(self : ThemeShape) -> Map[String, Double] {
  let mult = self.radius_scale *
    (match self.radius_style {
      Sharp => 0.0
      Default => 1.0
      Rounded => 1.75
      Pill => 2.0
    })
  let out : Map[String, Double] = Map([("none", 0.0), ("full", 9999.0)])
  let base = [
    ("xs", 2.0),
    ("sm", 4.0),
    ("md", 6.0),
    ("lg", 8.0),
    ("xl", 12.0),
    ("2xl", 16.0),
    ("3xl", 24.0),
    ("4xl", 32.0),
    ("control", 6.0),
    ("card", 10.0),
    ("panel", 8.0),
  ]
  for pair in base {
    let (k, v) = pair
    out[k] = round_px(v * mult)
  }
  if self.radius_style is Pill && self.radius_scale > 0.0 {
    out["control"] = 9999.0
  }
  out
}

///|
/// Fallback color of token-painted hard edges, for consumers that do not
/// resolve shadow tokens.
const EDGE_FALLBACK : UInt32 = 0x1B1B1F66U

///|
fn edge_layer(dx : Double, dy : Double, token : String) -> BoxShadowSpec {
  BoxShadowSpec::new(dx~, dy~, color=EDGE_FALLBACK, token~)
}

///|
fn ambient_layer(
  dy : Double,
  blur : Double,
  spread : Double,
  alpha : Double,
) -> Array[BoxShadowSpec] {
  let a = (alpha * 255.0)
    .round()
    .max(0.0)
    .min(255.0)
    .to_int()
    .reinterpret_as_uint()
  if a == 0U {
    []
  } else {
    [BoxShadowSpec::new(dy~, blur~, spread~, color=a)]
  }
}

///|
/// Resolve the elevation ladder (`2xs`..`2xl`) plus the role shadows
/// `control`, `control-hover`, `control-pressed`, `card`, `card-hover`,
/// `field`, and `field-focus` for this shape's `surface` style.
///
/// - `Soft`: the default Tailwind v4 ladder scaled by `shadow_strength`.
/// - `Tactile`: a solid `depth`px bottom lip painted by the `edge` color
///   token, with a soft ambient shadow under the higher steps.
/// - `Pixel`: zero-blur `depth`px diagonal offsets painted by `edge`, with a
///   second `edge-accent` layer on cards and the higher steps.
/// - `Tonal`: two-layer key + ambient elevation levels; controls rest flat
///   and gain level 1 on hover, focused fields thicken their outline.
/// - `Glass`: an inset `highlight` on top of a tight contact shadow and a
///   wide ambient one; focused fields get a soft `focus-halo`.
/// - `Mica`: an inset `highlight` plus a 1px `edge` under every control,
///   and an inset bottom indicator on fields (`field-edge`, 2px `primary`
///   when focused).
///
/// Inset layers painted by a token keep their color when a utility recolors
/// the shadow, so highlights and indicators survive on filled controls.
pub fn ThemeShape::shadows(
  self : ThemeShape,
) -> Map[String, Array[BoxShadowSpec]] {
  match self.surface {
    Soft => self.soft_shadows()
    Tactile => self.tactile_shadows()
    Pixel => self.pixel_shadows()
    Tonal => self.tonal_shadows()
    Glass => self.glass_shadows()
    Mica => self.mica_shadows()
  }
}

///|
/// A 2px `ring`-colored halo: the focus treatment of fields in the styles
/// that do not define their own.
fn ring_focus_shadows() -> Array[(String, Array[BoxShadowSpec])] {
  [
    ("field", []),
    (
      "field-focus",
      [BoxShadowSpec::new(spread=2.0, color=EDGE_FALLBACK, token="ring")],
    ),
  ]
}

///|
fn ThemeShape::tactile_shadows(
  self : ThemeShape,
) -> Map[String, Array[BoxShadowSpec]] {
  let d = self.depth
  let a = self.shadow_strength
  let lip = fn(n : Double) -> Array[BoxShadowSpec] {
    if n <= 0.0 {
      []
    } else {
      [edge_layer(0.0, round_px(n), "edge")]
    }
  }
  Map(
    [
      ("2xs", lip((d * 0.25).max(1.0).min(d))),
      ("xs", lip((d * 0.5).max(1.0).min(d))),
      ("sm", lip(d * 0.75)),
      ("md", lip(d) + ambient_layer(d + 4.0, 12.0, -2.0, 0.10 * a)),
      ("lg", lip(d + 2.0) + ambient_layer(d + 12.0, 24.0, -6.0, 0.16 * a)),
      ("xl", lip(d + 4.0) + ambient_layer(d + 20.0, 36.0, -8.0, 0.20 * a)),
      ("2xl", lip(d + 6.0) + ambient_layer(d + 28.0, 56.0, -12.0, 0.28 * a)),
      ("control", lip(d)),
      ("control-hover", lip(d + 2.0)),
      ("control-pressed", []),
      ("card", lip(d)),
      (
        "card-hover",
        lip(d + 2.0) + ambient_layer(d + 12.0, 24.0, -6.0, 0.14 * a),
      ),
      ..ring_focus_shadows(),
    ],
  )
}

///|
fn ThemeShape::pixel_shadows(
  self : ThemeShape,
) -> Map[String, Array[BoxShadowSpec]] {
  let d = self.depth
  let one = fn(n : Double) -> Array[BoxShadowSpec] {
    if n <= 0.0 {
      []
    } else {
      [edge_layer(round_px(n), round_px(n), "edge")]
    }
  }
  let two = fn(n : Double) -> Array[BoxShadowSpec] {
    if n <= 0.0 {
      []
    } else {
      [
        edge_layer(round_px(n), round_px(n), "edge"),
        edge_layer(round_px(n * 2.0), round_px(n * 2.0), "edge-accent"),
      ]
    }
  }
  Map(
    [
      ("2xs", one((d * 0.34).max(1.0).min(d))),
      ("xs", one((d * 0.67).max(1.0).min(d))),
      ("sm", one(d)),
      ("md", one(d + 1.0)),
      ("lg", two(d + 1.0)),
      ("xl", two(d + 3.0)),
      ("2xl", two(d + 5.0)),
      ("control", one(d)),
      ("control-hover", one(d + 2.0)),
      ("control-pressed", []),
      ("card", two(d + 1.0)),
      ("card-hover", two(d + 3.0)),
      ..ring_focus_shadows(),
    ],
  )
}

///|
/// Scale the default Tailwind v4 elevation ladder by `shadow_strength`
/// (alpha linearly, offset and blur sub-linearly); `0` removes every shadow.
fn ThemeShape::soft_shadows(
  self : ThemeShape,
) -> Map[String, Array[BoxShadowSpec]] {
  let s = self.shadow_strength
  let geo = 0.5 + 0.5 * s
  let out : Map[String, Array[BoxShadowSpec]] = Map([])
  default_shadows().each(fn(k, layers) {
    let scaled : Array[BoxShadowSpec] = []
    for l in layers {
      let alpha = (l.color & 0xFFU).reinterpret_as_int().to_double() * s
      let a = alpha.round().max(0.0).min(255.0).to_int().reinterpret_as_uint()
      if a > 0U {
        scaled.push({
          ..l,
          dy: round_px(l.dy * geo),
          blur: round_px(l.blur * geo),
          color: (l.color & 0xFFFFFF00U) | a,
        })
      }
    }
    out[k] = scaled
  })
  out["control-hover"] = out.get("sm").unwrap_or([])
  out["control-pressed"] = out.get("2xs").unwrap_or([])
  out["card-hover"] = out.get("lg").unwrap_or([])
  for pair in ring_focus_shadows() {
    out[pair.0] = pair.1
  }
  out
}

///|
/// Pointer-feedback offsets in px, emitted as `--lift-x`, `--lift-y` (hover)
/// and `--press-x`, `--press-y` (active). Hover lift plus the `*-hover`
/// shadow keeps the base of a hard edge in place; press travels exactly the
/// edge depth so the face lands on its base.
pub fn ThemeShape::press_numbers(self : ThemeShape) -> Map[String, Double] {
  let d = self.depth
  let (lx, ly, px, py) = match self.surface {
    Soft => (0.0, -1.0, 0.0, 0.0)
    Tactile => (0.0, -2.0, 0.0, d)
    Pixel => (-2.0, -2.0, d, d)
    // Platform styles answer in place: state layers, scale, and shadow.
    Tonal | Glass | Mica => (0.0, 0.0, 0.0, 0.0)
  }
  Map([("lift-x", lx), ("lift-y", ly), ("press-x", px), ("press-y", py)])
}

///|
fn css_num(x : Double) -> String {
  ((x * 1000.0).round() / 1000.0).to_string()
}

///|
/// Style personality as free-form CSS custom properties (see
/// `DesignTokens.vars`):
///
/// - `press-scale`: scale of a pressed control (hard-edge styles travel instead).
/// - `texture-image` / `texture-size` / `texture-opacity` / `texture-blend`:
///   a decorative overlay for canvases.
/// - `display-shadow`: `text-shadow` for display headings.
/// - `label-case` / `label-tracking`: `text-transform` and `letter-spacing`
///   for labels, kickers, and buttons.
/// - `ease-stage` / `stage-stagger`: easing and per-panel delay of stage
///   (curtain) transitions; pair with the `curtain` duration token.
/// - `stage-clip`: the closed `clip-path` an overlay wipes open from.
/// - `label-weight`: `font-weight` of button and chip labels.
/// - `hover-filter`: `filter` of a hovered filled control.
/// - `state-hover` / `state-press`: a `background-image` state layer drawn
///   over a hovered / pressed control (`none` when the style has no layer).
/// - `surface-backdrop`: `backdrop-filter` of cards, popovers, and windows.
/// - `canvas-image`: ambient `background-image` behind the whole canvas,
///   which translucent surfaces pick up.
/// - `inactive-filter`: `filter` of a window that lost focus.
pub fn ThemeShape::style_vars(self : ThemeShape) -> Map[String, String] {
  let out : Map[String, String] = Map([
    ("label-weight", "600"),
    ("hover-filter", "brightness(1.1)"),
    ("state-hover", "none"),
    ("state-press", "none"),
    ("surface-backdrop", "none"),
    ("canvas-image", "none"),
    ("inactive-filter", "none"),
  ])
  let layer = fn(color : String) -> String {
    "linear-gradient(\{color}, \{color})"
  }
  let soft_stage = fn(ease : String) {
    out["display-shadow"] = "none"
    out["label-case"] = "none"
    out["ease-stage"] = ease
    out["stage-stagger"] = "0ms"
    out["stage-clip"] = "inset(-200px)"
  }
  match self.surface {
    Tonal => {
      soft_stage("cubic-bezier(0.2, 0, 0, 1)")
      out["press-scale"] = "0.96"
      out["label-tracking"] = "0.01em"
      out["label-weight"] = "500"
      out["hover-filter"] = "none"
      out["state-hover"] = layer(
        "color-mix(in srgb, currentColor 8%, transparent)",
      )
      out["state-press"] = layer(
        "color-mix(in srgb, currentColor 12%, transparent)",
      )
    }
    Glass => {
      soft_stage("cubic-bezier(0.32, 0.72, 0, 1)")
      out["press-scale"] = "0.97"
      out["label-tracking"] = "-0.01em"
      out["label-weight"] = "500"
      out["hover-filter"] = "brightness(1.05)"
      out["state-press"] = layer("rgba(0, 0, 0, 0.12)")
      out["surface-backdrop"] = "blur(28px) saturate(180%)"
      out["canvas-image"] = "radial-gradient(42% 36% at 14% 16%, color-mix(in oklab, var(--color-primary) 46%, transparent), transparent 100%), radial-gradient(38% 34% at 88% 24%, color-mix(in oklab, var(--color-info) 40%, transparent), transparent 100%), radial-gradient(44% 38% at 72% 90%, color-mix(in oklab, var(--color-destructive) 16%, transparent), transparent 100%), radial-gradient(36% 32% at 20% 86%, color-mix(in oklab, var(--color-success) 18%, transparent), transparent 100%)"
      out["inactive-filter"] = "saturate(0.3)"
    }
    Mica => {
      soft_stage("cubic-bezier(0, 0, 0, 1)")
      out["press-scale"] = "1"
      out["label-tracking"] = "normal"
      out["label-weight"] = "400"
      out["hover-filter"] = "none"
      out["state-hover"] = layer(
        "color-mix(in srgb, var(--color-background) 10%, transparent)",
      )
      out["state-press"] = layer(
        "color-mix(in srgb, var(--color-background) 20%, transparent)",
      )
      out["surface-backdrop"] = "blur(30px) saturate(125%)"
      out["canvas-image"] = "linear-gradient(120deg, color-mix(in oklab, var(--color-primary) 13%, transparent), transparent 46%), linear-gradient(300deg, color-mix(in oklab, var(--color-info) 10%, transparent), transparent 52%)"
      out["inactive-filter"] = "saturate(0.6)"
    }
    Soft => {
      out["press-scale"] = "0.97"
      out["display-shadow"] = "none"
      out["label-case"] = "none"
      out["label-tracking"] = "normal"
      out["ease-stage"] = "cubic-bezier(0.22, 1, 0.36, 1)"
      out["stage-stagger"] = "0ms"
      out["stage-clip"] = "inset(-200px)"
    }
    Tactile => {
      out["press-scale"] = "1"
      out["display-shadow"] = "0 0.07em 0 var(--color-primary)"
      out["label-case"] = "none"
      out["label-tracking"] = "0.01em"
      out["ease-stage"] = "cubic-bezier(0.34, 1.36, 0.64, 1)"
      out["stage-stagger"] = "45ms"
      out["stage-clip"] = "inset(0 0 100% 0)"
    }
    Pixel => {
      out["press-scale"] = "1"
      out["display-shadow"] = "0.05em 0.05em 0 var(--color-edge), -0.03em -0.03em 0 var(--color-edge-accent)"
      out["label-case"] = "uppercase"
      out["label-tracking"] = "0.08em"
      out["ease-stage"] = "steps(6, end)"
      out["stage-stagger"] = "28ms"
      out["stage-clip"] = "inset(0 100% 0 0)"
    }
  }
  let k = self.texture_strength
  match self.texture {
    Plain => {
      out["texture-image"] = "none"
      out["texture-size"] = "auto"
      out["texture-opacity"] = "0"
      out["texture-blend"] = "normal"
    }
    Halftone => {
      out["texture-image"] = "radial-gradient(circle at center, var(--color-foreground) 1px, transparent 1.6px)"
      out["texture-size"] = "14px 14px"
      out["texture-opacity"] = css_num((0.1 * k).min(1.0))
      out["texture-blend"] = "normal"
    }
    Scanlines => {
      out["texture-image"] = "repeating-linear-gradient(0deg, rgba(0, 0, 0, 0.9) 0px, rgba(0, 0, 0, 0.9) 1px, transparent 1px, transparent 3px)"
      out["texture-size"] = "auto"
      out["texture-opacity"] = css_num((0.1 * k).min(1.0))
      out["texture-blend"] = "multiply"
    }
    Grid => {
      out["texture-image"] = "linear-gradient(var(--color-primary) 1px, transparent 1px), linear-gradient(90deg, var(--color-primary) 1px, transparent 1px)"
      out["texture-size"] = "32px 32px"
      out["texture-opacity"] = css_num((0.10 * k).min(1.0))
      out["texture-blend"] = "normal"
    }
  }
  out
}

///|
fn u32_alpha(c : @Colors.Color, alpha : Double) -> UInt32 {
  let a = (alpha * 255.0)
    .round()
    .max(0.0)
    .min(255.0)
    .to_int()
    .reinterpret_as_uint()
  (color_to_u32(c) & 0xFFFFFF00U) | a
}

///|
/// Per-appearance colors that paint hard edges and tint control shadows:
/// `edge` (neutral surfaces), `edge-accent` (second `Pixel` layer), and
/// `primary-edge`, `secondary-edge`, `success-edge`, `warning-edge`,
/// `destructive-edge`, `info-edge` (set as the shadow color of a filled
/// control, e.g. `[--tw-shadow-color:var(--color-primary-edge)]`).
///
/// - `Soft`: translucent tints, so recolored shadows stay ambient.
/// - `Tactile`: each fill darkened in OKLab, opaque; neutrals derive from
///   the border (light) or sink below the canvas (dark).
/// - `Pixel`: ink in light mode; in dark mode the accent and info fills
///   trade places for a neon clash.
/// - `Tonal`: key (`edge`) and ambient (`edge-accent`) elevation tints.
/// - `Glass`: a faint contact tint; fills cast a colored glow.
/// - `Mica`: the darker bottom edge of a control, opaque under fills.
///
/// Every style also carries `highlight` and `lowlight` (inset top and
/// pressed-in tints, transparent unless the style uses them), `field-edge`
/// (the resting indicator of a field), `field-active` (the border of a
/// focused field), and `focus-halo`.
pub fn surface_edge_tokens(
  scheme : @ColorsDesign.SurfaceScheme,
  shape : ThemeShape,
) -> Map[String, UInt32] {
  let black = @Colors.Color::rgb(r=0, g=0, b=0)
  let dark = scheme.seed.is_dark
  let fills = [
    ("primary-edge", scheme.accent),
    ("success-edge", scheme.success),
    ("warning-edge", scheme.warning),
    ("destructive-edge", scheme.danger),
    ("info-edge", scheme.info),
  ]
  let out : Map[String, UInt32] = Map([])
  match shape.surface {
    Soft => {
      let s = shape.shadow_strength
      let neutral = u32_alpha(black, (if dark { 0.45 } else { 0.08 }) * s)
      out["edge"] = neutral
      out["edge-accent"] = neutral
      out["secondary-edge"] = neutral
      for pair in fills {
        let (k, c) = pair
        out[k] = u32_alpha(c.lerp_oklab(black, 0.25), 0.30 * s)
      }
    }
    Tactile => {
      let neutral = if dark {
        scheme.surface.lerp_oklab(black, 0.62)
      } else {
        scheme.border.lerp_oklab(scheme.text_primary, 0.16)
      }
      out["edge"] = color_to_u32(neutral)
      out["secondary-edge"] = color_to_u32(neutral)
      for pair in fills {
        let (k, c) = pair
        out[k] = color_to_u32(
          c.lerp_oklab(black, if dark { 0.42 } else { 0.30 }),
        )
      }
      out["edge-accent"] = out
        .get("primary-edge")
        .unwrap_or(color_to_u32(neutral))
    }
    Pixel =>
      if dark {
        let accent = color_to_u32(scheme.accent)
        let info = color_to_u32(scheme.info)
        out["edge"] = accent
        out["edge-accent"] = info
        out["secondary-edge"] = accent
        out["primary-edge"] = info
        out["info-edge"] = accent
        out["success-edge"] = accent
        out["warning-edge"] = accent
        out["destructive-edge"] = info
      } else {
        let ink = color_to_u32(scheme.text_primary)
        out["edge"] = ink
        out["edge-accent"] = color_to_u32(scheme.accent)
        out["secondary-edge"] = ink
        for pair in fills {
          let (k, _) = pair
          out[k] = ink
        }
      }
    Tonal => {
      let s = shape.shadow_strength
      let key = u32_alpha(black, (if dark { 0.40 } else { 0.20 }) * s)
      out["edge"] = key
      out["edge-accent"] = u32_alpha(
        black,
        (if dark { 0.22 } else { 0.10 }) * s,
      )
      out["secondary-edge"] = key
      for pair in fills {
        let (k, c) = pair
        out[k] = u32_alpha(c.lerp_oklab(black, 0.4), 0.32 * s)
      }
    }
    Glass => {
      let s = shape.shadow_strength
      let contact = u32_alpha(black, (if dark { 0.42 } else { 0.10 }) * s)
      out["edge"] = contact
      out["edge-accent"] = contact
      out["secondary-edge"] = contact
      for pair in fills {
        let (k, c) = pair
        out[k] = u32_alpha(c.lerp_oklab(black, 0.2), 0.34 * s)
      }
    }
    Mica => {
      let s = shape.shadow_strength
      let lip = u32_alpha(black, (if dark { 0.22 } else { 0.16 }) * s)
      out["edge"] = lip
      out["edge-accent"] = lip
      out["secondary-edge"] = lip
      for pair in fills {
        let (k, c) = pair
        out[k] = color_to_u32(
          c.lerp_oklab(black, if dark { 0.30 } else { 0.38 }),
        )
      }
    }
  }
  let white = @Colors.Color::rgb(r=255, g=255, b=255)
  let clear : UInt32 = 0x00000000U
  let (highlight, lowlight, field_edge, halo) = match shape.surface {
    Glass =>
      (
        u32_alpha(white, if dark { 0.16 } else { 0.5 }),
        u32_alpha(black, if dark { 0.32 } else { 0.06 }),
        color_to_u32(scheme.border),
        0.45,
      )
    Mica =>
      (
        u32_alpha(white, if dark { 0.09 } else { 0.08 }),
        clear,
        u32_alpha(scheme.text_primary, if dark { 0.54 } else { 0.45 }),
        0.3,
      )
    Tonal => (clear, clear, color_to_u32(scheme.border_heavy), 0.3)
    Soft | Tactile | Pixel => (clear, clear, color_to_u32(scheme.border), 0.3)
  }
  out["highlight"] = highlight
  out["lowlight"] = lowlight
  out["field-edge"] = field_edge
  // Border of a focused field: the ring color, except where the indicator
  // alone marks focus.
  out["field-active"] = match shape.surface {
    Mica => color_to_u32(scheme.border)
    _ => color_to_u32(scheme.border_focus)
  }
  out["focus-halo"] = u32_alpha(scheme.accent, halo)
  out
}

///|
/// Convert this shape into a `DesignTokensPatch` (spacing, radii, corner
/// curve, border widths, fonts, shadows, press offsets, style vars).
pub fn ThemeShape::to_patch(self : ThemeShape) -> DesignTokensPatch {
  let bw = self.border_width
  {
    ..DesignTokensPatch::empty(),
    spacing_unit: Some(self.spacing_unit),
    radii: Some(self.radii()),
    corner_curve: Some(self.corner_curve),
    border_widths: Some(Map([("default", bw), ("card", bw), ("control", bw)])),
    fonts: Some(
      Map([
        ("sans", self.font_sans),
        ("display", self.font_sans),
        ("mono", self.font_mono),
      ]),
    ),
    shadows: Some(self.shadows()),
    numbers: Some(self.press_numbers()),
    vars: Some(self.style_vars()),
  }
}

///|
fn write_v4_color_block(
  out : StringBuilder,
  colors : Map[String, UInt32],
  indent : String,
) -> Unit {
  for k in sorted_map_keys(colors) {
    out.write_string(indent)
    out.write_string("--color-")
    out.write_string(k)
    out.write_string(": ")
    out.write_string(u32_to_oklch_css(colors[k]))
    out.write_string(";\n")
  }
}

///|
/// Emit a paste-ready Tailwind CSS v4 entry stylesheet: `@import "tailwindcss"`,
/// a class-based `dark` custom variant, an `@theme` block (spacing, radii,
/// fonts, shadows, light `oklch(...)` colors) and `.dark` color overrides.
pub fn DesignSystemSpec::to_tailwind_v4_theme_css(
  self : DesignSystemSpec,
) -> String {
  let t = self.tokens
  let out = StringBuilder(capacity=8192)
  out.write_string("/* ")
  out.write_string(self.name)
  out.write_string(
    " — Tailwind CSS v4 theme (generated by opraying/tailwind) */\n",
  )
  out.write_string("@import \"tailwindcss\";\n\n")
  out.write_string("@custom-variant dark (&:where(.dark, .dark *));\n\n")
  out.write_string("@theme {\n")
  out.write_string("  --spacing: ")
  out.write_string(t.spacing_unit.to_string())
  out.write_string("px;\n")
  out.write_string("  /* corner-curve: ")
  out.write_string(t.corner_curve.name())
  out.write_string("; default border width: ")
  out.write_string(t.border_widths.get("default").unwrap_or(1.0).to_string())
  out.write_string("px */\n")
  for k in sorted_map_keys(t.radii) {
    if k == "none" || k == "full" {
      continue
    }
    out.write_string("  --radius-")
    out.write_string(k)
    out.write_string(": ")
    out.write_string(t.radii[k].to_string())
    out.write_string("px;\n")
  }
  for k in sorted_map_keys(t.fonts) {
    out.write_string("  --font-")
    out.write_string(k)
    out.write_string(": ")
    out.write_string(t.fonts[k])
    out.write_string(";\n")
  }
  for k in sorted_map_keys(t.shadows) {
    if k == "none" {
      continue
    }
    out.write_string(if k.length() == 0 { "  --shadow" } else { "  --shadow-" })
    out.write_string(k)
    out.write_string(": ")
    let layers = t.shadows[k]
    out.write_string(
      if layers.length() == 0 {
        "0 0 #0000"
      } else {
        box_shadows_to_css(layers)
      },
    )
    out.write_string(";\n")
  }
  for k in sorted_map_keys(t.durations) {
    out.write_string("  --duration-")
    out.write_string(k)
    out.write_string(": ")
    out.write_string(t.durations[k].to_string())
    out.write_string("ms;\n")
  }
  for k in ["lift-x", "lift-y", "press-x", "press-y"] {
    match t.numbers.get(k) {
      Some(v) => {
        out.write_string("  --")
        out.write_string(k)
        out.write_string(": ")
        out.write_string(v.to_string())
        out.write_string("px;\n")
      }
      None => ()
    }
  }
  self.write_vars_css(out)
  write_v4_color_block(out, t.light, "  ")
  out.write_string("}\n")
  if t.dark.length() > 0 {
    out.write_string("\n.dark {\n")
    write_v4_color_block(out, t.dark, "  ")
    out.write_string("}\n")
  }
  out.to_string()
}
