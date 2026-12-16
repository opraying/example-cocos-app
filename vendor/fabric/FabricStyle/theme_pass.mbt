///|
/// Zero-layout Color-Only Theme Pass (`ThemeBits`, flat `ThemeBinding`, `ColorOnlyPatch`):
/// identifies theme-dependent color nodes (automatically excluding literal-color and
/// layout-only nodes) and re-resolves only their paint visuals on palette/dark-mode switches.

///|
pub const THEME_BIT_NONE : UInt32 = 0U

///|
pub const THEME_BIT_BG : UInt32 = 1U << 0

///|
pub const THEME_BIT_TEXT : UInt32 = 1U << 1

///|
pub const THEME_BIT_BORDER : UInt32 = 1U << 2

///|
pub const THEME_BIT_OUTLINE : UInt32 = 1U << 3

///|
pub const THEME_BIT_ACCENT : UInt32 = 1U << 4

///|
pub const THEME_BIT_SHADOW : UInt32 = 1U << 5

///|
pub const THEME_BIT_GRADIENT : UInt32 = 1U << 6

///|
pub const THEME_BIT_DARK_VARIANT : UInt32 = 1U << 7

///|
/// Flat per-node theme binding entry stored for O(N_themed) color-only theme passes.
#derive(Eq, @debug.Debug)
pub(all) struct ThemeBinding {
  node_id : Int32
  class_str : String
  bits : UInt32
  states : UInt32
  prev_visuals : NodeVisuals
}

///|
/// Construct a `ThemeBinding` for `node_id` with precomputed `ThemeBits`.
pub fn ThemeBinding::new(
  node_id : Int32,
  class_str : String,
  bits : UInt32,
  prev_visuals : NodeVisuals,
  states~ : UInt32 = 0U,
) -> ThemeBinding {
  { node_id, class_str, bits, states, prev_visuals, }
}

///|
/// Visual-only patch emitted by `StyleEngine::resolve_color_only_theme_pass`.
#derive(Eq, @debug.Debug)
pub(all) struct ColorOnlyPatch {
  node_id : Int32
  visuals : NodeVisuals
  patch : VisualPatch
}

///|
fn is_literal_color_token(core : StringView) -> Bool {
  core.contains("[#") ||
  core.contains("[rgb(") ||
  core.contains("[rgba(") ||
  core.contains("[hsl(") ||
  core.contains("[oklch(")
}

///|
/// Classify which color channels of `class_str` depend on theme tokens or `dark:` variants.
/// Returns `THEME_BIT_NONE` for layout-only classes or literal-color-only classes (e.g. `bg-[#112233]`).
pub fn StyleEngine::theme_bits_for(
  self : StyleEngine,
  class_str : StringView,
) -> UInt32 {
  if class_str.is_empty() {
    return THEME_BIT_NONE
  }
  let entry = self.parse_entry(class_str)
  let deps = entry.compiled.deps
  if (deps & (@Tailwind.TW_DEP_DARK | @Tailwind.TW_DEP_THEME)) == 0U {
    return THEME_BIT_NONE
  }
  let mut bits = THEME_BIT_NONE
  for raw_tok in class_str.split(" ") {
    let tok = raw_tok.trim()
    if tok.is_empty() {
      continue
    }
    let has_dark = tok.has_prefix("dark:") || tok.contains(":dark:")
    if has_dark {
      bits = bits | THEME_BIT_DARK_VARIANT
    }
    // Extract the utility segment after any variant prefixes (`hover:`, `dark:`, ...).
    let mut core = tok
    for part in tok.split(":") {
      core = part
    }
    if !has_dark && is_literal_color_token(core) {
      continue
    }
    if core.has_prefix("bg-") {
      bits = bits | THEME_BIT_BG
      if core.contains("gradient(") {
        bits = bits | THEME_BIT_GRADIENT
      }
    } else if core.has_prefix("text-") {
      bits = bits | THEME_BIT_TEXT
    } else if core.has_prefix("border-") {
      bits = bits | THEME_BIT_BORDER
    } else if core.has_prefix("outline-") {
      bits = bits | THEME_BIT_OUTLINE
    } else if core.has_prefix("accent-") {
      bits = bits | THEME_BIT_ACCENT
    } else if core.has_prefix("shadow-") ||
      core.has_prefix("inset-shadow-") ||
      core.has_prefix("ring-") {
      bits = bits | THEME_BIT_SHADOW
    } else if core.has_prefix("from-") ||
      core.has_prefix("via-") ||
      core.has_prefix("to-") {
      bits = bits | THEME_BIT_GRADIENT
    }
  }
  bits
}

///|
/// Execute a zero-layout color-only theme pass over flat `bindings`:
/// skips any binding with `bits == THEME_BIT_NONE`, resolves updated visuals under `inherited`,
/// and emits `ColorOnlyPatch` only for nodes whose paint visuals actually changed.
pub fn StyleEngine::resolve_color_only_theme_pass(
  self : StyleEngine,
  bindings : ArrayView[ThemeBinding],
  inherited : InheritedContext,
) -> Array[ColorOnlyPatch] {
  let patches : Array[ColorOnlyPatch] = []
  for b in bindings {
    if b.bits == THEME_BIT_NONE {
      continue
    }
    let next = self.resolve(
      class_str=b.class_str,
      inherited~,
      states=b.states,
      default_chrome=b.prev_visuals.chrome_mode,
    )
    let (vpatch, changed) = diff_visuals(Some(b.prev_visuals), next.visuals)
    if changed {
      patches.push({ node_id: b.node_id, visuals: next.visuals, patch: vpatch, })
    }
  }
  patches
}
