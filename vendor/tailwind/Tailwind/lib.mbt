/// - **Overlay**: builder-values — Public entrypoints, version metadata, and convenience re-exports for `opraying/tailwind/Tailwind`.

///|
pub using @tokens {
  type CssLength,
  type RgbaColor,
  type CornerCurve,
  type CornerRadiiSpec,
  type BorderLineStyle,
  type BorderSides,
  type BoxShadowSpec,
  type OutlineSpec,
  type GradientStop,
  type LinearGradientSpec,
  type RadialGradientSpec,
  type GradientKindSpec,
  type GradientSpec,
  type FilterOp,
  type FilterSpec,
  type TransformOp,
  type TransformSpec,
  type TransitionSpec,
  type Display,
  type Position,
  type BoxSizing,
  type OverflowMode,
  type FlexDirection,
  type FlexWrap,
  type AlignItems,
  type AlignSelf,
  type AlignContent,
  type JustifyContent,
  type GridTrackSpec,
  type GridAutoFlowSpec,
  type TextAlign,
  type TextDecoration,
  type TextTransform,
  type EllipsizeMode,
  type WhiteSpace,
  type PointerEvents,
  type UserSelect,
  type CursorStyleSpec,
  type TextScaleEntry,
  type DesignTokens,
  type DesignTokensPatch,
  type DesignSystemSpec,
  type ContrastTarget,
  type ContrastThresholds,
  type RadiusStyle,
  type SurfaceStyle,
  type SurfaceTexture,
  type ThemeShape,
  type StyleRecipe,
  type SemanticFamily,
  type SemanticPalette,
  parse_css_gradient_spec,
  joyful_tactile_design_system,
  vaporwave_pixel_design_system,
  material_tonal_design_system,
  cupertino_glass_design_system,
  fluent_mica_design_system,
  style_recipes,
  semantic_family_palette,
  semantic_design_system,
}

///|
/// Return the semantic version string of `opraying/tailwind`.
pub fn version() -> String {
  "0.5.13"
}

///|
/// Deduplicate conflicting Tailwind utility classes in a whitespace-separated string.
pub fn cn_merge(input : StringView) -> String {
  @merge.cn_merge(input)
}

///|
/// Concatenate and deduplicate conflicting Tailwind utility classes across multiple strings.
pub fn cn_merge_all(inputs : ArrayView[String]) -> String {
  @merge.cn_merge_all(inputs)
}

///|
/// Return the default built-in `DesignSystemSpec`.
pub fn default_design_system() -> DesignSystemSpec {
  @tokens.default_design_system()
}

///|
/// Return the Shadcn-inspired `DesignSystemSpec` preset.
pub fn shadcn_design_system() -> DesignSystemSpec {
  @tokens.shadcn_design_system()
}

///|
/// Return the retro 8-bit `DesignSystemSpec` preset.
pub fn eightbit_design_system() -> DesignSystemSpec {
  @tokens.eightbit_design_system()
}
