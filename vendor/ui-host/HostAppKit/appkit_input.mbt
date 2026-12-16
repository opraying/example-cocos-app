///|
/// `input_enabled` nodes: one `HostEvent::input(...)` stream of pointer
/// (down / drag / up / hover move / enter / leave), wheel, magnify, key and
/// focus events with modifiers and click counts. The view takes keyboard
/// focus on mouse-down, gets mouse moves from its own tracking area, and
/// takes wheel events from the enclosing scroll view per `input_wheel`.
priv struct ViewInputState {
  /// Pointer state and the canonical event sequence (shared by every host).
  stream : @UiHostCore.InputStream
  mut tracking : @Objc2Runtime.Subscription
  /// Pointer inside per synthetic moves (`send_mouse_testid`).
  mut synthetic_inside : Bool
  weak_view : @Objc2Runtime.WeakRef[@AppKit.NSView]
}

///|
let view_input_handlers : Map[Int64, ViewInputState] = Map([])

///|
fn view_input_state(view : @AppKit.NSView) -> ViewInputState? {
  if view_input_handlers.is_empty() {
    return None
  }
  view_input_handlers.get(view.as_object().raw_ptr().addr())
}

///|
fn input_mods_of(ev : @AppKit.NSEvent) -> @UiHostCore.InputModifiers {
  let f = ev.modifier_flags()
  {
    shift: f.contains(@AppKit.NSEventModifierFlags::shift()),
    control: f.contains(@AppKit.NSEventModifierFlags::control()),
    alt: f.contains(@AppKit.NSEventModifierFlags::option()),
    meta: f.contains(@AppKit.NSEventModifierFlags::command()),
  }
}

///|
fn input_emit_pointer(
  st : ViewInputState,
  view : @AppKit.NSView,
  ev : @AppKit.NSEvent,
  phase : @UiHostCore.PointerPhase,
) -> Unit {
  let pt = input_event_point(view, ev)
  // The window also hands mouse moves to the first responder wherever the
  // pointer is; the stream drops hover moves outside the bounds.
  let b = view.bounds()
  st.stream.set_bounds(b.size.width, b.size.height)
  let clicks = match phase {
    Down | Up => Some(ev.click_count().to_int())
    _ => None
  }
  st.stream.pointer(
    phase,
    pt.x,
    pt.y,
    mods=input_mods_of(ev),
    time_ms=ev.timestamp() * 1000.0,
    clicks?,
  )
}

///|
/// Enable (`Some(emit)`) or disable the input stream for `view`.
fn set_view_input_handler(
  view : @AppKit.NSView,
  emit : ((@UiHostCore.HostEvent) -> Unit)?,
) -> Unit {
  let key = view.as_object().raw_ptr().addr()
  match view_input_handlers.get(key) {
    Some(prev) => {
      prev.tracking.cancel()
      view_input_handlers.remove(key)
    }
    None => ()
  }
  guard emit is Some(cb) else { return }
  ensure_callback_container_class(view)
  let st : ViewInputState = {
    stream: @UiHostCore.InputStream::new(cb),
    tracking: @Objc2Runtime.Subscription::empty(),
    synthetic_inside: false,
    weak_view: @Objc2Runtime.WeakRef::new(view),
  }
  st.tracking = view.on_mouse_tracking(
    on_moved=fn(ev) {
      guard st.weak_view.get() is Some(v) else { return }
      // The window also hands mouse moves to the first responder wherever
      // the pointer is; only moves over the view are hovers.
      if !st.stream.pressed() && input_event_inside(v, ev) {
        input_emit_pointer(st, v, ev, Move)
      }
    },
    on_entered=fn(ev) {
      guard st.weak_view.get() is Some(v) else { return }
      input_emit_pointer(st, v, ev, Enter)
    },
    on_exited=fn(ev) {
      guard st.weak_view.get() is Some(v) else { return }
      input_emit_pointer(st, v, ev, Leave)
    },
    occlusion_guard=false,
  )
  view_input_handlers[key] = st
}

///|
fn set_view_input_wheel(
  view : @AppKit.NSView,
  wheel : @UiHostCore.WheelCapture,
) -> Unit {
  match view_input_state(view) {
    Some(st) => st.stream.set_wheel_capture(wheel)
    None => ()
  }
}

///|
/// Mouse down (0) / dragged (1) / up (2) on an input view. Never consumes:
/// the press / pan machinery of the view still runs.
fn dispatch_view_input_mouse(
  view : @AppKit.NSView,
  ev : @AppKit.NSEvent,
  phase : Int32,
) -> Unit {
  guard view_input_state(view) is Some(st) else { return }
  match phase {
    0 => {
      // Keys go to the chart the user clicked.
      match view.window() {
        Some(win) =>
          ignore(win.make_first_responder(Some(view.as_nsresponder())))
        None => ()
      }
      input_emit_pointer(st, view, ev, Down)
    }
    1 => input_emit_pointer(st, view, ev, Move)
    _ => input_emit_pointer(st, view, ev, Up)
  }
}

///|
fn input_wheel_phase(ev : @AppKit.NSEvent) -> (@UiHostCore.ZoomPhase, Bool) {
  let mom = ev.momentum_phase()
  if !mom.is_empty() {
    let phase : @UiHostCore.ZoomPhase = if mom.contains(
        @AppKit.NSEventPhase::ended(),
      ) ||
      mom.contains(@AppKit.NSEventPhase::cancelled()) {
      End
    } else {
      Move
    }
    (phase, true)
  } else {
    (nsevent_zoom_phase(ev), false)
  }
}

///|
/// Returns `true` when the wheel event was taken by the input view.
fn dispatch_view_input_wheel(
  view : @AppKit.NSView,
  ev : @AppKit.NSEvent,
) -> Bool {
  guard view_input_state(view) is Some(st) else { return false }
  let precise = ev.has_precise_scrolling_deltas()
  // Line-based wheels report lines; scale to points.
  let scale = if precise { 1.0 } else { 10.0 }
  let dx = ev.scrolling_delta_x() * scale
  let dy = ev.scrolling_delta_y() * scale
  let mods = input_mods_of(ev)
  let (phase, momentum) = input_wheel_phase(ev)
  let pt = input_event_point(view, ev)
  st.stream.wheel(
    pt.x,
    pt.y,
    dx,
    dy,
    precise~,
    momentum~,
    phase~,
    mods~,
    time_ms=ev.timestamp() * 1000.0,
  )
}

///|
/// Returns `true` when the pinch was taken by the input view.
fn dispatch_view_input_magnify(
  view : @AppKit.NSView,
  ev : @AppKit.NSEvent,
) -> Bool {
  guard view_input_state(view) is Some(st) else { return false }
  let pt = input_event_point(view, ev)
  st.stream.magnify(
    pt.x,
    pt.y,
    ev.magnification(),
    phase=nsevent_zoom_phase(ev),
    time_ms=ev.timestamp() * 1000.0,
  )
  true
}

///|
/// Event location in `view`'s layer coordinates. Window-less events
/// (posted from a `CGEvent`, e.g. by an automation tool) carry screen
/// coordinates and are mapped through the view's window.
fn input_event_point(
  view : @AppKit.NSView,
  ev : @AppKit.NSEvent,
) -> @CoreFoundation.CGPoint {
  let p = ev.location_in_window()
  let wp = match (ev.window(), view.window()) {
    (None, Some(w)) => w.convert_point_from_screen(p)
    _ => p
  }
  view.convert_layer_point_from_view(wp)
}

///|
fn input_event_inside(view : @AppKit.NSView, ev : @AppKit.NSEvent) -> Bool {
  let p = input_event_point(view, ev)
  let b = view.bounds()
  p.x >= 0.0 && p.y >= 0.0 && p.x < b.size.width && p.y < b.size.height
}

///|
/// DOM `KeyboardEvent.key` name of a key event.
fn input_key_name(ev : @AppKit.NSEvent) -> String {
  // Function keys by their AppKit character (what `keyDown:` reliably
  // carries), then by virtual key code, then the typed character.
  let chars = ev.characters_ignoring_modifiers().unwrap_or("")
  match chars {
    "\u{F702}" => return "ArrowLeft"
    "\u{F703}" => return "ArrowRight"
    "\u{F701}" => return "ArrowDown"
    "\u{F700}" => return "ArrowUp"
    "\u{1b}" => return "Escape"
    "\r" | "\u{3}" => return "Enter"
    "\u{7f}" | "\u{8}" => return "Backspace"
    "\u{F728}" => return "Delete"
    "\t" | "\u{19}" => return "Tab"
    "\u{F729}" => return "Home"
    "\u{F72B}" => return "End"
    "\u{F72C}" => return "PageUp"
    "\u{F72D}" => return "PageDown"
    _ => ()
  }
  match ev.key_code().to_int() {
    123 => "ArrowLeft"
    124 => "ArrowRight"
    125 => "ArrowDown"
    126 => "ArrowUp"
    53 => "Escape"
    36 | 76 => "Enter"
    51 => "Backspace"
    117 => "Delete"
    48 => "Tab"
    115 => "Home"
    119 => "End"
    116 => "PageUp"
    121 => "PageDown"
    49 => " "
    _ => chars
  }
}

///|
/// Returns `true` when the key event was taken by the input view (Tab
/// stays with the key-view loop).
fn dispatch_view_input_key(
  view : @AppKit.NSView,
  ev : @AppKit.NSEvent,
  down : Bool,
) -> Bool {
  guard view_input_state(view) is Some(st) else { return false }
  st.stream.key(
    input_key_name(ev),
    down~,
    repeat=ev.is_a_repeat(),
    mods=input_mods_of(ev),
  )
}

///|
fn view_accepts_input_focus(view : @AppKit.NSView) -> Bool {
  view_input_state(view) is Some(_)
}

///|
fn dispatch_view_input_focus(view : @AppKit.NSView, focused : Bool) -> Unit {
  match view_input_state(view) {
    Some(st) => st.stream.focus(focused)
    None => ()
  }
}
