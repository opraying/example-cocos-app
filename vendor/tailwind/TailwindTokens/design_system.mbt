/// - **Overlay**: builder-values — Multi-dimensional `DesignTokens`, `DesignTokensPatch`, and `DesignSystemSpec` with CSS custom-property emission.

///|
/// Paired font-size and line-height (in pixels) for a typography scale entry.
#derive(Eq, Debug)
pub(all) struct TextScaleEntry {
  font_size : Double
  line_height : Double
}

///|
/// Construct a `TextScaleEntry` with `font_size` and `line_height` in pixels.
pub fn TextScaleEntry::new(
  font_size : Double,
  line_height : Double,
) -> TextScaleEntry {
  { font_size, line_height, }
}

///|
/// Multi-dimensional design tokens driving Tailwind v4 compilation, layout spacing,
/// corner geometry, border widths, typography, shadows, and motion.
#derive(Eq, Debug)
pub(all) struct DesignTokens {
  light : Map[String, UInt32]
  dark : Map[String, UInt32]
  spacing_unit : Double
  numbers : Map[String, Double]
  radii : Map[String, Double]
  corner_curve : CornerCurve
  border_widths : Map[String, Double]
  fonts : Map[String, String]
  text_scale : Map[String, TextScaleEntry]
  shadows : Map[String, Array[BoxShadowSpec]]
  durations : Map[String, Double]
  springs : Map[String, (Double, Double, Double)]
  /// Free-form CSS custom properties (`--<name>: <value>`) for style
  /// personality that has no typed dimension: surface textures, stage
  /// easings, display text effects. Values may reference other tokens with
  /// `var(--color-*)`; consumers that cannot interpret one simply skip it.
  vars : Map[String, String]
}

///|
/// Partial patch for `DesignSystemSpec::extend_spec`. Only supplied fields and keys override.
#derive(Eq, Debug)
pub(all) struct DesignTokensPatch {
  light : Map[String, UInt32]?
  dark : Map[String, UInt32]?
  spacing_unit : Double?
  numbers : Map[String, Double]?
  radii : Map[String, Double]?
  corner_curve : CornerCurve?
  border_widths : Map[String, Double]?
  fonts : Map[String, String]?
  text_scale : Map[String, TextScaleEntry]?
  shadows : Map[String, Array[BoxShadowSpec]]?
  durations : Map[String, Double]?
  springs : Map[String, (Double, Double, Double)]?
  vars : Map[String, String]?
}

///|
/// Return an empty `DesignTokensPatch` with no overrides set.
pub fn DesignTokensPatch::empty() -> DesignTokensPatch {
  {
    light: None,
    dark: None,
    spacing_unit: None,
    numbers: None,
    radii: None,
    corner_curve: None,
    border_widths: None,
    fonts: None,
    text_scale: None,
    shadows: None,
    durations: None,
    springs: None,
    vars: None,
  }
}

///|
/// Complete multi-dimensional design system specification: semantic tokens and component-part class recipes.
#derive(Debug)
pub struct DesignSystemSpec {
  name : String
  tokens : DesignTokens
  parts : Map[String, String]
  priv mut cached_key : String?
  priv mut cached_palette_fp : String?
  priv mut cached_fonts_fp : String?
  priv mut cached_structure_fp : String?
}

///|
pub impl Eq for DesignSystemSpec with fn equal(self, other) {
  self.name == other.name &&
  self.tokens == other.tokens &&
  self.parts == other.parts
}

///|
/// Construct a `DesignSystemSpec` from explicit `name`, `tokens`, and `parts`.
pub fn DesignSystemSpec::new(
  name~ : StringView,
  tokens~ : DesignTokens,
  parts~ : Map[String, String],
) -> DesignSystemSpec {
  {
    name: name.to_owned(),
    tokens,
    parts,
    cached_key: None,
    cached_palette_fp: None,
    cached_fonts_fp: None,
    cached_structure_fp: None,
  }
}

///|
fn clone_u32_map(src : Map[String, UInt32]) -> Map[String, UInt32] {
  let out : Map[String, UInt32] = Map([])
  src.each(fn(k, v) { out[k] = v })
  out
}

///|
fn clone_f64_map(src : Map[String, Double]) -> Map[String, Double] {
  let out : Map[String, Double] = Map([])
  src.each(fn(k, v) { out[k] = v })
  out
}

///|
fn clone_str_map(src : Map[String, String]) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  src.each(fn(k, v) { out[k] = v })
  out
}

///|
fn clone_text_scale_map(
  src : Map[String, TextScaleEntry],
) -> Map[String, TextScaleEntry] {
  let out : Map[String, TextScaleEntry] = Map([])
  src.each(fn(k, v) { out[k] = v })
  out
}

///|
fn clone_shadow_map(
  src : Map[String, Array[BoxShadowSpec]],
) -> Map[String, Array[BoxShadowSpec]] {
  let out : Map[String, Array[BoxShadowSpec]] = Map([])
  src.each(fn(k, v) { out[k] = v.copy() })
  out
}

///|
fn clone_spring_map(
  src : Map[String, (Double, Double, Double)],
) -> Map[String, (Double, Double, Double)] {
  let out : Map[String, (Double, Double, Double)] = Map([])
  src.each(fn(k, v) { out[k] = v })
  out
}

///|
fn merge_u32_map(
  base : Map[String, UInt32],
  patch : Map[String, UInt32]?,
) -> Map[String, UInt32] {
  match patch {
    Some(p) if !p.is_empty() => {
      let out = clone_u32_map(base)
      p.each(fn(k, v) { out[k] = v })
      out
    }
    _ => base
  }
}

///|
fn merge_f64_map(
  base : Map[String, Double],
  patch : Map[String, Double]?,
) -> Map[String, Double] {
  match patch {
    Some(p) if !p.is_empty() => {
      let out = clone_f64_map(base)
      p.each(fn(k, v) { out[k] = v })
      out
    }
    _ => base
  }
}

///|
fn merge_str_map(
  base : Map[String, String],
  patch : Map[String, String]?,
) -> Map[String, String] {
  match patch {
    Some(p) if !p.is_empty() => {
      let out = clone_str_map(base)
      p.each(fn(k, v) { out[k] = v })
      out
    }
    _ => base
  }
}

///|
/// Return the default Tailwind v4 paired typography scale (`xs`..`9xl`).
pub fn default_text_scale() -> Map[String, TextScaleEntry] {
  let m : Map[String, TextScaleEntry] = Map([])
  for entry in text_scale_v4_defaults() {
    let (name, fs, lh) = entry
    m[name] = { font_size: fs, line_height: lh, }
  }
  m
}

///|
/// Return the default Tailwind v4 multi-layer soft Gaussian box shadows.
pub fn default_shadows() -> Map[String, Array[BoxShadowSpec]] {
  let m : Map[String, Array[BoxShadowSpec]] = Map([])
  let c05 = 0x0000000DU
  let c10 = 0x0000001AU
  let c25 = 0x00000040U
  m["none"] = []
  m["2xs"] = [
    BoxShadowSpec::new(dx=0.0, dy=1.0, blur=0.0, spread=0.0, color=c05),
  ]
  m["xs"] = [
    BoxShadowSpec::new(dx=0.0, dy=1.0, blur=2.0, spread=0.0, color=c05),
  ]
  m["sm"] = [
    BoxShadowSpec::new(dx=0.0, dy=1.0, blur=3.0, spread=0.0, color=c10),
    BoxShadowSpec::new(dx=0.0, dy=1.0, blur=2.0, spread=-1.0, color=c10),
  ]
  m[""] = [
    BoxShadowSpec::new(dx=0.0, dy=1.0, blur=3.0, spread=0.0, color=c10),
    BoxShadowSpec::new(dx=0.0, dy=1.0, blur=2.0, spread=-1.0, color=c10),
  ]
  m["md"] = [
    BoxShadowSpec::new(dx=0.0, dy=4.0, blur=6.0, spread=-1.0, color=c10),
    BoxShadowSpec::new(dx=0.0, dy=2.0, blur=4.0, spread=-2.0, color=c10),
  ]
  m["lg"] = [
    BoxShadowSpec::new(dx=0.0, dy=10.0, blur=15.0, spread=-3.0, color=c10),
    BoxShadowSpec::new(dx=0.0, dy=4.0, blur=6.0, spread=-4.0, color=c10),
  ]
  m["xl"] = [
    BoxShadowSpec::new(dx=0.0, dy=20.0, blur=25.0, spread=-5.0, color=c10),
    BoxShadowSpec::new(dx=0.0, dy=8.0, blur=10.0, spread=-6.0, color=c10),
  ]
  m["2xl"] = [
    BoxShadowSpec::new(dx=0.0, dy=25.0, blur=50.0, spread=-12.0, color=c25),
  ]
  m["control"] = [
    BoxShadowSpec::new(dx=0.0, dy=1.0, blur=2.0, spread=0.0, color=c05),
  ]
  m["card"] = [
    BoxShadowSpec::new(dx=0.0, dy=1.0, blur=3.0, spread=0.0, color=c10),
    BoxShadowSpec::new(dx=0.0, dy=1.0, blur=2.0, spread=-1.0, color=c10),
  ]
  m
}

///|
/// Return the default multi-dimensional `DesignTokens` (supporting standard semantic names and shadcn aliases).
pub fn default_design_tokens() -> DesignTokens {
  let light : Map[String, UInt32] = Map([
    ("canvas", 0xF8FAFCFFU),
    ("background", 0xF8FAFCFFU),
    ("surface", 0xFFFFFFFFU),
    ("surface-under", 0xF1F5F9FFU),
    ("sidebar", 0xF1F5F9FFU),
    ("card", 0xFFFFFFFFU),
    ("card-foreground", 0x0F172AFFU),
    ("elevated", 0xF1F5F9FFU),
    ("panel", 0xF1F5F9FFU),
    ("raised", 0xE2E8F0FFU),
    ("field", 0xFFFFFFFFU),
    ("control", 0xFFFFFFFCU),
    ("popover", 0xFFFFFFFFU),
    ("popover-foreground", 0x0F172AFFU),
    ("label", 0x0F172AFFU),
    ("foreground", 0x0F172AFFU),
    ("muted", 0x64748BFFU),
    ("muted-foreground", 0x64748BFFU),
    ("tertiary-foreground", 0x94A3B8FFU),
    ("accent", 0x2563EBFFU),
    ("primary", 0x2563EBFFU),
    ("text-accent", 0x1D4ED8FFU),
    ("on-accent", 0xFFFFFFFFU),
    ("primary-foreground", 0xFFFFFFFFU),
    ("secondary", 0xF1F5F9FFU),
    ("secondary-foreground", 0x0F172AFFU),
    ("danger", 0xDC2626FFU),
    ("destructive", 0xDC2626FFU),
    ("destructive-foreground", 0xFFFFFFFFU),
    ("destructive-soft", 0xFEE2E2FFU),
    ("warning", 0xD97706FFU),
    ("warning-foreground", 0xFFFFFFFFU),
    ("warning-soft", 0xFEF3C7FFU),
    ("warning-bg", 0xFEF3C7FFU),
    ("danger-bg", 0xFEE2E2FFU),
    ("success", 0x16A34AFFU),
    ("success-foreground", 0xFFFFFFFFU),
    ("success-soft", 0xDCFCE7FFU),
    ("info", 0x0284C7FFU),
    ("info-foreground", 0xFFFFFFFFU),
    ("info-soft", 0xE0F2FEFFU),
    ("line", 0xCBD5E1FFU),
    ("border", 0xCBD5E1FFU),
    ("border-soft", 0xE2E8F0FFU),
    ("input", 0xCBD5E1FFU),
    ("ring", 0x2563EBFFU),
    ("hover", 0xE2E8F0FFU),
    ("selection", 0xBFDBFEFFU),
    ("bubble", 0xEFF6FFFFU),
    ("code-string", 0x15803DFFU),
    ("code-number", 0xB45309FFU),
    ("code-key", 0x0369A1FFU),
    ("code-literal", 0x7E22CEFFU),
    ("code-tag", 0xBE123CFFU),
    ("code-attr", 0x0F766EFFU),
  ])
  let dark : Map[String, UInt32] = Map([
    ("canvas", 0x020617FFU),
    ("background", 0x020617FFU),
    ("surface", 0x0F172AFFU),
    ("surface-under", 0x090D16FFU),
    ("sidebar", 0x090D16FFU),
    ("card", 0x0F172AFFU),
    ("card-foreground", 0xF8FAFCFFU),
    ("elevated", 0x1E293BFFU),
    ("panel", 0x1E293BFFU),
    ("raised", 0x334155FFU),
    ("field", 0x0F172AFFU),
    ("control", 0x1E293BFFU),
    ("popover", 0x0F172AFFU),
    ("popover-foreground", 0xF8FAFCFFU),
    ("label", 0xF8FAFCFFU),
    ("foreground", 0xF8FAFCFFU),
    ("muted", 0x94A3B8FFU),
    ("muted-foreground", 0x94A3B8FFU),
    ("tertiary-foreground", 0x64748BFFU),
    ("accent", 0x38BDF8FFU),
    ("primary", 0x38BDF8FFU),
    ("text-accent", 0x38BDF8FFU),
    ("on-accent", 0x020617FFU),
    ("primary-foreground", 0x020617FFU),
    ("secondary", 0x1E293BFFU),
    ("secondary-foreground", 0xF8FAFCFFU),
    ("danger", 0xEF4444FFU),
    ("destructive", 0xEF4444FFU),
    ("destructive-foreground", 0xFFFFFFFFU),
    ("destructive-soft", 0x450A0AFFU),
    ("warning", 0xF59E0BFFU),
    ("warning-foreground", 0x020617FFU),
    ("warning-soft", 0x451A03FFU),
    ("warning-bg", 0x451A03FFU),
    ("danger-bg", 0x450A0AFFU),
    ("success", 0x22C55EFFU),
    ("success-foreground", 0x020617FFU),
    ("success-soft", 0x052E16FFU),
    ("info", 0x38BDF8FFU),
    ("info-foreground", 0x020617FFU),
    ("info-soft", 0x082F49FFU),
    ("line", 0x334155FFU),
    ("border", 0x334155FFU),
    ("border-soft", 0x1E293BFFU),
    ("input", 0x334155FFU),
    ("ring", 0x38BDF8FFU),
    ("hover", 0x1E293BFFU),
    ("selection", 0x1E3A8AFFU),
    ("bubble", 0x1E293BFFU),
    ("code-string", 0x4ADE80FFU),
    ("code-number", 0xFBBF24FFU),
    ("code-key", 0x38BDF8FFU),
    ("code-literal", 0xC084FCFFU),
    ("code-tag", 0xFB7185FFU),
    ("code-attr", 0x2DD4BFFFU),
  ])
  let numbers : Map[String, Double] = Map([
    ("control-h-sm", 28.0),
    ("control-h-md", 32.0),
    ("control-h-lg", 36.0),
    ("card-pad", 16.0),
    ("panel-pad", 12.0),
    ("nav-width", 240.0),
  ])
  let radii : Map[String, Double] = Map([])
  for pair in radius_defaults() {
    let (k, v) = pair
    radii[k] = v
  }
  radii["card"] = 12.0
  radii["control"] = 6.0
  radii["panel"] = 8.0
  let border_widths : Map[String, Double] = Map([
    ("default", 1.0),
    ("card", 1.0),
    ("control", 1.0),
  ])
  let fonts : Map[String, String] = Map([
    ("sans", "system-ui, -apple-system, sans-serif"),
    ("mono", "ui-monospace, SFMono-Regular, monospace"),
    ("serif", "ui-serif, Georgia, serif"),
    ("display", "system-ui, -apple-system, sans-serif"),
  ])
  let durations : Map[String, Double] = Map([
    ("fast", 100.0),
    ("normal", 150.0),
    ("slow", 300.0),
  ])
  let springs : Map[String, (Double, Double, Double)] = Map([
    // (stiffness, damping, mass), from response r and bounce b:
    // stiffness = (2pi / r)^2, damping = 2 (1 - b) sqrt(stiffness).
    // Restrained on purpose: only `bouncy` visibly overshoots.
    ("snappy", (438.6, 35.6, 1.0)), // r 0.30, b 0.15, damping ratio 0.85
    ("bouncy", (157.9, 17.6, 1.0)), // r 0.50, b 0.30, damping ratio 0.70
    ("gentle", (109.7, 20.9, 1.0)), // r 0.60, b 0, critically damped
    ("smooth", (157.9, 25.1, 1.0)), // r 0.50, b 0, critically damped
    ("interactive", (1754.6, 83.8, 1.0)), // r 0.15, b 0, gesture hand-off
  ])
  {
    light,
    dark,
    spacing_unit: 4.0,
    numbers,
    radii,
    corner_curve: Continuous,
    border_widths,
    fonts,
    text_scale: default_text_scale(),
    shadows: default_shadows(),
    durations,
    springs,
    vars: Map([]),
  }
}

///|
fn make_default_design_singleton() -> DesignSystemSpec {
  let spec : DesignSystemSpec = {
    name: "default",
    tokens: default_design_tokens(),
    parts: default_design_parts(),
    cached_key: None,
    cached_palette_fp: None,
    cached_fonts_fp: None,
    cached_structure_fp: None,
  }
  ignore(spec.cache_key())
  ignore(spec.palette_fingerprint())
  ignore(spec.fonts_fingerprint())
  ignore(spec.structure_fingerprint())
  spec
}

///|
let default_design_singleton : DesignSystemSpec = make_default_design_singleton()

///|
/// Return the default built-in `DesignSystemSpec` with light and dark semantic palettes.
pub fn default_design_system() -> DesignSystemSpec {
  default_design_singleton
}

///|
/// Extend a `DesignSystemSpec` with token overrides and/or component-part recipe overrides.
/// Part overrides are merged onto base recipes via `cn_merge` so unoverridden state variants remain intact.
pub fn DesignSystemSpec::extend_spec(
  self : DesignSystemSpec,
  name~ : StringView = "",
  tokens_patch~ : DesignTokensPatch = DesignTokensPatch::empty(),
  parts_patch~ : Map[String, String] = Map([]),
) -> DesignSystemSpec {
  let t = self.tokens
  let next_text_scale = match tokens_patch.text_scale {
    Some(p) if !p.is_empty() => {
      let m = clone_text_scale_map(t.text_scale)
      p.each(fn(k, v) { m[k] = v })
      m
    }
    _ => t.text_scale
  }
  let next_shadows = match tokens_patch.shadows {
    Some(p) if !p.is_empty() => {
      let m = clone_shadow_map(t.shadows)
      p.each(fn(k, v) { m[k] = v.copy() })
      m
    }
    _ => t.shadows
  }
  let next_springs = match tokens_patch.springs {
    Some(p) if !p.is_empty() => {
      let m = clone_spring_map(t.springs)
      p.each(fn(k, v) { m[k] = v })
      m
    }
    _ => t.springs
  }
  let next_tokens : DesignTokens = {
    light: merge_u32_map(t.light, tokens_patch.light),
    dark: merge_u32_map(t.dark, tokens_patch.dark),
    spacing_unit: tokens_patch.spacing_unit.unwrap_or(t.spacing_unit),
    numbers: merge_f64_map(t.numbers, tokens_patch.numbers),
    radii: merge_f64_map(t.radii, tokens_patch.radii),
    corner_curve: tokens_patch.corner_curve.unwrap_or(t.corner_curve),
    border_widths: merge_f64_map(t.border_widths, tokens_patch.border_widths),
    fonts: merge_str_map(t.fonts, tokens_patch.fonts),
    text_scale: next_text_scale,
    shadows: next_shadows,
    durations: merge_f64_map(t.durations, tokens_patch.durations),
    springs: next_springs,
    vars: merge_str_map(t.vars, tokens_patch.vars),
  }
  let next_parts = if parts_patch.is_empty() {
    self.parts
  } else {
    let m = clone_str_map(self.parts)
    parts_patch.each(fn(k, patch_cls) {
      match m.get(k) {
        Some(base_cls) => m[k] = @merge.cn_merge(base_cls + " " + patch_cls)
        None => m[k] = patch_cls
      }
    })
    m
  }
  let next_name = name.to_owned()
  {
    name: if next_name.length() > 0 {
      next_name
    } else {
      self.name
    },
    tokens: next_tokens,
    parts: next_parts,
    cached_key: None,
    cached_palette_fp: None,
    cached_fonts_fp: None,
    cached_structure_fp: None,
  }
}

///|
/// Look up a component part class string (`"card.title"`, `"button.root.primary.md"`, ...).
pub fn DesignSystemSpec::part(
  self : DesignSystemSpec,
  key : StringView,
) -> String? {
  self.parts.get(key.to_owned())
}

///|
/// Resolve a part class string from `self.parts` and optionally merge `extra` classes via `cn_merge`.
pub fn DesignSystemSpec::part_class(
  self : DesignSystemSpec,
  key : StringView,
  extra~ : StringView = "",
) -> String {
  let base = self.parts.get(key.to_owned()).unwrap_or("")
  if extra.length() == 0 {
    base
  } else if base.length() == 0 {
    extra.to_owned()
  } else {
    @merge.cn_merge(base + " " + extra.to_owned())
  }
}

///|
fn strip_css_var_prefix_view(name : StringView) -> StringView {
  match name.strip_prefix("--") {
    Some(r) => r
    None => name
  }
}

///|
/// Strip an optional leading `--` CSS custom-property prefix.
pub fn strip_css_var_prefix(name : StringView) -> String {
  strip_css_var_prefix_view(name).to_owned()
}

///|
/// Resolve a semantic color token (`0xRRGGBBAA`), normalizing optional `--` and `color-` prefixes.
pub fn DesignSystemSpec::resolve_color(
  self : DesignSystemSpec,
  name : StringView,
  dark~ : Bool = false,
) -> UInt32? {
  let clean_v = strip_css_var_prefix_view(name)
  let map = if dark { self.tokens.dark } else { self.tokens.light }
  if map.length() == 0 {
    return None
  }
  match map.get(clean_v.to_owned()) {
    Some(v) => Some(v)
    None =>
      match clean_v.strip_prefix("color-") {
        Some(s) => map.get(s.to_owned())
        None => None
      }
  }
}

///|
/// Resolve a numeric token from `numbers`, `radii`, `border_widths`, or `spacing_unit`.
pub fn DesignSystemSpec::resolve_number(
  self : DesignSystemSpec,
  name : StringView,
) -> Double? {
  let clean_v = strip_css_var_prefix_view(name)
  if clean_v == "spacing" {
    return Some(self.tokens.spacing_unit)
  }
  let clean = clean_v.to_owned()
  match self.tokens.numbers.get(clean) {
    Some(v) => Some(v)
    None =>
      match self.tokens.radii.get(clean) {
        Some(v) => Some(v)
        None =>
          match clean_v.strip_prefix("radius-") {
            Some(r) =>
              match self.tokens.radii.get(r.to_owned()) {
                Some(v) => Some(v)
                None => self.tokens.border_widths.get(clean)
              }
            None =>
              if clean_v == "border-w" {
                match self.tokens.border_widths.get(clean) {
                  Some(v) => Some(v)
                  None => self.tokens.border_widths.get("default")
                }
              } else {
                match clean_v.strip_prefix("border-w-") {
                  Some(bw) =>
                    match self.tokens.border_widths.get(clean) {
                      Some(v) => Some(v)
                      None => self.tokens.border_widths.get(bw.to_owned())
                    }
                  None => self.tokens.border_widths.get(clean)
                }
              }
          }
      }
  }
}

///|
/// Resolve a font family token (`sans`, `mono`, `serif`, `display`, or `--font-*`).
pub fn DesignSystemSpec::resolve_font(
  self : DesignSystemSpec,
  name : StringView,
) -> String? {
  if self.tokens.fonts.length() == 0 {
    return None
  }
  let clean_v = strip_css_var_prefix_view(name)
  match self.tokens.fonts.get(clean_v.to_owned()) {
    Some(v) => Some(v)
    None =>
      match clean_v.strip_prefix("font-") {
        Some(s) => self.tokens.fonts.get(s.to_owned())
        None => None
      }
  }
}

///|
/// Resolve a shadow token (`sm`, `md`, `2xl`, `card`, or custom names).
pub fn DesignSystemSpec::resolve_shadow(
  self : DesignSystemSpec,
  name : StringView,
) -> Array[BoxShadowSpec]? {
  if self.tokens.shadows.length() == 0 {
    return None
  }
  let clean_v = strip_css_var_prefix_view(name)
  match self.tokens.shadows.get(clean_v.to_owned()) {
    Some(v) => Some(v)
    None =>
      match clean_v.strip_prefix("shadow-") {
        Some(s) => self.tokens.shadows.get(s.to_owned())
        None => None
      }
  }
}

///|
/// Resolve token-painted shadow layers for one appearance: every layer whose
/// `token` names a known color gets that color written into `color` (and the
/// token cleared), for renderers that draw shadows natively.
pub fn DesignSystemSpec::resolve_shadow_layers(
  self : DesignSystemSpec,
  layers : ArrayView[BoxShadowSpec],
  dark~ : Bool = false,
) -> Array[BoxShadowSpec] {
  let out : Array[BoxShadowSpec] = []
  for l in layers {
    if l.token.length() == 0 {
      out.push(l)
    } else {
      out.push({
        ..l,
        color: self.resolve_color(l.token, dark~).unwrap_or(l.color),
        token: "",
      })
    }
  }
  out
}

///|
/// Look up a free-form style variable (`texture-image`, `ease-stage`, ...),
/// accepting an optional leading `--`.
pub fn DesignSystemSpec::resolve_var(
  self : DesignSystemSpec,
  name : StringView,
) -> String? {
  if self.tokens.vars.length() == 0 {
    return None
  }
  self.tokens.vars.get(strip_css_var_prefix_view(name).to_owned())
}

///|
/// Strip characters that could close a CSS declaration or rule (`;`, braces,
/// angle brackets, control characters) from a custom-property value.
pub fn css_value_safe(s : StringView) -> String {
  let out = StringBuilder()
  for ch in s {
    match ch {
      ';' | '{' | '}' | '<' | '>' | '\\' | '@' => ()
      _ => if ch.to_int() >= 32 { out.write_char(ch) }
    }
  }
  out.to_string().trim().to_owned()
}

///|
/// Append every `vars` entry as an indented `--<name>: <value>;` line.
pub fn DesignSystemSpec::write_vars_css(
  self : DesignSystemSpec,
  out : StringBuilder,
  indent~ : String = "  ",
) -> Unit {
  for k in sorted_map_keys(self.tokens.vars) {
    let name = css_ident_safe(k)
    let value = css_value_safe(self.tokens.vars[k])
    if name.length() == 0 || value.length() == 0 {
      continue
    }
    out.write_string(indent)
    out.write_string("--")
    out.write_string(name)
    out.write_string(": ")
    out.write_string(value)
    out.write_string(";\n")
  }
}

///|
/// Canonical short token for a CSS generic / system font keyword (lower-cased).
fn font_family_generic_token(low : String) -> String? {
  match low {
    "mono" | "monospace" | "ui-monospace" => Some("mono")
    "serif" | "ui-serif" => Some("serif")
    "rounded" | "ui-rounded" => Some("rounded")
    "sans"
    | "system"
    | "sans-serif"
    | "ui-sans-serif"
    | "system-ui"
    | "-apple-system"
    | "blinkmacsystemfont" => Some("sans")
    _ => None
  }
}

///|
fn strip_font_family_quotes(part : StringView) -> String {
  let buf = StringBuilder()
  for c in part {
    if c != '"' && c != '\'' {
      buf.write_char(c)
    }
  }
  buf.to_string().trim().to_owned()
}

///|
/// Legacy keyword heuristics for a stack with no recognised generic keyword.
fn classify_font_family_keywords(owned : String) -> String {
  let low = owned.to_lower()
  if low == "mono" ||
    low.contains("monospace") ||
    low.contains("menlo") ||
    low.contains("sf mono") ||
    low.contains("courier") {
    "mono"
  } else if low == "serif" ||
    (low.contains("serif") && !low.contains("sans-serif")) {
    "serif"
  } else if low == "rounded" {
    "rounded"
  } else if low == "sans" ||
    low == "system" ||
    low.contains("system-ui") ||
    low.contains("sans-serif") ||
    low.contains("-apple-system") {
    "sans"
  } else {
    owned
  }
}

///|
/// Normalize a CSS `font-family` stack for native text backends.
///
/// The stack is walked in CSS priority order up to the first generic / system
/// keyword (`system-ui`, `ui-monospace`, `sans-serif`, ...), which becomes a
/// canonical short token (`sans`, `mono`, `serif`, `rounded`):
///
/// - a stack that starts with a generic keyword collapses to that token
///   (`ui-monospace, Menlo, monospace` -> `mono`);
/// - named families listed *before* it are preserved, unquoted, as a
///   comma-separated candidate list ending in the token
///   (`"Noto Sans", Roboto, system-ui, sans-serif` -> `Noto Sans, Roboto, sans`),
///   so a backend can try each installed family before the platform font,
///   exactly as a browser does;
/// - a single custom family with no generic keyword is preserved as is.
pub fn normalize_font_family_stack(raw : StringView) -> String {
  let trimmed = raw.trim()
  match trimmed {
    "mono" => return "mono"
    "serif" => return "serif"
    "rounded" => return "rounded"
    "sans" | "system" => return "sans"
    _ => ()
  }
  let named : Array[String] = []
  let mut generic = ""
  for part in trimmed.split(",") {
    let name = strip_font_family_quotes(part)
    if name == "" {
      continue
    }
    match font_family_generic_token(name.to_lower()) {
      Some(g) => {
        generic = g
        break
      }
      None => named.push(name)
    }
  }
  if named.is_empty() {
    return if generic != "" { generic } else { trimmed.to_owned() }
  }
  if generic == "" {
    return if named.length() == 1 {
      classify_font_family_keywords(named[0])
    } else {
      named.join(", ")
    }
  }
  named.push(generic)
  named.join(", ")
}

///|
fn[V] sorted_map_keys(m : Map[String, V]) -> Array[String] {
  let keys : Array[String] = Array(capacity=m.length())
  m.each(fn(k, _) { keys.push(k) })
  keys.sort()
  keys
}

///|
#inline
fn fnv1a_feed_u64(h : UInt64, v : UInt64) -> UInt64 {
  let mut acc = h
  acc = (acc ^ (v & 0xFFUL)) * 0x00000100000001B3UL
  acc = (acc ^ ((v >> 8) & 0xFFUL)) * 0x00000100000001B3UL
  acc = (acc ^ ((v >> 16) & 0xFFUL)) * 0x00000100000001B3UL
  acc = (acc ^ ((v >> 24) & 0xFFUL)) * 0x00000100000001B3UL
  acc = (acc ^ ((v >> 32) & 0xFFUL)) * 0x00000100000001B3UL
  acc = (acc ^ ((v >> 40) & 0xFFUL)) * 0x00000100000001B3UL
  acc = (acc ^ ((v >> 48) & 0xFFUL)) * 0x00000100000001B3UL
  (acc ^ ((v >> 56) & 0xFFUL)) * 0x00000100000001B3UL
}

///|
#inline
fn fnv1a_feed_f64(h : UInt64, v : Double) -> UInt64 {
  // Normalize -0.0 to +0.0 so semantically equal floats hash identically.
  let bits = if v == 0.0 { 0UL } else { v.reinterpret_as_uint64() }
  fnv1a_feed_u64(h, bits)
}

///|
fn fnv1a_feed_str(h : UInt64, s : String) -> UInt64 {
  let mut acc = fnv1a_feed_u64(h, s.length().to_uint64())
  let len = s.length()
  for i = 0; i < len; i = i + 1 {
    acc = (acc ^ s.unsafe_get(i).to_uint64()) * 0x00000100000001B3UL
  }
  acc
}

///|
fn u64_to_hex(v : UInt64) -> String {
  let hex = "0123456789abcdef"
  let buf = StringBuilder()
  for shift = 60; shift >= 0; shift = shift - 4 {
    let nib = ((v >> shift) & 0xFUL).to_int()
    buf.write_char(hex.unsafe_get(nib).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
#inline
fn fmix64(x : UInt64) -> UInt64 {
  let mut v = x ^ (x >> 33)
  v = v * 0xFF51AFD7ED558CCDUL
  v = v ^ (v >> 33)
  v = v * 0xC4CEB9FE1A85EC53UL
  v ^ (v >> 33)
}

///|
#inline
fn hash_map_finish(
  h1_in : UInt64,
  h2_in : UInt64,
  tag : UInt64,
  len : Int32,
  sum1 : UInt64,
  sum2 : UInt64,
) -> (UInt64, UInt64) {
  let h1 = fnv1a_feed_u64(
    fnv1a_feed_u64(fnv1a_feed_u64(h1_in, tag), len.to_uint64()),
    sum1,
  )
  let h2 = fnv1a_feed_u64(
    fnv1a_feed_u64(
      fnv1a_feed_u64(h2_in, tag ^ 0x9E3779B97F4A7C15UL),
      len.to_uint64(),
    ),
    sum2,
  )
  (h1, h2)
}

///|
/// Order-independent 128-bit multiset hash over a `Map[String, V]`.
/// Each `(k, v)` is hashed independently across two distinct 64-bit lanes
/// (`seed1`, `seed2`) and combined via wrapping addition after `fmix64`
/// avalanche so the digest is deterministic regardless of iteration order,
/// needs no temporary array or sort, and preserves full 128-bit collision
/// resistance on both keys and values.
fn[V] hash_map_entries(
  h1_in : UInt64,
  h2_in : UInt64,
  tag : UInt64,
  m : Map[String, V],
  feed : (UInt64, V) -> UInt64,
) -> (UInt64, UInt64) {
  let seed1 = 0xCBF29CE484222325UL ^ (tag * 0x9E3779B97F4A7C15UL)
  let seed2 = 0x84222325CBF29CE4UL ^ (tag * 0x517CC1B727220A95UL)
  let mut sum1 = 0UL
  let mut sum2 = 0UL
  m.each(fn(k, v) {
    let e1 = feed(fnv1a_feed_str(seed1, k), v)
    let e2 = feed(fnv1a_feed_str(seed2, k), v)
    sum1 = sum1 + fmix64(e1)
    sum2 = sum2 + fmix64(e2)
  })
  hash_map_finish(h1_in, h2_in, tag, m.length(), sum1, sum2)
}

///|
fn compute_design_cache_key(spec : DesignSystemSpec) -> String {
  let mut h1 = fnv1a_feed_str(0xCBF29CE484222325UL, spec.name)
  let mut h2 = fnv1a_feed_str(0x84222325CBF29CE4UL, spec.name)
  h1 = fnv1a_feed_f64(h1, spec.tokens.spacing_unit)
  h2 = fnv1a_feed_f64(h2, spec.tokens.spacing_unit)
  h1 = fnv1a_feed_str(h1, spec.tokens.corner_curve.name())
  h2 = fnv1a_feed_str(h2, spec.tokens.corner_curve.name())
  let feed_u32 = fn(h : UInt64, v : UInt32) { fnv1a_feed_u64(h, v.to_uint64()) }
  let feed_f64 = fn(h : UInt64, v : Double) { fnv1a_feed_f64(h, v) }
  let feed_str = fn(h : UInt64, v : String) { fnv1a_feed_str(h, v) }
  let (a1, a2) = hash_map_entries(h1, h2, 1UL, spec.tokens.light, feed_u32)
  let (b1, b2) = hash_map_entries(a1, a2, 2UL, spec.tokens.dark, feed_u32)
  let (c1, c2) = hash_map_entries(b1, b2, 3UL, spec.tokens.numbers, feed_f64)
  let (d1, d2) = hash_map_entries(c1, c2, 4UL, spec.tokens.radii, feed_f64)
  let (e1, e2) = hash_map_entries(
    d1,
    d2,
    5UL,
    spec.tokens.border_widths,
    feed_f64,
  )
  let (f1, f2) = hash_map_entries(e1, e2, 6UL, spec.tokens.fonts, feed_str)
  let (g1, g2) = hash_map_entries(f1, f2, 7UL, spec.tokens.text_scale, fn(
    h,
    e,
  ) {
    fnv1a_feed_f64(fnv1a_feed_f64(h, e.font_size), e.line_height)
  })
  let (i1, i2) = hash_map_entries(g1, g2, 8UL, spec.tokens.shadows, fn(h, arr) {
    let mut acc = fnv1a_feed_u64(h, arr.length().to_uint64())
    for s in arr {
      acc = fnv1a_feed_f64(acc, s.dx)
      acc = fnv1a_feed_f64(acc, s.dy)
      acc = fnv1a_feed_f64(acc, s.blur)
      acc = fnv1a_feed_f64(acc, s.spread)
      acc = fnv1a_feed_u64(acc, s.color.to_uint64())
      acc = fnv1a_feed_u64(acc, if s.inset { 1UL } else { 0UL })
      acc = fnv1a_feed_str(acc, s.token)
    }
    acc
  })
  let (j1, j2) = hash_map_entries(i1, i2, 9UL, spec.tokens.durations, feed_f64)
  let (k1, k2) = hash_map_entries(j1, j2, 10UL, spec.tokens.springs, fn(h, sp) {
    fnv1a_feed_f64(fnv1a_feed_f64(fnv1a_feed_f64(h, sp.0), sp.1), sp.2)
  })
  let (l1, l2) = hash_map_entries(k1, k2, 11UL, spec.tokens.vars, feed_str)
  spec.name + "#" + u64_to_hex(l1) + u64_to_hex(l2)
}

///|
/// Return a deterministic, memoized O(1) cache-key fingerprint for this `DesignSystemSpec`.
pub fn DesignSystemSpec::cache_key(self : DesignSystemSpec) -> String {
  match self.cached_key {
    Some(k) => k
    None => {
      let k = compute_design_cache_key(self)
      self.cached_key = Some(k)
      k
    }
  }
}

///|
fn compute_palette_fingerprint(spec : DesignSystemSpec) -> String {
  let feed_u32 = fn(h : UInt64, v : UInt32) { fnv1a_feed_u64(h, v.to_uint64()) }
  let (a1, a2) = hash_map_entries(
    0xCBF29CE484222325UL,
    0x84222325CBF29CE4UL,
    1UL,
    spec.tokens.light,
    feed_u32,
  )
  let (b1, b2) = hash_map_entries(a1, a2, 2UL, spec.tokens.dark, feed_u32)
  u64_to_hex(b1) + u64_to_hex(b2)
}

///|
/// Return a deterministic, memoized 128-bit hex fingerprint over the theme color
/// palettes (`tokens.light` and `tokens.dark`), independent of font/spacing/motion tokens.
pub fn DesignSystemSpec::palette_fingerprint(self : DesignSystemSpec) -> String {
  match self.cached_palette_fp {
    Some(fp) => fp
    None => {
      let fp = compute_palette_fingerprint(self)
      self.cached_palette_fp = Some(fp)
      fp
    }
  }
}

///|
fn compute_fonts_fingerprint(spec : DesignSystemSpec) -> String {
  let feed_str = fn(h : UInt64, v : String) { fnv1a_feed_str(h, v) }
  let (f1, f2) = hash_map_entries(
    0xCBF29CE484222325UL,
    0x84222325CBF29CE4UL,
    6UL,
    spec.tokens.fonts,
    feed_str,
  )
  let (g1, g2) = hash_map_entries(f1, f2, 7UL, spec.tokens.text_scale, fn(
    h,
    e,
  ) {
    fnv1a_feed_f64(fnv1a_feed_f64(h, e.font_size), e.line_height)
  })
  u64_to_hex(g1) + u64_to_hex(g2)
}

///|
/// Return a deterministic, memoized 128-bit hex fingerprint over typography tokens
/// (`tokens.fonts` and `tokens.text_scale`) so callers can detect color-only theme switches
/// that preserve text metrics and require zero relayout or text reshaping.
pub fn DesignSystemSpec::fonts_fingerprint(self : DesignSystemSpec) -> String {
  match self.cached_fonts_fp {
    Some(fp) => fp
    None => {
      let fp = compute_fonts_fingerprint(self)
      self.cached_fonts_fp = Some(fp)
      fp
    }
  }
}

///|
fn[V] hash_map_keys(
  h1_in : UInt64,
  h2_in : UInt64,
  tag : UInt64,
  m : Map[String, V],
) -> (UInt64, UInt64) {
  let seed1 = 0xCBF29CE484222325UL ^ (tag * 0x9E3779B97F4A7C15UL)
  let seed2 = 0x84222325CBF29CE4UL ^ (tag * 0x517CC1B727220A95UL)
  let mut sum1 = 0UL
  let mut sum2 = 0UL
  m.each(fn(k, _v) {
    sum1 = sum1 + fmix64(fnv1a_feed_str(seed1, k))
    sum2 = sum2 + fmix64(fnv1a_feed_str(seed2, k))
  })
  hash_map_finish(h1_in, h2_in, tag, m.length(), sum1, sum2)
}

///|
fn compute_structure_fingerprint(spec : DesignSystemSpec) -> String {
  let mut h1 = 0xCBF29CE484222325UL
  let mut h2 = 0x84222325CBF29CE4UL
  h1 = fnv1a_feed_f64(h1, spec.tokens.spacing_unit)
  h2 = fnv1a_feed_f64(h2, spec.tokens.spacing_unit)
  h1 = fnv1a_feed_str(h1, spec.tokens.corner_curve.name())
  h2 = fnv1a_feed_str(h2, spec.tokens.corner_curve.name())
  let feed_f64 = fn(h : UInt64, v : Double) { fnv1a_feed_f64(h, v) }
  let feed_str = fn(h : UInt64, v : String) { fnv1a_feed_str(h, v) }
  let (a1, a2) = hash_map_keys(h1, h2, 1UL, spec.tokens.light)
  let (b1, b2) = hash_map_keys(a1, a2, 2UL, spec.tokens.dark)
  let (c1, c2) = hash_map_entries(b1, b2, 3UL, spec.tokens.numbers, feed_f64)
  let (d1, d2) = hash_map_entries(c1, c2, 4UL, spec.tokens.radii, feed_f64)
  let (e1, e2) = hash_map_entries(
    d1,
    d2,
    5UL,
    spec.tokens.border_widths,
    feed_f64,
  )
  let (f1, f2) = hash_map_entries(e1, e2, 6UL, spec.tokens.fonts, feed_str)
  let (g1, g2) = hash_map_entries(f1, f2, 7UL, spec.tokens.text_scale, fn(
    h,
    e,
  ) {
    fnv1a_feed_f64(fnv1a_feed_f64(h, e.font_size), e.line_height)
  })
  let (i1, i2) = hash_map_entries(g1, g2, 8UL, spec.tokens.shadows, fn(h, arr) {
    let mut acc = fnv1a_feed_u64(h, arr.length().to_uint64())
    for s in arr {
      acc = fnv1a_feed_f64(acc, s.dx)
      acc = fnv1a_feed_f64(acc, s.dy)
      acc = fnv1a_feed_f64(acc, s.blur)
      acc = fnv1a_feed_f64(acc, s.spread)
      acc = fnv1a_feed_u64(acc, s.color.to_uint64())
      acc = fnv1a_feed_u64(acc, if s.inset { 1UL } else { 0UL })
      acc = fnv1a_feed_str(acc, s.token)
    }
    acc
  })
  let (j1, j2) = hash_map_entries(i1, i2, 9UL, spec.tokens.durations, feed_f64)
  let (k1, k2) = hash_map_entries(j1, j2, 10UL, spec.tokens.springs, fn(h, sp) {
    fnv1a_feed_f64(fnv1a_feed_f64(fnv1a_feed_f64(h, sp.0), sp.1), sp.2)
  })
  let (l1, l2) = hash_map_entries(k1, k2, 11UL, spec.tokens.vars, feed_str)
  let (m1, m2) = hash_map_entries(l1, l2, 12UL, spec.parts, feed_str)
  u64_to_hex(m1) + u64_to_hex(m2)
}

///|
/// Return a deterministic, memoized 128-bit hex fingerprint over all structural
/// parsing inputs (`spacing_unit`, `corner_curve`, scale/layout/typography/shadow/
/// motion tokens, `parts`, and light/dark color token key names), excluding
/// `UInt32` color values so color-only theme updates can reuse parsed class caches.
pub fn DesignSystemSpec::structure_fingerprint(
  self : DesignSystemSpec,
) -> String {
  match self.cached_structure_fp {
    Some(fp) => fp
    None => {
      let fp = compute_structure_fingerprint(self)
      self.cached_structure_fp = Some(fp)
      fp
    }
  }
}
