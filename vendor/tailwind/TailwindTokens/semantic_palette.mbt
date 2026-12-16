/// - **Overlay**: builder-values — app-shell design-system alignment: the 12-slot `SemanticPalette`, stock theme families, and the app-shell token-name mapping for `DesignSystemSpec`.

///|
/// the app shell's built-in theme families.
#derive(Eq, Debug)
pub(all) enum SemanticFamily {
  Apple
  Neutral
  Synth
  Terminal
}

///|
/// Parse a family keyword (`apple`, `neutral`, `synth`, `terminal`).
pub fn SemanticFamily::parse(s : StringView) -> SemanticFamily? {
  match s.to_owned().trim().to_lower() {
    "apple" => Some(Apple)
    "neutral" => Some(Neutral)
    "synth" => Some(Synth)
    "terminal" => Some(Terminal)
    _ => None
  }
}

///|
/// Return the canonical keyword of this family (also the app shell's spec name).
pub fn SemanticFamily::name(self : SemanticFamily) -> String {
  match self {
    Apple => "apple"
    Neutral => "neutral"
    Synth => "synth"
    Terminal => "terminal"
  }
}

///|
/// Corner curve the app shell pairs with this family (`design_system_for_family`).
pub fn SemanticFamily::corner_curve(self : SemanticFamily) -> CornerCurve {
  match self {
    Apple => Continuous
    Neutral => Circular
    Synth => Bevel
    Terminal => Square
  }
}

///|
/// the app shell's semantic palette, as packed
/// `0xRRGGBBAA` colors.
#derive(Eq, Debug)
pub(all) struct SemanticPalette {
  /// Window / page background.
  canvas : UInt32
  /// Cards and content surfaces.
  surface : UInt32
  /// Secondary panels and wells.
  panel : UInt32
  /// Raised controls, popovers, hover wells.
  raised : UInt32
  /// Primary text.
  label : UInt32
  /// Secondary text.
  muted : UInt32
  /// Brand fill (buttons, selection, focus).
  accent : UInt32
  /// Accent while the window is inactive.
  inactive_accent : UInt32
  /// Text and icons on `accent`.
  on_accent : UInt32
  /// Hairlines and control borders.
  border : UInt32
  danger : UInt32
  success : UInt32
}

///|
/// The 12 slot names of a `SemanticPalette`, in declaration order.
pub fn semantic_slot_names() -> Array[String] {
  [
    "canvas", "surface", "panel", "raised", "label", "muted", "accent", "inactive_accent",
    "on_accent", "border", "danger", "success",
  ]
}

///|
/// Return every slot as `(name, rgba)` in declaration order.
pub fn SemanticPalette::slots(
  self : SemanticPalette,
) -> Array[(String, UInt32)] {
  [
    ("canvas", self.canvas),
    ("surface", self.surface),
    ("panel", self.panel),
    ("raised", self.raised),
    ("label", self.label),
    ("muted", self.muted),
    ("accent", self.accent),
    ("inactive_accent", self.inactive_accent),
    ("on_accent", self.on_accent),
    ("border", self.border),
    ("danger", self.danger),
    ("success", self.success),
  ]
}

///|
/// Return a copy with slot `name` replaced by `rgba`; unknown names are ignored.
pub fn SemanticPalette::with_slot(
  self : SemanticPalette,
  name : StringView,
  rgba : UInt32,
) -> SemanticPalette {
  match name {
    "canvas" => { ..self, canvas: rgba, }
    "surface" => { ..self, surface: rgba, }
    "panel" => { ..self, panel: rgba, }
    "raised" => { ..self, raised: rgba, }
    "label" => { ..self, label: rgba, }
    "muted" => { ..self, muted: rgba, }
    "accent" => { ..self, accent: rgba, }
    "inactive_accent" | "inactive-accent" => { ..self, inactive_accent: rgba, }
    "on_accent" | "on-accent" => { ..self, on_accent: rgba, }
    "border" => { ..self, border: rgba, }
    "danger" => { ..self, danger: rgba, }
    "success" => { ..self, success: rgba, }
    _ => self
  }
}

///|
fn semantic_rgb(rgb : UInt32) -> UInt32 {
  ((rgb & 0xFFFFFFU) << 8) | 0xFFU
}

///|
fn semantic_pal(
  canvas : UInt32,
  surface : UInt32,
  panel : UInt32,
  raised : UInt32,
  label : UInt32,
  muted : UInt32,
  accent : UInt32,
  inactive_accent : UInt32,
  on_accent : UInt32,
  border : UInt32,
  danger : UInt32,
  success : UInt32,
) -> SemanticPalette {
  {
    canvas: semantic_rgb(canvas),
    surface: semantic_rgb(surface),
    panel: semantic_rgb(panel),
    raised: semantic_rgb(raised),
    label: semantic_rgb(label),
    muted: semantic_rgb(muted),
    accent: semantic_rgb(accent),
    inactive_accent: semantic_rgb(inactive_accent),
    on_accent: semantic_rgb(on_accent),
    border: semantic_rgb(border),
    danger: semantic_rgb(danger),
    success: semantic_rgb(success),
  }
}

///|
/// the app shell's stock palette for `family`.
/// `Synth` and `Terminal` are dark-only and ignore `dark`.
pub fn semantic_family_palette(
  family : SemanticFamily,
  dark~ : Bool,
) -> SemanticPalette {
  match (family, dark) {
    (Apple, false) =>
      semantic_pal(
        0xf8fafcU, 0xffffffU, 0xf1f5f9U, 0xe2e8f0U, 0x0f172aU, 0x64748bU, 0x2563ebU,
        0x94a3b8U, 0xffffffU, 0xcbd5e1U, 0xdc2626U, 0x16a34aU,
      )
    (Apple, true) =>
      semantic_pal(
        0x020617U, 0x0f172aU, 0x1e293bU, 0x334155U, 0xf8fafcU, 0x94a3b8U, 0x38bdf8U,
        0x64748bU, 0x020617U, 0x334155U, 0xef4444U, 0x22c55eU,
      )
    (Synth, _) =>
      semantic_pal(
        0x090b10U, 0x11151dU, 0x161b26U, 0x1f2636U, 0xe2e8f0U, 0x94a3b8U, 0xf59e0bU,
        0x64748bU, 0x090b10U, 0x2d3748U, 0xf43f5eU, 0x10b981U,
      )
    (Terminal, _) =>
      semantic_pal(
        0x0c100dU, 0x141b17U, 0x1b241fU, 0x243129U, 0xe6f4eaU, 0x8ba896U, 0x34d399U,
        0x64748bU, 0x09110dU, 0x2e4337U, 0xf87171U, 0x4ade80U,
      )
    (Neutral, false) =>
      semantic_pal(
        0xfafafaU, 0xffffffU, 0xf4f4f5U, 0xe4e4e7U, 0x18181bU, 0x71717aU, 0x4f46e5U,
        0xa1a1aaU, 0xffffffU, 0xd4d4d8U, 0xe11d48U, 0x059669U,
      )
    (Neutral, true) =>
      semantic_pal(
        0x09090bU, 0x18181bU, 0x27272aU, 0x3f3f46U, 0xfafafaU, 0xa1a1aaU, 0x6366f1U,
        0x71717aU, 0xffffffU, 0x3f3f46U, 0xf43f5eU, 0x34d399U,
      )
  }
}

///|
/// Derive a `SemanticPalette` from a generated `@ColorsDesign.SurfaceScheme`:
/// the Codex surface ladder maps onto the app shell's canvas → surface → panel →
/// raised steps and the solved accent fill / on-color carry over unchanged.
pub fn SemanticPalette::from_scheme(
  scheme : @ColorsDesign.SurfaceScheme,
) -> SemanticPalette {
  {
    canvas: color_to_u32(scheme.surface),
    surface: color_to_u32(scheme.panel),
    panel: color_to_u32(scheme.elevated_secondary),
    raised: color_to_u32(
      if scheme.seed.is_dark {
        scheme.elevated_primary
      } else {
        scheme.border_light
      },
    ),
    label: color_to_u32(scheme.text_primary),
    muted: color_to_u32(scheme.text_secondary),
    accent: color_to_u32(scheme.accent),
    inactive_accent: color_to_u32(scheme.text_tertiary),
    on_accent: color_to_u32(scheme.on_accent),
    border: color_to_u32(scheme.border),
    danger: color_to_u32(scheme.danger),
    success: color_to_u32(scheme.success),
  }
}

///|
/// Map a palette onto the app shell's token names the way an app-shell `palette_map` does
/// (`accent` / `primary` are the brand **fill** and `muted` is **text**), plus
/// the unambiguous `panel`, `raised`, and `inactive-accent` slots.
pub fn SemanticPalette::to_token_map(
  self : SemanticPalette,
) -> Map[String, UInt32] {
  Map([
    ("canvas", self.canvas),
    ("background", self.canvas),
    ("surface", self.surface),
    ("card", self.surface),
    ("card-foreground", self.label),
    ("elevated", self.raised),
    ("popover", self.raised),
    ("popover-foreground", self.label),
    ("label", self.label),
    ("foreground", self.label),
    ("muted", self.muted),
    ("muted-foreground", self.muted),
    ("accent", self.accent),
    ("primary", self.accent),
    ("on-accent", self.on_accent),
    ("primary-foreground", self.on_accent),
    ("secondary", self.panel),
    ("secondary-foreground", self.label),
    ("line", self.border),
    ("border", self.border),
    ("input", self.border),
    ("ring", self.accent),
    ("danger", self.danger),
    ("destructive", self.danger),
    ("success", self.success),
    ("panel", self.panel),
    ("raised", self.raised),
    ("inactive-accent", self.inactive_accent),
  ])
}

///|
/// Full app-shell token map for one appearance: `palette.to_token_map()` plus the
/// scheme-derived tokens the app shell's default spec also carries (`warning`, `info`,
/// tinted `*-bg` wells, `hover`, `selection`, `sidebar`, `field`, `bubble`).
pub fn semantic_token_map(
  scheme : @ColorsDesign.SurfaceScheme,
  palette : SemanticPalette,
) -> Map[String, UInt32] {
  let out = palette.to_token_map()
  let raised = @Colors.Color::from_packed(palette.raised)
  let panel = @Colors.Color::from_packed(palette.panel)
  out["warning"] = color_to_u32(scheme.warning)
  out["info"] = color_to_u32(scheme.info)
  out["success-foreground"] = color_to_u32(scheme.on_success)
  out["warning-foreground"] = color_to_u32(scheme.on_warning)
  out["info-foreground"] = color_to_u32(scheme.on_info)
  out["warning-bg"] = color_to_u32(scheme.warning_soft)
  out["danger-bg"] = color_to_u32(scheme.danger_soft)
  out["success-bg"] = color_to_u32(scheme.success_soft)
  out["info-bg"] = color_to_u32(scheme.info_soft)
  out["success-soft"] = color_to_u32(scheme.success_soft)
  out["warning-soft"] = color_to_u32(scheme.warning_soft)
  out["destructive-soft"] = color_to_u32(scheme.danger_soft)
  out["info-soft"] = color_to_u32(scheme.info_soft)
  out["destructive-foreground"] = color_to_u32(scheme.on_danger)
  out["border-soft"] = color_to_u32(scheme.border_light)
  out["border-heavy"] = color_to_u32(scheme.border_heavy)
  out["text-accent"] = color_to_u32(scheme.text_accent)
  out["surface-under"] = color_to_u32(scheme.surface_under)
  out["control"] = color_to_u32(scheme.control)
  out["tertiary-foreground"] = color_to_u32(scheme.text_tertiary)
  out["sidebar-foreground"] = palette.label
  out["hover"] = color_to_u32(panel.lerp_oklab(raised, 0.5))
  out["selection"] = color_to_u32(scheme.accent_bg_active)
  out["bubble"] = color_to_u32(scheme.accent_bg)
  out["sidebar"] = color_to_u32(scheme.surface_under)
  out["field"] = palette.surface
  out
}

///|
/// Build a app-shell-ready `DesignSystemSpec` from light and dark schemes.
///
/// `light` / `dark` override the derived palettes (pass a pinned or stock
/// family palette); `shape` supplies the edge color tokens and its own
/// token patch; `tokens_patch` then layers the remaining non-color dimensions
/// (spacing, radii, corner curve, borders, fonts, type scale, shadows,
/// durations, springs). `parts` are left to the consumer's own base spec:
/// load the JSON with `DesignSystemSpec::from_json_str(json, base=...)` or
/// call `to_moonbit_source` so the app shell's kit recipes stay intact.
pub fn semantic_design_system(
  light_scheme~ : @ColorsDesign.SurfaceScheme,
  dark_scheme~ : @ColorsDesign.SurfaceScheme,
  light? : SemanticPalette,
  dark? : SemanticPalette,
  name~ : String = "app-theme",
  tokens_patch~ : DesignTokensPatch = DesignTokensPatch::empty(),
  shape? : ThemeShape,
) -> DesignSystemSpec {
  let edge_shape = match shape {
    Some(s) => s
    None => ThemeShape::new()
  }
  let lp = match light {
    Some(p) => p
    None => SemanticPalette::from_scheme(light_scheme)
  }
  let dp = match dark {
    Some(p) => p
    None => SemanticPalette::from_scheme(dark_scheme)
  }
  let light_map = semantic_token_map(light_scheme, lp)
  let dark_map = semantic_token_map(dark_scheme, dp)
  for pair in [(light_scheme, light_map), (dark_scheme, dark_map)] {
    let (scheme, map) = pair
    surface_edge_tokens(scheme, edge_shape).each(fn(k, v) { map[k] = v })
    // Merge platform surface material tokens (Tonal roles, translucent Glass
    // surfaces, lifted Mica layers), preserving the two app-shell keys
    // whose semantics differ from shadcn (`accent` = brand fill, `muted` =
    // secondary text).
    surface_material_tokens(scheme, edge_shape).each(fn(k, v) {
      if k != "accent" && k != "muted" {
        map[k] = v
      }
    })
  }
  let colored = default_design_system().extend_spec(name~, tokens_patch={
    ..DesignTokensPatch::empty(),
    light: Some(light_map),
    dark: Some(dark_map),
  })
  let shaped = match shape {
    Some(s) => colored.extend_spec(name~, tokens_patch=s.to_patch())
    None => colored
  }
  shaped.extend_spec(name~, tokens_patch~)
}

///|
/// Serialize only `name` and `tokens` (with empty `parts`), so loading the
/// JSON over a consumer's base spec keeps that base's component recipes:
/// `DesignSystemSpec::from_json_str(json, base=@style.default_design_system())`.
pub fn DesignSystemSpec::to_tokens_json_str(self : DesignSystemSpec) -> String {
  match self.to_json() {
    Object(obj) => {
      obj["parts"] = Json::object(Map([]))
      Json::object(obj).stringify()
    }
    other => other.stringify()
  }
}
