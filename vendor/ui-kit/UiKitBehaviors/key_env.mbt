///|
/// Cross-platform keyboard shortcut parsing & matching (`KeyEnv`, `KeyStroke`, `KeyWhen`):
/// resolves `mod` to `Meta` (Cmd) on Apple and `Ctrl` elsewhere, mirrors `ArrowLeft`/`ArrowRight`
/// when `directed = true` under RTL, and gates editing contexts via `KeyWhen`.

///|
#derive(Eq, Debug)
pub(all) enum KeyWhen {
  Auto
  Always
  NotEditing
}

///|
#derive(Eq, Debug)
pub(all) struct KeyEnv {
  apple : Bool
  rtl : Bool
}

///|
pub fn KeyEnv::new(apple~ : Bool = false, rtl~ : Bool = false) -> KeyEnv {
  { apple, rtl, }
}

///|
#derive(Eq, Debug)
pub(all) struct KeyEvent {
  key : String
  ctrl : Bool
  alt : Bool
  shift : Bool
  meta : Bool
  repeat : Bool
  editing : Bool
}

///|
pub fn KeyEvent::new(
  key : String,
  ctrl~ : Bool = false,
  alt~ : Bool = false,
  shift~ : Bool = false,
  meta~ : Bool = false,
  repeat~ : Bool = false,
  editing~ : Bool = false,
) -> KeyEvent {
  { key, ctrl, alt, shift, meta, repeat, editing, }
}

///|
#derive(Eq, Debug)
pub(all) struct KeyStroke {
  key : String
  ctrl : Bool
  alt : Bool
  shift : Bool
  meta : Bool
}

///|
fn normalize_key_name(raw : String) -> String {
  match raw.to_lower() {
    "esc" | "escape" => "Escape"
    "enter" | "return" => "Enter"
    "space" | " " => " "
    "tab" => "Tab"
    "backspace" => "Backspace"
    "delete" | "del" => "Delete"
    "left" | "arrowleft" => "ArrowLeft"
    "right" | "arrowright" => "ArrowRight"
    "up" | "arrowup" => "ArrowUp"
    "down" | "arrowdown" => "ArrowDown"
    "home" => "Home"
    "end" => "End"
    "pageup" => "PageUp"
    "pagedown" => "PageDown"
    other => other
  }
}

///|
/// Parse a shortcut string such as `"mod+k"`, `"shift+tab"`, `"escape"`, `"arrowright"`.
pub fn KeyStroke::parse(spec : String, apple~ : Bool = false) -> KeyStroke {
  let mut ctrl = false
  let mut alt = false
  let mut shift = false
  let mut meta = false
  let mut key = ""
  for raw_part in spec.split("+") {
    let part = raw_part.trim().to_owned()
    if part.is_empty() {
      continue
    }
    match part.to_lower() {
      "mod" => if apple { meta = true } else { ctrl = true }
      "ctrl" | "control" => ctrl = true
      "alt" | "opt" | "option" => alt = true
      "shift" => shift = true
      "meta" | "cmd" | "command" => meta = true
      _ => key = normalize_key_name(part)
    }
  }
  { key, ctrl, alt, shift, meta, }
}

///|
pub fn KeyStroke::has_modifier(self : KeyStroke) -> Bool {
  self.ctrl || self.alt || self.meta
}

///|
pub fn KeyStroke::matches(
  self : KeyStroke,
  ev : KeyEvent,
  env : KeyEnv,
  when_~ : KeyWhen = Auto,
  directed~ : Bool = false,
  allow_repeat~ : Bool = false,
) -> Bool {
  if ev.repeat && !allow_repeat {
    return false
  }
  match when_ {
    Always => ()
    NotEditing => if ev.editing { return false }
    Auto =>
      if ev.editing && !self.has_modifier() && self.key != "Escape" {
        return false
      }
  }
  let target_key = if directed && env.rtl {
    match self.key {
      "ArrowLeft" => "ArrowRight"
      "ArrowRight" => "ArrowLeft"
      other => other
    }
  } else {
    self.key
  }
  let ev_key = normalize_key_name(ev.key)
  ev_key == target_key &&
  ev.ctrl == self.ctrl &&
  ev.alt == self.alt &&
  ev.shift == self.shift &&
  ev.meta == self.meta
}
