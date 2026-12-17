///|
/// The host-neutral half of an `input_enabled` node: every host turns its
/// native events into calls on one `InputStream`, which keeps the pointer
/// state and emits the canonical `HostEvent::input(...)` sequence, so the
/// stream a node sees is the same on every platform:
///
/// - `Enter` comes before the first `Move` / `Down` over the node and
///   `Leave` after the last; duplicates are dropped.
/// - Hover `Move`s (no button held) outside the node's bounds are dropped
///   (they leave the node); drags report everywhere.
/// - A `Leave` during a drag waits for the `Up` / `Cancel`.
/// - `Down` / `Up` carry a click count; hosts without one get it from
///   the time and distance between presses.
/// - Wheels the node's `WheelCapture` does not take are refused (the host
///   lets them scroll the enclosing view); `Tab` and unnamed keys are
///   refused (focus navigation stays with the host).
/// - Losing focus ends a press.
pub struct InputStream {
  priv emit : (HostEvent) -> Unit
  priv mut wheel : WheelCapture
  priv mut pressed : Bool
  priv mut button : Int32
  priv mut inside : Bool
  priv mut leave_pending : Bool
  priv mut focused : Bool
  priv mut width : Double
  priv mut height : Double
  priv mut last_down_ms : Double
  priv mut last_down_x : Double
  priv mut last_down_y : Double
  priv mut clicks : Int32
}

///|
/// Presses closer than this (ms and points) count as one multi-click.
pub let input_multi_click_ms : Double = 500.0

///|
pub let input_multi_click_slop : Double = 5.0

///|
pub fn InputStream::new(emit : (HostEvent) -> Unit) -> InputStream {
  {
    emit,
    wheel: Horizontal,
    pressed: false,
    button: 0,
    inside: false,
    leave_pending: false,
    focused: false,
    width: -1.0,
    height: -1.0,
    last_down_ms: -1.0e9,
    last_down_x: 0.0,
    last_down_y: 0.0,
    clicks: 0,
  }
}

///|
/// Which wheels the node takes (prop `input_wheel`).
pub fn InputStream::set_wheel_capture(
  self : InputStream,
  wheel : WheelCapture,
) -> Unit {
  self.wheel = wheel
}

///|
pub fn InputStream::wheel_capture(self : InputStream) -> WheelCapture {
  self.wheel
}

///|
/// The node's size in its local points, for dropping hover moves outside
/// it (hosts that only deliver moves over the node can skip this).
pub fn InputStream::set_bounds(
  self : InputStream,
  width : Double,
  height : Double,
) -> Unit {
  self.width = width
  self.height = height
}

///|
/// A button is held (between `Down` and `Up` / `Cancel`).
pub fn InputStream::pressed(self : InputStream) -> Bool {
  self.pressed
}

///|
/// The pointer is over the node (between `Enter` and `Leave`).
pub fn InputStream::inside(self : InputStream) -> Bool {
  self.inside
}

///|
pub fn InputStream::focused(self : InputStream) -> Bool {
  self.focused
}

///|
fn InputStream::contains(self : InputStream, x : Double, y : Double) -> Bool {
  self.width < 0.0 ||
  (x >= 0.0 && y >= 0.0 && x < self.width && y < self.height)
}

///|
fn InputStream::send(
  self : InputStream,
  phase : PointerPhase,
  x : Double,
  y : Double,
  clicks : Int32,
  mods : InputModifiers,
  time_ms : Double,
) -> Unit {
  (self.emit)(
    HostEvent::input(
      Pointer({
        phase,
        x,
        y,
        button: self.button,
        pressed: self.pressed,
        clicks,
        mods,
        time_ms,
      }),
    ),
  )
}

///|
fn InputStream::enter(
  self : InputStream,
  x : Double,
  y : Double,
  mods : InputModifiers,
  time_ms : Double,
) -> Unit {
  self.leave_pending = false
  if !self.inside {
    self.inside = true
    self.send(Enter, x, y, 0, mods, time_ms)
  }
}

///|
fn InputStream::finish_press(
  self : InputStream,
  x : Double,
  y : Double,
  mods : InputModifiers,
  time_ms : Double,
) -> Unit {
  if self.inside && (self.leave_pending || !self.contains(x, y)) {
    self.inside = false
    self.send(Leave, x, y, 0, mods, time_ms)
  }
  self.leave_pending = false
}

///|
/// One native pointer event at node-local `(x, y)` (points, y down).
/// `button`: 0 primary, 1 secondary, 2 middle. `clicks`: the platform's
/// click count of a `Down` / `Up`, when it has one.
pub fn InputStream::pointer(
  self : InputStream,
  phase : PointerPhase,
  x : Double,
  y : Double,
  mods~ : InputModifiers = InputModifiers::none(),
  time_ms~ : Double = 0.0,
  button~ : Int32 = 0,
  clicks? : Int32,
) -> Unit {
  match phase {
    Enter =>
      if !self.pressed || self.contains(x, y) {
        self.enter(x, y, mods, time_ms)
      }
    Leave =>
      if self.pressed {
        self.leave_pending = self.inside
      } else if self.inside {
        self.inside = false
        self.send(Leave, x, y, 0, mods, time_ms)
      }
    Move =>
      if self.pressed {
        if self.contains(x, y) {
          self.leave_pending = false
        }
        self.send(Move, x, y, 0, mods, time_ms)
      } else if !self.contains(x, y) {
        if self.inside {
          self.inside = false
          self.send(Leave, x, y, 0, mods, time_ms)
        }
      } else {
        self.enter(x, y, mods, time_ms)
        self.send(Move, x, y, 0, mods, time_ms)
      }
    Down => {
      self.enter(x, y, mods, time_ms)
      let n = match clicks {
        Some(c) if c > 0 => c
        _ =>
          if button == self.button &&
            time_ms - self.last_down_ms <= input_multi_click_ms &&
            (x - self.last_down_x).abs() <= input_multi_click_slop &&
            (y - self.last_down_y).abs() <= input_multi_click_slop {
            self.clicks + 1
          } else {
            1
          }
      }
      self.clicks = n
      self.last_down_ms = time_ms
      self.last_down_x = x
      self.last_down_y = y
      self.button = button
      self.pressed = true
      self.send(Down, x, y, n, mods, time_ms)
    }
    Up => {
      let n = match clicks {
        Some(c) if c > 0 => c
        _ => self.clicks.max(1)
      }
      self.pressed = false
      self.send(Up, x, y, n, mods, time_ms)
      self.finish_press(x, y, mods, time_ms)
    }
    Cancel => {
      let was = self.pressed
      self.pressed = false
      self.send(Cancel, x, y, 0, mods, time_ms)
      if was {
        self.finish_press(x, y, mods, time_ms)
      }
    }
  }
}

///|
/// A scroll at node-local `(x, y)`; `dx` / `dy` in points, positive when
/// content should move right / down. Returns whether the node took it
/// (per its `WheelCapture`); a refused wheel should scroll the enclosing
/// view as usual.
pub fn InputStream::wheel(
  self : InputStream,
  x : Double,
  y : Double,
  dx : Double,
  dy : Double,
  precise~ : Bool = false,
  momentum~ : Bool = false,
  phase~ : ZoomPhase = Move,
  mods~ : InputModifiers = InputModifiers::none(),
  time_ms~ : Double = 0.0,
) -> Bool {
  if !self.wheel.captures(dx, dy, mods) {
    return false
  }
  (self.emit)(
    HostEvent::input(
      Wheel({ x, y, dx, dy, precise, momentum, phase, mods, time_ms, }),
    ),
  )
  true
}

///|
/// A pinch at node-local `(x, y)`: `delta` is the relative scale change
/// of this sample (`scale / previous_scale - 1` for hosts that report an
/// absolute scale).
pub fn InputStream::magnify(
  self : InputStream,
  x : Double,
  y : Double,
  delta : Double,
  phase~ : ZoomPhase = Move,
  time_ms~ : Double = 0.0,
) -> Unit {
  (self.emit)(HostEvent::input(Magnify({ x, y, delta, phase, time_ms, })))
}

///|
/// A key event while the node has focus; `key` is a DOM
/// `KeyboardEvent.key` name (see `KeyInput`). Returns whether the node
/// took it: `Tab` and unnamed keys stay with the host's focus handling.
pub fn InputStream::key(
  self : InputStream,
  key : String,
  down~ : Bool = true,
  repeat~ : Bool = false,
  mods~ : InputModifiers = InputModifiers::none(),
) -> Bool {
  if key == "" || key == "Tab" {
    return false
  }
  (self.emit)(
    HostEvent::input(Key({ key, down, repeat: down && repeat, mods, })),
  )
  true
}

///|
/// Keyboard focus moved to (`true`) or away from the node. Losing it ends
/// a press.
pub fn InputStream::focus(self : InputStream, focused : Bool) -> Unit {
  if focused == self.focused {
    return
  }
  self.focused = focused
  if !focused {
    self.pressed = false
    self.leave_pending = false
  }
  (self.emit)(HostEvent::input(Focus(focused)))
}

///|
/// Keys whose default action scrolls or zooms the enclosing view; a host
/// suppresses that default when the node took the key (without the
/// primary modifier, so shortcuts keep working).
pub fn input_key_moves_view(key : StringView, mods : InputModifiers) -> Bool {
  if mods.primary() {
    return false
  }
  match key {
    "ArrowLeft"
    | "ArrowRight"
    | "ArrowUp"
    | "ArrowDown"
    | "PageUp"
    | "PageDown"
    | "Home"
    | "End"
    | " "
    | "+"
    | "-"
    | "=" => true
    _ => false
  }
}
