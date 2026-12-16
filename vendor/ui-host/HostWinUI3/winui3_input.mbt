///|
/// `input_enabled` nodes: XAML routed pointer, wheel, key and focus events
/// (`winui3_input.c`) feed one `@UiHostCore.InputStream`, which emits the
/// same `HostEvent::input(...)` sequence as the other hosts. A press
/// captures the pointer and focuses the element; wheels the node refuses
/// (`input_wheel`) stay unhandled and scroll the enclosing `ScrollViewer`;
/// precision-touchpad pinches arrive as Ctrl + wheel, as in browsers.

///|
extern "C" fn c_subscribe_input(
  elem : UInt64,
  add_slot : Int32,
  cb_id : Int32,
  kind : Int32,
) -> Int64 = "uin_winui3_subscribe_input"

///|
extern "C" fn c_unsubscribe_input(
  elem : UInt64,
  remove_slot : Int32,
  token : Int64,
) -> Unit = "uin_winui3_unsubscribe_input"

///|
extern "C" fn c_capture_input_pointer(elem : UInt64) -> Int32 = "uin_winui3_capture_input_pointer"

///|
extern "C" fn c_input_set_handled() -> Unit = "uin_winui3_input_set_handled"

///|
extern "C" fn c_input_x() -> Double = "uin_winui3_input_x"

///|
extern "C" fn c_input_y() -> Double = "uin_winui3_input_y"

///|
extern "C" fn c_input_time_ms() -> Double = "uin_winui3_input_time_ms"

///|
extern "C" fn c_input_mods() -> Int32 = "uin_winui3_input_mods"

///|
extern "C" fn c_input_buttons() -> Int32 = "uin_winui3_input_buttons"

///|
extern "C" fn c_input_wheel() -> Int32 = "uin_winui3_input_wheel"

///|
extern "C" fn c_input_hwheel() -> Int32 = "uin_winui3_input_hwheel"

///|
extern "C" fn c_key_vk() -> Int32 = "uin_winui3_key_vk"

///|
extern "C" fn c_key_char() -> Int32 = "uin_winui3_key_char"

///|
extern "C" fn c_key_repeat() -> Int32 = "uin_winui3_key_repeat"

///|
/// `IUIElement` `add_*` event slots (WinMD order; `remove_*` is the next
/// slot).
const WINUI3_ADD_KEY_UP : Int32 = 130

///|
const WINUI3_ADD_KEY_DOWN : Int32 = 132

///|
const WINUI3_ADD_GOT_FOCUS : Int32 = 134

///|
const WINUI3_ADD_LOST_FOCUS : Int32 = 136

///|
const WINUI3_ADD_POINTER_PRESSED : Int32 = 152

///|
const WINUI3_ADD_POINTER_MOVED : Int32 = 154

///|
const WINUI3_ADD_POINTER_RELEASED : Int32 = 156

///|
const WINUI3_ADD_POINTER_ENTERED : Int32 = 158

///|
const WINUI3_ADD_POINTER_EXITED : Int32 = 160

///|
const WINUI3_ADD_POINTER_CAPTURE_LOST : Int32 = 162

///|
const WINUI3_ADD_POINTER_CANCELED : Int32 = 164

///|
const WINUI3_ADD_POINTER_WHEEL_CHANGED : Int32 = 166

///|
/// Wheel notch (`WHEEL_DELTA` = 120) in points.
const WINUI3_WHEEL_NOTCH : Double = 48.0

///|
/// One node's input stream and its event registrations.
priv struct WinUI3Input {
  stream : @UiHostCore.InputStream
  mut enabled : Bool
  regs : Array[(UInt64, Int32, Int64)] // (element, remove slot, token)
  cb_ids : Array[Int32]
}

///|
/// `winui3_input.c` modifier bits (shift 1, control 2, alt 4, meta 8).
fn winui3_input_mods(bits : Int32) -> @UiHostCore.InputModifiers {
  {
    shift: (bits & 1) != 0,
    control: (bits & 2) != 0,
    alt: (bits & 4) != 0,
    meta: (bits & 8) != 0,
  }
}

///|
/// Pressed button (0 primary, 1 secondary, 2 middle) from the
/// `winui3_input.c` button bits (left 1, right 2, middle 4).
fn winui3_input_button(bits : Int32) -> Int32 {
  if (bits & 1) != 0 {
    0
  } else if (bits & 2) != 0 {
    1
  } else if (bits & 4) != 0 {
    2
  } else {
    0
  }
}

///|
/// DOM key name for a `VirtualKey` and the character it types (`0` =
/// none); `""` for keys without one.
fn winui3_key_name(vk : Int32, ch : Int32) -> String {
  match vk {
    0x08 => "Backspace"
    0x09 => "Tab"
    0x0D => "Enter"
    0x1B => "Escape"
    0x20 => " "
    0x21 => "PageUp"
    0x22 => "PageDown"
    0x23 => "End"
    0x24 => "Home"
    0x25 => "ArrowLeft"
    0x26 => "ArrowUp"
    0x27 => "ArrowRight"
    0x28 => "ArrowDown"
    0x2E => "Delete"
    0x10 => "Shift"
    0x11 => "Control"
    0x12 => "Alt"
    0x5B | 0x5C => "Meta"
    _ if vk >= 0x70 && vk <= 0x7B => "F\{vk - 0x6F}"
    _ =>
      if ch > 0 {
        match ch.to_char() {
          Some(c) => c.to_string()
          None => ""
        }
      } else {
        ""
      }
  }
}

///|
/// Wheel deltas in points (positive moves content right / down) from a
/// `MouseWheelDelta` (positive = away from the user / tilt right).
fn winui3_wheel_deltas(delta : Int32, horizontal : Bool) -> (Double, Double) {
  let pts = delta.to_double() / 120.0 * WINUI3_WHEEL_NOTCH
  if horizontal {
    (-pts, 0.0)
  } else {
    (0.0, pts)
  }
}

///|
fn WinUI3Surface::input_of(self : WinUI3Surface, id : Int32) -> WinUI3Input {
  match self.inputs.get(id) {
    Some(inp) => inp
    None => {
      let inp : WinUI3Input = {
        stream: @UiHostCore.InputStream::new(fn(ev) { self.emit_event(id, ev) }),
        enabled: false,
        regs: [],
        cb_ids: [],
      }
      self.inputs[id] = inp
      inp
    }
  }
}

///|
fn WinUI3Surface::input_unbind(self : WinUI3Surface, inp : WinUI3Input) -> Unit {
  for reg in inp.regs {
    c_unsubscribe_input(reg.0, reg.1, reg.2)
  }
  inp.regs.clear()
  for cb_id in inp.cb_ids {
    event_callbacks.remove(cb_id)
  }
  inp.cb_ids.clear()
  ignore(self)
}

///|
fn WinUI3Surface::input_teardown(self : WinUI3Surface, id : Int32) -> Unit {
  match self.inputs.get(id) {
    Some(inp) => {
      self.input_unbind(inp)
      self.inputs.remove(id)
    }
    None => ()
  }
}

///|
fn WinUI3Surface::set_input_wheel(
  self : WinUI3Surface,
  id : Int32,
  raw : String,
) -> Unit {
  self.input_of(id).stream.set_wheel_capture(
    @UiHostCore.WheelCapture::from_token(raw).unwrap_or(Horizontal),
  )
}

///|
fn WinUI3Surface::set_input_enabled(
  self : WinUI3Surface,
  id : Int32,
  enabled : Bool,
) -> Unit {
  let inp = self.input_of(id)
  if inp.enabled == enabled {
    return
  }
  inp.enabled = enabled
  self.input_unbind(inp)
  if !enabled {
    return
  }
  guard self.nodes.get(id) is Some(node) else { return }
  let elem = node.outer
  let raw = elem.as_com().raw()
  let stream = inp.stream
  // Hit testing needs a fill (panels without one let pointers through);
  // focus needs a tab stop.
  match node.widget {
    WNative(native) =>
      match
        (Some(@Microsoft_UI_Xaml_Controls.IPanel::query(native)) catch {
          _ => None
        }) {
        Some(panel) =>
          match self.make_brush(b'\x00', b'\x00', b'\x00', b'\x00') {
            Some(br) => panel.set_background(br) catch { _ => () }
            None => ()
          }
        None => ()
      }
    _ => ()
  }
  elem.set_is_tab_stop(true) catch {
    _ => ()
  }
  let sub = fn(slot : Int32, kind : Int32, cb : () -> Unit) {
    let cb_id = register_event_cb(cb)
    inp.cb_ids.push(cb_id)
    let token = c_subscribe_input(raw, slot, cb_id, kind)
    if token != 0L {
      inp.regs.push((raw, slot + 1, token))
    }
  }
  let sample = fn() {
    match self.nodes.get(id) {
      Some(n) => stream.set_bounds(n.frame_w, n.frame_h)
      None => ()
    }
    (
      c_input_x(),
      c_input_y(),
      winui3_input_mods(c_input_mods()),
      c_input_time_ms(),
    )
  }
  sub(WINUI3_ADD_POINTER_PRESSED, 1, fn() {
    let (x, y, mods, t) = sample()
    ignore(c_capture_input_pointer(raw))
    ignore(elem.focus(@Microsoft_UI_Xaml.FocusState::Pointer)) catch {
      _ => ()
    }
    stream.pointer(
      Down,
      x,
      y,
      mods~,
      time_ms=t,
      button=winui3_input_button(c_input_buttons()),
    )
    c_input_set_handled()
  })
  sub(WINUI3_ADD_POINTER_MOVED, 1, fn() {
    let (x, y, mods, t) = sample()
    stream.pointer(Move, x, y, mods~, time_ms=t)
    if stream.pressed() {
      c_input_set_handled()
    }
  })
  sub(WINUI3_ADD_POINTER_RELEASED, 1, fn() {
    let (x, y, mods, t) = sample()
    if stream.pressed() {
      stream.pointer(Up, x, y, mods~, time_ms=t)
      elem.release_pointer_captures() catch {
        _ => ()
      }
      c_input_set_handled()
    }
  })
  sub(WINUI3_ADD_POINTER_ENTERED, 1, fn() {
    let (x, y, mods, t) = sample()
    stream.pointer(Enter, x, y, mods~, time_ms=t)
  })
  sub(WINUI3_ADD_POINTER_EXITED, 1, fn() {
    let (x, y, mods, t) = sample()
    stream.pointer(Leave, x, y, mods~, time_ms=t)
  })
  let cancel = fn() {
    let (x, y, mods, t) = sample()
    if stream.pressed() {
      stream.pointer(Cancel, x, y, mods~, time_ms=t)
    }
  }
  sub(WINUI3_ADD_POINTER_CAPTURE_LOST, 1, cancel)
  sub(WINUI3_ADD_POINTER_CANCELED, 1, cancel)
  sub(WINUI3_ADD_POINTER_WHEEL_CHANGED, 1, fn() {
    let (x, y, mods, t) = sample()
    let delta = c_input_wheel()
    let (dx, dy) = winui3_wheel_deltas(delta, c_input_hwheel() != 0)
    if stream.wheel(x, y, dx, dy, precise=delta % 120 != 0, mods~, time_ms=t) {
      c_input_set_handled()
    }
  })
  let key = fn(down : Bool) {
    let mods = winui3_input_mods(c_input_mods())
    let name = winui3_key_name(c_key_vk(), c_key_char())
    let taken = stream.key(
      name,
      down~,
      repeat=down && c_key_repeat() != 0,
      mods~,
    )
    if taken && @UiHostCore.input_key_moves_view(name, mods) {
      c_input_set_handled()
    }
  }
  sub(WINUI3_ADD_KEY_DOWN, 2, fn() { key(true) })
  sub(WINUI3_ADD_KEY_UP, 2, fn() { key(false) })
  sub(WINUI3_ADD_GOT_FOCUS, 3, fn() { stream.focus(true) })
  sub(WINUI3_ADD_LOST_FOCUS, 3, fn() { stream.focus(false) })
}
