///|
/// Canonical 11-bit component state flags and OS `NativeWidgetKind` catalog,
/// aligned with `holt/core/element` and `opraying/tailwind` `TW_STATE_*`.

///|
pub const STATE_NONE : UInt32 = 0U

///|
pub const STATE_DISABLED : UInt32 = 1U << 0

///|
pub const STATE_CHECKED : UInt32 = 1U << 1

///|
pub const STATE_INDETERMINATE : UInt32 = 1U << 2

///|
pub const STATE_SELECTED : UInt32 = 1U << 3

///|
pub const STATE_FOCUSED : UInt32 = 1U << 4

///|
pub const STATE_FOCUS_WITHIN : UInt32 = 1U << 5

///|
pub const STATE_FOCUS_VISIBLE : UInt32 = 1U << 6

///|
pub const STATE_HOVERED : UInt32 = 1U << 7

///|
pub const STATE_PRESSED : UInt32 = 1U << 8

///|
pub const STATE_EXPANDED : UInt32 = 1U << 9

///|
/// ARIA active descendant (e.g. highlighted menu/listbox option while trigger/input keeps focus).
pub const STATE_HIGHLIGHTED : UInt32 = 1U << 10

///|
/// 18 controls that have an optional OS-native `ChromeMode::System` counterpart.
#derive(Eq, Debug)
pub(all) enum NativeWidgetKind {
  None
  Button
  Checkbox
  Switch
  Radio
  Slider
  Stepper
  ColorWell
  Progress
  TextField
  SecureField
  TextArea
  SearchField
  Popover
  Select
  Dialog
  AlertDialog
  DatePicker
  Glass
}

///|
pub fn NativeWidgetKind::ordinal(self : NativeWidgetKind) -> Int32 {
  match self {
    None => 0
    Button => 1
    Checkbox => 2
    Switch => 3
    Radio => 4
    Slider => 5
    Stepper => 6
    ColorWell => 7
    Progress => 8
    TextField => 9
    SecureField => 10
    TextArea => 11
    SearchField => 12
    Popover => 13
    Select => 14
    Dialog => 15
    AlertDialog => 16
    DatePicker => 17
    Glass => 18
  }
}

///|
/// Project a `STATE_*` bitmask into standard `data-*` attribute pairs for DOM/CSS/Agent consumers.
pub fn state_mask_to_data_attrs(states : UInt32) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  if (states & STATE_DISABLED) != 0U {
    out.push(("data-disabled", "true"))
  }
  if (states & STATE_CHECKED) != 0U {
    out.push(("data-checked", "true"))
  }
  if (states & STATE_INDETERMINATE) != 0U {
    out.push(("data-indeterminate", "true"))
  }
  if (states & STATE_SELECTED) != 0U {
    out.push(("data-selected", "true"))
  }
  if (states & STATE_EXPANDED) != 0U {
    out.push(("data-expanded", "true"))
  }
  if (states & STATE_HIGHLIGHTED) != 0U {
    out.push(("data-highlighted", "true"))
  }
  out
}
