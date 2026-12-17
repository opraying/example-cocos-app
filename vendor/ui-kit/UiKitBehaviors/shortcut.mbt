///|
/// Cross-platform keyboard shortcut and multi-stroke chord formatting
/// (`ShortcutMods`, `platform_mods`, `format_shortcut`, `format_chord`).
/// Maps Cmd (`meta`) to `Ctrl` on non-Apple platforms (unless `ctrl` is already
/// active) and formats modifiers in Apple (`⌃⌥⇧⌘`) or Win/Linux (`Ctrl+Alt+Shift+Win`) HIG order.

///|
#derive(Eq, Hash, Debug)
pub(all) struct ShortcutMods {
  ctrl : Bool
  alt : Bool
  shift : Bool
  meta : Bool
}

///|
pub fn ShortcutMods::new(
  ctrl~ : Bool = false,
  alt~ : Bool = false,
  shift~ : Bool = false,
  meta~ : Bool = false,
) -> ShortcutMods {
  { ctrl, alt, shift, meta, }
}

///|
/// Normalize `mods` for target platform: on non-Apple platforms, Cmd (`meta`)
/// maps to `ctrl` when `ctrl` is not simultaneously set.
pub fn platform_mods(
  mods : ShortcutMods,
  apple~ : Bool = false,
) -> ShortcutMods {
  if !apple && mods.meta && !mods.ctrl {
    { ctrl: true, alt: mods.alt, shift: mods.shift, meta: false, }
  } else {
    mods
  }
}

///|
fn format_key_cap(raw : String, apple : Bool) -> String {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return ""
  }
  let lower = trimmed.to_lower()
  match lower {
    "esc" | "escape" => if apple { "⎋" } else { "Esc" }
    "enter" | "return" => if apple { "↩" } else { "Enter" }
    "tab" => if apple { "⇥" } else { "Tab" }
    "backspace" => if apple { "⌫" } else { "Backspace" }
    "del" | "delete" => if apple { "⌦" } else { "Delete" }
    "space" | "spacebar" => "Space"
    "arrowleft" | "left" => if apple { "←" } else { "Left" }
    "arrowright" | "right" => if apple { "→" } else { "Right" }
    "arrowup" | "up" => if apple { "↑" } else { "Up" }
    "arrowdown" | "down" => if apple { "↓" } else { "Down" }
    "home" => "Home"
    "end" => "End"
    "pageup" => if apple { "⇞" } else { "PageUp" }
    "pagedown" => if apple { "⇟" } else { "PageDown" }
    _ =>
      if trimmed.length() == 1 {
        trimmed.to_upper()
      } else {
        // Preserve multi-char function/unknown keys without dropping them.
        trimmed
      }
  }
}

///|
/// Format a single shortcut combination for Apple (`⌃⌥⇧⌘K`) or Win/Linux (`Ctrl+Alt+Shift+Win+K`).
pub fn format_shortcut(
  mods : ShortcutMods,
  key : String,
  apple~ : Bool = false,
) -> String {
  let m = platform_mods(mods, apple~)
  let cap = format_key_cap(key, apple)
  if apple {
    let sb = StringBuilder()
    if m.ctrl {
      sb.write_string("⌃")
    }
    if m.alt {
      sb.write_string("⌥")
    }
    if m.shift {
      sb.write_string("⇧")
    }
    if m.meta {
      sb.write_string("⌘")
    }
    sb.write_string(cap)
    sb.to_string()
  } else {
    let parts : Array[String] = []
    if m.ctrl {
      parts.push("Ctrl")
    }
    if m.alt {
      parts.push("Alt")
    }
    if m.shift {
      parts.push("Shift")
    }
    if m.meta {
      parts.push("Win")
    }
    if !cap.is_empty() {
      parts.push(cap)
    }
    parts.join("+")
  }
}

///|
/// Format a sequence of keystrokes as a chord string (e.g. `"⌘K ⌘B"` or `"Ctrl+K Ctrl+B"`).
pub fn format_chord(
  steps : Array[(ShortcutMods, String)],
  apple~ : Bool = false,
) -> String {
  let out : Array[String] = []
  for step in steps {
    let (mods, key) = step
    let s = format_shortcut(mods, key, apple~)
    if !s.is_empty() {
      out.push(s)
    }
  }
  out.join(" ")
}
