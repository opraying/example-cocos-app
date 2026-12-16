///|
/// `input_enabled` nodes: GTK event controllers feed one
/// `@UiHostCore.InputStream`, which emits the same `HostEvent::input(...)`
/// sequence as the other hosts. A drag gesture (any button) gives presses
/// and drags, a motion controller hovers, enter and leave, a scroll
/// controller wheels (refused ones propagate to the enclosing scrolled
/// window), a zoom gesture pinches, and a key controller keys; the widget
/// becomes focusable and takes focus when pressed.

///|
fn gtk_input_mods(state : @Gdk.ModifierType) -> @UiHostCore.InputModifiers {
  {
    shift: state.contains(@Gdk.ModifierType::shift_mask()),
    control: state.contains(@Gdk.ModifierType::control_mask()),
    alt: state.contains(@Gdk.ModifierType::alt_mask()),
    meta: state.contains(@Gdk.ModifierType::super_mask()) ||
    state.contains(@Gdk.ModifierType::meta_mask()),
  }
}

///|
/// GDK button (1 primary, 2 middle, 3 secondary) as an input button.
fn gtk_input_button(button : UInt32) -> Int32 {
  match button {
    3U => 1
    2U => 2
    _ => 0
  }
}

///|
/// DOM `KeyboardEvent.key` name of a GDK keyval.
fn gtk_input_key_name(keyval : UInt32) -> String {
  match @Gdk.keyval_name(keyval) {
    Some("Left") | Some("KP_Left") => return "ArrowLeft"
    Some("Right") | Some("KP_Right") => return "ArrowRight"
    Some("Up") | Some("KP_Up") => return "ArrowUp"
    Some("Down") | Some("KP_Down") => return "ArrowDown"
    Some("Escape") => return "Escape"
    Some("Return") | Some("KP_Enter") => return "Enter"
    Some("BackSpace") => return "Backspace"
    Some("Delete") | Some("KP_Delete") => return "Delete"
    Some("Tab") | Some("ISO_Left_Tab") => return "Tab"
    Some("Home") | Some("KP_Home") => return "Home"
    Some("End") | Some("KP_End") => return "End"
    Some("Page_Up") | Some("KP_Page_Up") => return "PageUp"
    Some("Page_Down") | Some("KP_Page_Down") => return "PageDown"
    Some("space") => return " "
    _ => ()
  }
  let cp = @Gdk.keyval_to_unicode(keyval)
  if cp >= 0x20U && cp != 0x7fU {
    match cp.reinterpret_as_int().to_char() {
      Some(c) => c.to_string()
      None => ""
    }
  } else {
    ""
  }
}

///|
/// Points per wheel notch (about three lines).
let gtk_input_notch : Double = 48.0

///|
fn gtk_input_stream(node : GtkNode) -> @UiHostCore.InputStream {
  match node.input {
    Some(s) => s
    None => {
      let s = @UiHostCore.InputStream::new(fn(ev) { node.emit(ev) })
      s.set_wheel_capture(node.input_wheel)
      node.input = Some(s)
      s
    }
  }
}

///|
fn gtk_input_teardown(node : GtkNode) -> Unit {
  for sub in node.input_subs {
    sub.cancel()
  }
  node.input_subs.clear()
  let w = node.outer_widget()
  for ctrl in node.input_ctrls {
    w.remove_controller(ctrl)
  }
  node.input_ctrls.clear()
}

///|
fn sync_gtk_input_controllers(node : GtkNode) -> Unit {
  gtk_input_teardown(node)
  let w = node.outer_widget()
  if !node.input_enabled {
    w.set_focusable(false)
    return
  }
  let stream = gtk_input_stream(node)
  let subs = node.input_subs
  let bounds = fn() {
    stream.set_bounds(w.width().to_double(), w.height().to_double())
  }
  w.set_focusable(true)
  w.set_focus_on_click(true)
  // Presses and drags (any button).
  let drag = @Gtk.GestureDrag::new()
  drag.set_button(0U)
  let start = Ref((0.0, 0.0))
  subs.push(
    drag
    .connect_drag_begin(fn(g, x, y) {
      start.val = (x, y)
      node.input_last_x = x
      node.input_last_y = y
      bounds()
      ignore(w.grab_focus())
      stream.pointer(
        Down,
        x,
        y,
        mods=gtk_input_mods(g.current_event_state()),
        time_ms=g.current_event_time().to_double(),
        button=gtk_input_button(g.current_button()),
      )
    })
    .to_subscription(drag),
  )
  subs.push(
    drag
    .connect_drag_update(fn(g, ox, oy) {
      let x = start.val.0 + ox
      let y = start.val.1 + oy
      node.input_last_x = x
      node.input_last_y = y
      stream.pointer(
        Move,
        x,
        y,
        mods=gtk_input_mods(g.current_event_state()),
        time_ms=g.current_event_time().to_double(),
      )
    })
    .to_subscription(drag),
  )
  subs.push(
    drag
    .connect_drag_end(fn(g, ox, oy) {
      bounds()
      stream.pointer(
        Up,
        start.val.0 + ox,
        start.val.1 + oy,
        mods=gtk_input_mods(g.current_event_state()),
        time_ms=g.current_event_time().to_double(),
      )
    })
    .to_subscription(drag),
  )
  subs.push(
    drag
    .connect_cancel(fn(_g, _seq) {
      stream.pointer(Cancel, node.input_last_x, node.input_last_y)
    })
    .to_subscription(drag),
  )
  // Hover, enter and leave (drag moves come from the gesture).
  let motion = @Gtk.EventControllerMotion::new()
  subs.push(
    motion
    .connect_enter(fn(c, x, y) {
      bounds()
      stream.pointer(
        Enter,
        x,
        y,
        mods=gtk_input_mods(c.current_event_state()),
        time_ms=c.current_event_time().to_double(),
      )
    })
    .to_subscription(motion),
  )
  subs.push(
    motion
    .connect_motion(fn(c, x, y) {
      node.input_last_x = x
      node.input_last_y = y
      if !stream.pressed() {
        bounds()
        stream.pointer(
          Move,
          x,
          y,
          mods=gtk_input_mods(c.current_event_state()),
          time_ms=c.current_event_time().to_double(),
        )
      }
    })
    .to_subscription(motion),
  )
  subs.push(
    motion
    .connect_leave(fn(c) {
      stream.pointer(
        Leave,
        node.input_last_x,
        node.input_last_y,
        time_ms=c.current_event_time().to_double(),
      )
    })
    .to_subscription(motion),
  )
  // Wheels: refused ones propagate to the enclosing scrolled window.
  let scroll = @Gtk.EventControllerScroll::new(
    @Gtk.EventControllerScrollFlags::both_axes(),
  )
  subs.push(
    scroll
    .connect_scroll(fn(c, dx, dy) {
      let precise = c.unit() is Surface
      let k = if precise { 1.0 } else { gtk_input_notch }
      stream.wheel(
        node.input_last_x,
        node.input_last_y,
        -dx * k,
        -dy * k,
        precise~,
        mods=gtk_input_mods(c.current_event_state()),
        time_ms=c.current_event_time().to_double(),
      )
    })
    .to_subscription(scroll),
  )
  // Pinch: GTK reports the scale since the gesture began.
  let zoom = @Gtk.GestureZoom::new()
  let last_scale = Ref(1.0)
  let center = fn(g : @Gtk.GestureZoom) {
    match g.bounding_box_center() {
      Some(p) => p
      None => (node.input_last_x, node.input_last_y)
    }
  }
  subs.push(
    zoom
    .connect_begin(fn(g, _seq) {
      last_scale.val = 1.0
      let (x, y) = center(g)
      stream.magnify(x, y, 0.0, phase=Start)
    })
    .to_subscription(zoom),
  )
  subs.push(
    zoom
    .connect_scale_changed(fn(g, scale) {
      if last_scale.val > 0.0 {
        let (x, y) = center(g)
        stream.magnify(
          x,
          y,
          scale / last_scale.val - 1.0,
          time_ms=g.current_event_time().to_double(),
        )
      }
      last_scale.val = scale
    })
    .to_subscription(zoom),
  )
  subs.push(
    zoom
    .connect_end(fn(g, _seq) {
      let (x, y) = center(g)
      stream.magnify(x, y, 0.0, phase=End)
    })
    .to_subscription(zoom),
  )
  // Keys while focused; Tab keeps moving focus.
  let key = @Gtk.EventControllerKey::new()
  subs.push(
    key
    .connect_key_pressed(fn(_c, keyval, _code, state) {
      stream.key(
        gtk_input_key_name(keyval),
        down=true,
        mods=gtk_input_mods(state),
      )
    })
    .to_subscription(key),
  )
  subs.push(
    key
    .connect_key_released(fn(_c, keyval, _code, state) {
      ignore(
        stream.key(
          gtk_input_key_name(keyval),
          down=false,
          mods=gtk_input_mods(state),
        ),
      )
    })
    .to_subscription(key),
  )
  let focus = @Gtk.EventControllerFocus::new()
  subs.push(
    focus.connect_enter(fn(_c) { stream.focus(true) }).to_subscription(focus),
  )
  subs.push(
    focus.connect_leave(fn(_c) { stream.focus(false) }).to_subscription(focus),
  )
  let ctrls = [
    drag.as_gtk_event_controller(),
    motion.as_gtk_event_controller(),
    scroll.as_gtk_event_controller(),
    zoom.as_gtk_event_controller(),
    key.as_gtk_event_controller(),
    focus.as_gtk_event_controller(),
  ]
  for c in ctrls {
    w.add_controller(c)
    node.input_ctrls.push(c)
  }
}
