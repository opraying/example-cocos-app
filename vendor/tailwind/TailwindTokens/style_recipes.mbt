/// - **Overlay**: builder-values — Built-in style recipes: complete seed + shape + motion definitions that generate first-class `DesignSystemSpec` presets (`joyful-tactile`, `vaporwave-pixel`, `material-tonal`, `cupertino-glass`, `fluent-mica`).

///|
/// Everything needed to generate a complete design system: light and dark
/// `ThemeSeed`s, a contrast target, a `ThemeShape`, and the type and motion
/// dimensions the shape does not model. Tools can load a recipe, let users
/// tune any field, and regenerate; `design_system` / `semantic_design_system`
/// turn it into a spec.
#derive(Eq, Debug)
pub(all) struct StyleRecipe {
  id : String
  name : String
  tagline : String
  light_seed : @ColorsDesign.ThemeSeed
  dark_seed : @ColorsDesign.ThemeSeed
  /// The appearance the style was designed around.
  prefers_dark : Bool
  target : ContrastTarget
  shape : ThemeShape
  /// Explicit radii (px) layered over the shape's ladder, e.g. `control`,
  /// `card`, `panel`.
  radii : Map[String, Double]
  type_scale : Double
  type_leading : Double
  durations : Map[String, Double]
  springs : Map[String, (Double, Double, Double)]
}

///|
/// Explicit radii, type ramp, durations, and springs of this recipe as a
/// `DesignTokensPatch`.
pub fn StyleRecipe::tokens_patch(self : StyleRecipe) -> DesignTokensPatch {
  {
    ..DesignTokensPatch::empty(),
    radii: Some(self.radii),
    text_scale: Some(
      scaled_text_scale(scale=self.type_scale, leading=self.type_leading),
    ),
    durations: Some(self.durations),
    springs: Some(self.springs),
  }
}

///|
/// Generate the Tailwind v4 / shadcn-named `DesignSystemSpec` of this recipe.
pub fn StyleRecipe::design_system(self : StyleRecipe) -> DesignSystemSpec {
  generate_tailwind_theme(
    light_seed=self.light_seed,
    dark_seed=self.dark_seed,
    name=self.id,
    target=self.target,
    shape=self.shape,
    tokens_patch=self.tokens_patch(),
  )
}

///|
/// Generate the app-shell-named `DesignSystemSpec` of this recipe (`accent`
/// is the fill, `muted` is text), built on `default_design_system()`.
pub fn StyleRecipe::semantic_design_system(
  self : StyleRecipe,
) -> DesignSystemSpec {
  semantic_design_system(
    light_scheme=self.scheme(),
    dark_scheme=self.scheme(dark=true),
    name=self.id,
    shape=self.shape,
    tokens_patch=self.tokens_patch(),
  )
}

///|
/// The solved `SurfaceScheme` of one appearance of this recipe
/// (`solve_surface_scheme` for its seed, target, and surface style).
pub fn StyleRecipe::scheme(
  self : StyleRecipe,
  dark~ : Bool = false,
) -> @ColorsDesign.SurfaceScheme {
  solve_surface_scheme(
    if dark {
      self.dark_seed
    } else {
      self.light_seed
    },
    target=self.target,
    surface=self.shape.surface,
  )
}

///|
fn recipe_seed(
  dark : Bool,
  surface : UInt32,
  ink : UInt32,
  accent : UInt32,
  success : UInt32,
  warning : UInt32,
  danger : UInt32,
  info : UInt32,
  contrast : Double,
) -> @ColorsDesign.ThemeSeed {
  let c = fn(hex : UInt32) { @Colors.Color::from_rgb_hex(hex) }
  {
    accent: c(accent),
    surface: c(surface),
    ink: c(ink),
    contrast,
    is_dark: dark,
    success: c(success),
    warning: c(warning),
    danger: c(danger),
    info: c(info),
    enforce_wcag: true,
  }
}

///|
/// Spring `(stiffness, damping, mass)` from a perceptual response time in
/// seconds and a bounce amount in `0..1` (`0` is critically damped).
pub fn spring_from_response(
  response : Double,
  bounce~ : Double = 0.0,
) -> (Double, Double, Double) {
  let r = response.max(0.05)
  let w = 2.0 * @math.PI / r
  let k = w * w
  let c = 2.0 * (1.0 - bounce.max(0.0).min(0.95)) * w
  (round_px(k), round_px(c), 1.0)
}

///|
/// **Joyful Tactile** — toy-like game-console UI: warm card-stock canvas (or a
/// deep-sea navy at night), a signal red accent with sky blue, star gold and
/// pipe green companions, big squircle corners, chunky 2px outlines, solid
/// push-down lips under every control, bouncy springs, and a curtain-style
/// stage transition.
pub fn joyful_tactile_recipe() -> StyleRecipe {
  {
    id: "joyful-tactile",
    name: "Joyful Tactile",
    tagline: "Toy-plastic surfaces, push-down lips, bouncy stage curtains",
    light_seed: recipe_seed(
      false, 0xFAF7F2, 0x2B2420, 0xE60012, 0x00A859, 0xFFB800, 0xC2185B, 0x0AB9E6,
      60.0,
    ),
    dark_seed: recipe_seed(
      true, 0x0E1A2B, 0xF6F2EA, 0xE60012, 0x00A859, 0xFFB800, 0xC2185B, 0x0AB9E6,
      60.0,
    ),
    prefers_dark: false,
    target: Standard,
    shape: ThemeShape::new(
      spacing_unit=4.0,
      radius_style=Rounded,
      radius_scale=1.2,
      corner_curve=Continuous,
      border_width=2.0,
      font_sans="\"SF Pro Rounded\", \"Hiragino Maru Gothic ProN\", \"Varela Round\", Nunito, Quicksand, ui-rounded, system-ui, sans-serif",
      font_mono="ui-monospace, \"SF Mono\", Menlo, monospace",
      shadow_strength=1.0,
      surface=Tactile,
      depth=4.0,
      texture=Halftone,
      texture_strength=1.0,
    ),
    radii: Map([]),
    type_scale: 1.0,
    type_leading: 1.0,
    durations: Map([
      ("fast", 120.0),
      ("normal", 200.0),
      ("slow", 380.0),
      ("curtain", 520.0),
    ]),
    springs: Map([
      ("snappy", spring_from_response(0.28, bounce=0.38)),
      ("bouncy", spring_from_response(0.5, bounce=0.5)),
      ("gentle", spring_from_response(0.6, bounce=0.2)),
      ("smooth", spring_from_response(0.45, bounce=0.1)),
      ("interactive", spring_from_response(0.15)),
    ]),
  }
}

///|
/// **Vaporwave Pixel** — 1990s neon arcade: a deep CRT indigo canvas (or a
/// retro paper magazine by day), electric magenta with laser cyan, sunset
/// amber and phosphor green, square pixel corners, 2px solid outlines,
/// zero-blur offset shadows in clashing neon layers, monospace type with
/// uppercase labels, scanlines, and quick stepped transitions.
pub fn vaporwave_pixel_recipe() -> StyleRecipe {
  let mono = "\"SF Mono\", ui-monospace, \"JetBrains Mono\", \"IBM Plex Mono\", Menlo, Consolas, monospace"
  {
    id: "vaporwave-pixel",
    name: "Vaporwave Pixel",
    tagline: "CRT indigo, neon offset shadows, arcade-quick motion",
    light_seed: recipe_seed(
      false, 0xF4ECDD, 0x1A0B3B, 0xFF2A85, 0x39FF14, 0xFFB800, 0xFF3B30, 0x00F0FF,
      72.0,
    ),
    dark_seed: recipe_seed(
      true, 0x0B061A, 0xF3EEFF, 0xFF2A85, 0x39FF14, 0xFFB800, 0xFF3B30, 0x00F0FF,
      72.0,
    ),
    prefers_dark: true,
    target: Standard,
    shape: ThemeShape::new(
      spacing_unit=4.0,
      radius_style=Sharp,
      radius_scale=1.0,
      corner_curve=Square,
      border_width=2.0,
      font_sans=mono,
      font_mono=mono,
      shadow_strength=1.0,
      surface=Pixel,
      depth=3.0,
      texture=Scanlines,
      texture_strength=1.0,
    ),
    radii: Map([]),
    type_scale: 0.94,
    type_leading: 1.0,
    durations: Map([
      ("fast", 60.0),
      ("normal", 100.0),
      ("slow", 160.0),
      ("curtain", 300.0),
    ]),
    springs: Map([
      ("snappy", spring_from_response(0.16)),
      ("bouncy", spring_from_response(0.22, bounce=0.12)),
      ("gentle", spring_from_response(0.3)),
      ("smooth", spring_from_response(0.25)),
      ("interactive", spring_from_response(0.12)),
    ]),
  }
}

///|
/// **Material Tonal** — the Material 3 language driven by one seed: `accent`
/// is measured in HCT (CAM16 hue and chroma, L* tone) and expanded into
/// primary, secondary, tertiary, neutral, and neutral-variant tonal palettes,
/// whose fixed tones become every surface container, text, outline, and fill
/// (`tonal_surface_scheme`). Pill buttons, 16px cards, containers instead of
/// borders, soft two-layer elevation, currentColor state layers, and
/// expressive springs.
///
/// The surface and ink of both seeds are tones of the accent's own neutral
/// palette; changing `accent` re-derives the whole system.
pub fn material_tonal_recipe(
  accent~ : @Colors.Color = @Colors.Color::from_rgb_hex(0x6750A4),
) -> StyleRecipe {
  let c = fn(hex : UInt32) { @Colors.Color::from_rgb_hex(hex) }
  let neutral = TonalPalettes::from_seed(accent).neutral
  let seed = fn(dark : Bool) -> @ColorsDesign.ThemeSeed {
    {
      accent,
      surface: neutral.tone(if dark { 6.0 } else { 98.0 }),
      ink: neutral.tone(if dark { 90.0 } else { 10.0 }),
      contrast: 60.0,
      is_dark: dark,
      success: c(0x2E7D32),
      warning: c(0xB26A00),
      danger: c(0xB3261E),
      info: c(0x00639B),
      enforce_wcag: true,
    }
  }
  {
    id: "material-tonal",
    name: "Material Tonal",
    tagline: "HCT tonal containers from one seed, pill buttons, state layers",
    light_seed: seed(false),
    dark_seed: seed(true),
    prefers_dark: false,
    target: Standard,
    shape: ThemeShape::new(
      spacing_unit=4.0,
      radius_style=Pill,
      radius_scale=1.0,
      corner_curve=Circular,
      border_width=1.0,
      font_sans="\"Google Sans Text\", \"Google Sans\", Roboto, \"Roboto Flex\", \"Noto Sans\", system-ui, sans-serif",
      font_mono="\"Google Sans Mono\", \"Roboto Mono\", ui-monospace, Menlo, monospace",
      shadow_strength=1.0,
      surface=Tonal,
    ),
    radii: Map([("card", 16.0), ("panel", 12.0)]),
    type_scale: 1.0,
    type_leading: 1.0,
    durations: Map([
      ("fast", 150.0),
      ("normal", 250.0),
      ("slow", 400.0),
      ("curtain", 0.0),
    ]),
    springs: Map([
      ("snappy", spring_from_response(0.26, bounce=0.34)),
      ("bouncy", spring_from_response(0.42, bounce=0.45)),
      ("gentle", spring_from_response(0.55, bounce=0.15)),
      ("smooth", spring_from_response(0.4, bounce=0.1)),
      ("interactive", spring_from_response(0.16, bounce=0.2)),
    ]),
  }
}

///|
/// **Cupertino Glass** — the restrained, translucent Apple desktop and
/// mobile language: frosted cards, sidebars, and windows over an ambient
/// backdrop, continuous-curvature corners, 1px translucent hairlines with a
/// specular top highlight, system blue (`#007AFF` by day, `#0A84FF` at
/// night) with the system semantic colors, tightly tracked system type,
/// layered contact + ambient shadows, crisp springs, and controls that
/// desaturate when their window loses focus.
///
/// The `Soft` target keeps the system fills exactly as specified (white on
/// system blue is about 4:1) while body text still clears 4.5:1.
pub fn cupertino_glass_recipe() -> StyleRecipe {
  {
    id: "cupertino-glass",
    name: "Cupertino Glass",
    tagline: "Frosted vibrancy, squircle corners, hairlines, system blue",
    light_seed: recipe_seed(
      false, 0xF2F2F7, 0x1D1D1F, 0x007AFF, 0x34C759, 0xFF9500, 0xFF3B30, 0x5856D6,
      64.0,
    ),
    dark_seed: recipe_seed(
      true, 0x1C1C1E, 0xF5F5F7, 0x0A84FF, 0x30D158, 0xFF9F0A, 0xFF453A, 0x5E5CE6,
      64.0,
    ),
    prefers_dark: false,
    target: Soft,
    shape: ThemeShape::new(
      spacing_unit=4.0,
      radius_style=Rounded,
      radius_scale=1.0,
      corner_curve=Continuous,
      border_width=1.0,
      font_sans="-apple-system, BlinkMacSystemFont, \"SF Pro Text\", \"SF Pro Display\", \"Helvetica Neue\", system-ui, sans-serif",
      font_mono="\"SF Mono\", ui-monospace, SFMono-Regular, Menlo, monospace",
      shadow_strength=1.0,
      surface=Glass,
    ),
    // Continuous corners spend part of their radius on the ease-in, so they
    // are specified larger than the circular arc they read as.
    radii: Map([("control", 14.0), ("panel", 20.0), ("card", 30.0)]),
    type_scale: 0.94,
    type_leading: 1.0,
    durations: Map([
      ("fast", 150.0),
      ("normal", 250.0),
      ("slow", 350.0),
      ("curtain", 0.0),
    ]),
    springs: Map([
      ("snappy", spring_from_response(0.3, bounce=0.15)),
      ("bouncy", spring_from_response(0.5, bounce=0.3)),
      ("gentle", spring_from_response(0.55)),
      ("smooth", spring_from_response(0.4)),
      ("interactive", spring_from_response(0.15)),
    ]),
  }
}

///|
/// **Fluent Mica** — the Fluent 2 desktop language: a quiet neutral canvas
/// (`#F3F3F3` by day, `#202020` at night) with cards and layers lifted from
/// it (`#FBFBFB` / `#FFFFFF`, `#2C2C2C` / `#323232`), exact 4px control and
/// 8px card corners, a 1px top highlight and darker bottom edge on every
/// control, a 2px accent indicator under focused fields, Fluent blue
/// (`#0067C0` by day, `#60CDFF` at night), and fast decelerating motion.
pub fn fluent_mica_recipe() -> StyleRecipe {
  {
    id: "fluent-mica",
    name: "Fluent Mica",
    tagline: "Layered neutrals, 4px controls, edge strokes, focus underline",
    light_seed: recipe_seed(
      false, 0xF3F3F3, 0x1A1A1A, 0x0067C0, 0x0F7B0F, 0x9D5D00, 0xC42B1C, 0x8764B8,
      62.0,
    ),
    dark_seed: recipe_seed(
      true, 0x202020, 0xFFFFFF, 0x60CDFF, 0x6CCB5F, 0xFCE100, 0xFF99A4, 0xB4A0FF,
      62.0,
    ),
    prefers_dark: false,
    target: Standard,
    shape: ThemeShape::new(
      spacing_unit=4.0,
      radius_style=Default,
      radius_scale=1.0,
      corner_curve=Circular,
      border_width=1.0,
      font_sans="\"Segoe UI Variable Text\", \"Segoe UI Variable\", \"Segoe UI\", system-ui, sans-serif",
      font_mono="\"Cascadia Code\", \"Cascadia Mono\", Consolas, ui-monospace, monospace",
      shadow_strength=1.0,
      surface=Mica,
    ),
    radii: Map([("control", 4.0), ("panel", 8.0), ("card", 8.0)]),
    type_scale: 1.0,
    type_leading: 1.0,
    durations: Map([
      ("fast", 83.0),
      ("normal", 167.0),
      ("slow", 250.0),
      ("curtain", 0.0),
    ]),
    springs: Map([
      ("snappy", spring_from_response(0.17)),
      ("bouncy", spring_from_response(0.25, bounce=0.05)),
      ("gentle", spring_from_response(0.33)),
      ("smooth", spring_from_response(0.25)),
      ("interactive", spring_from_response(0.1)),
    ]),
  }
}

///|
/// Every built-in style recipe.
pub fn style_recipes() -> Array[StyleRecipe] {
  [
    joyful_tactile_recipe(),
    vaporwave_pixel_recipe(),
    material_tonal_recipe(),
    cupertino_glass_recipe(),
    fluent_mica_recipe(),
  ]
}

///|
let material_tonal_slot : PresetCacheSlot = { spec: None, }

///|
let cupertino_glass_slot : PresetCacheSlot = { spec: None, }

///|
let fluent_mica_slot : PresetCacheSlot = { spec: None, }

///|
fn cached_recipe_spec(
  slot : PresetCacheSlot,
  recipe : () -> StyleRecipe,
) -> DesignSystemSpec {
  match slot.spec {
    Some(s) => s
    None => {
      let s = recipe().design_system()
      slot.spec = Some(s)
      s
    }
  }
}

///|
/// Return the built-in `"material-tonal"` `DesignSystemSpec` preset
/// (see `material_tonal_recipe`).
pub fn material_tonal_design_system() -> DesignSystemSpec {
  cached_recipe_spec(material_tonal_slot, fn() { material_tonal_recipe() })
}

///|
/// Return the built-in `"cupertino-glass"` `DesignSystemSpec` preset
/// (see `cupertino_glass_recipe`).
pub fn cupertino_glass_design_system() -> DesignSystemSpec {
  cached_recipe_spec(cupertino_glass_slot, cupertino_glass_recipe)
}

///|
/// Return the built-in `"fluent-mica"` `DesignSystemSpec` preset
/// (see `fluent_mica_recipe`).
pub fn fluent_mica_design_system() -> DesignSystemSpec {
  cached_recipe_spec(fluent_mica_slot, fluent_mica_recipe)
}

///|
let joyful_tactile_slot : PresetCacheSlot = { spec: None, }

///|
let vaporwave_pixel_slot : PresetCacheSlot = { spec: None, }

///|
/// Return the built-in `"joyful-tactile"` `DesignSystemSpec` preset
/// (see `joyful_tactile_recipe`).
pub fn joyful_tactile_design_system() -> DesignSystemSpec {
  match joyful_tactile_slot.spec {
    Some(s) => s
    None => {
      let s = joyful_tactile_recipe().design_system()
      joyful_tactile_slot.spec = Some(s)
      s
    }
  }
}

///|
/// Return the built-in `"vaporwave-pixel"` `DesignSystemSpec` preset
/// (see `vaporwave_pixel_recipe`).
pub fn vaporwave_pixel_design_system() -> DesignSystemSpec {
  match vaporwave_pixel_slot.spec {
    Some(s) => s
    None => {
      let s = vaporwave_pixel_recipe().design_system()
      vaporwave_pixel_slot.spec = Some(s)
      s
    }
  }
}
