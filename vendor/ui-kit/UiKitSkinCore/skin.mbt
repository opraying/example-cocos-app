///|
/// The 12-slot semantic palette (RGB24, `0xRRGGBB`) consumed by palette-driven
/// kit components.
#derive(Eq, Debug)
pub(all) struct SemanticPalette {
  canvas : UInt32
  surface : UInt32
  panel : UInt32
  raised : UInt32
  label : UInt32
  muted : UInt32
  accent : UInt32
  inactive_accent : UInt32
  on_accent : UInt32
  border : UInt32
  danger : UInt32
  success : UInt32
}

///|
/// A skin's palette for both appearances. Mandatory on every `Skin`
/// (§3.7 v2): the framework never guesses a palette from a skin's name.
#derive(Eq, Debug)
pub(all) struct SkinPalette {
  light : SemanticPalette
  dark : SemanticPalette
}

///|
/// The palette for the given appearance.
pub fn SkinPalette::for_dark(
  self : SkinPalette,
  dark : Bool,
) -> SemanticPalette {
  if dark {
    self.dark
  } else {
    self.light
  }
}

///|
/// The skin contract (§3.7 v2). `base` is the explicit token base (and its
/// own parts), `parts` the overlay delta applied on top of the SkinCore base
/// part table, `palette` the mandatory semantic palette. Build with
/// `Skin::new`; the composed `DesignSystemSpec` is built lazily on first
/// `design()` and cached.
pub struct Skin {
  name : String
  base : @tw.DesignSystemSpec
  parts : Map[String, String]
  palette : SkinPalette
  priv composed : Ref[@tw.DesignSystemSpec?]
}

///|
let skins_constructed : Ref[Int32] = Ref(0)

///|
let designs_composed : Ref[Int32] = Ref(0)

///|
/// Number of `Skin` values constructed in this process (startup-cost probe,
/// §8 P2.5 acceptance: an app must not construct skins it never uses).
pub fn skins_constructed_count() -> Int32 {
  skins_constructed.val
}

///|
/// Number of composed skin `DesignSystemSpec`s built in this process.
pub fn designs_composed_count() -> Int32 {
  designs_composed.val
}

///|
/// Construct a skin. `name` is the skin's public id (e.g. `"@ui-kit/shadcn"`,
/// `"@acme/neon"`); `parts` must only contain keys of the base table
/// (`required_part_keys`; checked by `UiKitSkinTesting.check_skin`).
pub fn Skin::new(
  name : String,
  base~ : @tw.DesignSystemSpec,
  parts~ : Map[String, String] = Map([]),
  palette~ : SkinPalette,
) -> Skin {
  skins_constructed.val += 1
  { name, base, parts, palette, composed: Ref(None), }
}

///|
/// The composed design system: `base` tokens, base parts overlaid by the
/// SkinCore base table, then by this skin's `parts`, named `self.name`.
pub fn Skin::design(self : Skin) -> @tw.DesignSystemSpec {
  match self.composed.val {
    Some(d) => d
    None => {
      let merged = base_parts_ref()
      let patch : Map[String, String] = Map([])
      merged.each(fn(k, v) { patch[k] = v })
      self.parts.each(fn(k, v) { patch[k] = v })
      let d = self.base.extend_spec(name=self.name, parts_patch=patch)
      designs_composed.val += 1
      self.composed.val = Some(d)
      d
    }
  }
}

///|
/// The skin's semantic palette for the given appearance.
pub fn Skin::palette_for(self : Skin, dark : Bool) -> SemanticPalette {
  self.palette.for_dark(dark)
}

///|
let base_parts_cache : Ref[Map[String, String]?] = Ref(None)

///|
fn base_parts_ref() -> Map[String, String] {
  match base_parts_cache.val {
    Some(m) => m
    None => {
      let parts = base_component_parts()
      workbench_parts().each(fn(k, v) { parts[k] = v })
      base_parts_cache.val = Some(parts)
      parts
    }
  }
}

///|
/// A copy of the SkinCore base part table (component parts + workbench).
pub fn base_parts() -> Map[String, String] {
  base_parts_ref().copy()
}

///|
let required_keys_cache : Ref[Map[String, Unit]?] = Ref(None)

///|
fn required_keys_ref() -> Map[String, Unit] {
  match required_keys_cache.val {
    Some(m) => m
    None => {
      let m : Map[String, Unit] = Map([])
      @tw.default_design_system().parts.each(fn(k, _) { m[k] = () })
      base_parts_ref().each(fn(k, _) { m[k] = () })
      required_keys_cache.val = Some(m)
      m
    }
  }
}

///|
/// The required part-key list, sorted: the tailwind default parts plus the
/// SkinCore base table. A skin overlay may only override these keys; new
/// components extend the list (existing skins resolve new keys through the
/// base, §3.7 policy).
pub fn required_part_keys() -> Array[String] {
  let keys : Array[String] = []
  required_keys_ref().each(fn(k, _) { keys.push(k) })
  keys.sort()
  keys
}

///|
/// Whether `key` is in the required part-key list.
pub fn is_required_part_key(key : String) -> Bool {
  required_keys_ref().contains(key)
}

///|
/// Overlay the SkinCore base table onto an arbitrary `DesignSystemSpec`
/// (keeps `spec.name`; the base table wins over `spec.parts`).
pub fn with_base_parts(spec : @tw.DesignSystemSpec) -> @tw.DesignSystemSpec {
  let merged : Map[String, String] = Map([])
  spec.parts.each(fn(k, v) { merged[k] = v })
  base_parts_ref().each(fn(k, v) { merged[k] = v })
  spec.extend_spec(name=spec.name, parts_patch=merged)
}

///|
fn rgba_to_rgb24(rgba : UInt32) -> UInt32 {
  (rgba >> 8) & 0xFFFFFFU
}

///|
fn palette_of_family(p : @tw.SemanticPalette) -> SemanticPalette {
  {
    canvas: rgba_to_rgb24(p.canvas),
    surface: rgba_to_rgb24(p.surface),
    panel: rgba_to_rgb24(p.panel),
    raised: rgba_to_rgb24(p.raised),
    label: rgba_to_rgb24(p.label),
    muted: rgba_to_rgb24(p.muted),
    accent: rgba_to_rgb24(p.accent),
    inactive_accent: rgba_to_rgb24(p.inactive_accent),
    on_accent: rgba_to_rgb24(p.on_accent),
    border: rgba_to_rgb24(p.border),
    danger: rgba_to_rgb24(p.danger),
    success: rgba_to_rgb24(p.success),
  }
}

///|
/// A stock tailwind semantic family as a `SkinPalette` (explicit choice by
/// the skin author, never inferred from a name).
pub fn family_palette(family : @tw.SemanticFamily) -> SkinPalette {
  {
    light: palette_of_family(@tw.semantic_family_palette(family, dark=false)),
    dark: palette_of_family(@tw.semantic_family_palette(family, dark=true)),
  }
}

///|
fn token_rgb(
  spec : @tw.DesignSystemSpec,
  names : Array[String],
  dark : Bool,
  fallback : UInt32,
) -> UInt32 {
  for n in names {
    match spec.resolve_color(n, dark~) {
      Some(c) => return rgba_to_rgb24(c)
      None => ()
    }
  }
  fallback
}

///|
/// Derive a palette from a design system's own color tokens (for skin
/// authors who want their palette to follow their tokens). Missing tokens
/// fall back to the stock `Apple` family colors slot by slot.
pub fn palette_from_tokens(spec : @tw.DesignSystemSpec) -> SkinPalette {
  let fb = family_palette(@tw.SemanticFamily::Apple)
  fn side(dark : Bool) -> SemanticPalette {
    let f = fb.for_dark(dark)
    {
      canvas: token_rgb(spec, ["background"], dark, f.canvas),
      surface: token_rgb(spec, ["card", "background"], dark, f.surface),
      panel: token_rgb(spec, ["panel", "muted", "secondary"], dark, f.panel),
      raised: token_rgb(spec, ["popover", "secondary"], dark, f.raised),
      label: token_rgb(spec, ["foreground"], dark, f.label),
      muted: token_rgb(spec, ["muted-foreground"], dark, f.muted),
      accent: token_rgb(spec, ["primary"], dark, f.accent),
      inactive_accent: token_rgb(
        spec,
        ["inactive-accent", "muted-foreground"],
        dark,
        f.inactive_accent,
      ),
      on_accent: token_rgb(spec, ["primary-foreground"], dark, f.on_accent),
      border: token_rgb(spec, ["border"], dark, f.border),
      danger: token_rgb(spec, ["destructive"], dark, f.danger),
      success: token_rgb(spec, ["success"], dark, f.success),
    }
  }
  { light: side(false), dark: side(true), }
}

///|
let default_skin_cache : Ref[Skin?] = Ref(None)

///|
/// The Default base skin (`"@ui-kit/default"`): tailwind default tokens, no
/// overlay, `Apple` family palette. This is what the `KitEnv` slot default
/// renders with: always styled, never empty.
pub fn default_skin() -> Skin {
  match default_skin_cache.val {
    Some(s) => s
    None => {
      let s = Skin::new(
        "@ui-kit/default",
        base=@tw.default_design_system(),
        palette=family_palette(@tw.SemanticFamily::Apple),
      )
      default_skin_cache.val = Some(s)
      s
    }
  }
}

///|
/// `default_skin().design()` — the default for stateless components that
/// are not given an explicit `design`.
pub fn default_design() -> @tw.DesignSystemSpec {
  default_skin().design()
}

///|
/// `palette` if given, otherwise the Default skin's light palette.
pub fn resolve_palette(palette : SemanticPalette?) -> SemanticPalette {
  match palette {
    Some(p) => p
    None => default_skin().palette.light
  }
}

///|
let part_merge_cache : Map[(String, String), String] = Map([])

///|
/// Resolve a component part's class list from `design` (falling back to the
/// SkinCore base table), conflict-merging optional `extra` utilities.
pub fn part_class(
  design : @tw.DesignSystemSpec,
  part : String,
  extra~ : String = "",
) -> String {
  let raw = design.part_class(part)
  let base = if raw.is_empty() {
    base_parts_ref().get(part).unwrap_or("")
  } else {
    raw
  }
  if extra.is_empty() {
    base
  } else if base.is_empty() {
    extra
  } else {
    let ck = (base, extra)
    match part_merge_cache.get(ck) {
      Some(hit) => hit
      None => {
        let merged = merge_part_classes(base, extra)
        if part_merge_cache.length() >= 1024 {
          part_merge_cache.clear()
        }
        part_merge_cache[ck] = merged
        merged
      }
    }
  }
}

///|
/// Compile a resolved part class against `design`.
pub fn compile_part(
  design : @tw.DesignSystemSpec,
  part : String,
  extra~ : String = "",
) -> @tw_compiler.CompiledClassList {
  @tw_compiler.compile_tw_classes(part_class(design, part, extra~), design~)
}
