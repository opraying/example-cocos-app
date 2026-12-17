///|
/// Unified low-level input for interactive leaves (`input_enabled` nodes):
/// pointer, wheel, magnify and key events with modifiers, click counts and
/// device timestamps, emitted as one `HostEvent::input(...)` stream
/// (`Custom("input_event", ...)`). Widgets that do their own gesture
/// recognition (charts, canvases, editors) consume this instead of the
/// separate press / pan / zoom / pointer-move events.

///|
/// Event name the reconciler dispatches `InputEvent`s under.
pub const INPUT_EVENT_NAME : String = "input_event"

///|
/// Modifier keys held while an input event happened.
#derive(Eq, Debug, Default)
pub(all) struct InputModifiers {
  shift : Bool
  control : Bool
  alt : Bool
  meta : Bool
}

///|
pub fn InputModifiers::none() -> InputModifiers {
  { shift: false, control: false, alt: false, meta: false, }
}

///|
/// The platform's primary shortcut modifier is held (Command on Apple
/// platforms, Control elsewhere; either counts).
pub fn InputModifiers::primary(self : InputModifiers) -> Bool {
  self.meta || self.control
}

///|
pub fn InputModifiers::any(self : InputModifiers) -> Bool {
  self.shift || self.control || self.alt || self.meta
}

///|
pub fn InputModifiers::to_bits(self : InputModifiers) -> Int32 {
  (if self.shift { 1 } else { 0 }) |
  (if self.control { 2 } else { 0 }) |
  (if self.alt { 4 } else { 0 }) |
  (if self.meta { 8 } else { 0 })
}

///|
pub fn InputModifiers::from_bits(bits : Int32) -> InputModifiers {
  {
    shift: (bits & 1) != 0,
    control: (bits & 2) != 0,
    alt: (bits & 4) != 0,
    meta: (bits & 8) != 0,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum PointerPhase {
  Down
  Move
  Up
  Enter
  Leave
  Cancel
}

///|
pub fn PointerPhase::to_token(self : PointerPhase) -> String {
  match self {
    Down => "down"
    Move => "move"
    Up => "up"
    Enter => "enter"
    Leave => "leave"
    Cancel => "cancel"
  }
}

///|
pub fn PointerPhase::from_token(token : StringView) -> PointerPhase? {
  match token {
    "down" => Some(Down)
    "move" => Some(Move)
    "up" => Some(Up)
    "enter" => Some(Enter)
    "leave" => Some(Leave)
    "cancel" => Some(Cancel)
    _ => None
  }
}

///|
/// One pointer sample in the node's local coordinates (y down).
/// `button`: 0 primary, 1 secondary, 2 middle. `pressed`: a button is held
/// (true for `Down` and drags, false for hover moves). `clicks`: click
/// count of a `Down` / `Up` (2 for a double click).
#derive(Eq, Debug)
pub(all) struct PointerInput {
  phase : PointerPhase
  x : Double
  y : Double
  button : Int32
  pressed : Bool
  clicks : Int32
  mods : InputModifiers
  time_ms : Double
}

///|
/// Scroll wheel or two-finger trackpad scroll. `dx` / `dy` are in points
/// (line-based wheels are scaled to points), positive when content should
/// move right / down. `precise`: trackpad or Magic Mouse; `momentum`: the
/// inertial tail after the fingers lifted.
#derive(Eq, Debug)
pub(all) struct WheelInput {
  x : Double
  y : Double
  dx : Double
  dy : Double
  precise : Bool
  momentum : Bool
  phase : ZoomPhase
  mods : InputModifiers
  time_ms : Double
}

///|
/// Trackpad pinch: `delta` is the relative scale change of this sample.
#derive(Eq, Debug)
pub(all) struct MagnifyInput {
  x : Double
  y : Double
  delta : Double
  phase : ZoomPhase
  time_ms : Double
}

///|
/// Key press or release while the node has keyboard focus. `key` uses
/// DOM `KeyboardEvent.key` names: `ArrowLeft`, `ArrowRight`, `ArrowUp`,
/// `ArrowDown`, `Escape`, `Enter`, `Backspace`, `Delete`, `Tab`, `Home`,
/// `End`, `PageUp`, `PageDown`, `" "`, or the typed character (`"+"`,
/// `"a"`) without modifiers applied.
#derive(Eq, Debug)
pub(all) struct KeyInput {
  key : String
  down : Bool
  repeat : Bool
  mods : InputModifiers
}

///|
#derive(Eq, Debug)
pub(all) enum InputEvent {
  Pointer(PointerInput)
  Wheel(WheelInput)
  Magnify(MagnifyInput)
  Key(KeyInput)
  Focus(Bool)
}

///|
fn input_bool(b : Bool) -> String {
  if b {
    "1"
  } else {
    "0"
  }
}

///|
pub fn InputEvent::encode(self : InputEvent) -> String {
  match self {
    Pointer(p) =>
      "p,\{p.phase.to_token()},\{p.x},\{p.y},\{p.button},\{input_bool(p.pressed)},\{p.clicks},\{p.mods.to_bits()},\{p.time_ms}"
    Wheel(w) =>
      "w,\{w.x},\{w.y},\{w.dx},\{w.dy},\{input_bool(w.precise)},\{input_bool(w.momentum)},\{w.phase.to_token()},\{w.mods.to_bits()},\{w.time_ms}"
    Magnify(m) =>
      "m,\{m.x},\{m.y},\{m.delta},\{m.phase.to_token()},\{m.time_ms}"
    // The key goes last: it may itself be ",".
    Key(k) =>
      "k,\{input_bool(k.down)},\{input_bool(k.repeat)},\{k.mods.to_bits()},\{k.key}"
    Focus(f) => "f,\{input_bool(f)}"
  }
}

///|
pub fn InputEvent::decode(raw : StringView) -> InputEvent? {
  let parts : Array[StringView] = []
  for part in raw.split(",") {
    parts.push(part)
  }
  guard parts.length() >= 2 else { return None }
  let num = fn(i : Int32) -> Double? {
    if i < parts.length() {
      parse_double_wire(parts[i])
    } else {
      None
    }
  }
  let int = fn(i : Int32) -> Int32? {
    match num(i) {
      Some(v) => Some(v.to_int())
      None => None
    }
  }
  let flag = fn(i : Int32) { i < parts.length() && parts[i] == "1" }
  match parts[0] {
    "p" => {
      guard parts.length() == 9 else { return None }
      guard PointerPhase::from_token(parts[1]) is Some(phase) else {
        return None
      }
      guard (num(2), num(3), int(4), int(6), int(7), num(8))
        is (Some(x), Some(y), Some(button), Some(clicks), Some(mods), Some(t)) else {
        return None
      }
      Some(
        Pointer({
          phase,
          x,
          y,
          button,
          pressed: flag(5),
          clicks,
          mods: InputModifiers::from_bits(mods),
          time_ms: t,
        }),
      )
    }
    "w" => {
      guard parts.length() == 10 else { return None }
      guard ZoomPhase::from_token(parts[7].to_owned()) is Some(phase) else {
        return None
      }
      guard (num(1), num(2), num(3), num(4), int(8), num(9))
        is (Some(x), Some(y), Some(dx), Some(dy), Some(mods), Some(t)) else {
        return None
      }
      Some(
        Wheel({
          x,
          y,
          dx,
          dy,
          precise: flag(5),
          momentum: flag(6),
          phase,
          mods: InputModifiers::from_bits(mods),
          time_ms: t,
        }),
      )
    }
    "m" => {
      guard parts.length() == 6 else { return None }
      guard ZoomPhase::from_token(parts[4].to_owned()) is Some(phase) else {
        return None
      }
      guard (num(1), num(2), num(3), num(5))
        is (Some(x), Some(y), Some(delta), Some(t)) else {
        return None
      }
      Some(Magnify({ x, y, delta, phase, time_ms: t, }))
    }
    "k" => {
      guard parts.length() >= 5 else { return None }
      guard int(3) is Some(mods) else { return None }
      // Re-join the key (",").
      let key = StringBuilder()
      for i in 4..<parts.length() {
        if i > 4 {
          key.write_char(',')
        }
        key.write_string(parts[i].to_owned())
      }
      Some(
        Key({
          key: key.to_string(),
          down: flag(1),
          repeat: flag(2),
          mods: InputModifiers::from_bits(mods),
        }),
      )
    }
    "f" => Some(Focus(flag(1)))
    _ => None
  }
}

///|
/// Wrap `ev` as the canonical `Custom("input_event", ...)` host event.
pub fn HostEvent::input(ev : InputEvent) -> HostEvent {
  Custom(INPUT_EVENT_NAME, [Str(ev.encode())])
}

///|
/// The typed input event when `self` is one.
pub fn HostEvent::as_input(self : HostEvent) -> InputEvent? {
  match self {
    Custom(name, args) if name == INPUT_EVENT_NAME =>
      match args.get(0) {
        Some(Str(raw)) => InputEvent::decode(raw)
        _ => None
      }
    _ => None
  }
}

///|
/// Which wheel events an `input_enabled` node takes from the scroll view
/// it sits in (prop `input_wheel`). `Horizontal` (the default) keeps
/// vertical page scrolling working over a chart while horizontal swipes
/// and modified wheels go to the node.
#derive(Eq, Debug)
pub(all) enum WheelCapture {
  /// Never: every wheel event scrolls the enclosing view.
  Off
  /// Only with a modifier held (Shift, Control, Option, Command).
  Modified
  /// Modified, or mostly horizontal.
  Horizontal
  /// Every wheel event.
  All
}

///|
pub fn WheelCapture::from_token(token : StringView) -> WheelCapture? {
  match token {
    "off" | "none" => Some(Off)
    "modified" => Some(Modified)
    "horizontal" => Some(Horizontal)
    "all" => Some(All)
    _ => None
  }
}

///|
pub fn WheelCapture::to_token(self : WheelCapture) -> String {
  match self {
    Off => "off"
    Modified => "modified"
    Horizontal => "horizontal"
    All => "all"
  }
}

///|
/// Whether a wheel sample with deltas `(dx, dy)` and `mods` is captured.
pub fn WheelCapture::captures(
  self : WheelCapture,
  dx : Double,
  dy : Double,
  mods : InputModifiers,
) -> Bool {
  match self {
    Off => false
    Modified => mods.any()
    Horizontal => mods.any() || dx.abs() > dy.abs()
    All => true
  }
}
