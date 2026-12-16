///|
/// Native Android mappings for the system extended views
/// (`ui:custom:text_area` multi-line `EditText`, `radio` `RadioButton`,
/// `stepper` `NumberPicker`, `date_picker` a compact `Button` opening
/// `DatePickerDialog` / `TimePickerDialog`, `glass_view` a translucent
/// rounded `FrameLayout`). Props and events keep
/// `HostAppKit/appkit_system_views.mbt`'s wire shape (see
/// `docs/system-views.md`). `color_well` has no platform color picker and
/// renders through the portable `UiHostSession` fallback.
///
/// `glass_view` deliberately does not use `RenderEffect` blur (API 31+):
/// `View.setRenderEffect` blurs the view's own content (its children), not
/// what is behind it, so it cannot produce a backdrop material. The view
/// uses a translucent material tint on every API level instead.

///|
priv struct AndroidSystemViewState {
  edit : @AndroidWidget.EditText?
  radio : @AndroidWidget.RadioButton?
  picker : @AndroidWidget.NumberPicker?
  button : @AndroidWidget.Button?
  frame : @AndroidWidget.FrameLayout?
  switch_ : @AndroidWidget.Switch?
  mut watcher : @AndroidText.TextWatcher?
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut disabled : Bool
  mut applying : Bool
  mut checked : Bool
  mut controlled : Bool
  mut text : String
  mut num : Double
  mut min : Double
  mut max : Double
  mut step : Double
  mut date_mode : String
  mut material : String
  mut radius : Double
}

///|
fn new_android_system_view_state(
  edit? : @AndroidWidget.EditText,
  radio? : @AndroidWidget.RadioButton,
  picker? : @AndroidWidget.NumberPicker,
  button? : @AndroidWidget.Button,
  frame? : @AndroidWidget.FrameLayout,
  switch_? : @AndroidWidget.Switch,
) -> AndroidSystemViewState {
  {
    edit,
    radio,
    picker,
    button,
    frame,
    switch_,
    watcher: None,
    emit: None,
    disabled: false,
    applying: false,
    checked: false,
    controlled: false,
    text: "",
    num: 0.0,
    min: 0.0,
    max: 100.0,
    step: 1.0,
    date_mode: "date",
    material: "regular",
    radius: 16.0,
  }
}

///|
fn AndroidSystemViewState::fire(
  self : AndroidSystemViewState,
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
/// `EditText.setInputType` value for a text field: `secure` selects the
/// password variation (`UiKitSystem.secure_field`'s `__secure`),
/// `multiline` the multi-line flag (`text_area`).
fn android_text_input_type(secure~ : Bool, multiline~ : Bool) -> Int32 {
  let base = @AndroidText.InputType_TYPE_CLASS_TEXT
  let ml = if multiline {
    @AndroidText.InputType_TYPE_TEXT_FLAG_MULTI_LINE
  } else {
    0
  }
  if secure {
    base | @AndroidText.InputType_TYPE_TEXT_VARIATION_PASSWORD | ml
  } else {
    base | ml
  }
}

///|
/// Translucent ARGB tint for a `glass_view` `material` (no backdrop blur on
/// Android, see the file header).
fn android_glass_argb(material : String, dark~ : Bool) -> Int32 {
  let alpha = match material {
    "clear" => 0x59
    "thin" | "popover" | "menu" => 0x99
    "thick" | "sheet" => 0xE0
    _ => 0xBF
  }
  let rgb = if dark { 0x1F232A } else { 0xF6F7F9 }
  (alpha << 24) | rgb
}

///|
/// Button caption of a `date_picker` (UTC wall clock, like Dom and the
/// fallback): `"2026-03-05"`, `"14:07"` or `"2026-03-05 14:07"`.
fn android_date_label(epoch_ms : Double, mode : String) -> String {
  @UiHostCore.format_date_wire(epoch_ms, mode).replace(old="T", new=" ")
}

///|
/// Wrap `fl` as a container node (children are inserted into it).
fn AndroidSurface::register_frame_view(
  self : AndroidSurface,
  fl : @AndroidWidget.FrameLayout,
) -> Int32 {
  let id = self.alloc_node_id()
  self.nodes.set(id, new_android_node(AFrame(fl)))
  id
}

///|
fn AndroidSurface::android_system_view_spec(
  self : AndroidSurface,
  build : () -> (Int32, AndroidSystemViewState),
  apply : (AndroidSystemViewState, @UiHostCore.HostProp) -> Unit,
  measure? : (Int32, AndroidSystemViewState, Double?, Double?) -> (
    Double,
    Double,
  ),
  set_frame? : (AndroidSystemViewState) -> Unit,
  run_command? : (AndroidSystemViewState, String, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    String,
  ],
  controlled_props~ : Array[String] = [],
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, AndroidSystemViewState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let (id, st) = with_jni_frame(build)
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
      st.applying = true
      with_jni_frame(fn() { apply(st, prop) })
      st.applying = false
    },
    measure_leaf=fn(id, aw, ah) {
      match (states.get(id), measure) {
        (Some(st), Some(m)) => m(id, st, aw, ah)
        _ => self.measure_leaf(id, aw, ah)
      }
    },
    set_frame=fn(id, _x, _y, _w, _h) {
      match (states.get(id), set_frame) {
        (Some(st), Some(f)) => with_jni_frame(fn() { f(st) })
        _ => ()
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
      st.emit = None
      with_jni_frame(fn() {
        match (st.edit, st.watcher) {
          (Some(et), Some(w)) => et.remove_text_changed_listener(w)
          _ => ()
        }
        match st.picker {
          Some(np) =>
            np.set_on_value_changed_listener(
              @AndroidWidget.NumberPicker_OnValueChangeListener::from_jobject(
                @JniRuntime.null_object(),
              ),
            )
          None => ()
        }
        match st.switch_ {
          Some(sw) => {
            let null_chk : @AndroidWidget.CompoundButton_OnCheckedChangeListener? = None
            sw.set_on_checked_change_listener(null_chk)
          }
          None => ()
        }
      })
      st.watcher = None
      states.remove(id)
    },
    should_recycle=fn(_id) { false },
    controlled_props~,
  )
}

///|
fn AndroidSurface::make_android_text_area_spec(
  self : AndroidSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.android_system_view_spec(
    fn() {
      let et = @AndroidWidget.EditText::new(self.activity)
      et.set_single_line_bool(false)
      et.set_input_type(android_text_input_type(secure=false, multiline=true))
      et.set_min_lines(3)
      et.set_horizontally_scrolling(false)
      et.set_gravity(@AndroidView.Gravity_TOP | @AndroidView.Gravity_START)
      et.set_text_size_int_float(
        @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
        Float::from_double(13.0),
      )
      et.set_text_color(color_argb(Primary, dark=self.dark_mode))
      et.set_hint_text_color_int(color_argb(Tertiary, dark=self.dark_mode))
      et
      .as_view()
      .set_padding(self.px(10.0), self.px(6.0), self.px(10.0), self.px(6.0))
      let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
      gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
      gd.set_color(surface_argb(Card, dark=self.dark_mode))
      gd.set_corner_radius(Float::from_double(self.px(7.0).to_double()))
      gd.set_stroke(self.px(1.0).max(1), border_argb(dark=self.dark_mode))
      et.as_view().set_background(gd.as_drawable())
      let id = self.register_view(et.as_view())
      let st = new_android_system_view_state(edit=et)
      try {
        let proxy = @JniRuntime.implement([b"android/text/TextWatcher"], fn(
          name,
          args,
        ) {
          if name == "afterTextChanged" && args.length() > 0 {
            match args[0] {
              Some(obj) => {
                let text = @AndroidText.Editable::from_jobject(obj).to_string_()
                if text != st.text {
                  st.text = text
                  st.fire(Edit(text))
                }
              }
              None => ()
            }
          }
          None
        })
        let watcher = @AndroidText.TextWatcher::from_jobject(proxy)
        et.add_text_changed_listener(watcher)
        st.watcher = Some(watcher)
      } catch {
        _ => ()
      }
      (id, st)
    },
    fn(st, prop) {
      guard st.edit is Some(et) else { return }
      match prop {
        Value(s) =>
          if s != st.text {
            st.text = s
            et.set_text(s)
            et.set_selection(s.length())
          }
        Placeholder(s) => et.set_hint(s)
        Disabled(b) => {
          st.disabled = b
          et.set_enabled(!b)
        }
        _ => ()
      }
    },
    measure=fn(_id, _st, aw, ah) {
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
fn AndroidSurface::make_android_radio_spec(
  self : AndroidSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.android_system_view_spec(
    fn() {
      let rb = @AndroidWidget.RadioButton::new(self.activity)
      rb.set_text_color(color_argb(Primary, dark=self.dark_mode))
      rb.set_text_size_int_float(
        @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
        Float::from_double(13.0),
      )
      let id = self.register_view(rb.as_view())
      let st = new_android_system_view_state(radio=rb)
      try {
        let click = @AndroidView.View_OnClickListener::implement(fn(_v) {
          // `performClick` already checked the button; `checked` stays
          // controlled by the app, so restore it and report the press.
          st.applying = true
          rb.set_checked(st.checked)
          st.applying = false
          st.fire(Press)
        })
        rb.as_view().set_on_click_listener(Some(click))
      } catch {
        _ => ()
      }
      (id, st)
    },
    fn(st, prop) {
      guard st.radio is Some(rb) else { return }
      match prop {
        Title(t) => rb.set_text(t)
        Checked(b) => {
          st.checked = b
          rb.set_checked(b)
        }
        Disabled(b) => {
          st.disabled = b
          rb.set_enabled(!b)
        }
        _ => ()
      }
    },
  )
}

///|
/// Re-apply the integer position range after `min` / `max` / `step` change.
fn resync_android_stepper(st : AndroidSystemViewState) -> Unit {
  guard st.picker is Some(np) else { return }
  np.set_min_value(0)
  np.set_max_value(@UiHostCore.stepper_max_index(st.min, st.max, st.step))
  np.set_value(@UiHostCore.stepper_index_of(st.num, st.min, st.max, st.step))
}

///|
fn AndroidSurface::make_android_stepper_spec(
  self : AndroidSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.android_system_view_spec(
    fn() {
      let np = @AndroidWidget.NumberPicker::new(self.activity)
      np.set_wrap_selector_wheel(false)
      let id = self.register_view(np.as_view())
      let st = new_android_system_view_state(picker=np)
      // `NumberPicker` positions are integers: position `i` shows and emits
      // `min + i * step` (see `@UiHostCore.stepper_value_at`).
      try {
        np.set_formatter(
          @AndroidWidget.NumberPicker_Formatter::implement(fn(i) {
            Some(
              @UiHostCore.format_stepper_wire(
                @UiHostCore.stepper_value_at(i, st.min, st.max, st.step),
              ),
            )
          }),
        )
        np.set_on_value_changed_listener(
          @AndroidWidget.NumberPicker_OnValueChangeListener::implement(fn(
            _p,
            _old,
            next,
          ) {
            let v = @UiHostCore.stepper_value_at(next, st.min, st.max, st.step)
            if v != st.num {
              st.num = v
              st.fire(ChangeNum(v))
            }
          }),
        )
      } catch {
        _ => ()
      }
      resync_android_stepper(st)
      (id, st)
    },
    fn(st, prop) {
      guard st.picker is Some(np) else { return }
      match prop {
        NumValue(v) => {
          st.num = v
          np.set_value(@UiHostCore.stepper_index_of(v, st.min, st.max, st.step))
        }
        Min(v) => {
          st.min = v
          resync_android_stepper(st)
        }
        Max(v) => {
          st.max = v
          resync_android_stepper(st)
        }
        Step(v) =>
          if v > 0.0 {
            st.step = v
            resync_android_stepper(st)
          }
        Disabled(b) => {
          st.disabled = b
          np.set_enabled(!b)
        }
        _ => ()
      }
    },
  )
}

///|
fn AndroidSystemViewState::commit_date(
  self : AndroidSystemViewState,
  ms : Double,
) -> Unit {
  if ms == self.num {
    return
  }
  self.num = ms
  match self.button {
    Some(btn) => btn.set_text(android_date_label(ms, self.date_mode))
    None => ()
  }
  self.fire(ChangeNum(ms))
}

///|
/// Open `TimePickerDialog` seeded from `base_ms`; commits the combined value.
fn AndroidSurface::open_android_time_dialog(
  self : AndroidSurface,
  st : AndroidSystemViewState,
  base_ms : Double,
) -> Unit {
  let (_, _, _, hour, minute) = @UiHostCore.date_wire_fields(base_ms)
  try {
    let listener = @AndroidApp.TimePickerDialog_OnTimeSetListener::implement(fn(
      _tp,
      h,
      mi,
    ) {
      let (y, m, d, _, _) = @UiHostCore.date_wire_fields(base_ms)
      match @UiHostCore.date_from_wire_fields(y, m, d, h, mi) {
        Some(ms) => st.commit_date(ms)
        None => ()
      }
    })
    @AndroidApp.TimePickerDialog::new(
      self.activity,
      listener,
      hour,
      minute,
      true,
    ).show()
  } catch {
    _ => ()
  }
}

///|
/// Open the picker dialog(s) for the current `dateMode`: date, time, or a
/// date dialog chained into a time dialog (`datetime`, committed once).
fn AndroidSurface::open_android_date_dialogs(
  self : AndroidSurface,
  st : AndroidSystemViewState,
) -> Unit {
  if st.disabled {
    return
  }
  if st.date_mode == "time" {
    self.open_android_time_dialog(st, st.num)
    return
  }
  let (year, month, day, _, _) = @UiHostCore.date_wire_fields(st.num)
  try {
    let listener = @AndroidApp.DatePickerDialog_OnDateSetListener::implement(fn(
      _dp,
      y,
      month0,
      d,
    ) {
      let (_, _, _, h, mi) = @UiHostCore.date_wire_fields(st.num)
      match @UiHostCore.date_from_wire_fields(y, month0 + 1, d, h, mi) {
        Some(ms) =>
          if st.date_mode == "datetime" {
            self.open_android_time_dialog(st, ms)
          } else {
            st.commit_date(ms)
          }
        None => ()
      }
    })
    @AndroidApp.DatePickerDialog::new(
      self.activity,
      Some(listener),
      year,
      month - 1,
      day,
    ).show()
  } catch {
    _ => ()
  }
}

///|
fn AndroidSurface::make_android_date_picker_spec(
  self : AndroidSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.android_system_view_spec(
    fn() {
      let btn = @AndroidWidget.Button::new(self.activity)
      self.configure_compact_button(btn)
      btn.set_text(android_date_label(0.0, "date"))
      let id = self.register_view(btn.as_view())
      let st = new_android_system_view_state(button=btn)
      try {
        let click = @AndroidView.View_OnClickListener::implement(fn(_v) {
          self.open_android_date_dialogs(st)
        })
        btn.as_view().set_on_click_listener(Some(click))
      } catch {
        _ => ()
      }
      (id, st)
    },
    fn(st, prop) {
      guard st.button is Some(btn) else { return }
      let mode = match prop {
        NumValue(ms) => {
          st.num = ms
          None
        }
        CustomProp("dateMode", Str(m)) => Some(m)
        CustomProp("dateModeCode", Num(code)) =>
          Some(@UiHostCore.date_mode_from_code(code))
        Disabled(b) => {
          st.disabled = b
          btn.set_enabled(!b)
          return
        }
        _ => return
      }
      match mode {
        Some(m) => st.date_mode = m
        None => ()
      }
      btn.set_text(android_date_label(st.num, st.date_mode))
    },
  )
}

///|
fn AndroidSurface::apply_android_glass(
  self : AndroidSurface,
  st : AndroidSystemViewState,
) -> Unit {
  guard st.frame is Some(fl) else { return }
  let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
  gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
  gd.set_color(android_glass_argb(st.material, dark=self.dark_mode))
  gd.set_corner_radius(Float::from_double(self.px(st.radius).to_double()))
  gd.set_stroke(self.px(1.0).max(1), border_argb(dark=self.dark_mode))
  fl.as_view().set_background(gd.as_drawable())
  fl.as_view().set_clip_to_outline(st.radius > 0.0)
}

///|
fn AndroidSurface::make_android_glass_view_spec(
  self : AndroidSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.android_system_view_spec(
    fn() {
      let fl = @AndroidWidget.FrameLayout::new(self.activity)
      let id = self.register_frame_view(fl)
      let st = new_android_system_view_state(frame=fl)
      self.apply_android_glass(st)
      (id, st)
    },
    fn(st, prop) {
      match prop {
        CornerRadius(r) => st.radius = r.max(0.0)
        CustomProp("material", Str(m)) => st.material = m
        _ => ()
      }
      // Re-assert after every prop: generic visuals may repaint the frame.
      self.apply_android_glass(st)
    },
    measure=fn(_id, _st, _aw, _ah) { (48.0, 48.0) },
    // Generic visuals can reset the background between layouts; the material
    // is re-applied once the frame is placed.
    set_frame=fn(st) { self.apply_android_glass(st) },
  )
}

///|
fn AndroidSurface::make_android_switch_spec(
  self : AndroidSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.android_system_view_spec(
    fn() {
      let sw = @AndroidWidget.Switch::new(self.activity)
      sw.set_text_color(color_argb(Primary, dark=self.dark_mode))
      let id = self.register_view(sw.as_view())
      let st = new_android_system_view_state(switch_=sw)
      try {
        let l = @AndroidWidget.CompoundButton_OnCheckedChangeListener::implement(fn(
            _b,
            checked,
          ) {
            if st.applying {
              return
            }
            if st.disabled {
              st.applying = true
              sw.set_checked(st.checked)
              st.applying = false
              return
            }
            if st.controlled {
              st.applying = true
              sw.set_checked(st.checked)
              st.applying = false
            } else {
              st.checked = checked
            }
            st.fire(ChangeBool(checked))
          },
        )
        sw.set_on_checked_change_listener(Some(l))
      } catch {
        _ => ()
      }
      (id, st)
    },
    fn(st, prop) {
      guard st.switch_ is Some(sw) else { return }
      match prop {
        Title(t) => sw.set_text(t)
        Checked(b) => {
          st.controlled = true
          st.checked = b
          sw.set_checked(b)
        }
        Disabled(b) => {
          st.disabled = b
          sw.set_enabled(!b)
        }
        _ => ()
      }
    },
    run_command=fn(st, name, arg) {
      guard st.switch_ is Some(sw) else {
        return Err("switch: missing Android Switch widget")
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
            with_jni_frame(fn() {
              st.applying = true
              st.checked = b
              sw.set_checked(b)
              st.applying = false
            })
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
/// Register the Android-native system extended views (plus `ui:custom:switch`) on
/// `self` (called by `AndroidSurface::new`). Names already defined are left
/// untouched, so a host `define_view` (before or after) always wins. `color_well`
/// is left to the portable `UiHostSession` fallback.
fn AndroidSurface::register_system_views(self : AndroidSurface) -> Unit {
  // Canvas 2D measureText and canvas text alignment measure with
  // Paint.measureText.
  @UiCanvas.install_text_measurer(Some(android_text_advance))
  let specs : Array[(String, () -> @UiHostCore.HostCustomViewSpec[Int32])] = [
    ("text_area", fn() { self.make_android_text_area_spec() }),
    ("radio", fn() { self.make_android_radio_spec() }),
    ("stepper", fn() { self.make_android_stepper_spec() }),
    ("date_picker", fn() { self.make_android_date_picker_spec() }),
    ("glass_view", fn() { self.make_android_glass_view_spec() }),
    ("switch", fn() { self.make_android_switch_spec() }),
    ("canvas", fn() { self.make_android_canvas_spec() }),
    (
      @UiGpu.GPU_VIEW_NAME,
      fn() {
        self.make_android_gpu_spec({
          on_ready: None,
          on_resize: None,
          on_destroy: None,
        })
      },
    ),
  ]
  for entry in specs {
    if !self.custom_views.contains(entry.0) {
      self.custom_views[entry.0] = (entry.1)()
    }
  }
}
