///|
/// Pure P6a batch-3 models and deterministic formatting/indexing helpers (Ring-0):
/// moved from `UiKitReactive` so both the reactive compatibility layer and
/// `UiKitAuthoring` / `UiKitComponents` share one definition.

///|
#derive(Eq, Debug)
pub(all) enum TerminalTone {
  Info
  Success
  Warn
  Error
  Dim
}

///|
#derive(Eq, Debug)
pub(all) struct TerminalLine {
  text : String
  tone : TerminalTone
}

///|
pub fn TerminalLine::new(
  text : String,
  tone~ : TerminalTone = Info,
) -> TerminalLine {
  { text, tone, }
}

///|
/// Strip basic ANSI SGR escape sequences (`\u001b[...m`) and infer a semantic
/// `TerminalTone` from common color codes (`32`/`92` -> `Success`,
/// `33`/`93` -> `Warn`, `31`/`91` -> `Error`, `2`/`90` -> `Dim`,
/// `34`/`36`/`94`/`96` -> `Info`).
pub fn parse_ansi_terminal_line(
  raw : String,
  default_tone~ : TerminalTone = Info,
) -> TerminalLine {
  let chars = raw.to_array()
  let n = chars.length()
  let sb = StringBuilder()
  let mut tone = default_tone
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if ch.to_int() == 27 && i + 1 < n && chars[i + 1] == '[' {
      let mut j = i + 2
      let code_sb = StringBuilder()
      while j < n && chars[j] != 'm' {
        code_sb.write_char(chars[j])
        j += 1
      }
      if j < n && chars[j] == 'm' {
        let code = code_sb.to_string()
        if code == "31" || code == "91" || code == "1;31" {
          tone = Error
        } else if code == "32" || code == "92" || code == "1;32" {
          tone = Success
        } else if code == "33" || code == "93" || code == "1;33" {
          tone = Warn
        } else if code == "2" || code == "90" {
          tone = Dim
        } else if code == "34" || code == "36" || code == "94" || code == "96" {
          tone = Info
        }
        i = j + 1
        continue
      }
    }
    sb.write_char(ch)
    i += 1
  }
  { text: sb.to_string(), tone, }
}

///|
/// Append a line to a terminal output buffer while enforcing a `max_lines` cap.
pub fn append_terminal_line(
  lines : Array[TerminalLine],
  line : TerminalLine,
  max_lines~ : Int32 = 200,
) -> Array[TerminalLine] {
  let cap = if max_lines < 1 { 1 } else { max_lines }
  let next = lines.copy()
  next.push(line)
  while next.length() > cap {
    ignore(next.remove(0))
  }
  next
}

///|
pub(all) enum MenuEntry {
  Action(
    id~ : String,
    label~ : String,
    shortcut~ : String,
    checked~ : Bool,
    disabled~ : Bool,
    on_select~ : () -> Unit,
  )
  Separator
  Submenu(id~ : String, label~ : String, items~ : Array[MenuEntry])
}

///|
pub fn menu_item(
  id : String,
  label : String,
  shortcut~ : String = "",
  checked~ : Bool = false,
  disabled~ : Bool = false,
  on_select~ : () -> Unit = fn() { () },
) -> MenuEntry {
  Action(id~, label~, shortcut~, checked~, disabled~, on_select~)
}

///|
pub fn menu_separator() -> MenuEntry {
  Separator
}

///|
pub fn menu_submenu(
  id : String,
  label : String,
  items : Array[MenuEntry],
) -> MenuEntry {
  Submenu(id~, label~, items~)
}

///|
pub(all) struct MenubarMenu {
  id : String
  label : String
  items : Array[MenuEntry]
}

///|
pub fn MenubarMenu::new(
  id : String,
  label : String,
  items : Array[MenuEntry],
) -> MenubarMenu {
  { id, label, items, }
}

///|
pub(all) struct AvatarItem {
  initials : String
  bg : UInt32?
}

///|
pub fn AvatarItem::new(initials : String, bg~ : UInt32? = None) -> AvatarItem {
  { initials, bg, }
}

///|
#derive(Eq, Debug)
pub(all) enum LinkKind {
  Inline
  Route
  External
}

///|
#derive(Eq, Debug)
pub(all) enum AspectRatio {
  Ratio16x9
  Ratio4x3
  Ratio1x1
  Custom(Double)
}

///|
/// Numeric width-to-height ratio for `AspectRatio`.
pub fn AspectRatio::value(self : AspectRatio) -> Double {
  match self {
    Ratio16x9 => 16.0 / 9.0
    Ratio4x3 => 4.0 / 3.0
    Ratio1x1 => 1.0
    Custom(r) => if r > 0.01 { r } else { 1.0 }
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ShortcutEntry {
  keys : String
  description : String
  group : String
}

///|
pub fn ShortcutEntry::new(
  keys : String,
  description : String,
  group~ : String = "General",
) -> ShortcutEntry {
  { keys, description, group, }
}

///|
#derive(Eq, Debug)
pub(all) enum CodeTone {
  Plain
  Keyword
  Literal
  Str
  Num
  Comment
  TypeName
  Punctuation
}

///|
/// Map a `ValueKind` to its semantic `CodeTone`.
pub fn value_kind_tone(kind : ValueKind) -> CodeTone {
  match kind {
    StrKind => Str
    NumKind => Num
    BoolKind | NullKind => Literal
    ArrKind | ObjKind | LazyKind => Plain
  }
}

///|
/// Compute the next slide index for a carousel given `current`, `delta`, `count`,
/// and whether `looping` wraps around.
pub fn carousel_step_index(
  current : Int32,
  delta : Int32,
  count : Int32,
  looping~ : Bool = true,
) -> Int32 {
  if count <= 0 {
    return 0
  }
  let raw = current + delta
  if looping {
    let m = raw % count
    if m < 0 {
      m + count
    } else {
      m
    }
  } else if raw < 0 {
    0
  } else if raw >= count {
    count - 1
  } else {
    raw
  }
}

///|
/// Progress in `[0, 1]` for how far the header has collapsed.
pub fn collapsing_header_progress(
  scroll_y : Double,
  collapse_range~ : Double = 80.0,
) -> Double {
  if collapse_range <= 1.0 {
    if scroll_y <= 0.0 {
      0.0
    } else {
      1.0
    }
  } else {
    (scroll_y / collapse_range).max(0.0).min(1.0)
  }
}

///|
/// Interpolated header height for the given scroll offset.
pub fn collapsing_header_height(
  scroll_y : Double,
  expanded_height~ : Double = 96.0,
  collapsed_height~ : Double = 48.0,
  collapse_range~ : Double = 80.0,
) -> Double {
  let t = collapsing_header_progress(scroll_y, collapse_range~)
  let lo = collapsed_height.min(expanded_height)
  let hi = collapsed_height.max(expanded_height)
  hi + (lo - hi) * t
}

///|
/// Format an integer value with optional thousands grouping, prefix, and suffix.
pub fn number_roller_format(
  value : Int32,
  prefix~ : String = "",
  suffix~ : String = "",
  grouping~ : Bool = true,
) -> String {
  let neg = value < 0
  let abs_str = if neg {
    (-value.to_int64()).to_string()
  } else {
    value.to_string()
  }
  let body = if !grouping || abs_str.length() <= 3 {
    abs_str
  } else {
    let buf = StringBuilder()
    let len = abs_str.length()
    let chars = abs_str.to_array()
    for i in 0..<len {
      if i > 0 && (len - i) % 3 == 0 {
        buf.write_char(',')
      }
      buf.write_char(chars[i])
    }
    buf.to_string()
  }
  let sign = if neg { "-" } else { "" }
  "\{prefix}\{sign}\{body}\{suffix}"
}

///|
/// Split a formatted numeric string into individual 1-character slots.
pub fn number_roller_slots(formatted : String) -> Array[String] {
  let out : Array[String] = []
  for ch in formatted {
    out.push(ch.to_string())
  }
  out
}

///|
/// Compute the vertical pixel offset (`-digit * slot_height`) for a decimal digit
/// character `'0'..'9'` inside a vertical 10-digit roller reel.
pub fn number_roller_digit_offset_y(
  digit_ch : Char,
  slot_height : Double,
) -> Double {
  if digit_ch >= '0' && digit_ch <= '9' {
    let d = (digit_ch.to_int() - '0'.to_int()).to_double()
    -(d * slot_height.max(1.0))
  } else {
    0.0
  }
}

///|
/// Semantic tone shared across `Badge`, `Callout`, and `Toast`.
#derive(Eq, Debug)
pub(all) enum Tone {
  Neutral
  Info
  Success
  Warning
  Danger
}

///|
pub fn tone_part_key(tone : Tone) -> String {
  match tone {
    Neutral => "neutral"
    Info => "info"
    Success => "success"
    Warning => "warning"
    Danger => "danger"
  }
}

///|
/// Item descriptor for `ToggleGroup`.
#derive(Eq, Debug)
pub(all) struct ToggleItem {
  id : String
  label : String
  disabled : Bool
}

///|
pub fn ToggleItem::new(
  id : String,
  label : String,
  disabled~ : Bool = false,
) -> ToggleItem {
  { id, label, disabled, }
}

///|
/// Row descriptor for `DataTable`.
#derive(Eq, Debug)
pub(all) struct DataTableRow {
  id : String
  cells : Array[String]
}

///|
pub fn DataTableRow::new(id : String, cells : Array[String]) -> DataTableRow {
  { id, cells, }
}

///|
/// Flat rendered row descriptor for `TreeView`.
#derive(Eq, Debug)
pub(all) struct TreeViewRow {
  id : String
  label : String
  depth : Int32
  has_children : Bool
  expanded : Bool
  disabled : Bool
}

///|
pub fn TreeViewRow::new(
  id : String,
  label : String,
  depth~ : Int32 = 0,
  has_children~ : Bool = false,
  expanded~ : Bool = false,
  disabled~ : Bool = false,
) -> TreeViewRow {
  { id, label, depth, has_children, expanded, disabled, }
}
