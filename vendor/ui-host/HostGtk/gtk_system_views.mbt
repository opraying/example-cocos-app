///|
/// Native GTK4 mappings for the system extended views (`ui:custom:text_area`
/// `TextView` in a `ScrolledWindow`, `radio` a grouped `CheckButton`,
/// `stepper` `SpinButton`, `date_picker` a `MenuButton` whose popover
/// holds a `Calendar` and hour/minute `SpinButton`s, `color_well`
/// `ColorDialogButton`, `glass_view` a `Fixed` container with a
/// translucent CSS material). Props and events keep
/// `HostAppKit/appkit_system_views.mbt`'s wire shape (see
/// `docs/system-views.md`). Dates are UTC wall clock, like Dom and the
/// fallback. `Calendar` field setters need GTK 4.14+.

///|
priv struct GtkSystemViewState {
  text_view : @Gtk.TextView?
  radio : (@Gtk.CheckButton, @Gtk.CheckButton)?
  spin : @Gtk.SpinButton?
  date : (
    @Gtk.MenuButton,
    @Gtk.Calendar,
    @Gtk.Box,
    @Gtk.SpinButton,
    @Gtk.SpinButton,
  )?
  color : @Gtk.ColorDialogButton?
  glass : @Gtk.Fixed?
  sw : @Gtk.Switch?
  subs : Array[@LinuxRuntime.Subscription]
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut disabled : Bool
  mut applying : Bool
  mut checked : Bool
  mut controlled : Bool
  mut text : String
  mut num : Double
  mut min : Double
  mut max : Double
  mut date_mode : String
  mut material : String
}

///|
fn new_gtk_system_view_state(
  text_view? : @Gtk.TextView,
  radio? : (@Gtk.CheckButton, @Gtk.CheckButton),
  spin? : @Gtk.SpinButton,
  date? : (
    @Gtk.MenuButton,
    @Gtk.Calendar,
    @Gtk.Box,
    @Gtk.SpinButton,
    @Gtk.SpinButton,
  ),
  color? : @Gtk.ColorDialogButton,
  glass? : @Gtk.Fixed,
  sw? : @Gtk.Switch,
) -> GtkSystemViewState {
  {
    text_view,
    radio,
    spin,
    date,
    color,
    glass,
    sw,
    subs: [],
    emit: None,
    disabled: false,
    applying: false,
    checked: false,
    controlled: false,
    text: "",
    num: 0.0,
    min: 0.0,
    max: 100.0,
    date_mode: "date",
    material: "regular",
  }
}

///|
fn GtkSystemViewState::fire(
  self : GtkSystemViewState,
  ev : @UiHostCore.HostEvent,
) -> Unit {
  if self.applying || self.disabled {
    return
  }
  match self.emit {
    Some(f) => f(ev)
    None => ()
  }
}

///|
/// `SpinButton` decimal places needed to show values on a `step` grid
/// (`1` -> 0, `0.5` -> 1, `0.25` -> 2), capped at 6.
fn gtk_spin_digits(step : Double) -> UInt32 {
  if !(step > 0.0) {
    return 0
  }
  let mut scale = 1.0
  for d in 0U..<6U {
    let v = step * scale
    if (v - v.round()).abs() < 1.0e-9 {
      return d
    }
    scale = scale * 10.0
  }
  6
}

///|
/// CSS class carrying a `glass_view` `material` (see `GTK_THEME_CSS`).
fn gtk_glass_class(material : String) -> String {
  match material {
    "clear" => "uin-glass-clear"
    "thin" | "popover" | "menu" => "uin-glass-thin"
    "thick" | "sheet" => "uin-glass-thick"
    _ => "uin-glass-regular"
  }
}

///|
/// `GdkRGBA` float channels to the `"#rrggbb"` `color_well` wire value.
fn gtk_rgba_to_hex(r : Float, g : Float, b : Float) -> String {
  fn ch(v : Float) -> Int32 {
    (v.to_double() * 255.0).round().to_int()
  }

  @UiHostCore.hex_color_from_channels(ch(r), ch(g), ch(b))
}

///|
/// `MenuButton` caption of a `date_picker`.
fn gtk_date_label(epoch_ms : Double, mode : String) -> String {
  @UiHostCore.format_date_wire(epoch_ms, mode).replace(old="T", new=" ")
}

///|
/// Wrap a leaf widget owned by a system view spec as a node.
fn GtkSurface::register_widget(self : GtkSurface, w : @Gtk.Widget) -> Int32 {
  let id = self.alloc_node_id()
  self.nodes.set(id, new_gtk_node(WCustomWidget(w)))
  id
}

///|
fn GtkSurface::gtk_system_view_spec(
  self : GtkSurface,
  build : () -> (Int32, GtkSystemViewState),
  apply : (GtkSystemViewState, @UiHostCore.HostProp) -> Unit,
  measure? : (Double?, Double?) -> (Double, Double),
  run_command? : (GtkSystemViewState, String, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    String,
  ],
  controlled_props~ : Array[String] = [],
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, GtkSystemViewState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let (id, st) = build()
      states[id] = st
      id
    },
    attach=fn(id, emit) {
      match states.get(id) {
        Some(st) => st.emit = Some(emit)
        None => ()
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      let prev = st.applying
      st.applying = true
      apply(st, prop)
      st.applying = prev
    },
    measure_leaf=fn(id, aw, ah) {
      match measure {
        Some(m) => m(aw, ah)
        None => self.measure_leaf(id, aw, ah)
      }
    },
    run_command?=run_command.map(fn(cmd_fn) {
      fn(id, name, arg) {
        match states.get(id) {
          Some(st) => cmd_fn(st, name, arg)
          None => Err("system_view: unknown view id \{id}")
        }
      }
    }),
    destroy=fn(id) {
      guard states.get(id) is Some(st) else { return }
      for sub in st.subs {
        sub.cancel()
      }
      st.subs.clear()
      st.emit = None
      states.remove(id)
    },
    should_recycle=fn(_id) { false },
    controlled_props~,
  )
}

///|
fn GtkSurface::make_gtk_text_area_spec(
  self : GtkSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.gtk_system_view_spec(
    fn() {
      let sw = @Gtk.ScrolledWindow::new()
      sw.set_policy(@Gtk.PolicyType::Never, @Gtk.PolicyType::Automatic)
      sw.set_has_frame(true)
      let tv = @Gtk.TextView::new()
      tv.set_wrap_mode(@Gtk.WrapMode::WordChar)
      tv.set_left_margin(6)
      tv.set_right_margin(6)
      tv.set_top_margin(4)
      tv.set_bottom_margin(4)
      sw.set_child(Some(tv))
      let id = self.register_widget(sw.as_gtk_widget())
      let st = new_gtk_system_view_state(text_view=tv)
      let buf = tv.buffer()
      st.subs.push(
        buf
        .connect_changed(fn(b) {
          let (s, e) = b.bounds()
          let text = b.get_text(s, e, false)
          if text != st.text {
            st.text = text
            st.fire(Edit(text))
          }
        })
        .to_subscription(buf),
      )
      (id, st)
    },
    fn(st, prop) {
      guard st.text_view is Some(tv) else { return }
      match prop {
        Value(s) =>
          if s != st.text {
            st.text = s
            tv.buffer().set_text(s, -1)
          }
        Disabled(b) => {
          st.disabled = b
          tv.set_editable(!b)
          tv.set_sensitive(!b)
        }
        _ => ()
      }
    },
    measure=fn(aw, ah) {
      let w = match aw {
        Some(v) if v > 0.0 => v.min(240.0).max(120.0)
        _ => 240.0
      }
      let h = match ah {
        Some(v) if v > 0.0 => v.min(96.0).max(60.0)
        _ => 96.0
      }
      (w, h)
    },
  )
}

///|
/// Show the controlled `checked` state: the radio itself, or its hidden
/// group anchor (which deactivates the radio).
fn reassert_gtk_radio(st : GtkSystemViewState) -> Unit {
  guard st.radio is Some((rb, anchor)) else { return }
  if st.checked {
    if !rb.active() {
      rb.set_active(true)
    }
  } else if !anchor.active() {
    anchor.set_active(true)
  }
}

///|
fn GtkSurface::make_gtk_radio_spec(
  self : GtkSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.gtk_system_view_spec(
    fn() {
      let rb = @Gtk.CheckButton::new()
      // A grouped CheckButton renders as a radio. The anchor is never
      // mounted; it holds the "unchecked" state of the group.
      let anchor = @Gtk.CheckButton::new()
      rb.set_group(Some(anchor))
      anchor.set_active(true)
      let id = self.register_widget(rb.as_gtk_widget())
      let st = new_gtk_system_view_state(radio=(rb, anchor))
      st.subs.push(
        rb
        .connect_toggled(fn(c) {
          if st.applying || !c.active() {
            return
          }
          // `checked` is controlled: restore it, then report the press.
          st.applying = true
          reassert_gtk_radio(st)
          st.applying = false
          st.fire(Press)
        })
        .to_subscription(rb),
      )
      (id, st)
    },
    fn(st, prop) {
      guard st.radio is Some((rb, _)) else { return }
      match prop {
        Title(t) => rb.set_label(Some(t))
        Checked(b) => {
          st.checked = b
          reassert_gtk_radio(st)
        }
        Disabled(b) => {
          st.disabled = b
          rb.set_sensitive(!b)
        }
        _ => ()
      }
    },
  )
}

///|
fn GtkSurface::make_gtk_stepper_spec(
  self : GtkSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.gtk_system_view_spec(
    fn() {
      let spin = @Gtk.SpinButton::new_with_range(0.0, 100.0, 1.0)
      spin.set_digits(0)
      let id = self.register_widget(spin.as_gtk_widget())
      let st = new_gtk_system_view_state(spin~)
      st.subs.push(
        spin
        .connect_value_changed(fn(s) {
          let v = s.value()
          if v != st.num {
            st.num = v
            st.fire(ChangeNum(v))
          }
        })
        .to_subscription(spin),
      )
      (id, st)
    },
    fn(st, prop) {
      guard st.spin is Some(spin) else { return }
      match prop {
        NumValue(v) => {
          st.num = v
          spin.set_value(v)
        }
        Min(v) => {
          st.min = v
          spin.set_range(st.min, st.max.max(st.min))
          spin.set_value(st.num)
        }
        Max(v) => {
          st.max = v
          spin.set_range(st.min, st.max.max(st.min))
          spin.set_value(st.num)
        }
        Step(v) =>
          if v > 0.0 {
            spin.set_increments(v, v * 10.0)
            spin.set_digits(gtk_spin_digits(v))
          }
        Disabled(b) => {
          st.disabled = b
          spin.set_sensitive(!b)
        }
        _ => ()
      }
    },
  )
}

///|
/// Push `num` / `date_mode` into the calendar, the time spins and the caption.
fn sync_gtk_date_widgets(st : GtkSystemViewState) -> Unit {
  guard st.date is Some((mb, cal, time_row, hour, minute)) else { return }
  let (y, m, d, h, mi) = @UiHostCore.date_wire_fields(st.num)
  cal.set_day(1)
  cal.set_year(y)
  cal.set_month(m - 1)
  cal.set_day(d)
  hour.set_value(h.to_double())
  minute.set_value(mi.to_double())
  cal.set_visible(st.date_mode != "time")
  time_row.set_visible(st.date_mode != "date")
  mb.set_label(gtk_date_label(st.num, st.date_mode))
}

///|
/// Read the calendar and time spins back into an epoch value and emit it.
fn commit_gtk_date(st : GtkSystemViewState) -> Unit {
  guard !st.applying && st.date is Some((mb, cal, _, hour, minute)) else {
    return
  }
  match
    @UiHostCore.date_from_wire_fields(
      cal.year(),
      cal.month() + 1,
      cal.day(),
      hour.value_as_int(),
      minute.value_as_int(),
    ) {
    Some(ms) if ms != st.num => {
      st.num = ms
      mb.set_label(gtk_date_label(ms, st.date_mode))
      st.fire(ChangeNum(ms))
    }
    _ => ()
  }
}

///|
fn GtkSurface::make_gtk_date_picker_spec(
  self : GtkSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.gtk_system_view_spec(
    fn() {
      let mb = @Gtk.MenuButton::new()
      let pop = @Gtk.Popover::new()
      let body = @Gtk.Box::new(@Gtk.Orientation::Vertical, 6)
      let cal = @Gtk.Calendar::new()
      let time_row = @Gtk.Box::new(@Gtk.Orientation::Horizontal, 4)
      let hour = @Gtk.SpinButton::new_with_range(0.0, 23.0, 1.0)
      let minute = @Gtk.SpinButton::new_with_range(0.0, 59.0, 1.0)
      hour.set_wrap(true)
      minute.set_wrap(true)
      time_row.append(hour)
      time_row.append(@Gtk.Label::new(":"))
      time_row.append(minute)
      body.append(cal)
      body.append(time_row)
      pop.set_child(Some(body))
      mb.set_popover(Some(pop))
      let id = self.register_widget(mb.as_gtk_widget())
      let st = new_gtk_system_view_state(date=(mb, cal, time_row, hour, minute))
      st.applying = true
      sync_gtk_date_widgets(st)
      st.applying = false
      st.subs.push(
        cal
        .connect_day_selected(fn(_c) { commit_gtk_date(st) })
        .to_subscription(cal),
      )
      st.subs.push(
        hour
        .connect_value_changed(fn(_s) { commit_gtk_date(st) })
        .to_subscription(hour),
      )
      st.subs.push(
        minute
        .connect_value_changed(fn(_s) { commit_gtk_date(st) })
        .to_subscription(minute),
      )
      (id, st)
    },
    fn(st, prop) {
      guard st.date is Some((mb, _, _, _, _)) else { return }
      match prop {
        NumValue(ms) => st.num = ms
        CustomProp("dateMode", Str(m)) => st.date_mode = m
        CustomProp("dateModeCode", Num(code)) =>
          st.date_mode = @UiHostCore.date_mode_from_code(code)
        Disabled(b) => {
          st.disabled = b
          mb.set_sensitive(!b)
          return
        }
        _ => return
      }
      sync_gtk_date_widgets(st)
    },
  )
}

///|
fn GtkSurface::make_gtk_color_well_spec(
  self : GtkSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.gtk_system_view_spec(
    fn() {
      let dialog = @Gtk.ColorDialog::new()
      dialog.set_with_alpha(false)
      let cb = @Gtk.ColorDialogButton::new(Some(dialog))
      let id = self.register_widget(cb.as_gtk_widget())
      let st = new_gtk_system_view_state(color=cb)
      st.subs.push(
        cb
        .connect_notify(
          fn(b, _pspec) {
            let c = b.rgba()
            let hex = gtk_rgba_to_hex(c.red(), c.green(), c.blue())
            if hex != st.text {
              st.text = hex
              st.fire(ChangeStr(hex))
            }
          },
          detail="rgba",
        )
        .to_subscription(cb),
      )
      (id, st)
    },
    fn(st, prop) {
      guard st.color is Some(cb) else { return }
      match prop {
        Value(raw) =>
          match @UiHostCore.hex_color_channels(raw) {
            Some((r, g, b)) => {
              st.text = @UiHostCore.hex_color_from_channels(r, g, b)
              cb.set_rgba(
                @Gdk.RGBA::new(
                  red=Float::from_double(r.to_double() / 255.0),
                  green=Float::from_double(g.to_double() / 255.0),
                  blue=Float::from_double(b.to_double() / 255.0),
                  alpha=1.0,
                ),
              )
            }
            None => ()
          }
        Disabled(b) => {
          st.disabled = b
          cb.set_sensitive(!b)
        }
        _ => ()
      }
    },
  )
}

///|
fn GtkSurface::make_gtk_glass_view_spec(
  self : GtkSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.gtk_system_view_spec(
    fn() {
      let f = @Gtk.Fixed::new()
      f.add_css_class("uin-glass")
      f.add_css_class(gtk_glass_class("regular"))
      f.set_overflow(@Gtk.Overflow::Hidden)
      // A container node: session children are inserted into `f`.
      let id = self.alloc_node_id()
      self.nodes.set(id, new_gtk_node(WFixed(f)))
      (id, new_gtk_system_view_state(glass=f))
    },
    fn(st, prop) {
      guard st.glass is Some(f) else { return }
      match prop {
        CustomProp("material", Str(m)) => {
          f.remove_css_class(gtk_glass_class(st.material))
          st.material = m
          f.add_css_class(gtk_glass_class(m))
        }
        _ => ()
      }
    },
    measure=fn(_aw, _ah) { (48.0, 48.0) },
  )
}

///|
fn GtkSurface::make_gtk_switch_spec(
  self : GtkSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let sync_gtk_switch = fn(
    st : GtkSystemViewState,
    sw : @Gtk.Switch,
    b : Bool,
  ) {
    let prev = st.applying
    st.applying = true
    st.checked = b
    if sw.active() != b {
      sw.set_active(b)
    }
    if sw.state() != b {
      sw.set_state(b)
    }
    st.applying = prev
  }
  self.gtk_system_view_spec(
    fn() {
      let sw = @Gtk.Switch::new()
      let id = self.register_widget(sw.as_gtk_widget())
      let st = new_gtk_system_view_state(sw~)
      let sub = sw
        .connect_state_set(fn(_s, state) {
          if st.applying || st.disabled {
            let prev = st.applying
            st.applying = true
            if sw.active() != st.checked {
              sw.set_active(st.checked)
            }
            if sw.state() != st.checked {
              sw.set_state(st.checked)
            }
            st.applying = prev
            return true
          }
          if st.controlled {
            let prev = st.applying
            st.applying = true
            if sw.active() != st.checked {
              sw.set_active(st.checked)
            }
            if sw.state() != st.checked {
              sw.set_state(st.checked)
            }
            st.applying = prev
            st.fire(ChangeBool(state))
            return true
          }
          st.checked = state
          st.fire(ChangeBool(state))
          false
        })
        .to_subscription(sw)
      st.subs.push(sub)
      (id, st)
    },
    fn(st, prop) {
      guard st.sw is Some(sw) else { return }
      match prop {
        Checked(b) => {
          st.controlled = true
          sync_gtk_switch(st, sw, b)
        }
        Disabled(b) => {
          st.disabled = b
          sw.as_gtk_widget().set_sensitive(!b)
        }
        Title(t) =>
          sw
          .as_gtk_widget()
          .set_tooltip_text(if t.is_empty() { None } else { Some(t) })
        _ => ()
      }
    },
    run_command=fn(st, name, arg) {
      guard st.sw is Some(sw) else {
        return Err("switch: missing GtkSwitch widget")
      }
      match name {
        "get_checked" => Ok(Bool(st.checked))
        "set_checked" => {
          let b = match arg {
            Bool(v) => v
            _ => return Err("switch: set_checked expects a Bool argument")
          }
          if st.disabled {
            return Ok(Bool(st.checked))
          }
          if !st.controlled {
            sync_gtk_switch(st, sw, b)
          }
          st.fire(ChangeBool(b))
          Ok(Bool(st.checked))
        }
        _ => Err("switch: unknown command \{name}")
      }
    },
    controlled_props=["checked"],
  )
}

///|
/// Register the GTK4-native system extended views (plus `ui:custom:switch`) on
/// `self` (called by `GtkSurface::new`). Names already defined are left untouched,
/// so a host `define_view` (before or after) always wins.
fn GtkSurface::register_system_views(self : GtkSurface) -> Unit {
  let specs : Array[(String, () -> @UiHostCore.HostCustomViewSpec[Int32])] = [
    ("text_area", fn() { self.make_gtk_text_area_spec() }),
    ("radio", fn() { self.make_gtk_radio_spec() }),
    ("stepper", fn() { self.make_gtk_stepper_spec() }),
    ("date_picker", fn() { self.make_gtk_date_picker_spec() }),
    ("color_well", fn() { self.make_gtk_color_well_spec() }),
    ("glass_view", fn() { self.make_gtk_glass_view_spec() }),
    ("switch", fn() { self.make_gtk_switch_spec() }),
    (@UiCanvas.CANVAS_VIEW_NAME, fn() { self.make_gtk_canvas_spec() }),
  ]
  for entry in specs {
    if !self.custom_views.contains(entry.0) {
      self.custom_views[entry.0] = (entry.1)()
    }
  }
}
