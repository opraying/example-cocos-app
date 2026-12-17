///|
/// Terminal line types & ANSI helpers re-exported from `@UiKitBehaviors`.
/// The `terminal_view` component lives in `UiKitAuthoring` / `UiKitComponents` (P6a).
pub using @UiKitBehaviors {
  type TerminalTone,
  type TerminalLine,
  parse_ansi_terminal_line,
  append_terminal_line,
}
