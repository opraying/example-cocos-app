///|
/// Platform-neutral gesture phase constants, cursor code <-> CSS name helpers,
/// and `ViewPropsPatch.focusable` (`focusable` + `tab_index`) packing helpers.

///|
/// Native gesture lifecycle phase: gesture began (e.g. pinch/rotation start).
pub const GESTURE_PHASE_BEGAN : Int32 = 1

///|
/// Native gesture lifecycle phase: gesture updated (active scale/rotation delta).
pub const GESTURE_PHASE_CHANGED : Int32 = 2

///|
/// Native gesture lifecycle phase: gesture ended normally.
pub const GESTURE_PHASE_ENDED : Int32 = 3

///|
/// Native gesture lifecycle phase: gesture cancelled or failed by the OS.
pub const GESTURE_PHASE_CANCELLED : Int32 = 4

///|
/// Return `true` when `phase` terminates an active gesture (`Ended` or `Cancelled`).
pub fn gesture_phase_is_end(phase : Int32) -> Bool {
  phase == GESTURE_PHASE_ENDED || phase == GESTURE_PHASE_CANCELLED
}

///|
/// Convert a `ViewPropsPatch.cursor` code (`0..20`) into its canonical CSS `cursor` keyword.
/// Unknown codes fall back to `"auto"`.
pub fn cursor_css_name(code : Int32) -> String {
  @FabricStyle.CursorMode::from_code(code).to_css()
}

///|
/// Parse a CSS / Tailwind `cursor` keyword into its canonical `ViewPropsPatch.cursor` code (`0..20`).
pub fn cursor_code_from_css(name : StringView) -> Int32? {
  @FabricStyle.CursorMode::parse(name).map(fn(c) { c.to_code() })
}

///|
/// Pack `(focusable, tab_index)` into the `ViewPropsPatch.focusable` integer wire encoding:
/// - `0` = not focusable
/// - `-1` = focusable via pointer/programmatic focus, skipped by Tab traversal (`tab_index < 0`)
/// - `tab_index + 1` = focusable and participating in Tab order (`tab_index >= 0`).
pub fn pack_focusable_patch(focusable : Bool, tab_index : Int32) -> Int32 {
  if !focusable {
    0
  } else if tab_index < 0 {
    -1
  } else {
    tab_index + 1
  }
}

///|
/// Unpack a `ViewPropsPatch.focusable` integer into `(focusable, tab_index)`.
pub fn unpack_focusable_patch(packed : Int32) -> (Bool, Int32) {
  if packed == 0 {
    (false, 0)
  } else if packed < 0 {
    (true, -1)
  } else {
    (true, packed - 1)
  }
}
