/// - **Overlay**: builder-values — Built-in multi-dimensional `DesignSystemSpec` presets (`shadcn` and `8bit`).

///|
priv struct PresetCacheSlot {
  mut spec : DesignSystemSpec?
}

///|
let shadcn_design_slot : PresetCacheSlot = { spec: None, }

///|
let eightbit_design_slot : PresetCacheSlot = { spec: None, }

///|
fn build_shadcn_design_system() -> DesignSystemSpec {
  let light : Map[String, UInt32] = Map([
    ("canvas", 0xFFFFFFFFU),
    ("background", 0xFFFFFFFFU),
    ("surface", 0xFFFFFFFFU),
    ("card", 0xFFFFFFFFU),
    ("card-foreground", 0x09090BFFU),
    ("popover", 0xFFFFFFFFU),
    ("popover-foreground", 0x09090BFFU),
    ("elevated", 0xF4F4F5FFU),
    ("hover", 0xF4F4F5FFU),
    ("selection", 0xE4E4E7FFU),
    ("line", 0xE4E4E7FFU),
    ("border", 0xE4E4E7FFU),
    ("input", 0xE4E4E7FFU),
    ("label", 0x09090BFFU),
    ("foreground", 0x09090BFFU),
    ("muted", 0x71717AFFU),
    ("muted-foreground", 0x71717AFFU),
    ("accent", 0x18181BFFU),
    ("primary", 0x18181BFFU),
    ("on-accent", 0xFAFAFAFFU),
    ("primary-foreground", 0xFAFAFAFFU),
    ("secondary", 0xF4F4F5FFU),
    ("secondary-foreground", 0x18181BFFU),
    ("danger", 0xEF4444FFU),
    ("destructive", 0xEF4444FFU),
    ("destructive-foreground", 0xFAFAFAFFU),
    ("ring", 0x18181BFFU),
  ])
  let dark : Map[String, UInt32] = Map([
    ("canvas", 0x09090BFFU),
    ("background", 0x09090BFFU),
    ("surface", 0x09090BFFU),
    ("card", 0x09090BFFU),
    ("card-foreground", 0xFAFAFAFFU),
    ("popover", 0x09090BFFU),
    ("popover-foreground", 0xFAFAFAFFU),
    ("elevated", 0x27272AFFU),
    ("hover", 0x27272AFFU),
    ("selection", 0x27272AFFU),
    ("line", 0x27272AFFU),
    ("border", 0x27272AFFU),
    ("input", 0x27272AFFU),
    ("label", 0xFAFAFAFFU),
    ("foreground", 0xFAFAFAFFU),
    ("muted", 0xA1A1AAFFU),
    ("muted-foreground", 0xA1A1AAFFU),
    ("accent", 0xFAFAFAFFU),
    ("primary", 0xFAFAFAFFU),
    ("on-accent", 0x18181BFFU),
    ("primary-foreground", 0x18181BFFU),
    ("secondary", 0x27272AFFU),
    ("secondary-foreground", 0xFAFAFAFFU),
    ("danger", 0xDC2626FFU),
    ("destructive", 0xDC2626FFU),
    ("destructive-foreground", 0xFAFAFAFFU),
    ("ring", 0xD4D4D8FFU),
  ])
  let radii : Map[String, Double] = Map([
    ("control", 6.0),
    ("card", 8.0),
    ("panel", 8.0),
    ("md", 6.0),
    ("lg", 8.0),
  ])
  let numbers : Map[String, Double] = Map([
    ("control-h-sm", 28.0),
    ("control-h-md", 32.0),
    ("control-h-lg", 36.0),
    ("card-pad", 16.0),
    ("panel-pad", 12.0),
  ])
  let border_widths : Map[String, Double] = Map([
    ("default", 1.0),
    ("card", 1.0),
    ("control", 1.0),
  ])
  let parts_patch : Map[String, String] = Map([
    ("card.root", "rounded-[6] corner-round p-4 shadow-sm"),
    ("card.title", "text-base font-semibold text-label"),
    ("card.description", "text-xs text-muted"),
    ("button.root.primary.sm", "corner-round"),
    ("button.root.secondary.sm", "corner-round"),
    ("button.root.outline.sm", "corner-round bg-canvas"),
    ("button.root.ghost.sm", "corner-round"),
    ("button.root.danger.sm", "corner-round"),
    ("button.root.primary.md", "corner-round px-4 font-medium"),
    ("button.root.secondary.md", "corner-round px-4 font-medium"),
    ("button.root.outline.md", "corner-round px-4 bg-canvas"),
    ("button.root.ghost.md", "corner-round px-4 font-medium"),
    ("button.root.danger.md", "corner-round px-4 font-medium"),
    ("button.label.primary", "font-medium"),
    ("button.label", "font-medium"),
    ("chip.root", "h-[26] px-2.5 rounded-(--radius-control)"),
    ("search.field", "h-[30] px-3 bg-canvas"),
    ("select.trigger", "h-(--control-h-md) px-3 corner-round bg-canvas"),
    (
      "select.panel", "w-[200] flex-col gap-1 p-1 rounded-(--radius-panel) bg-surface border border-line shadow-md",
    ),
    ("checkbox.indicator", "rounded-[4] border border-line bg-canvas"),
    ("switch.track", "bg-elevated border border-line"),
  ])
  let spec = default_design_system().extend_spec(
    name="shadcn",
    tokens_patch={
      ..DesignTokensPatch::empty(),
      light: Some(light),
      dark: Some(dark),
      radii: Some(radii),
      numbers: Some(numbers),
      corner_curve: Some(CornerCurve::Circular),
      border_widths: Some(border_widths),
    },
    parts_patch~,
  )
  ignore(spec.cache_key())
  spec
}

///|
/// Return the editorial neutral Shadcn-inspired `DesignSystemSpec` preset (`"shadcn"`).
pub fn shadcn_design_system() -> DesignSystemSpec {
  match shadcn_design_slot.spec {
    Some(s) => s
    None => {
      let s = build_shadcn_design_system()
      shadcn_design_slot.spec = Some(s)
      s
    }
  }
}

///|
fn build_eightbit_design_system() -> DesignSystemSpec {
  let light : Map[String, UInt32] = Map([
    ("canvas", 0xF4F0DCFFU),
    ("background", 0xF4F0DCFFU),
    ("surface", 0xFFFDF5FFU),
    ("card", 0xFFFDF5FFU),
    ("card-foreground", 0x111111FFU),
    ("popover", 0xFFFDF5FFU),
    ("popover-foreground", 0x111111FFU),
    ("elevated", 0xEBE4C8FFU),
    ("hover", 0xE0D8B6FFU),
    ("selection", 0xD3C89EFFU),
    ("line", 0x1B1B1BFFU),
    ("border", 0x1B1B1BFFU),
    ("input", 0x1B1B1BFFU),
    ("label", 0x111111FFU),
    ("foreground", 0x111111FFU),
    ("muted", 0x545042FFU),
    ("muted-foreground", 0x545042FFU),
    ("accent", 0xFF6B00FFU),
    ("primary", 0xFF6B00FFU),
    ("on-accent", 0xFFFFFFFFU),
    ("primary-foreground", 0xFFFFFFFFU),
    ("secondary", 0xEBE4C8FFU),
    ("secondary-foreground", 0x111111FFU),
    ("danger", 0xD91E36FFU),
    ("destructive", 0xD91E36FFU),
    ("destructive-foreground", 0xFFFFFFFFU),
    ("success", 0x169C48FFU),
    ("ring", 0x1B1B1BFFU),
  ])
  let dark : Map[String, UInt32] = Map([
    ("canvas", 0x12101CFFU),
    ("background", 0x12101CFFU),
    ("surface", 0x1E1A2EFFU),
    ("card", 0x1E1A2EFFU),
    ("card-foreground", 0xF8F5E4FFU),
    ("popover", 0x1E1A2EFFU),
    ("popover-foreground", 0xF8F5E4FFU),
    ("elevated", 0x2B2642FFU),
    ("hover", 0x352F52FFU),
    ("selection", 0x3F3861FFU),
    ("line", 0xFFE66DFFU),
    ("border", 0xFFE66DFFU),
    ("input", 0xFFE66DFFU),
    ("label", 0xF8F5E4FFU),
    ("foreground", 0xF8F5E4FFU),
    ("muted", 0xB5AECFFFU),
    ("muted-foreground", 0xB5AECFFFU),
    ("accent", 0xFF9F1CFFU),
    ("primary", 0xFF9F1CFFU),
    ("on-accent", 0x12101CFFU),
    ("primary-foreground", 0x12101CFFU),
    ("secondary", 0x2B2642FFU),
    ("secondary-foreground", 0xF8F5E4FFU),
    ("danger", 0xFF3366FFU),
    ("destructive", 0xFF3366FFU),
    ("destructive-foreground", 0xFFFFFFFFU),
    ("success", 0x2EC4B6FFU),
    ("ring", 0xFFE66DFFU),
  ])
  let radii : Map[String, Double] = Map([
    ("control", 0.0),
    ("card", 0.0),
    ("panel", 0.0),
    ("xs", 0.0),
    ("sm", 0.0),
    ("md", 0.0),
    ("lg", 0.0),
    ("xl", 0.0),
    ("2xl", 0.0),
  ])
  let border_widths : Map[String, Double] = Map([
    ("default", 2.0),
    ("card", 2.0),
    ("control", 2.0),
  ])
  let fonts : Map[String, String] = Map([
    ("sans", "ui-monospace, SFMono-Regular, monospace"),
    ("display", "ui-monospace, SFMono-Regular, monospace"),
  ])
  let sh_ctrl = [
    BoxShadowSpec::new(dx=2.0, dy=2.0, blur=0.0, spread=0.0, color=0x000000FFU),
  ]
  let sh_card = [
    BoxShadowSpec::new(dx=4.0, dy=4.0, blur=0.0, spread=0.0, color=0x000000FFU),
  ]
  let sh_lg = [
    BoxShadowSpec::new(dx=6.0, dy=6.0, blur=0.0, spread=0.0, color=0x000000FFU),
  ]
  let shadows : Map[String, Array[BoxShadowSpec]] = Map([
    ("control", sh_ctrl),
    ("card", sh_card),
    ("xs", sh_ctrl),
    ("sm", sh_ctrl),
    ("md", sh_card),
    ("lg", sh_lg),
  ])
  let parts_patch : Map[String, String] = Map([
    ("card.root", "rounded-none corner-square shadow-(--shadow-card) font-mono"),
    ("card.title", "font-bold font-mono"),
    ("card.description", "font-mono"),
    (
      "button.root.primary.sm", "rounded-none corner-square border border-line shadow-(--shadow-control) font-mono",
    ),
    (
      "button.root.secondary.sm", "rounded-none corner-square shadow-(--shadow-control) font-mono",
    ),
    (
      "button.root.outline.sm", "rounded-none corner-square bg-canvas shadow-(--shadow-control) font-mono",
    ),
    ("button.root.ghost.sm", "rounded-none corner-square font-mono"),
    (
      "button.root.danger.sm", "rounded-none corner-square border border-line shadow-(--shadow-control) font-mono",
    ),
    (
      "button.root.primary.md", "rounded-none corner-square border border-line shadow-(--shadow-control) font-mono",
    ),
    (
      "button.root.secondary.md", "rounded-none corner-square shadow-(--shadow-control) font-mono",
    ),
    (
      "button.root.outline.md", "rounded-none corner-square bg-canvas shadow-(--shadow-control) font-mono",
    ),
    ("button.root.ghost.md", "rounded-none corner-square font-mono"),
    (
      "button.root.danger.md", "rounded-none corner-square border border-line shadow-(--shadow-control) font-mono",
    ),
    (
      "button.root", "rounded-none corner-square border border-line shadow-(--shadow-control) font-mono",
    ),
    ("button.label.primary", "font-bold font-mono"),
    ("button.label.secondary", "font-bold font-mono"),
    ("button.label.outline", "font-bold font-mono"),
    ("button.label.ghost", "font-bold font-mono"),
    ("button.label.danger", "font-bold font-mono"),
    ("button.label", "font-bold font-mono"),
    (
      "chip.root", "rounded-none corner-square shadow-(--shadow-control) font-mono",
    ),
    ("badge.root", "rounded-none corner-square font-mono"),
    ("badge.root.neutral", "rounded-none corner-square font-mono"),
    ("badge.root.secondary", "rounded-none corner-square font-mono"),
    ("badge.root.outline", "rounded-none corner-square font-mono"),
    ("badge.root.accent", "rounded-none corner-square font-mono"),
    ("badge.root.danger", "rounded-none corner-square font-mono"),
    (
      "switch.track", "rounded-none corner-square border-[2] border-line bg-elevated checked:bg-accent",
    ),
    ("switch.thumb", "rounded-none corner-square"),
    (
      "checkbox.indicator", "rounded-none corner-square border-[2] border-line bg-canvas",
    ),
    ("radio.control", "rounded-none corner-square"),
    ("search.field", "rounded-none border-[2] border-line bg-canvas font-mono"),
    (
      "select.trigger", "rounded-none border-[2] border-line bg-surface shadow-(--shadow-control) font-mono",
    ),
    (
      "select.panel", "w-[200] flex-col gap-1 p-1 rounded-none border-[2] border-line bg-surface shadow-(--shadow-card) font-mono",
    ),
  ])
  let spec = default_design_system().extend_spec(
    name="8bit",
    tokens_patch={
      ..DesignTokensPatch::empty(),
      light: Some(light),
      dark: Some(dark),
      radii: Some(radii),
      corner_curve: Some(CornerCurve::Square),
      border_widths: Some(border_widths),
      fonts: Some(fonts),
      shadows: Some(shadows),
    },
    parts_patch~,
  )
  ignore(spec.cache_key())
  spec
}

///|
/// Return the retro arcade HUD `DesignSystemSpec` preset (`"8bit"`) with 0px radii,
/// thick pixel borders, hard offset pixel shadows, and monospace typography.
pub fn eightbit_design_system() -> DesignSystemSpec {
  match eightbit_design_slot.spec {
    Some(s) => s
    None => {
      let s = build_eightbit_design_system()
      eightbit_design_slot.spec = Some(s)
      s
    }
  }
}
