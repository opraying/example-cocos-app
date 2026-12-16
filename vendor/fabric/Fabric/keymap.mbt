///|
/// Platform-neutral Keymap Dispatcher (`KeymapDispatcher`):
/// - Normalizes `Primary` / `Mod` -> `Cmd` on Apple (`MacOS`/`IOS`) and `Ctrl` elsewhere
/// - Supports `Capture` and `Bubble` phases across scoped ancestor chains + root table
/// - Enforces `When` (`Auto` / `Always` / `NotEditing`), `allow_repeat` (`Held`),
///   and dev-reload guard (`Primary+R`)
/// - Coordinates synchronously with `ElementDeliveryRouter` target key claim.

///|
/// Keyboard modifier flags for a keystroke.
#derive(Eq, @debug.Debug)
pub(all) struct KeyModifiers {
  ctrl : Bool
  alt : Bool
  shift : Bool
  cmd : Bool
}

///|
/// Return `KeyModifiers` with no modifiers pressed.
pub fn KeyModifiers::none() -> KeyModifiers {
  { ctrl: false, alt: false, shift: false, cmd: false, }
}

///|
/// Return the platform primary shortcut modifier (`Cmd` on Apple, `Ctrl` elsewhere).
pub fn KeyModifiers::primary(platform : PlatformKind) -> KeyModifiers {
  if platform.is_apple() {
    { ctrl: false, alt: false, shift: false, cmd: true, }
  } else {
    { ctrl: true, alt: false, shift: false, cmd: false, }
  }
}

///|
/// Platform-neutral logical key identifier.
#derive(Eq, @debug.Debug)
pub(all) enum KeyCode {
  KeyChar(Char)
  Enter
  Escape
  Tab
  Backspace
  Delete
  Insert
  Left
  Right
  Up
  Down
  Home
  End
  PageUp
  PageDown
  F(Int32)
}

///|
/// Convert a `KeyCode` to its canonical DOM-like key event name.
pub fn KeyCode::event_name(self : KeyCode) -> String {
  match self {
    KeyChar(' ') => "Space"
    KeyChar(c) => c.to_string()
    Enter => "Enter"
    Escape => "Escape"
    Tab => "Tab"
    Backspace => "Backspace"
    Delete => "Delete"
    Insert => "Insert"
    Left => "ArrowLeft"
    Right => "ArrowRight"
    Up => "ArrowUp"
    Down => "ArrowDown"
    Home => "Home"
    End => "End"
    PageUp => "PageUp"
    PageDown => "PageDown"
    F(n) => "F\{n}"
  }
}

///|
/// Normalized `(modifiers, key)` combination.
#derive(Eq, @debug.Debug)
pub(all) struct Keystroke {
  modifiers : KeyModifiers
  key : KeyCode
}

///|
/// Construct a `Keystroke` from `modifiers` and `key`.
pub fn Keystroke::new(modifiers : KeyModifiers, key : KeyCode) -> Keystroke {
  { modifiers, key, }
}

///|
/// Return `true` when `self` is a plain text-editing keystroke without command modifiers.
pub fn Keystroke::edits_text(self : Keystroke) -> Bool {
  if self.modifiers.ctrl || self.modifiers.cmd || self.modifiers.alt {
    return false
  }
  match self.key {
    KeyChar(_)
    | Enter
    | Backspace
    | Delete
    | Left
    | Right
    | Up
    | Down
    | Home
    | End => true
    _ => false
  }
}

///|
/// Return `true` when `self` matches the dev reload chord (`Primary+R`).
pub fn Keystroke::is_dev_reload(
  self : Keystroke,
  platform : PlatformKind,
) -> Bool {
  self.key == KeyChar('r') && self.modifiers == KeyModifiers::primary(platform)
}

///|
fn ascii_lower_str(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    if c >= 'A' && c <= 'Z' {
      sb.write_char((c.to_int() + 32).to_char().unwrap_or(c))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn parse_key_code(raw : String) -> (KeyCode, Bool)? {
  let chars : Array[Char] = []
  for c in raw {
    chars.push(c)
  }
  if chars.length() == 1 {
    let c = chars[0]
    if c >= 'A' && c <= 'Z' {
      return Some((KeyChar((c.to_int() + 32).to_char().unwrap_or(c)), true))
    }
    if (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == ' ' {
      return Some((KeyChar(c), false))
    }
    if c.to_int() >= 0x21 && c.to_int() <= 0x7e {
      return Some((KeyChar(c), false))
    }
    return None
  }
  let lower = ascii_lower_str(raw)
  match lower {
    "enter" | "return" => Some((Enter, false))
    "escape" | "esc" => Some((Escape, false))
    "tab" => Some((Tab, false))
    "backspace" => Some((Backspace, false))
    "delete" | "del" => Some((Delete, false))
    "insert" => Some((Insert, false))
    "space" => Some((KeyChar(' '), false))
    "left" | "arrowleft" => Some((Left, false))
    "right" | "arrowright" => Some((Right, false))
    "up" | "arrowup" => Some((Up, false))
    "down" | "arrowdown" => Some((Down, false))
    "home" => Some((Home, false))
    "end" => Some((End, false))
    "pageup" => Some((PageUp, false))
    "pagedown" => Some((PageDown, false))
    _ =>
      if lower.has_prefix("f") && lower.length() >= 2 && lower.length() <= 3 {
        let mut n = 0
        let mut idx = 0
        for c in lower {
          if idx > 0 {
            if c < '0' || c > '9' {
              return None
            }
            n = n * 10 + (c.to_int() - '0'.to_int())
          }
          idx += 1
        }
        if n >= 1 && n <= 20 {
          Some((F(n), false))
        } else {
          None
        }
      } else {
        None
      }
  }
}

///|
/// Parse chord string (e.g. `"Primary+K"`, `"Primary+Shift+P"`, `"Alt+Left"`, `"Escape"`)
/// normalizing `Primary`/`Mod` according to `platform`.
pub fn Keystroke::parse(
  spec : String,
  platform : PlatformKind,
) -> Result[Keystroke, String] {
  if spec.length() == 0 {
    return Err("empty keystroke")
  }
  let parts : Array[String] = []
  let mut cur = StringBuilder()
  let mut i = 0
  let total = spec.length()
  for c in spec {
    if c == '+' && i < total - 1 && cur.to_string().length() > 0 {
      parts.push(cur.to_string())
      cur = StringBuilder()
    } else {
      cur.write_char(c)
    }
    i += 1
  }
  let last = cur.to_string()
  if last.length() == 0 {
    return Err("trailing '+' in keystroke: \{spec}")
  }
  let mut ctrl = false
  let mut alt = false
  let mut shift = false
  let mut cmd = false
  for p in parts {
    match ascii_lower_str(p) {
      "primary" | "mod" =>
        if platform.is_apple() {
          cmd = true
        } else {
          ctrl = true
        }
      "cmd" | "command" | "meta" | "super" | "win" => cmd = true
      "ctrl" | "control" => ctrl = true
      "alt" | "opt" | "option" => alt = true
      "shift" => shift = true
      other => return Err("unknown modifier '\{other}' in '\{spec}'")
    }
  }
  match parse_key_code(last) {
    None => Err("unknown key '\{last}' in '\{spec}'")
    Some((key, implied_shift)) => {
      let has_chord = ctrl || alt || cmd
      let final_shift = shift || (implied_shift && !has_chord)
      Ok({ modifiers: { ctrl, alt, shift: final_shift, cmd, }, key, })
    }
  }
}

///|
/// Keymap dispatch phase (`Capture` root-down or `Bubble` focus-up).
#derive(Eq, @debug.Debug)
pub(all) enum KeyPhase {
  Capture
  Bubble
}

///|
/// Condition controlling whether a keybinding fires while a text input is focused.
#derive(Eq, @debug.Debug)
pub(all) enum KeyWhen {
  Auto
  Always
  NotEditing
}

///|
/// Declarative keybinding entry compiled by `KeymapDispatcher`.
#derive(Eq, @debug.Debug)
pub(all) struct KeyBindingSpec {
  id : UInt32
  chord : String
  when_ : KeyWhen
  phase : KeyPhase
  allow_repeat : Bool
}

///|
/// Construct a `KeyBindingSpec`.
pub fn KeyBindingSpec::new(
  id : UInt32,
  chord : String,
  when_~ : KeyWhen = Auto,
  phase~ : KeyPhase = Bubble,
  allow_repeat~ : Bool = false,
) -> KeyBindingSpec {
  { id, chord, when_, phase, allow_repeat, }
}

///|
/// Platform-compiled keybinding stored inside `KeymapDispatcher`.
#derive(Eq, @debug.Debug)
pub(all) struct CompiledBinding {
  id : UInt32
  keystroke : Keystroke
  in_text : Bool
  phase : KeyPhase
  allow_repeat : Bool
}

///|
/// Result of querying a focused semantic control for key ownership.
#derive(Eq, @debug.Debug)
pub(all) enum KeyClaimStatus {
  NotComponent
  Declined
  Claimed
}

///|
/// Outcome returned by `KeymapDispatcher::dispatch`.
#derive(Eq, @debug.Debug)
pub(all) enum KeyDispatchOutcome {
  Miss
  Fired(owner_id~ : Int32, binding_id~ : UInt32, phase~ : KeyPhase)
  Held(owner_id~ : Int32, binding_id~ : UInt32, phase~ : KeyPhase)
  ClaimedByElement(node_id~ : Int32)
  ConsumedByOverlay
}

///|
/// Return `true` when `self` consumed the key event (anything other than `Miss`).
pub fn KeyDispatchOutcome::consumed(self : KeyDispatchOutcome) -> Bool {
  !(self is Miss)
}

///|
/// Scoped + root keyboard shortcut router shared across all platforms.
pub struct KeymapDispatcher {
  mut root : Array[CompiledBinding]
  scoped : Map[Int32, Array[CompiledBinding]]
  mut errors : Array[String]
  mut dev_reload_guard : Bool
}

///|
/// Create a new empty `KeymapDispatcher`.
pub fn KeymapDispatcher::new(
  dev_reload_guard~ : Bool = false,
) -> KeymapDispatcher {
  { root: [], scoped: Map([]), errors: [], dev_reload_guard, }
}

///|
/// Enable or disable the `Primary+R` dev-reload guard.
pub fn KeymapDispatcher::set_dev_reload_guard(
  self : KeymapDispatcher,
  on : Bool,
) -> Unit {
  self.dev_reload_guard = on
}

///|
fn compile_specs(
  specs : Array[KeyBindingSpec],
  platform : PlatformKind,
) -> (Array[CompiledBinding], Array[String]) {
  let out : Array[CompiledBinding] = []
  let errs : Array[String] = []
  for s in specs {
    match Keystroke::parse(s.chord, platform) {
      Err(e) => errs.push(e)
      Ok(ks) => {
        let in_text = match s.when_ {
          Always => true
          NotEditing => false
          Auto => !ks.edits_text()
        }
        out.push({
          id: s.id,
          keystroke: ks,
          in_text,
          phase: s.phase,
          allow_repeat: s.allow_repeat,
        })
      }
    }
  }
  (out, errs)
}

///|
/// Compile and replace the root keymap table for `platform`.
pub fn KeymapDispatcher::set_root_keymap(
  self : KeymapDispatcher,
  specs : Array[KeyBindingSpec],
  platform : PlatformKind,
) -> Array[String] {
  let (compiled, errs) = compile_specs(specs, platform)
  self.root = compiled
  self.errors = errs
  errs
}

///|
/// Compile and attach a scoped keymap table to `owner_id` for `platform`.
pub fn KeymapDispatcher::set_scoped_keymap(
  self : KeymapDispatcher,
  owner_id : Int32,
  specs : Array[KeyBindingSpec],
  platform : PlatformKind,
) -> Array[String] {
  let (compiled, errs) = compile_specs(specs, platform)
  if compiled.is_empty() {
    self.scoped.remove(owner_id)
  } else {
    self.scoped.set(owner_id, compiled)
  }
  self.errors = errs
  errs
}

///|
/// Remove any scoped keymap registered on `owner_id`.
pub fn KeymapDispatcher::remove_node(
  self : KeymapDispatcher,
  owner_id : Int32,
) -> Unit {
  self.scoped.remove(owner_id)
}

///|
/// Return the total number of active compiled bindings across root and all scopes.
pub fn KeymapDispatcher::active_binding_count(self : KeymapDispatcher) -> Int32 {
  let mut count = self.root.length()
  for _, list in self.scoped {
    count += list.length()
  }
  count
}

///|
fn find_in_table(
  table : Array[CompiledBinding],
  stroke : Keystroke,
  phase : KeyPhase,
  editing : Bool,
  repeat : Bool,
  owner_id : Int32,
) -> KeyDispatchOutcome? {
  // Newest binding wins.
  let mut i = table.length() - 1
  while i >= 0 {
    let b = table[i]
    if b.phase == phase && b.keystroke == stroke && (b.in_text || !editing) {
      if repeat && !b.allow_repeat {
        return Some(Held(owner_id~, binding_id=b.id, phase~))
      } else {
        return Some(Fired(owner_id~, binding_id=b.id, phase~))
      }
    }
    i -= 1
  }
  None
}

///|
/// Route `stroke` in full capture -> target claim -> bubble order:
/// 1. Capture phase: root surface table, then ancestors root-down along `focus_path`
/// 2. Target component key claim (`claim_target`)
/// 3. Bubble phase: focused node up along `focus_path`, then root surface table
pub fn KeymapDispatcher::dispatch(
  self : KeymapDispatcher,
  stroke : Keystroke,
  focus_path : Array[Int32],
  editing~ : Bool = false,
  repeat~ : Bool = false,
  platform~ : PlatformKind = MacOS,
  claim_target~ : (Int32, String, Bool) -> KeyClaimStatus = fn(_, _, _) {
    NotComponent
  },
  overlay_escape~ : () -> Bool = fn() { false },
) -> KeyDispatchOutcome {
  if self.dev_reload_guard && stroke.is_dev_reload(platform) {
    return Miss
  }
  // 1. Capture phase (root -> ancestors -> focused)
  match find_in_table(self.root, stroke, Capture, editing, repeat, 1) {
    Some(hit) => return hit
    None => ()
  }
  let mut ri = focus_path.length() - 1
  while ri >= 0 {
    let nid = focus_path[ri]
    if nid > 1 {
      match self.scoped.get(nid) {
        Some(tbl) =>
          match find_in_table(tbl, stroke, Capture, editing, repeat, nid) {
            Some(hit) => return hit
            None => ()
          }
        None => ()
      }
    }
    ri -= 1
  }

  // 2. Target / element semantic claim on focused node (only when no modifiers)
  let no_mods = stroke.modifiers == KeyModifiers::none()
  if no_mods && focus_path.length() > 0 {
    let target = focus_path[0]
    if claim_target(target, stroke.key.event_name(), repeat) == Claimed {
      return ClaimedByElement(node_id=target)
    }
  }

  // 3. Open overlay Escape dismissal before guest bubble keymaps
  if no_mods && stroke.key == Escape && overlay_escape() {
    return ConsumedByOverlay
  }

  // 4. Bubble phase (focused -> ancestors -> root)
  for nid in focus_path {
    if nid > 1 {
      match self.scoped.get(nid) {
        Some(tbl) =>
          match find_in_table(tbl, stroke, Bubble, editing, repeat, nid) {
            Some(hit) => return hit
            None => ()
          }
        None => ()
      }
    }
  }
  match find_in_table(self.root, stroke, Bubble, editing, repeat, 1) {
    Some(hit) => return hit
    None => ()
  }
  Miss
}
