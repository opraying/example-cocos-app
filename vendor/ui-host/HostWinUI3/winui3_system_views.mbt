///|
/// WinUI 3 mappings for the system extended views: `ui:custom:text_area` is a
/// `TextBox` with `AcceptsReturn` and wrapping, `radio` a `RadioButton`
/// (driven through `IToggleButton` / `IButtonBase`), `stepper` a
/// `NumberBox` with inline spin buttons, `date_picker` a
/// `CalendarDatePicker` and / or a 24-hour `TimePicker` (per `dateMode`),
/// and `color_well` a swatch `Button` opening a `ColorPicker` flyout. The
/// last three are driven through raw vtable calls (`winui3_winrt.mbt`) and
/// are registered only when WinUI can activate their classes; otherwise,
/// like `glass_view`, they render through the portable `UiHostSession`
/// fallback (see `docs/system-views.md`). `secure_field` (`__secure`) is a
/// `PasswordBox` swapped into the `TextField` (`winui3_host.mbt`).
///
/// `IRadioButton` exposes no `GroupName`, so XAML groups sibling radios
/// with an empty group name; a click can uncheck a sibling the app still
/// marks `checked` until the app re-renders it.

///|
/// XAML `TextWrapping.Wrap`.
const WINUI3_TEXT_WRAP : Int32 = 2

///|
/// `IButtonBase.Click` event vtable slot (also used by `Button`).
const WINUI3_CLICK_SLOT : Int32 = 14

///|
fn WinUI3Surface::make_winui3_text_area_spec(
  self : WinUI3Surface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      // A `TextField` node already wires `TextChanged` to `Edit` and the
      // host's `Value` / `Placeholder` handling; make it multi-line.
      let id = self.create_node(TextField)
      match self.nodes.get(id) {
        Some({ widget: WTextBox(_, tb), .. }) => {
          tb.set_accepts_return(true) catch {
            _ => ()
          }
          tb.set_text_wrapping(WINUI3_TEXT_WRAP) catch {
            _ => ()
          }
        }
        _ => ()
      }
      id
    },
    measure_leaf=fn(_id, aw, ah) {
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
    should_recycle=fn(_id) { false },
  )
}

///|
fn WinUI3Surface::make_winui3_radio_spec(
  self : WinUI3Surface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let checked : Map[Int32, Bool] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let id = self.alloc_node_id()
      try {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.RadioButton",
        )
        let ctrl = @Microsoft_UI_Xaml_Controls.IControl::query(raw)
        let cc = @Microsoft_UI_Xaml_Controls.IContentControl::query(raw)
        let tb = @Microsoft_UI_Xaml_Controls_Primitives.IToggleButton::query(
          raw,
        )
        let bb = @Microsoft_UI_Xaml_Controls_Primitives.IButtonBase::query(raw)
        ctrl.set_font_size(13.0)
        // `WCheckbox` gives the node the host's `Title` (content) and
        // `Checked` (`IsChecked`) handling.
        self.insert_built_node(
          id,
          Custom("radio"),
          WCheckbox(cc, tb),
          @Microsoft_UI_Xaml.IUIElement::query(raw),
          @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
        )
        // `Click` only fires for user input; `checked` stays controlled, so
        // restore it and report the press.
        let cb_id = register_event_cb(fn() {
          match self.box_bool(checked.get(id).unwrap_or(false)) {
            Some(b) => tb.set_is_checked(b) catch { _ => () }
            None => ()
          }
          self.emit_event(id, Press)
        })
        ignore(c_subscribe_event(bb.as_com().raw(), WINUI3_CLICK_SLOT, cb_id))
        match self.nodes.get(id) {
          Some(node) => node.event_cb_ids.push(cb_id)
          None => ()
        }
      } catch {
        _ => ()
      }
      id
    },
    set_prop=fn(id, prop) {
      match prop {
        Checked(b) => checked[id] = b
        _ => ()
      }
    },
    measure_leaf=fn(id, aw, ah) { self.measure_leaf(id, aw, ah) },
    destroy=fn(id) { checked.remove(id) },
    should_recycle=fn(_id) { false },
  )
}

///|
/// Mutable state of one native stepper / date picker / color well.
priv struct WinUI3SysView {
  mut num : Double
  mut min : Double
  mut max : Double
  mut step : Double
  mut mode : String
  mut hex : String
  mut applying : Bool
  mut ctrl : @Win32Runtime.ComPtr? // INumberBox / ICalendarDatePicker / IColorPicker
  mut aux : @Win32Runtime.ComPtr? // ITimePicker (date_picker)
  mut swatch : @Microsoft_UI_Xaml_Controls.IBorder?
  mut caption : @Microsoft_UI_Xaml_Controls.ITextBlock?
}

///|
fn WinUI3SysView::new() -> WinUI3SysView {
  {
    num: 0.0,
    min: 0.0,
    max: 100.0,
    step: 1.0,
    mode: "date",
    hex: "#000000",
    applying: false,
    ctrl: None,
    aux: None,
    swatch: None,
    caption: None,
  }
}

///|
/// Snap a `NumberBox` value to `[min, max]` on the `step` grid.
fn winui3_stepper_snap(
  v : Double,
  min : Double,
  max : Double,
  step : Double,
) -> Double {
  let pos = @UiHostCore.stepper_index_of(v, min, max, step)
  @UiHostCore.stepper_value_at(pos, min, max, step)
}

///|
/// `date_picker` size per `dateMode` (`CalendarDatePicker` 150, the
/// `TimePicker` template's 242 minimum width, 6 apart).
fn winui3_date_picker_size(mode : String) -> (Double, Double) {
  match mode {
    "time" => (242.0, 32.0)
    "datetime" => (398.0, 32.0)
    _ => (150.0, 32.0)
  }
}

///|
fn WinUI3Surface::register_native_view(
  self : WinUI3Surface,
  name : String,
  raw : @Win32Runtime.ComPtr,
) -> Int32 raise @Win32Runtime.Win32Failure {
  let id = self.alloc_node_id()
  self.insert_built_node(
    id,
    Custom(name),
    WNative(raw),
    @Microsoft_UI_Xaml.IUIElement::query(raw),
    @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
  )
  id
}

///|
fn WinUI3Surface::subscribe_node_event(
  self : WinUI3Surface,
  id : Int32,
  iface : @Win32Runtime.ComPtr,
  slot : Int32,
  cb : () -> Unit,
) -> Unit {
  let cb_id = register_event_cb(cb)
  match self.nodes.get(id) {
    Some(node) => node.event_cb_ids.push(cb_id)
    None => ()
  }
  ignore(c_subscribe_event(iface.raw(), slot, cb_id))
}

///|
fn WinUI3Surface::set_view_enabled(
  self : WinUI3Surface,
  id : Int32,
  enabled : Bool,
) -> Unit {
  match self.nodes.get(id) {
    Some({ widget: WNative(raw), .. }) =>
      match
        (Some(@Microsoft_UI_Xaml_Controls.IControl::query(raw)) catch {
          _ => None
        }) {
        Some(ctrl) => ctrl.set_is_enabled(enabled) catch { _ => () }
        None =>
          // Containers (date_picker): disable hit testing instead.
          @Microsoft_UI_Xaml.IUIElement::query(raw).set_is_hit_test_visible(
            enabled,
          ) catch {
            _ => ()
          }
      }
    _ => ()
  }
}

///|
fn WinUI3Surface::make_winui3_stepper_spec(
  self : WinUI3Surface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, WinUI3SysView] = Map([])
  let sync = fn(st : WinUI3SysView) {
    guard st.ctrl is Some(nb) else { return }
    st.applying = true
    try {
      com_put_f64(nb, NUMBER_BOX_PUT_MINIMUM, st.min)
      com_put_f64(nb, NUMBER_BOX_PUT_MAXIMUM, st.max)
      com_put_f64(nb, NUMBER_BOX_PUT_SMALL_CHANGE, st.step)
      com_put_f64(nb, NUMBER_BOX_PUT_VALUE, st.num)
    } catch {
      _ => ()
    }
    st.applying = false
  }
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let st = WinUI3SysView::new()
      try {
        let (raw, nb) = activate_as(
          "Microsoft.UI.Xaml.Controls.NumberBox",
          iid_number_box,
          factory_iid=iid_number_box_factory,
        )
        com_put_u64(
          nb,
          NUMBER_BOX_PUT_SPIN_PLACEMENT,
          NUMBER_BOX_SPIN_INLINE.to_uint64(),
        )
        @Microsoft_UI_Xaml_Controls.IControl::query(raw).set_font_size(13.0)
        st.ctrl = Some(nb)
        let id = self.register_native_view("stepper", raw)
        states[id] = st
        sync(st)
        self.subscribe_node_event(id, nb, NUMBER_BOX_ADD_VALUE_CHANGED, fn() {
          if st.applying {
            return
          }
          let raw_v = com_get_f64(nb, NUMBER_BOX_GET_VALUE) catch {
            _ => st.num
          }
          // An emptied box reads NaN: restore the controlled value.
          let v = if raw_v.is_nan() {
            st.num
          } else {
            winui3_stepper_snap(raw_v, st.min, st.max, st.step)
          }
          if v != raw_v {
            sync(st)
          }
          if v != st.num {
            st.num = v
            self.emit_event(id, ChangeNum(v))
          }
        })
        id
      } catch {
        _ => self.alloc_node_id()
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        NumValue(v) => {
          st.num = v
          sync(st)
        }
        Min(v) => {
          st.min = v
          sync(st)
        }
        Max(v) => {
          st.max = v
          sync(st)
        }
        Step(v) =>
          if v > 0.0 {
            st.step = v
            sync(st)
          }
        Disabled(b) => self.set_view_enabled(id, !b)
        _ => ()
      }
    },
    measure_leaf=fn(_id, _aw, _ah) { (150.0, 32.0) },
    destroy=fn(id) {
      states.remove(id)
      self.destroy_node(id)
    },
    should_recycle=fn(_id) { false },
  )
}

///|
fn WinUI3Surface::make_winui3_date_picker_spec(
  self : WinUI3Surface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, WinUI3SysView] = Map([])
  let sync = fn(st : WinUI3SysView) {
    st.applying = true
    let (y, m, d, _, _) = @UiHostCore.date_wire_fields(st.num)
    match st.ctrl {
      Some(cdp) =>
        try {
          let boxed = self.pv.create_date_time(c_local_noon_ticks(y, m, d))
          let dt_ref = boxed.query_interface(iid_ireference_datetime)
          com_put_ptr(cdp, CALENDAR_DATE_PICKER_PUT_DATE, dt_ref)
          ignore(dt_ref.release())
          ignore(boxed.release())
        } catch {
          _ => ()
        }
      None => ()
    }
    match st.aux {
      Some(tp) =>
        com_put_u64(
          tp,
          TIME_PICKER_PUT_TIME,
          winui3_time_of_day_ticks(st.num).reinterpret_as_uint64(),
        ) catch {
          _ => ()
        }
      None => ()
    }
    st.applying = false
  }
  let show_parts = fn(st : WinUI3SysView) {
    let vis = fn(p : @Win32Runtime.ComPtr?, on : Bool) {
      match p {
        Some(c) =>
          (@Microsoft_UI_Xaml.IUIElement::query(c) catch { _ => return }).set_visibility(
            if on {
              @Microsoft_UI_Xaml.Visibility::Visible
            } else {
              @Microsoft_UI_Xaml.Visibility::Collapsed
            },
          ) catch {
            _ => ()
          }
        None => ()
      }
    }
    vis(st.ctrl, st.mode != "time")
    vis(st.aux, st.mode != "date")
  }
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let st = WinUI3SysView::new()
      try {
        let sp_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.StackPanel",
        )
        let sp = @Microsoft_UI_Xaml_Controls.IStackPanel::query(sp_raw)
        sp.set_orientation(@Microsoft_UI_Xaml_Controls.Orientation::Horizontal)
        sp.set_spacing(6.0)
        let kids = match
          @Microsoft_UI_Xaml_Controls.IPanel::query(sp_raw).children() {
          Some(k) => k
          None => @Win32Runtime.raise_hresult(-2147467261)
        }
        let (cdp_raw, cdp) = activate_as(
          "Microsoft.UI.Xaml.Controls.CalendarDatePicker", iid_calendar_date_picker,
        )
        let (tp_raw, tp) = activate_as(
          "Microsoft.UI.Xaml.Controls.TimePicker", iid_time_picker,
        )
        com_put_string(tp, TIME_PICKER_PUT_CLOCK_IDENTIFIER, "24HourClock")
        let cdp_fe = @Microsoft_UI_Xaml.IFrameworkElement::query(cdp_raw)
        cdp_fe.set_width(150.0)
        @Microsoft_UI_Xaml.ivector_append(
          kids,
          @Microsoft_UI_Xaml.IUIElement::query(cdp_raw).as_com(),
        )
        @Microsoft_UI_Xaml.ivector_append(
          kids,
          @Microsoft_UI_Xaml.IUIElement::query(tp_raw).as_com(),
        )
        st.ctrl = Some(cdp)
        st.aux = Some(tp)
        let id = self.register_native_view("date_picker", sp_raw)
        states[id] = st
        show_parts(st)
        sync(st)
        self.subscribe_node_event(
          id,
          cdp,
          CALENDAR_DATE_PICKER_ADD_DATE_CHANGED,
          fn() {
            if st.applying {
              return
            }
            let ymd = match
              (com_get_ptr(cdp, CALENDAR_DATE_PICKER_GET_DATE) catch {
                _ => None
              }) {
              Some(dt_ref) => {
                let ticks = com_get_i64(dt_ref, IREFERENCE_GET_VALUE) catch {
                  _ => 0L
                }
                ignore(dt_ref.release())
                c_ticks_local_ymd(ticks)
              }
              None => 0
            }
            match winui3_with_date(st.num, ymd) {
              Some(ms) if ms != st.num => {
                st.num = ms
                self.emit_event(id, ChangeNum(ms))
              }
              _ => ()
            }
          },
        )
        self.subscribe_node_event(id, tp, TIME_PICKER_ADD_TIME_CHANGED, fn() {
          if st.applying {
            return
          }
          let ticks = com_get_i64(tp, TIME_PICKER_GET_TIME) catch {
            _ => return
          }
          match winui3_with_time_of_day(st.num, ticks) {
            Some(ms) if ms != st.num => {
              st.num = ms
              self.emit_event(id, ChangeNum(ms))
            }
            _ => ()
          }
        })
        id
      } catch {
        _ => self.alloc_node_id()
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        NumValue(ms) => {
          st.num = ms
          sync(st)
        }
        CustomProp("dateMode", Str(m)) => {
          st.mode = m
          show_parts(st)
        }
        CustomProp("dateModeCode", Num(code)) => {
          st.mode = @UiHostCore.date_mode_from_code(code)
          show_parts(st)
        }
        Disabled(b) =>
          for p in [st.ctrl, st.aux] {
            match p {
              Some(c) =>
                match
                  (Some(@Microsoft_UI_Xaml_Controls.IControl::query(c)) catch {
                    _ => None
                  }) {
                  Some(ctrl) => ctrl.set_is_enabled(!b) catch { _ => () }
                  None => ()
                }
              None => ()
            }
          }
        _ => ()
      }
    },
    measure_leaf=fn(id, _aw, _ah) {
      match states.get(id) {
        Some(st) => winui3_date_picker_size(st.mode)
        None => winui3_date_picker_size("date")
      }
    },
    destroy=fn(id) {
      states.remove(id)
      self.destroy_node(id)
    },
    should_recycle=fn(_id) { false },
  )
}

///|
fn WinUI3Surface::make_winui3_color_well_spec(
  self : WinUI3Surface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, WinUI3SysView] = Map([])
  let paint = fn(st : WinUI3SysView) {
    match @UiHostCore.hex_color_channels(st.hex) {
      Some((r, g, b)) => {
        match st.swatch {
          Some(sw) =>
            match
              self.make_brush(b'\xFF', r.to_byte(), g.to_byte(), b.to_byte()) {
              Some(br) => sw.set_background(br) catch { _ => () }
              None => ()
            }
          None => ()
        }
        match st.caption {
          Some(tb) => tb.set_text(st.hex) catch { _ => () }
          None => ()
        }
        match st.ctrl {
          Some(cp) => {
            st.applying = true
            com_put_u64(
              cp,
              COLOR_PICKER_PUT_COLOR,
              winui3_color_u32(255, r, g, b).to_uint64(),
            ) catch {
              _ => ()
            }
            st.applying = false
          }
          None => ()
        }
      }
      None => ()
    }
  }
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let st = WinUI3SysView::new()
      try {
        let btn_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Button",
        )
        let ctrl = @Microsoft_UI_Xaml_Controls.IControl::query(btn_raw)
        ctrl.set_font_size(13.0)
        ctrl.set_padding({ left: 8.0, top: 4.0, right: 10.0, bottom: 4.0, })
        // Content: [swatch] #rrggbb
        let sp_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.StackPanel",
        )
        let sp = @Microsoft_UI_Xaml_Controls.IStackPanel::query(sp_raw)
        sp.set_orientation(@Microsoft_UI_Xaml_Controls.Orientation::Horizontal)
        sp.set_spacing(8.0)
        let kids = match
          @Microsoft_UI_Xaml_Controls.IPanel::query(sp_raw).children() {
          Some(k) => k
          None => @Win32Runtime.raise_hresult(-2147467261)
        }
        let sw_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Border",
        )
        let sw = @Microsoft_UI_Xaml_Controls.IBorder::query(sw_raw)
        sw.set_corner_radius({
          top_left: 3.0,
          top_right: 3.0,
          bottom_right: 3.0,
          bottom_left: 3.0,
        })
        let sw_fe = @Microsoft_UI_Xaml.IFrameworkElement::query(sw_raw)
        sw_fe.set_width(16.0)
        sw_fe.set_height(16.0)
        sw_fe.set_vertical_alignment(
          @Microsoft_UI_Xaml.VerticalAlignment::Center,
        )
        let tb_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.TextBlock",
        )
        let tb = @Microsoft_UI_Xaml_Controls.ITextBlock::query(tb_raw)
        tb.set_font_size(13.0)
        @Microsoft_UI_Xaml.IFrameworkElement::query(tb_raw).set_vertical_alignment(
          @Microsoft_UI_Xaml.VerticalAlignment::Center,
        )
        @Microsoft_UI_Xaml.ivector_append(
          kids,
          @Microsoft_UI_Xaml.IUIElement::query(sw_raw).as_com(),
        )
        @Microsoft_UI_Xaml.ivector_append(
          kids,
          @Microsoft_UI_Xaml.IUIElement::query(tb_raw).as_com(),
        )
        @Microsoft_UI_Xaml_Controls.IContentControl::query(btn_raw).set_content(
          sp_raw,
        )
        // Flyout { ColorPicker }
        let (cp_raw, cp) = activate_as(
          "Microsoft.UI.Xaml.Controls.ColorPicker",
          iid_color_picker,
          factory_iid=iid_color_picker_factory,
        )
        let (fly_raw, fly) = activate_as(
          "Microsoft.UI.Xaml.Controls.Flyout", iid_flyout,
        )
        com_put_ptr(
          fly,
          FLYOUT_PUT_CONTENT,
          @Microsoft_UI_Xaml.IUIElement::query(cp_raw).as_com(),
        )
        @Microsoft_UI_Xaml_Controls.IButton::query(btn_raw).set_flyout(
          fly_raw.query_interface(iid_flyout_base),
        )
        st.ctrl = Some(cp)
        st.swatch = Some(sw)
        st.caption = Some(tb)
        let id = self.register_native_view("color_well", btn_raw)
        states[id] = st
        paint(st)
        self.subscribe_node_event(id, cp, COLOR_PICKER_ADD_COLOR_CHANGED, fn() {
          if st.applying {
            return
          }
          let c = com_get_u32(cp, COLOR_PICKER_GET_COLOR) catch { _ => return }
          let hex = winui3_hex_from_color_u32(c)
          if hex != st.hex {
            st.hex = hex
            paint(st)
            self.emit_event(id, ChangeStr(hex))
          }
        })
        id
      } catch {
        _ => self.alloc_node_id()
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        Value(raw) =>
          match @UiHostCore.normalize_hex_color(raw) {
            Some(hex) => {
              st.hex = hex
              paint(st)
            }
            None => ()
          }
        Disabled(b) => self.set_view_enabled(id, !b)
        _ => ()
      }
    },
    measure_leaf=fn(_id, _aw, _ah) { (120.0, 32.0) },
    destroy=fn(id) {
      states.remove(id)
      self.destroy_node(id)
    },
    should_recycle=fn(_id) { false },
  )
}

///|
priv struct WinUI3SwitchState {
  ts : @Microsoft_UI_Xaml_Controls.IToggleSwitch
  mut checked : Bool
  mut controlled : Bool
  mut disabled : Bool
  mut applying : Bool
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
}

///|
fn WinUI3Surface::make_winui3_switch_spec(
  self : WinUI3Surface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, WinUI3SwitchState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let id = self.alloc_node_id()
      try {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.ToggleSwitch",
        )
        let ts = @Microsoft_UI_Xaml_Controls.IToggleSwitch::query(raw)
        match self.box_str("") {
          Some(empty) => {
            ts.set_on_content(empty) catch {
              _ => ()
            }
            ts.set_off_content(empty) catch {
              _ => ()
            }
          }
          None => ()
        }
        let st : WinUI3SwitchState = {
          ts,
          checked: false,
          controlled: false,
          disabled: false,
          applying: false,
          emit: None,
        }
        states[id] = st
        self.insert_built_node(
          id,
          Custom("switch"),
          WSwitch(ts),
          @Microsoft_UI_Xaml.IUIElement::query(raw),
          @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
        )
        let cb_id = register_event_cb(fn() {
          if st.applying {
            return
          }
          if st.disabled {
            st.applying = true
            ts.set_is_on(st.checked) catch {
              _ => ()
            }
            st.applying = false
            return
          }
          let v = ts.is_on() catch { _ => st.checked }
          if st.controlled {
            st.applying = true
            ts.set_is_on(st.checked) catch {
              _ => ()
            }
            st.applying = false
          } else {
            st.checked = v
          }
          match st.emit {
            Some(f) => f(ChangeBool(v))
            None => ()
          }
        })
        ignore(c_subscribe_event(ts.as_com().raw(), 21, cb_id))
        match self.nodes.get(id) {
          Some(node) => node.event_cb_ids.push(cb_id)
          None => ()
        }
      } catch {
        _ => ()
      }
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
      match prop {
        Checked(b) => {
          st.controlled = true
          st.checked = b
          st.ts.set_is_on(b) catch {
            _ => ()
          }
        }
        Disabled(b) => st.disabled = b
        _ => ()
      }
      st.applying = false
    },
    measure_leaf=fn(id, aw, ah) { self.measure_leaf(id, aw, ah) },
    run_command=fn(id, name, arg) {
      guard states.get(id) is Some(st) else {
        return Err("switch: unknown view id \{id}")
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
            st.applying = true
            st.checked = b
            st.ts.set_is_on(b) catch {
              _ => ()
            }
            st.applying = false
          }
          match st.emit {
            Some(f) => f(ChangeBool(b))
            None => ()
          }
          Ok(Bool(st.checked))
        }
        _ => Err("switch: unknown command \{name}")
      }
    },
    destroy=fn(id) {
      match states.get(id) {
        Some(st) => {
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
    should_recycle=fn(_id) { false },
    controlled_props=["checked"],
  )
}

///|
/// Register the WinUI 3 system extended views on `self` (called by
/// `WinUI3Surface::new`). Names already defined are left untouched, so a
/// host `define_view` (before or after) always wins; a view whose XAML
/// class cannot be activated is left to the portable fallback.
fn WinUI3Surface::register_system_views(self : WinUI3Surface) -> Unit {
  if !self.custom_views.contains("text_area") {
    self.custom_views["text_area"] = self.make_winui3_text_area_spec()
  }
  if !self.custom_views.contains("radio") {
    self.custom_views["radio"] = self.make_winui3_radio_spec()
  }
  if !self.custom_views.contains("stepper") &&
    winui3_class_available("Microsoft.UI.Xaml.Controls.NumberBox") {
    self.custom_views["stepper"] = self.make_winui3_stepper_spec()
  }
  if !self.custom_views.contains("date_picker") &&
    winui3_class_available("Microsoft.UI.Xaml.Controls.CalendarDatePicker") &&
    winui3_class_available("Microsoft.UI.Xaml.Controls.TimePicker") {
    self.custom_views["date_picker"] = self.make_winui3_date_picker_spec()
  }
  if !self.custom_views.contains("color_well") &&
    winui3_class_available("Microsoft.UI.Xaml.Controls.ColorPicker") &&
    winui3_class_available("Microsoft.UI.Xaml.Controls.Flyout") {
    self.custom_views["color_well"] = self.make_winui3_color_well_spec()
  }
  if !self.custom_views.contains("switch") &&
    winui3_class_available("Microsoft.UI.Xaml.Controls.ToggleSwitch") {
    self.custom_views["switch"] = self.make_winui3_switch_spec()
  }
  // Direct2D on a SwapChainPanel (winui3_canvas.mbt); falls back to the
  // "unavailable" label per node when the panel / device cannot be created.
  if !self.custom_views.contains(@UiCanvas.CANVAS_VIEW_NAME) {
    self.custom_views[@UiCanvas.CANVAS_VIEW_NAME] = self.make_winui3_canvas_spec()
  }
}
