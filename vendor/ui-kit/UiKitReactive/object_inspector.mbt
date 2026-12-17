///|
pub using @UiKitBehaviors {type CodeTone, value_kind_tone}

///|
/// Resolve a display color for a `CodeTone` against `palette`.
pub fn code_tone_color(
  tone : CodeTone,
  pal : @UiKitSkinCore.SemanticPalette,
) -> UInt32 {
  match tone {
    Keyword => pal.accent
    Literal => 0x38bdf8U
    Str => pal.success
    Num => 0xf59e0bU
    Comment => pal.muted
    TypeName => pal.accent
    Punctuation | Plain => pal.label
  }
}
