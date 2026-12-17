///|
/// Cross-OS accelerator keycode parser and platform keycode projector
/// (`native+js`, zero FFI).

///|
/// macOS Carbon virtual modifier mask constants (`<HIToolbox/Events.h>`).
pub const CARBON_CMD_KEY : UInt32 = 256U

///|
pub const CARBON_SHIFT_KEY : UInt32 = 512U

///|
pub const CARBON_OPTION_KEY : UInt32 = 2048U

///|
pub const CARBON_CONTROL_KEY : UInt32 = 4096U

///|
/// Win32 `RegisterHotKey` modifier flags (`<winuser.h>`).
pub const WIN_MOD_ALT : UInt32 = 0x0001U

///|
pub const WIN_MOD_CONTROL : UInt32 = 0x0002U

///|
pub const WIN_MOD_SHIFT : UInt32 = 0x0004U

///|
pub const WIN_MOD_WIN : UInt32 = 0x0008U

///|
pub const WIN_MOD_NOREPEAT : UInt32 = 0x4000U

///|
/// Structured errors raised by accelerator parsing or platform projection.
#derive(Eq, Debug)
pub(all) suberror HotkeyError {
  EmptyAccelerator
  MissingKey(String)
  MultipleKeys(String)
  DuplicateModifier(String)
  UnknownToken(String)
  UnsupportedKeyForPlatform(String)
}

///|
pub extend HotkeyError with Eq::{equal, not_equal}

///|
pub extend HotkeyError with @debug.Debug::{to_repr}

///|
pub extend HotkeyError with Show::{to_string, output}

///|
pub impl Show for HotkeyError with fn output(self, logger) {
  let msg = match self {
    EmptyAccelerator => "EmptyAccelerator"
    MissingKey(s) => "MissingKey(\{s})"
    MultipleKeys(s) => "MultipleKeys(\{s})"
    DuplicateModifier(s) => "DuplicateModifier(\{s})"
    UnknownToken(s) => "UnknownToken(\{s})"
    UnsupportedKeyForPlatform(s) => "UnsupportedKeyForPlatform(\{s})"
  }
  logger.write_string(msg)
}

///|
/// Normalized non-modifier trigger keys supported by `Hotkeys`.
#derive(Eq, Debug)
pub(all) enum HotkeyKey {
  Letter(Char)
  Digit(Int32)
  Function(Int32)
  Space
  Enter
  Tab
  Escape
  Backspace
  Delete
  Insert
  Home
  End
  PageUp
  PageDown
  Up
  Down
  Left
  Right
  Minus
  Equal
  BracketLeft
  BracketRight
  Backslash
  Semicolon
  Quote
  Backquote
  Comma
  Period
  Slash
}

///|
pub extend HotkeyKey with Eq::{equal, not_equal}

///|
pub extend HotkeyKey with @debug.Debug::{to_repr}

///|
/// Normalized modifier flags for an accelerator chord.
#derive(Eq, Debug)
pub(all) struct Modifiers {
  ctrl : Bool
  alt : Bool
  shift : Bool
  meta : Bool
  cmd_or_ctrl : Bool
}

///|
pub extend Modifiers with Eq::{equal, not_equal}

///|
pub extend Modifiers with @debug.Debug::{to_repr}

///|
/// Returns an empty `Modifiers` mask.
pub fn Modifiers::empty() -> Modifiers {
  { ctrl: false, alt: false, shift: false, meta: false, cmd_or_ctrl: false, }
}

///|
/// Returns `true` when no modifier flags are set.
pub fn Modifiers::is_empty(self : Modifiers) -> Bool {
  !self.ctrl && !self.alt && !self.shift && !self.meta && !self.cmd_or_ctrl
}

///|
/// Parsed accelerator chord combining modifier flags and a primary key.
#derive(Eq, Debug)
pub(all) struct Accelerator {
  modifiers : Modifiers
  key : HotkeyKey
}

///|
pub extend Accelerator with Eq::{equal, not_equal}

///|
pub extend Accelerator with @debug.Debug::{to_repr}

///|
fn is_ascii_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn trim_and_lower_ascii(s : String) -> String {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let mut start = 0
  while start < chars.length() && is_ascii_ws(chars[start]) {
    start += 1
  }
  let mut end = chars.length()
  while end > start && is_ascii_ws(chars[end - 1]) {
    end -= 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    let ch = chars[i]
    let code = ch.to_int()
    if code >= 65 && code <= 90 {
      sb.write_char(Int32::unsafe_to_char(code + 32))
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn trim_ascii(s : String) -> String {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let mut start = 0
  while start < chars.length() && is_ascii_ws(chars[start]) {
    start += 1
  }
  let mut end = chars.length()
  while end > start && is_ascii_ws(chars[end - 1]) {
    end -= 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn split_plus_segments(s : String) -> Array[String] {
  let out : Array[String] = []
  let mut sb = StringBuilder()
  for c in s {
    if c == '+' {
      out.push(sb.to_string())
      sb = StringBuilder()
    } else {
      sb.write_char(c)
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn parse_function_key(tok : String) -> HotkeyKey? {
  let chars : Array[Char] = []
  for c in tok {
    chars.push(c)
  }
  if chars.length() < 2 || chars.length() > 3 || chars[0] != 'f' {
    return None
  }
  let mut n = 0
  for i = 1; i < chars.length(); i = i + 1 {
    let code = chars[i].to_int()
    if code < 48 || code > 57 {
      return None
    }
    n = n * 10 + (code - 48)
  }
  if n >= 1 && n <= 24 {
    Some(Function(n))
  } else {
    None
  }
}

///|
fn parse_letter_or_digit_key(tok : String) -> HotkeyKey? {
  let chars : Array[Char] = []
  for c in tok {
    chars.push(c)
  }
  if chars.length() == 1 {
    let code = chars[0].to_int()
    if code >= 97 && code <= 122 {
      return Some(Letter(Int32::unsafe_to_char(code - 32)))
    }
    if code >= 48 && code <= 57 {
      return Some(Digit(code - 48))
    }
  }
  if chars.length() == 4 &&
    chars[0] == 'k' &&
    chars[1] == 'e' &&
    chars[2] == 'y' {
    let code = chars[3].to_int()
    if code >= 97 && code <= 122 {
      return Some(Letter(Int32::unsafe_to_char(code - 32)))
    }
  }
  if chars.length() == 6 &&
    chars[0] == 'd' &&
    chars[1] == 'i' &&
    chars[2] == 'g' &&
    chars[3] == 'i' &&
    chars[4] == 't' {
    let code = chars[5].to_int()
    if code >= 48 && code <= 57 {
      return Some(Digit(code - 48))
    }
  }
  None
}

///|
fn parse_key_token(tok : String) -> HotkeyKey? {
  match parse_letter_or_digit_key(tok) {
    Some(k) => return Some(k)
    None => ()
  }
  match parse_function_key(tok) {
    Some(k) => return Some(k)
    None => ()
  }
  match tok {
    "space" | "spacebar" => Some(Space)
    "enter" | "return" => Some(Enter)
    "tab" => Some(Tab)
    "escape" | "esc" => Some(Escape)
    "backspace" | "bs" => Some(Backspace)
    "delete" | "del" => Some(Delete)
    "insert" | "ins" => Some(Insert)
    "home" => Some(Home)
    "end" => Some(End)
    "pageup" | "pgup" => Some(PageUp)
    "pagedown" | "pgdn" => Some(PageDown)
    "up" | "arrowup" => Some(Up)
    "down" | "arrowdown" => Some(Down)
    "left" | "arrowleft" => Some(Left)
    "right" | "arrowright" => Some(Right)
    "minus" | "-" => Some(Minus)
    "equal" | "equals" | "=" | "plus" => Some(Equal)
    "bracketleft" | "leftbracket" | "[" => Some(BracketLeft)
    "bracketright" | "rightbracket" | "]" => Some(BracketRight)
    "backslash" | "\\" => Some(Backslash)
    "semicolon" | ";" => Some(Semicolon)
    "quote" | "apostrophe" | "'" => Some(Quote)
    "backquote" | "grave" | "`" => Some(Backquote)
    "comma" | "," => Some(Comma)
    "period" | "." => Some(Period)
    "slash" | "/" => Some(Slash)
    _ => None
  }
}

///|
/// Parses an Electron/Web-style accelerator string such as
/// `"CmdOrCtrl+Shift+K"`, `"Super+Alt+Space"`, or `"Meta+F12"`.
pub fn parse_accelerator(input : String) -> Accelerator raise HotkeyError {
  let trimmed = trim_ascii(input)
  if trimmed == "" {
    raise EmptyAccelerator
  }
  let segments = split_plus_segments(trimmed)
  let mut ctrl = false
  let mut alt = false
  let mut shift = false
  let mut meta = false
  let mut cmd_or_ctrl = false
  let mut key : HotkeyKey? = None
  for raw_seg in segments {
    let tok = trim_and_lower_ascii(raw_seg)
    if tok == "" {
      raise UnknownToken("")
    }
    match tok {
      "cmdorctrl" | "commandorcontrol" => {
        if cmd_or_ctrl {
          raise DuplicateModifier("CmdOrCtrl")
        }
        cmd_or_ctrl = true
      }
      "cmd" | "command" | "meta" | "super" | "win" | "windows" => {
        if meta {
          raise DuplicateModifier("Meta")
        }
        meta = true
      }
      "ctrl" | "control" => {
        if ctrl {
          raise DuplicateModifier("Ctrl")
        }
        ctrl = true
      }
      "alt" | "option" | "opt" => {
        if alt {
          raise DuplicateModifier("Alt")
        }
        alt = true
      }
      "shift" => {
        if shift {
          raise DuplicateModifier("Shift")
        }
        shift = true
      }
      _ =>
        match parse_key_token(tok) {
          Some(parsed_key) => {
            if !(key is None) {
              raise MultipleKeys(trimmed)
            }
            key = Some(parsed_key)
          }
          None => raise UnknownToken(trim_ascii(raw_seg))
        }
    }
  }
  match key {
    Some(k) => { modifiers: { ctrl, alt, shift, meta, cmd_or_ctrl, }, key: k, }
    None => raise MissingKey(trimmed)
  }
}

///|
fn canonical_key_string(key : HotkeyKey) -> String {
  match key {
    Letter(c) => {
      let sb = StringBuilder()
      sb.write_char(c)
      sb.to_string()
    }
    Digit(d) => "\{d}"
    Function(n) => "F\{n}"
    Space => "Space"
    Enter => "Enter"
    Tab => "Tab"
    Escape => "Escape"
    Backspace => "Backspace"
    Delete => "Delete"
    Insert => "Insert"
    Home => "Home"
    End => "End"
    PageUp => "PageUp"
    PageDown => "PageDown"
    Up => "Up"
    Down => "Down"
    Left => "Left"
    Right => "Right"
    Minus => "Minus"
    Equal => "Equal"
    BracketLeft => "BracketLeft"
    BracketRight => "BracketRight"
    Backslash => "Backslash"
    Semicolon => "Semicolon"
    Quote => "Quote"
    Backquote => "Backquote"
    Comma => "Comma"
    Period => "Period"
    Slash => "Slash"
  }
}

///|
/// Serializes an `Accelerator` into canonical PascalCase `+` notation.
pub fn Accelerator::to_canonical_string(self : Accelerator) -> String {
  let parts : Array[String] = []
  if self.modifiers.cmd_or_ctrl {
    parts.push("CmdOrCtrl")
  }
  if self.modifiers.ctrl {
    parts.push("Ctrl")
  }
  if self.modifiers.meta {
    parts.push("Meta")
  }
  if self.modifiers.alt {
    parts.push("Alt")
  }
  if self.modifiers.shift {
    parts.push("Shift")
  }
  parts.push(canonical_key_string(self.key))
  let sb = StringBuilder()
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('+')
    }
    sb.write_string(parts[i])
  }
  sb.to_string()
}

///|
fn macos_carbon_keycode(key : HotkeyKey) -> UInt32 raise HotkeyError {
  match key {
    Letter(c) =>
      match c {
        'A' => 0x00U
        'B' => 0x0BU
        'C' => 0x08U
        'D' => 0x02U
        'E' => 0x0EU
        'F' => 0x03U
        'G' => 0x05U
        'H' => 0x04U
        'I' => 0x22U
        'J' => 0x26U
        'K' => 0x28U
        'L' => 0x25U
        'M' => 0x2EU
        'N' => 0x2DU
        'O' => 0x1FU
        'P' => 0x23U
        'Q' => 0x0CU
        'R' => 0x0FU
        'S' => 0x01U
        'T' => 0x11U
        'U' => 0x20U
        'V' => 0x09U
        'W' => 0x0DU
        'X' => 0x07U
        'Y' => 0x10U
        'Z' => 0x06U
        _ => raise UnsupportedKeyForPlatform("Unknown letter \{c}")
      }
    Digit(d) =>
      match d {
        0 => 0x1DU
        1 => 0x12U
        2 => 0x13U
        3 => 0x14U
        4 => 0x15U
        5 => 0x17U
        6 => 0x16U
        7 => 0x1AU
        8 => 0x1CU
        9 => 0x19U
        _ => raise UnsupportedKeyForPlatform("Unknown digit \{d}")
      }
    Function(n) =>
      match n {
        1 => 0x7AU
        2 => 0x78U
        3 => 0x63U
        4 => 0x76U
        5 => 0x60U
        6 => 0x61U
        7 => 0x62U
        8 => 0x64U
        9 => 0x65U
        10 => 0x6DU
        11 => 0x67U
        12 => 0x6FU
        13 => 0x69U
        14 => 0x6BU
        15 => 0x71U
        16 => 0x6AU
        17 => 0x40U
        18 => 0x4FU
        19 => 0x50U
        20 => 0x5AU
        _ =>
          raise UnsupportedKeyForPlatform(
            "macOS Carbon has no kVK constant for F\{n}",
          )
      }
    Enter => 0x24U
    Tab => 0x30U
    Space => 0x31U
    Backspace => 0x33U
    Escape => 0x35U
    Home => 0x73U
    PageUp => 0x74U
    Delete => 0x75U
    End => 0x77U
    PageDown => 0x79U
    Left => 0x7BU
    Right => 0x7CU
    Down => 0x7DU
    Up => 0x7EU
    Equal => 0x18U
    Minus => 0x1BU
    BracketRight => 0x1EU
    BracketLeft => 0x21U
    Quote => 0x27U
    Semicolon => 0x29U
    Backslash => 0x2AU
    Comma => 0x2BU
    Slash => 0x2CU
    Period => 0x2FU
    Backquote => 0x32U
    Insert =>
      raise UnsupportedKeyForPlatform(
        "macOS Carbon has no Insert virtual keycode",
      )
  }
}

///|
/// Projects an `Accelerator` to `(keycode, modifiers)` for macOS Carbon
/// `RegisterEventHotKey`.
pub fn Accelerator::to_macos_carbon(
  self : Accelerator,
  is_macos~ : Bool = true,
) -> (UInt32, UInt32) raise HotkeyError {
  let kc = macos_carbon_keycode(self.key)
  let mut mods = 0U
  if self.modifiers.cmd_or_ctrl {
    mods = mods | (if is_macos { CARBON_CMD_KEY } else { CARBON_CONTROL_KEY })
  }
  if self.modifiers.meta {
    mods = mods | CARBON_CMD_KEY
  }
  if self.modifiers.shift {
    mods = mods | CARBON_SHIFT_KEY
  }
  if self.modifiers.alt {
    mods = mods | CARBON_OPTION_KEY
  }
  if self.modifiers.ctrl {
    mods = mods | CARBON_CONTROL_KEY
  }
  (kc, mods)
}

///|
fn win32_vk(key : HotkeyKey) -> UInt32 raise HotkeyError {
  match key {
    Letter(c) => {
      let code = c.to_int()
      if code < 65 || code > 90 {
        raise UnsupportedKeyForPlatform("Unknown letter \{c}")
      }
      code.reinterpret_as_uint()
    }
    Digit(d) => {
      if d < 0 || d > 9 {
        raise UnsupportedKeyForPlatform("Unknown digit \{d}")
      }
      (0x30 + d).reinterpret_as_uint()
    }
    Function(n) => {
      if n < 1 || n > 24 {
        raise UnsupportedKeyForPlatform("Invalid Win32 function key F\{n}")
      }
      0x70U + (n - 1).reinterpret_as_uint()
    }
    Backspace => 0x08U
    Tab => 0x09U
    Enter => 0x0DU
    Escape => 0x1BU
    Space => 0x20U
    PageUp => 0x21U
    PageDown => 0x22U
    End => 0x23U
    Home => 0x24U
    Left => 0x25U
    Up => 0x26U
    Right => 0x27U
    Down => 0x28U
    Insert => 0x2DU
    Delete => 0x2EU
    Semicolon => 0xBAU
    Equal => 0xBBU
    Comma => 0xBCU
    Minus => 0xBDU
    Period => 0xBEU
    Slash => 0xBFU
    Backquote => 0xC0U
    BracketLeft => 0xDBU
    Backslash => 0xDCU
    BracketRight => 0xDDU
    Quote => 0xDEU
  }
}

///|
/// Projects an `Accelerator` to `(vk, fs_modifiers)` for Win32
/// `RegisterHotKey`.
pub fn Accelerator::to_win32_hotkey(
  self : Accelerator,
  is_win~ : Bool = true,
  no_repeat~ : Bool = true,
) -> (UInt32, UInt32) raise HotkeyError {
  let vk = win32_vk(self.key)
  let mut mods = 0U
  if self.modifiers.cmd_or_ctrl {
    mods = mods | (if is_win { WIN_MOD_CONTROL } else { WIN_MOD_WIN })
  }
  if self.modifiers.ctrl {
    mods = mods | WIN_MOD_CONTROL
  }
  if self.modifiers.alt {
    mods = mods | WIN_MOD_ALT
  }
  if self.modifiers.shift {
    mods = mods | WIN_MOD_SHIFT
  }
  if self.modifiers.meta {
    mods = mods | WIN_MOD_WIN
  }
  if no_repeat {
    mods = mods | WIN_MOD_NOREPEAT
  }
  (vk, mods)
}

///|
fn xdg_keysym(key : HotkeyKey) -> String {
  match key {
    Letter(c) => {
      let sb = StringBuilder()
      sb.write_char(Int32::unsafe_to_char(c.to_int() + 32))
      sb.to_string()
    }
    Digit(d) => "\{d}"
    Function(n) => "F\{n}"
    Space => "space"
    Enter => "Return"
    Tab => "Tab"
    Escape => "Escape"
    Backspace => "BackSpace"
    Delete => "Delete"
    Insert => "Insert"
    Home => "Home"
    End => "End"
    PageUp => "Page_Up"
    PageDown => "Page_Down"
    Up => "Up"
    Down => "Down"
    Left => "Left"
    Right => "Right"
    Minus => "minus"
    Equal => "equal"
    BracketLeft => "bracketleft"
    BracketRight => "bracketright"
    Backslash => "backslash"
    Semicolon => "semicolon"
    Quote => "apostrophe"
    Backquote => "grave"
    Comma => "comma"
    Period => "period"
    Slash => "slash"
  }
}

///|
/// Projects an `Accelerator` to a GTK / XDG `GlobalShortcuts` preferred
/// trigger string (e.g. `"<Control><Shift>k"` or `"<Alt>space"`).
pub fn Accelerator::to_xdg_portal_trigger(
  self : Accelerator,
  is_macos~ : Bool = false,
) -> String {
  let sb = StringBuilder()
  let effective_ctrl = self.modifiers.ctrl ||
    (self.modifiers.cmd_or_ctrl && !is_macos)
  let effective_super = self.modifiers.meta ||
    (self.modifiers.cmd_or_ctrl && is_macos)
  if effective_ctrl {
    sb.write_string("<Control>")
  }
  if self.modifiers.alt {
    sb.write_string("<Alt>")
  }
  if self.modifiers.shift {
    sb.write_string("<Shift>")
  }
  if effective_super {
    sb.write_string("<Super>")
  }
  sb.write_string(xdg_keysym(self.key))
  sb.to_string()
}
