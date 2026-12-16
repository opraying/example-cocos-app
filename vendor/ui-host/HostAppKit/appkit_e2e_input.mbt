///|
/// Synthetic window input for end-to-end tests and scripted demos. Events are
/// built like the ones WindowServer delivers and go through
/// `-[NSWindow sendEvent:]`, so hit-testing, tracking areas, the first
/// responder and the scroll-view chain run exactly as for a user (no
/// Accessibility permission, the real cursor never moves).
#derive(Eq, Debug)
pub(all) enum WindowMouse {
  Move
  Down
  Drag
  Up
}

///|
fn ns_modifier_flags(
  mods : @UiHostCore.InputModifiers,
) -> @Objc2Runtime.Bitflags[@AppKit.NSEventModifierFlags] {
  let mut f : @Objc2Runtime.Bitflags[@AppKit.NSEventModifierFlags] = @Objc2Runtime.Bitflags::empty()
  if mods.shift {
    f = f | @AppKit.NSEventModifierFlags::shift()
  }
  if mods.control {
    f = f | @AppKit.NSEventModifierFlags::control()
  }
  if mods.alt {
    f = f | @AppKit.NSEventModifierFlags::option()
  }
  if mods.meta {
    f = f | @AppKit.NSEventModifierFlags::command()
  }
  f
}

///|
/// Window coordinates (AppKit, y up) of the point `(x, y)` in the local
/// coordinates (y down) of the widget identified by `testid`.
pub fn AppKitSurface::window_point_in_testid(
  self : AppKitSurface,
  testid : String,
  x : Double,
  y : Double,
) -> @CoreFoundation.CGPoint? {
  self.flush_batched_frames()
  guard self.by_testid.get(testid) is Some(id) else { return None }
  guard self.nodes.get(id) is Some(node) else { return None }
  let v = node.view
  let local_y = if v.is_flipped() { y } else { v.bounds().size.height - y }
  Some(v.convert_point_to_view(@CoreFoundation.CGPoint::new(x, local_y)))
}

///|
fn AppKitSurface::synth_time(self : AppKitSurface) -> Double {
  self.synth_clock.val = self.synth_clock.val + 0.016
  self.synth_clock.val
}

///|
/// Send one mouse event at lp `(x, y)` of the widget `testid` through
/// the window. `Move` drives tracking areas (hover), `Down` / `Drag` /
/// `Up` the hit-tested view (`clicks` = 2 for a double click).
pub fn AppKitSurface::send_mouse_testid(
  self : AppKitSurface,
  testid : String,
  kind : WindowMouse,
  x : Double,
  y : Double,
  mods~ : @UiHostCore.InputModifiers = @UiHostCore.InputModifiers::none(),
  clicks~ : Int32 = 1,
) -> Bool {
  guard self.window is Some(win) else { return false }
  guard self.window_point_in_testid(testid, x, y) is Some(p) else {
    return false
  }
  let ty = match kind {
    Move => @AppKit.NSEventType::mouse_moved()
    Down => @AppKit.NSEventType::left_mouse_down()
    Drag => @AppKit.NSEventType::left_mouse_dragged()
    Up => @AppKit.NSEventType::left_mouse_up()
  }
  guard @AppKit.NSEvent::mouse_event_with_type(
      ty,
      location=p,
      modifier_flags=ns_modifier_flags(mods),
      timestamp=self.synth_time(),
      window_number=win.window_number(),
      context=None,
      event_number=0L,
      click_count=if kind == Move { 0L } else { clicks.to_int64() },
      pressure=if kind == Up || kind == Move { 0.0 } else { 1.0 },
    )
    is Some(ev) else {
    return false
  }
  win.send_event(ev)
  if kind == Move {
    // Tracking areas get moves from the window server, which a synthetic
    // event bypasses: hand it to the hovered tracking owners directly.
    deliver_synthetic_mouse_moved(win, ev)
  }
  true
}

///|
/// Press at `from`, drag through `steps` samples to `to`, release.
pub fn AppKitSurface::drag_testid(
  self : AppKitSurface,
  testid : String,
  from : (Double, Double),
  to : (Double, Double),
  steps~ : Int32 = 8,
  mods~ : @UiHostCore.InputModifiers = @UiHostCore.InputModifiers::none(),
) -> Bool {
  if !self.send_mouse_testid(testid, Down, from.0, from.1, mods~) {
    return false
  }
  let n = steps.max(1)
  for i in 1..<=n {
    let t = i.to_double() / n.to_double()
    ignore(
      self.send_mouse_testid(
        testid,
        Drag,
        from.0 + (to.0 - from.0) * t,
        from.1 + (to.1 - from.1) * t,
        mods~,
      ),
    )
  }
  self.send_mouse_testid(testid, Up, to.0, to.1, mods~)
}

///|
/// Send a pixel-precise (trackpad-like) scroll of `(dx, dy)` points at
/// lp `(x, y)` of `testid` to the view under that point.
pub fn AppKitSurface::send_wheel_testid(
  self : AppKitSurface,
  testid : String,
  x : Double,
  y : Double,
  dx : Double,
  dy : Double,
  mods~ : @UiHostCore.InputModifiers = @UiHostCore.InputModifiers::none(),
) -> Bool {
  guard self.window is Some(win) else { return false }
  guard self.window_point_in_testid(testid, x, y) is Some(p) else {
    return false
  }
  guard win.content_view() is Some(cv) else { return false }
  let q = match cv.superview() {
    Some(sv) => sv.convert_point_from_view(p)
    None => p
  }
  guard cv.hit_test(q) is Some(hit) else { return false }
  let cg = @CoreGraphics.cg_event_create_scroll_wheel_event2(
    None,
    @CoreGraphics.CGScrollEventUnit::pixel(),
    2U,
    dy.round().to_int(),
    dx.round().to_int(),
    0,
  ) catch {
    _ => None
  }
  guard cg is Some(cg) else { return false }
  let ok = cg.with_raw(fn(raw) {
    // Global display coordinates (y down from the top of the main screen).
    let sp = win.convert_point_to_screen(p)
    let screen_h = match @AppKit.NSScreen::main_screen() {
      Some(s) => s.frame().size.height
      None => 0.0
    }
    let wn = win.window_number()
    (fn() raise {
      raw.set_location(@CoreFoundation.CGPoint::new(sp.x, screen_h - sp.y))
      let f : @Objc2Runtime.Bitflags[@CoreGraphics.CGEventFlags] = @Objc2Runtime.Bitflags::from_bits(
        ns_modifier_flags(mods).bits(),
      )
      raw.set_flags(f)
      raw.set_integer_value_field(
        @CoreGraphics.CGEventField::scroll_wheel_event_is_continuous(),
        1L,
      )
      raw.set_integer_value_field(
        @CoreGraphics.CGEventField::mouse_event_window_under_mouse_pointer(),
        wn,
      )
      raw.set_integer_value_field(
        @CoreGraphics.CGEventField::mouse_event_window_under_mouse_pointer_that_can_handle_this_event(),
        wn,
      )
    })() catch {
      _ => return false
    }
    match @AppKit.NSEvent::event_with_cg_event(raw) {
      Some(ev) => {
        hit.as_nsresponder().scroll_wheel(ev)
        true
      }
      None => false
    }
  })
  ok
}

///|
fn synthetic_key_code(key : String) -> (UInt16, String) {
  match key {
    "ArrowLeft" => (123, "\u{F702}")
    "ArrowRight" => (124, "\u{F703}")
    "ArrowDown" => (125, "\u{F701}")
    "ArrowUp" => (126, "\u{F700}")
    "Escape" => (53, "\u{1b}")
    "Enter" => (36, "\r")
    "Backspace" => (51, "\u{7f}")
    "Delete" => (117, "\u{F728}")
    "Home" => (115, "\u{F729}")
    "End" => (119, "\u{F72B}")
    "PageUp" => (116, "\u{F72C}")
    "PageDown" => (121, "\u{F72D}")
    " " => (49, " ")
    // Unnamed keys: the character itself (key code 0xFFFF is unused).
    k => (0xFFFF, k)
  }
}

///|
/// Press and release `key` (DOM key name or character) in the key window:
/// the event goes to the first responder, as typing would.
pub fn AppKitSurface::send_key(
  self : AppKitSurface,
  key : String,
  mods~ : @UiHostCore.InputModifiers = @UiHostCore.InputModifiers::none(),
) -> Bool {
  guard self.window is Some(win) else { return false }
  let (code, chars) = synthetic_key_code(key)
  for down in [true, false] {
    let ty = if down {
      @AppKit.NSEventType::key_down()
    } else {
      @AppKit.NSEventType::key_up()
    }
    match
      @AppKit.NSEvent::key_event_with_type(
        ty,
        location=@CoreFoundation.CGPoint::new(0.0, 0.0),
        modifier_flags=ns_modifier_flags(mods),
        timestamp=self.synth_time(),
        window_number=win.window_number(),
        context=None,
        characters=chars,
        characters_ignoring_modifiers=chars,
        is_a_repeat=false,
        key_code=code,
      ) {
      Some(ev) => win.send_event(ev)
      None => return false
    }
  }
  true
}

///|
/// Hand a synthetic mouse-moved event to every input view whose tracking
/// rect contains it, with enter / leave transitions, as the window server
/// would for a real cursor.
fn deliver_synthetic_mouse_moved(
  win : @AppKit.NSWindow,
  ev : @AppKit.NSEvent,
) -> Unit {
  for _, st in view_input_handlers {
    guard st.weak_view.get() is Some(v) else { continue }
    guard v.window() is Some(vw) else { continue }
    if vw.window_number() != win.window_number() {
      continue
    }
    let inside = !v.is_hidden_or_has_hidden_ancestor() &&
      input_event_inside(v, ev)
    if inside && !st.synthetic_inside {
      st.synthetic_inside = true
      input_emit_pointer(st, v, ev, Enter)
    } else if !inside && st.synthetic_inside {
      st.synthetic_inside = false
      input_emit_pointer(st, v, ev, Leave)
    }
    if inside && !st.stream.pressed() {
      input_emit_pointer(st, v, ev, Move)
    }
  }
}
