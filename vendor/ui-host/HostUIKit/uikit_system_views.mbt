///|
/// Native UIKit mappings for the system extended views (`ui:custom:text_area`
/// `UITextView`, `stepper` `UIStepper`, `date_picker` compact
/// `UIDatePicker`, `color_well` `UIColorWell`, `glass_view`
/// `UIVisualEffectView` with `UIGlassEffect` on iOS 26+ / `UIBlurEffect`
/// otherwise). Props and events keep `HostAppKit/appkit_system_views.mbt`'s
/// wire shape. `radio` has no UIKit control and renders through the portable
/// `UiHostSession` fallback (a `Checkbox` with radio semantics).

///|
priv struct UIKitSystemViewState {
  view : @UIKit.UIView
  text_view : @UIKit.UITextView?
  stepper : @UIKit.UIStepper?
  picker : @UIKit.UIDatePicker?
  well : @UIKit.UIColorWell?
  effect_view : @UIKit.UIVisualEffectView?
  switch_ : @UIKit.UISwitch?
  subs : Array[@Objc2Runtime.Subscription]
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut disabled : Bool
  mut applying : Bool
  mut checked : Bool
  mut controlled : Bool
  mut target_value : Double?
  mut pad_w : Double
  mut pad_h : Double
}

///|
fn new_uikit_system_view_state(
  view : @UIKit.UIView,
  text_view? : @UIKit.UITextView,
  stepper? : @UIKit.UIStepper,
  picker? : @UIKit.UIDatePicker,
  well? : @UIKit.UIColorWell,
  effect_view? : @UIKit.UIVisualEffectView,
  switch_? : @UIKit.UISwitch,
) -> UIKitSystemViewState {
  {
    view,
    text_view,
    stepper,
    picker,
    well,
    effect_view,
    switch_,
    subs: [],
    emit: None,
    disabled: false,
    applying: false,
    checked: false,
    controlled: false,
    target_value: None,
    pad_w: 32.0,
    pad_h: 32.0,
  }
}

///|
fn UIKitSystemViewState::fire(
  self : UIKitSystemViewState,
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
/// iOS body-relative font size for a `nativeControlSize` wire value.
fn uikit_system_font_size(raw : String) -> Double {
  match raw {
    "mini" => 12.0
    "small" => 14.0
    "large" => 19.0
    _ => 17.0
  }
}

///|
/// `UIDatePickerMode` for a `date_picker` `dateMode` wire value.
fn uikit_date_picker_mode(mode : String) -> @UIKit.UIDatePickerMode {
  match mode {
    "time" => @UIKit.UIDatePickerMode::time()
    "datetime" => @UIKit.UIDatePickerMode::date_and_time()
    _ => @UIKit.UIDatePickerMode::date()
  }
}

///|
/// Fallback `UIBlurEffectStyle` for a `glass_view` `material` (pre-iOS 26).
fn uikit_blur_style_for_material(material : String) -> @UIKit.UIBlurEffectStyle {
  match material {
    "clear" => @UIKit.UIBlurEffectStyle::system_ultra_thin_material()
    "thin" | "popover" | "menu" =>
      @UIKit.UIBlurEffectStyle::system_thin_material()
    "thick" | "sheet" => @UIKit.UIBlurEffectStyle::system_thick_material()
    "header" | "titlebar" | "sidebar" =>
      @UIKit.UIBlurEffectStyle::system_chrome_material()
    _ => @UIKit.UIBlurEffectStyle::system_material()
  }
}

///|
fn uikit_glass_effect_for_material(material : String) -> @UIKit.UIVisualEffect {
  if @UIKit.UIGlassEffect::effect_with_style_available() {
    let style = if material == "clear" {
      @UIKit.UIGlassEffectStyle::clear()
    } else {
      @UIKit.UIGlassEffectStyle::regular()
    }
    let glass : @UIKit.UIGlassEffect? = Some(
      @UIKit.UIGlassEffect::effect_with_style(style),
    ) catch {
      _ => None
    }
    match glass {
      Some(g) => return g.as_uivisualeffect()
      None => ()
    }
  }
  @UIKit.UIBlurEffect::effect_with_style(
    uikit_blur_style_for_material(material),
  ).as_uivisualeffect()
}

///|
/// Convert sRGB float components to the `"#rrggbb"` `color_well` wire shape.
fn uikit_rgb_to_hex(r : Double, g : Double, b : Double) -> String {
  let digits = "0123456789abcdef".to_array()
  let sb = StringBuilder()
  sb.write_char('#')
  for v in [r, g, b] {
    let c = (v * 255.0).round().to_int().max(0).min(255)
    sb.write_char(digits[(c >> 4) & 0xF])
    sb.write_char(digits[c & 0xF])
  }
  sb.to_string()
}

///|
/// Parse a `color_well` hex value into sRGB float components.
fn uikit_hex_to_rgb(raw : String) -> (Double, Double, Double)? {
  guard @UiHostCore.normalize_hex_color(raw) is Some(hex) else { return None }
  let cs = hex.to_array()
  fn nib(c : Char) -> Int32 {
    if c >= '0' && c <= '9' {
      c.to_int() - '0'.to_int()
    } else {
      c.to_int() - 'a'.to_int() + 10
    }
  }
  fn byte(i : Int32) -> Double {
    (nib(cs[i]) * 16 + nib(cs[i + 1])).to_double() / 255.0
  }
  Some((byte(1), byte(3), byte(5)))
}

///|
fn uikit_fitting_size(
  view : @UIKit.UIView,
  min_w : Double,
  min_h : Double,
) -> (Double, Double) {
  let sz = view.size_that_fits(@CoreFoundation.CGSize::new(0.0, 0.0))
  (sz.width.max(min_w), sz.height.max(min_h))
}

///|
/// Register `view` as a host node whose session children are parented into
/// `content` (e.g. `UIVisualEffectView.contentView`).
fn UIKitSurface::register_view_with_content(
  self : UIKitSurface,
  view : @UIKit.UIView,
  content : @UIKit.UIView,
) -> Int32 {
  let id = self.alloc_node_id()
  self.nodes.set(
    id,
    make_base_node(id, Custom("external"), view, content_view=content),
  )
  id
}

///|
fn UIKitSurface::system_view_spec(
  self : UIKitSurface,
  build : () -> (Int32, UIKitSystemViewState),
  apply : (UIKitSystemViewState, @UiHostCore.HostProp) -> Unit,
  measure : (UIKitSystemViewState, Double?, Double?) -> (Double, Double),
  run_command? : (UIKitSystemViewState, String, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    String,
  ],
  controlled_props~ : Array[String] = [],
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  ignore(self)
  let states : Map[Int32, UIKitSystemViewState] = Map([])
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
      st.applying = true
      apply(st, prop)
      st.applying = false
    },
    measure_leaf=fn(id, aw, ah) {
      match states.get(id) {
        Some(st) => measure(st, aw, ah)
        None => (0.0, 0.0)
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
      match states.get(id) {
        Some(st) => {
          for sub in st.subs {
            sub.cancel()
          }
          st.subs.clear()
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
    controlled_props~,
  )
}

///|
fn UIKitSurface::make_uikit_text_area_spec(
  self : UIKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let tv = @UIKit.UITextView::new()
      tv.set_editable(true)
      tv.set_selectable(true)
      tv.set_font(Some(@UIKit.UIFont::system_font_of_size(17.0)))
      tv
      .as_uiview()
      .set_background_color(
        Some(@UIKit.UIColor::secondary_system_background_color()),
      )
      tv.as_uiview().layer().set_corner_radius(8.0)
      let id = self.register_view(tv.as_uiview())
      let st = new_uikit_system_view_state(tv.as_uiview(), text_view=tv)
      st.subs.push(
        tv.on_committed_text_changed(fn(_v, txt) { st.fire(Edit(txt)) }),
      )
      (id, st)
    },
    fn(st, prop) {
      guard st.text_view is Some(tv) else { return }
      match prop {
        Value(s) => ignore(tv.set_text_unless_composing(s))
        Placeholder(s) =>
          tv
          .as_uiview()
          .set_accessibility_label(if s.is_empty() { None } else { Some(s) })
        Disabled(b) => {
          st.disabled = b
          tv.set_editable(!b)
        }
        CustomProp("nativeControlSize", Str(sz)) =>
          tv.set_font(
            Some(@UIKit.UIFont::system_font_of_size(uikit_system_font_size(sz))),
          )
        _ => ()
      }
    },
    fn(_st, aw, ah) {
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
/// `UIStepper` clamps `value` into its current range; re-apply the declared
/// value once a bound changes (same reasoning as AppKit's NSStepper).
fn resync_uikit_stepper(st : UIKitSystemViewState) -> Unit {
  match (st.stepper, st.target_value) {
    (Some(sp), Some(v)) => if sp.value() != v { sp.set_value(v) }
    _ => ()
  }
}

///|
fn UIKitSurface::make_uikit_stepper_spec(
  self : UIKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let sp = @UIKit.UIStepper::new()
      sp.set_minimum_value(0.0)
      sp.set_maximum_value(100.0)
      sp.set_step_value(1.0)
      sp.set_wraps(false)
      let id = self.register_view(sp.as_uiview())
      let st = new_uikit_system_view_state(sp.as_uiview(), stepper=sp)
      st.subs.push(
        sp
        .as_uicontrol()
        .on_event(@UIKit.UIControlEvents::value_changed(), fn(_) {
          let v = sp.value()
          st.target_value = Some(v)
          st.fire(ChangeNum(v))
        }),
      )
      (id, st)
    },
    fn(st, prop) {
      guard st.stepper is Some(sp) else { return }
      match prop {
        NumValue(v) => {
          st.target_value = Some(v)
          sp.set_value(v)
        }
        Min(v) => {
          sp.set_minimum_value(v)
          resync_uikit_stepper(st)
        }
        Max(v) => {
          sp.set_maximum_value(v)
          resync_uikit_stepper(st)
        }
        Step(v) => if v > 0.0 { sp.set_step_value(v) }
        Disabled(b) => {
          st.disabled = b
          sp.as_uicontrol().set_enabled(!b)
        }
        _ => ()
      }
    },
    fn(st, _aw, _ah) { uikit_fitting_size(st.view, 94.0, 32.0) },
  )
}

///|
fn UIKitSurface::make_uikit_date_picker_spec(
  self : UIKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let dp = @UIKit.UIDatePicker::new()
      dp.set_preferred_date_picker_style(@UIKit.UIDatePickerStyle::compact())
      dp.set_date_picker_mode(@UIKit.UIDatePickerMode::date())
      let id = self.register_view(dp.as_uiview())
      let st = new_uikit_system_view_state(dp.as_uiview(), picker=dp)
      st.subs.push(
        dp
        .as_uicontrol()
        .on_event(@UIKit.UIControlEvents::value_changed(), fn(_) {
          st.fire(ChangeNum(dp.date().time_interval_since1970() * 1000.0))
        }),
      )
      (id, st)
    },
    fn(st, prop) {
      guard st.picker is Some(dp) else { return }
      match prop {
        NumValue(ms) =>
          dp.set_date(
            @Foundation.NSDate::date_with_time_interval_since1970(ms / 1000.0),
          )
        CustomProp("dateMode", Str(mode)) =>
          dp.set_date_picker_mode(uikit_date_picker_mode(mode))
        CustomProp("dateModeCode", Num(code)) =>
          dp.set_date_picker_mode(
            uikit_date_picker_mode(@UiHostCore.date_mode_from_code(code)),
          )
        Disabled(b) => {
          st.disabled = b
          dp.as_uicontrol().set_enabled(!b)
        }
        _ => ()
      }
    },
    fn(st, _aw, _ah) { uikit_fitting_size(st.view, 110.0, 34.0) },
  )
}

///|
fn UIKitSurface::make_uikit_color_well_spec(
  self : UIKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let cw = @UIKit.UIColorWell::new()
      cw.set_supports_alpha(false)
      let id = self.register_view(cw.as_uiview())
      let st = new_uikit_system_view_state(cw.as_uiview(), well=cw)
      st.subs.push(
        cw
        .as_uicontrol()
        .on_event(@UIKit.UIControlEvents::value_changed(), fn(_) {
          match cw.selected_color() {
            Some(c) => {
              let (ok, r, g, b, _a) = c.get_red_green_blue_alpha()
              if ok {
                st.fire(ChangeStr(uikit_rgb_to_hex(r, g, b)))
              }
            }
            None => ()
          }
        }),
      )
      (id, st)
    },
    fn(st, prop) {
      guard st.well is Some(cw) else { return }
      match prop {
        Value(hex) =>
          match uikit_hex_to_rgb(hex) {
            Some((r, g, b)) =>
              cw.set_selected_color(
                Some(
                  @UIKit.UIColor::color_with_red(r, green=g, blue=b, alpha=1.0),
                ),
              )
            None => ()
          }
        Disabled(b) => {
          st.disabled = b
          cw.as_uicontrol().set_enabled(!b)
        }
        _ => ()
      }
    },
    fn(st, _aw, _ah) { uikit_fitting_size(st.view, 44.0, 44.0) },
  )
}

///|
fn UIKitSurface::make_uikit_glass_view_spec(
  self : UIKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let vev = @UIKit.UIVisualEffectView::new_with_effect(
        Some(uikit_glass_effect_for_material("regular")),
      )
      vev.as_uiview().set_clips_to_bounds(true)
      vev.as_uiview().layer().set_corner_radius(16.0)
      let id = self.register_view_with_content(
        vev.as_uiview(),
        vev.content_view(),
      )
      (id, new_uikit_system_view_state(vev.as_uiview(), effect_view=vev))
    },
    fn(st, prop) {
      guard st.effect_view is Some(vev) else { return }
      match prop {
        CornerRadius(r) => vev.as_uiview().layer().set_corner_radius(r.max(0.0))
        Padding(ins) => {
          st.pad_w = ins.left + ins.right
          st.pad_h = ins.top + ins.bottom
        }
        CustomProp("material", Str(mat)) =>
          vev.set_effect(Some(uikit_glass_effect_for_material(mat)))
        _ => ()
      }
    },
    fn(st, _aw, _ah) { (st.pad_w.max(48.0), st.pad_h.max(48.0)) },
  )
}

///|
fn UIKitSurface::make_uikit_switch_spec(
  self : UIKitSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  self.system_view_spec(
    fn() {
      let sw = @UIKit.UISwitch::new_with_frame(
        @CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0),
      )
      let id = self.register_view(sw.as_uiview())
      let st = new_uikit_system_view_state(sw.as_uiview(), switch_=sw)
      if is_uikit_available() {
        st.subs.push(
          sw
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::value_changed(), fn(_) {
            if st.applying {
              return
            }
            if st.disabled {
              st.applying = true
              sw.set_on(st.checked)
              st.applying = false
              return
            }
            let on = sw.is_on()
            if st.controlled {
              st.applying = true
              sw.set_on(st.checked)
              st.applying = false
            } else {
              st.checked = on
            }
            st.fire(ChangeBool(on))
          }),
        )
      }
      (id, st)
    },
    fn(st, prop) {
      guard st.switch_ is Some(sw) else { return }
      match prop {
        Checked(b) => {
          st.controlled = true
          st.checked = b
          sw.set_on(b)
        }
        Disabled(b) => {
          st.disabled = b
          sw.as_uicontrol().set_enabled(!b)
        }
        Title(t) =>
          sw
          .as_uiview()
          .set_accessibility_label(if t.is_empty() { None } else { Some(t) })
        _ => ()
      }
    },
    fn(st, _aw, _ah) { uikit_fitting_size(st.view, 51.0, 31.0) },
    run_command=fn(st, name, arg) {
      guard st.switch_ is Some(sw) else {
        return Err("switch: missing UISwitch handle")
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
            sw.set_on(b)
            st.applying = false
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
/// Register the UIKit-native system extended views (plus `ui:custom:switch`) on
/// `self` (called by `UIKitSurface::new`). Names already defined are left
/// untouched, so a host `define_view` (before or after) always wins. `radio` is
/// left to the portable `UiHostSession` fallback.
pub fn UIKitSurface::register_system_views(self : UIKitSurface) -> Unit {
  let specs : Array[(String, () -> @UiHostCore.HostCustomViewSpec[Int32])] = [
    ("text_area", fn() { self.make_uikit_text_area_spec() }),
    ("stepper", fn() { self.make_uikit_stepper_spec() }),
    ("date_picker", fn() { self.make_uikit_date_picker_spec() }),
    ("color_well", fn() { self.make_uikit_color_well_spec() }),
    ("glass_view", fn() { self.make_uikit_glass_view_spec() }),
    ("switch", fn() { self.make_uikit_switch_spec() }),
  ]
  for entry in specs {
    if !self.custom_views.contains(entry.0) {
      self.custom_views[entry.0] = (entry.1)()
    }
  }
}
