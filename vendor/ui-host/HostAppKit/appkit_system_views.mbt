///|
/// Built-in AppKit `HostCustomViewSpec` implementations backing the 6 macOS
/// system extended views (`ui:custom:text_area`, `radio`, `stepper`,
/// `date_picker`, `color_well`, `glass_view`) with real AppKit views, IME
/// `has_marked_text` safety, event routing, and non-zero intrinsic
/// `measure_leaf`. Every `AppKitSurface` constructor registers them, so both
/// `opraying/ui-native` (`UiAppKit`) and engine guests driving `HostAppKit`
/// directly (e.g. Hermes) get the same native controls.

///|
fn parse_appkit_control_size(raw : String) -> @AppKit.NSControlSize {
  match raw {
    "mini" => @AppKit.NSControlSize::mini()
    "small" => @AppKit.NSControlSize::small()
    "large" => @AppKit.NSControlSize::large()
    _ => @AppKit.NSControlSize::regular()
  }
}

///|
fn font_size_for_control_size(raw : String) -> Double {
  match raw {
    "mini" => 10.0
    "small" => 11.0
    "large" => 15.0
    _ => 13.0
  }
}

///|
fn hex_nibble(c : Char) -> Int32? {
  if c >= '0' && c <= '9' {
    Some(c.to_int() - '0'.to_int())
  } else if c >= 'a' && c <= 'f' {
    Some(c.to_int() - 'a'.to_int() + 10)
  } else if c >= 'A' && c <= 'F' {
    Some(c.to_int() - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
fn parse_hex_byte(hi : Char, lo : Char) -> Double? {
  match (hex_nibble(hi), hex_nibble(lo)) {
    (Some(h), Some(l)) => Some((h * 16 + l).to_double() / 255.0)
    _ => None
  }
}

///|
fn parse_hex_nscolor(raw : String) -> @AppKit.NSColor? {
  let trimmed = raw.trim().to_owned()
  let body = match trimmed.strip_prefix("#") {
    Some(rest) => rest.to_owned()
    None => trimmed
  }
  let chars = body.to_array()
  if chars.length() == 3 {
    match
      (
        parse_hex_byte(chars[0], chars[0]),
        parse_hex_byte(chars[1], chars[1]),
        parse_hex_byte(chars[2], chars[2]),
      ) {
      (Some(r), Some(g), Some(b)) =>
        Some(
          @AppKit.NSColor::color_with_srgb_red(r, green=g, blue=b, alpha=1.0),
        )
      _ => None
    }
  } else if chars.length() == 6 {
    match
      (
        parse_hex_byte(chars[0], chars[1]),
        parse_hex_byte(chars[2], chars[3]),
        parse_hex_byte(chars[4], chars[5]),
      ) {
      (Some(r), Some(g), Some(b)) =>
        Some(
          @AppKit.NSColor::color_with_srgb_red(r, green=g, blue=b, alpha=1.0),
        )
      _ => None
    }
  } else if chars.length() == 8 {
    match
      (
        parse_hex_byte(chars[0], chars[1]),
        parse_hex_byte(chars[2], chars[3]),
        parse_hex_byte(chars[4], chars[5]),
        parse_hex_byte(chars[6], chars[7]),
      ) {
      (Some(r), Some(g), Some(b), Some(a)) =>
        Some(@AppKit.NSColor::color_with_srgb_red(r, green=g, blue=b, alpha=a))
      _ => None
    }
  } else {
    None
  }
}

///|
fn byte_to_hex(v : Double) -> String {
  let digits = "0123456789abcdef".to_array()
  let clamped = (v * 255.0).round().to_int().max(0).min(255)
  let sb = StringBuilder()
  sb.write_char(digits[(clamped >> 4) & 0xF])
  sb.write_char(digits[clamped & 0xF])
  sb.to_string()
}

///|
fn nscolor_to_hex(col : @AppKit.NSColor) -> String {
  let srgb = match
    col.color_using_color_space(@AppKit.NSColorSpace::s_rgb_color_space()) {
    Some(c) => c
    None => col
  }
  let r = byte_to_hex(srgb.red_component())
  let g = byte_to_hex(srgb.green_component())
  let b = byte_to_hex(srgb.blue_component())
  "#\{r}\{g}\{b}"
}

///|
priv struct AppKitTextAreaState {
  scroll_view : @AppKit.NSScrollView
  text_view : @AppKit.NSTextView
  mut sub : @Objc2Runtime.Subscription?
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut applying : Bool
  mut prop_w : Double
  mut prop_h : Double
}

///|
fn make_text_area_spec(
  surface : AppKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, AppKitTextAreaState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let sv = @AppKit.NSScrollView::new()
      sv.set_has_vertical_scroller(true)
      sv.set_scroller_style(@AppKit.NSScrollerStyle::overlay())
      sv.set_border_type(@AppKit.NSBorderType::bezel_border())
      sv.set_draws_background(true)
      let tv = @AppKit.NSTextView::new()
      tv.set_editable(true)
      tv.set_selectable(true)
      tv.set_rich_text(false)
      tv.as_nstext().set_vertically_resizable(true)
      tv.as_nstext().set_horizontally_resizable(false)
      tv.as_nstext().set_font(Some(@AppKit.NSFont::system_font_of_size(13.0)))
      match tv.text_container() {
        Some(tc) => tc.set_width_tracks_text_view(true)
        None => ()
      }
      sv.set_document_view(Some(tv.as_nsview()))
      let id = surface.register_view(sv.as_nsview())
      let st : AppKitTextAreaState = {
        scroll_view: sv,
        text_view: tv,
        sub: None,
        emit: None,
        applying: false,
        prop_w: 0.0,
        prop_h: 0.0,
      }
      st.sub = Some(
        tv.on_committed_text_changed(fn(_v, txt) {
          if !st.applying {
            match st.emit {
              Some(f) => f(Edit(txt))
              None => ()
            }
          }
        }),
      )
      states[id] = st
      id
    },
    attach=fn(id, emit) {
      match states.get(id) {
        Some(st) => st.emit = Some(emit)
        None => ()
      }
    },
    measure_leaf=fn(id, avail_w, avail_h) {
      match states.get(id) {
        Some(st) => {
          let w = if st.prop_w > 0.0 {
            st.prop_w
          } else {
            match avail_w {
              Some(aw) if aw > 0.0 => aw.min(240.0).max(120.0)
              _ => 240.0
            }
          }
          let h = if st.prop_h > 0.0 {
            st.prop_h
          } else {
            match avail_h {
              Some(ah) if ah > 0.0 => ah.min(96.0).max(60.0)
              _ => 96.0
            }
          }
          (w, h)
        }
        None => (240.0, 96.0)
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        Value(s) => {
          st.applying = true
          ignore(st.text_view.set_text_unless_composing(s))
          st.applying = false
        }
        Placeholder(s) =>
          st.text_view
          .as_nsview()
          .as_nsaccessibility()
          .set_accessibility_placeholder_value(
            if s.is_empty() {
              None
            } else {
              Some(@Foundation.NSString::of(s))
            },
          )
        Disabled(b) => st.text_view.set_editable(!b)
        CustomProp("nativeControlSize", Str(sz)) =>
          st.text_view
          .as_nstext()
          .set_font(
            Some(
              @AppKit.NSFont::system_font_of_size(
                font_size_for_control_size(sz),
              ),
            ),
          )
        Width(w) | CustomProp("width", Num(w)) => st.prop_w = w
        Height(h) | CustomProp("height", Num(h)) => st.prop_h = h
        _ => ()
      }
    },
    set_frame=fn(id, _x, _y, w, h) {
      guard states.get(id) is Some(st) else { return }
      let cw = w.max(0.0)
      let ch = h.max(0.0)
      st.text_view.as_nsview().set_frame_rect(0.0, 0.0, cw, ch)
      match st.text_view.text_container() {
        Some(tc) =>
          tc.set_container_size(@CoreFoundation.CGSize::new(cw, 1.0e7))
        None => ()
      }
      let _ = st.scroll_view
    },
    destroy=fn(id) {
      match states.get(id) {
        Some(st) => {
          match st.sub {
            Some(s) => s.cancel()
            None => ()
          }
          st.sub = None
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
  )
}

///|
priv struct AppKitRadioState {
  button : @AppKit.NSButton
  mut sub : @Objc2Runtime.Subscription?
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut disabled : Bool
  mut prop_w : Double
  mut prop_h : Double
}

///|
fn make_radio_spec(
  surface : AppKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, AppKitRadioState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let btn = @AppKit.NSButton::radio_button_with_title("")
      let id = surface.register_view(btn.as_nsview())
      let st : AppKitRadioState = {
        button: btn,
        sub: None,
        emit: None,
        disabled: false,
        prop_w: 0.0,
        prop_h: 0.0,
      }
      st.sub = Some(
        btn.on_click(fn(_b) {
          if !st.disabled {
            match st.emit {
              Some(f) => f(Press)
              None => ()
            }
          }
        }),
      )
      states[id] = st
      id
    },
    attach=fn(id, emit) {
      match states.get(id) {
        Some(st) => st.emit = Some(emit)
        None => ()
      }
    },
    measure_leaf=fn(id, _aw, _ah) {
      match states.get(id) {
        Some(st) => {
          let fs = st.button.as_nsview().fitting_size()
          let w = if st.prop_w > 0.0 { st.prop_w } else { fs.width.max(22.0) }
          let h = if st.prop_h > 0.0 { st.prop_h } else { fs.height.max(18.0) }
          (w, h)
        }
        None => (22.0, 18.0)
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        Title(t) => st.button.set_title(t)
        Checked(b) => st.button.set_state(if b { 1L } else { 0L })
        Disabled(b) => {
          st.disabled = b
          st.button.as_nscontrol().set_enabled(!b)
        }
        CustomProp("nativeControlSize", Str(sz)) =>
          st.button
          .as_nscontrol()
          .set_control_size(parse_appkit_control_size(sz))
        Width(w) | CustomProp("width", Num(w)) => st.prop_w = w
        Height(h) | CustomProp("height", Num(h)) => st.prop_h = h
        _ => ()
      }
    },
    destroy=fn(id) {
      match states.get(id) {
        Some(st) => {
          match st.sub {
            Some(s) => s.cancel()
            None => ()
          }
          st.sub = None
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
  )
}

///|
priv struct AppKitStepperState {
  stepper : @AppKit.NSStepper
  mut sub : @Objc2Runtime.Subscription?
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut disabled : Bool
  mut target_value : Double?
  mut prop_w : Double
  mut prop_h : Double
}

///|
/// `NSStepper` clamps `doubleValue` into its current `[minValue, maxValue]`
/// range (default `[0.0, 100.0]`). Since `UiNativeSystem::stepper` emits
/// `num_value` before `min`/`max`, re-apply the declared `target_value` once
/// either bound updates so out-of-default-range values (e.g. `value=150` with
/// `min=100, max=200`) are not left clamped at `100.0`.
fn resync_stepper_value(st : AppKitStepperState) -> Unit {
  match st.target_value {
    Some(v) =>
      if st.stepper.as_nscontrol().double_value() != v {
        st.stepper.as_nscontrol().set_double_value(v)
      }
    None => ()
  }
}

///|
fn make_stepper_spec(
  surface : AppKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, AppKitStepperState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let sp = @AppKit.NSStepper::new()
      sp.set_min_value(0.0)
      sp.set_max_value(100.0)
      sp.set_increment(1.0)
      sp.set_value_wraps(false)
      let id = surface.register_view(sp.as_nsview())
      let st : AppKitStepperState = {
        stepper: sp,
        sub: None,
        emit: None,
        disabled: false,
        target_value: None,
        prop_w: 0.0,
        prop_h: 0.0,
      }
      st.sub = Some(
        sp
        .as_nscontrol()
        .on_action(fn(c) {
          if !st.disabled {
            let v = c.double_value()
            st.target_value = Some(v)
            match st.emit {
              Some(f) => f(ChangeNum(v))
              None => ()
            }
          }
        }),
      )
      states[id] = st
      id
    },
    attach=fn(id, emit) {
      match states.get(id) {
        Some(st) => st.emit = Some(emit)
        None => ()
      }
    },
    measure_leaf=fn(id, _aw, _ah) {
      match states.get(id) {
        Some(st) => {
          let fs = st.stepper.as_nsview().fitting_size()
          let w = if st.prop_w > 0.0 { st.prop_w } else { fs.width.max(19.0) }
          let h = if st.prop_h > 0.0 { st.prop_h } else { fs.height.max(24.0) }
          (w, h)
        }
        None => (19.0, 24.0)
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        NumValue(v) => {
          st.target_value = Some(v)
          st.stepper.as_nscontrol().set_double_value(v)
        }
        Min(v) => {
          st.stepper.set_min_value(v)
          resync_stepper_value(st)
        }
        Max(v) => {
          st.stepper.set_max_value(v)
          resync_stepper_value(st)
        }
        Step(v) if v > 0.0 => st.stepper.set_increment(v)
        Disabled(b) => {
          st.disabled = b
          st.stepper.as_nscontrol().set_enabled(!b)
        }
        CustomProp("nativeControlSize", Str(sz)) =>
          st.stepper
          .as_nscontrol()
          .set_control_size(parse_appkit_control_size(sz))
        Width(w) | CustomProp("width", Num(w)) => st.prop_w = w
        Height(h) | CustomProp("height", Num(h)) => st.prop_h = h
        _ => ()
      }
    },
    destroy=fn(id) {
      match states.get(id) {
        Some(st) => {
          match st.sub {
            Some(s) => s.cancel()
            None => ()
          }
          st.sub = None
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
  )
}

///|
priv struct AppKitDatePickerState {
  picker : @AppKit.NSDatePicker
  mut sub : @Objc2Runtime.Subscription?
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut disabled : Bool
  mut prop_w : Double
  mut prop_h : Double
}

///|
fn date_elements_for_mode(
  mode : String,
) -> @Objc2Runtime.Bitflags[@AppKit.NSDatePickerElementFlags] {
  match mode {
    "time" => @AppKit.NSDatePickerElementFlags::hour_minute()
    "datetime" =>
      @AppKit.NSDatePickerElementFlags::year_month_day().insert(
        @AppKit.NSDatePickerElementFlags::hour_minute(),
      )
    _ => @AppKit.NSDatePickerElementFlags::year_month_day()
  }
}

///|
fn make_date_picker_spec(
  surface : AppKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, AppKitDatePickerState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let dp = @AppKit.NSDatePicker::new()
      dp.set_date_picker_style(
        @AppKit.NSDatePickerStyle::text_field_and_stepper(),
      )
      dp.set_date_picker_elements(
        @AppKit.NSDatePickerElementFlags::year_month_day(),
      )
      let id = surface.register_view(dp.as_nsview())
      let st : AppKitDatePickerState = {
        picker: dp,
        sub: None,
        emit: None,
        disabled: false,
        prop_w: 0.0,
        prop_h: 0.0,
      }
      st.sub = Some(
        dp
        .as_nscontrol()
        .on_action(fn(_c) {
          if !st.disabled {
            let ms = st.picker.date_value().time_interval_since1970() * 1000.0
            match st.emit {
              Some(f) => f(ChangeNum(ms))
              None => ()
            }
          }
        }),
      )
      states[id] = st
      id
    },
    attach=fn(id, emit) {
      match states.get(id) {
        Some(st) => st.emit = Some(emit)
        None => ()
      }
    },
    measure_leaf=fn(id, _aw, _ah) {
      match states.get(id) {
        Some(st) => {
          let fs = st.picker.as_nsview().fitting_size()
          let w = if st.prop_w > 0.0 { st.prop_w } else { fs.width.max(110.0) }
          let h = if st.prop_h > 0.0 { st.prop_h } else { fs.height.max(24.0) }
          (w, h)
        }
        None => (110.0, 24.0)
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        NumValue(ms) =>
          st.picker.set_date_value(
            @Foundation.NSDate::date_with_time_interval_since1970(ms / 1000.0),
          )
        CustomProp("dateMode", Str(mode)) =>
          st.picker.set_date_picker_elements(date_elements_for_mode(mode))
        CustomProp("dateModeCode", Num(code)) => {
          let mode = if code == 1.0 {
            "time"
          } else if code == 2.0 {
            "datetime"
          } else {
            "date"
          }
          st.picker.set_date_picker_elements(date_elements_for_mode(mode))
        }
        Disabled(b) => {
          st.disabled = b
          st.picker.as_nscontrol().set_enabled(!b)
        }
        CustomProp("nativeControlSize", Str(sz)) =>
          st.picker
          .as_nscontrol()
          .set_control_size(parse_appkit_control_size(sz))
        Width(w) | CustomProp("width", Num(w)) => st.prop_w = w
        Height(h) | CustomProp("height", Num(h)) => st.prop_h = h
        _ => ()
      }
    },
    destroy=fn(id) {
      match states.get(id) {
        Some(st) => {
          match st.sub {
            Some(s) => s.cancel()
            None => ()
          }
          st.sub = None
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
  )
}

///|
priv struct AppKitColorWellState {
  well : @AppKit.NSColorWell
  mut sub : @Objc2Runtime.Subscription?
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut disabled : Bool
  mut prop_w : Double
  mut prop_h : Double
}

///|
fn make_color_well_spec(
  surface : AppKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, AppKitColorWellState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let cw = @AppKit.NSColorWell::new()
      let id = surface.register_view(cw.as_nsview())
      let st : AppKitColorWellState = {
        well: cw,
        sub: None,
        emit: None,
        disabled: false,
        prop_w: 0.0,
        prop_h: 0.0,
      }
      st.sub = Some(
        cw
        .as_nscontrol()
        .on_action(fn(_c) {
          if !st.disabled {
            match st.emit {
              Some(f) => f(ChangeStr(nscolor_to_hex(st.well.color())))
              None => ()
            }
          }
        }),
      )
      states[id] = st
      id
    },
    attach=fn(id, emit) {
      match states.get(id) {
        Some(st) => st.emit = Some(emit)
        None => ()
      }
    },
    measure_leaf=fn(id, _aw, _ah) {
      match states.get(id) {
        Some(st) => {
          let fs = st.well.as_nsview().fitting_size()
          let w = if st.prop_w > 0.0 { st.prop_w } else { fs.width.max(44.0) }
          let h = if st.prop_h > 0.0 { st.prop_h } else { fs.height.max(24.0) }
          (w, h)
        }
        None => (44.0, 24.0)
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        Value(hex) =>
          match parse_hex_nscolor(hex) {
            Some(c) => st.well.set_color(c)
            None => ()
          }
        Disabled(b) => {
          st.disabled = b
          st.well.as_nscontrol().set_enabled(!b)
        }
        CustomProp("nativeControlSize", Str(sz)) =>
          st.well.as_nscontrol().set_control_size(parse_appkit_control_size(sz))
        Width(w) | CustomProp("width", Num(w)) => st.prop_w = w
        Height(h) | CustomProp("height", Num(h)) => st.prop_h = h
        _ => ()
      }
    },
    destroy=fn(id) {
      match states.get(id) {
        Some(st) => {
          match st.sub {
            Some(s) => s.cancel()
            None => ()
          }
          st.sub = None
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
  )
}

///|
priv struct AppKitGlassState {
  glass : @AppKit.NSGlassEffectView?
  visual_effect : @AppKit.NSVisualEffectView?
  mut corner_radius : Double
  mut pad_x : Double
  mut pad_y : Double
  mut prop_w : Double
  mut prop_h : Double
}

///|
fn visual_effect_material_for(raw : String) -> @AppKit.NSVisualEffectMaterial {
  match raw {
    "sidebar" => @AppKit.NSVisualEffectMaterial::sidebar()
    "popover" => @AppKit.NSVisualEffectMaterial::popover()
    "menu" => @AppKit.NSVisualEffectMaterial::menu()
    "sheet" => @AppKit.NSVisualEffectMaterial::sheet()
    "header" => @AppKit.NSVisualEffectMaterial::header_view()
    "titlebar" => @AppKit.NSVisualEffectMaterial::titlebar()
    "clear" => @AppKit.NSVisualEffectMaterial::under_window_background()
    _ => @AppKit.NSVisualEffectMaterial::hud_window()
  }
}

///|
fn apply_glass_corner_radius(st : AppKitGlassState) -> Unit {
  let r = st.corner_radius.max(0.0)
  match st.glass {
    Some(gv) => gv.set_corner_radius(r) catch { _ => () }
    None => ()
  }
  match st.visual_effect {
    Some(vev) =>
      match vev.as_nsview().ensure_layer() {
        Some(layer) =>
          @QuartzCore.CATransaction::without_actions(fn() {
            layer.set_corner_radius(r)
            layer.set_masks_to_bounds(true)
          })
        None => ()
      }
    None => ()
  }
}

///|
fn make_glass_view_spec(
  surface : AppKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, AppKitGlassState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let (id, host_view) = surface.create_custom_view(name="glass_view")
      host_view.set_wants_layer(true)
      let glass_opt : @AppKit.NSGlassEffectView? = if @AppKit.NSGlassEffectView::new_available() {
        Some(@AppKit.NSGlassEffectView::new()) catch {
          _ => None
        }
      } else {
        None
      }
      let vev_opt : @AppKit.NSVisualEffectView? = match glass_opt {
        Some(gv) => {
          gv.set_style(@AppKit.NSGlassEffectViewStyle::regular()) catch {
            _ => ()
          }
          gv.set_corner_radius(16.0) catch {
            _ => ()
          }
          host_view.add_subview_positioned(
            gv.as_nsview(),
            @AppKit.NSWindowOrderingMode::below(),
          )
          None
        }
        None => {
          let vev = @AppKit.NSVisualEffectView::new()
          vev.set_material(@AppKit.NSVisualEffectMaterial::hud_window())
          vev.set_blending_mode(
            @AppKit.NSVisualEffectBlendingMode::within_window(),
          )
          vev.set_state(@AppKit.NSVisualEffectState::active())
          match vev.as_nsview().ensure_layer() {
            Some(layer) =>
              @QuartzCore.CATransaction::without_actions(fn() {
                layer.set_corner_radius(16.0)
                layer.set_masks_to_bounds(true)
              })
            None => ()
          }
          host_view.add_subview_positioned(
            vev.as_nsview(),
            @AppKit.NSWindowOrderingMode::below(),
          )
          Some(vev)
        }
      }
      states[id] = {
        glass: glass_opt,
        visual_effect: vev_opt,
        corner_radius: 16.0,
        pad_x: 32.0,
        pad_y: 32.0,
        prop_w: 0.0,
        prop_h: 0.0,
      }
      id
    },
    measure_leaf=fn(id, _aw, _ah) {
      match states.get(id) {
        Some(st) => {
          let w = if st.prop_w > 0.0 { st.prop_w } else { st.pad_x.max(48.0) }
          let h = if st.prop_h > 0.0 { st.prop_h } else { st.pad_y.max(48.0) }
          (w, h)
        }
        None => (48.0, 48.0)
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        CornerRadius(r) => {
          st.corner_radius = r
          apply_glass_corner_radius(st)
        }
        Padding(ins) => {
          st.pad_x = ins.left + ins.right
          st.pad_y = ins.top + ins.bottom
        }
        CustomProp("material", Str(mat)) => {
          match st.glass {
            Some(gv) => {
              let style = if mat == "clear" {
                @AppKit.NSGlassEffectViewStyle::clear()
              } else {
                @AppKit.NSGlassEffectViewStyle::regular()
              }
              gv.set_style(style) catch {
                _ => ()
              }
            }
            None => ()
          }
          match st.visual_effect {
            Some(vev) => vev.set_material(visual_effect_material_for(mat))
            None => ()
          }
        }
        Width(w) | CustomProp("width", Num(w)) => st.prop_w = w
        Height(h) | CustomProp("height", Num(h)) => st.prop_h = h
        _ => ()
      }
    },
    set_frame=fn(id, _x, _y, w, h) {
      guard states.get(id) is Some(st) else { return }
      let cw = w.max(0.0)
      let ch = h.max(0.0)
      match st.glass {
        Some(gv) => gv.as_nsview().set_frame_rect(0.0, 0.0, cw, ch)
        None => ()
      }
      match st.visual_effect {
        Some(vev) => vev.as_nsview().set_frame_rect(0.0, 0.0, cw, ch)
        None => ()
      }
    },
    destroy=fn(id) {
      match states.get(id) {
        Some(st) => {
          match st.glass {
            Some(gv) => gv.as_nsview().remove_from_superview()
            None => ()
          }
          match st.visual_effect {
            Some(vev) => vev.as_nsview().remove_from_superview()
            None => ()
          }
          states.remove(id)
        }
        None => ()
      }
    },
  )
}

///|
/// Register the 6 macOS system extended views (`text_area`, `radio`,
/// `stepper`, `date_picker`, `color_well`, `glass_view`) on `surface`.
///
/// Called by every `AppKitSurface` constructor. Names already defined on
/// `surface` are left untouched, so repeated calls never clobber live view
/// state and a host-supplied `define_view` (before or after) always wins.
pub fn register_system_views(surface : AppKitSurface) -> Unit {
  let existing = surface.custom_views
  if !existing.contains("text_area") {
    surface.define_view("text_area", make_text_area_spec(surface))
  }
  if !existing.contains("radio") {
    surface.define_view("radio", make_radio_spec(surface))
  }
  if !existing.contains("stepper") {
    surface.define_view("stepper", make_stepper_spec(surface))
  }
  if !existing.contains("date_picker") {
    surface.define_view("date_picker", make_date_picker_spec(surface))
  }
  if !existing.contains("color_well") {
    surface.define_view("color_well", make_color_well_spec(surface))
  }
  if !existing.contains("glass_view") {
    surface.define_view("glass_view", make_glass_view_spec(surface))
  }
}
