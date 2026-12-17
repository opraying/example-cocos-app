///|
/// Portable standalone OS-native system controls (`opraying/ui-kit/UiKitSystem`).
/// Emits canonical `ui:*` ViewNodes with `ChromeMode::System` and zero `ui-native` dependency.

///|
fn[Msg, R] apply_system_identity(
  builder : @Ui.ViewBuilder[Msg, R],
  key : String?,
  testid : String?,
  ref_ : @Ui.ElemRef[Unit]?,
  tooltip : String?,
  disabled : Bool?,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  match key {
    Some(k) if !k.is_empty() => b = b.key(k)
    _ => ()
  }
  match testid {
    Some(id) if !id.is_empty() =>
      b = b.attr("data-testid", id).prop_str("testid", id)
    _ => ()
  }
  match ref_ {
    Some(r) => b = b.ref_(r)
    None => ()
  }
  match tooltip {
    Some(t) => b = b.attr("title", t).prop_str("tooltip", t)
    None => ()
  }
  match disabled {
    Some(d) => b = b.bool_attr("disabled", d).prop_bool("disabled", d)
    None => ()
  }
  b
}

///|
fn[Msg, R] apply_system_layout(
  builder : @Ui.ViewBuilder[Msg, R],
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  match width {
    Some(v) => b = b.prop_num("width", v)
    None => ()
  }
  match height {
    Some(v) => b = b.prop_num("height", v)
    None => ()
  }
  match min_width {
    Some(v) => b = b.prop_num("min_width", v)
    None => ()
  }
  match max_width {
    Some(v) => b = b.prop_num("max_width", v)
    None => ()
  }
  match min_height {
    Some(v) => b = b.prop_num("min_height", v)
    None => ()
  }
  match max_height {
    Some(v) => b = b.prop_num("max_height", v)
    None => ()
  }
  match grow {
    Some(g) => b = b.prop_bool("grow", g)
    None => ()
  }
  match flex_grow {
    Some(v) => b = b.prop_num("flex_grow", v)
    None => ()
  }
  match flex_shrink {
    Some(v) => b = b.prop_num("flex_shrink", v)
    None => ()
  }
  b
}

///|
fn effective_size(
  control_size : SystemControlSize?,
  size : SystemControlSize?,
) -> SystemControlSize? {
  match size {
    Some(s) => Some(s)
    None => control_size
  }
}

///|
fn effective_testid(testid : String?, id : String) -> String? {
  match testid {
    Some(t) if !t.is_empty() => Some(t)
    _ => if !id.is_empty() { Some(id) } else { None }
  }
}

///|
fn[Msg, R] apply_unit_events(
  builder : @Ui.ViewBuilder[Msg, R],
  event_name : String,
  on_msg : Msg?,
  on_unit : (() -> Unit)?,
  disabled : Bool?,
  msg_when_disabled~ : Bool = true,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  let is_dis = disabled.unwrap_or(false)
  match on_msg {
    Some(m) if msg_when_disabled || !is_dis =>
      b = b.on_ex(event_name, fn(_) { Some(m) })
    _ => ()
  }
  match on_unit {
    Some(cb) if !is_dis =>
      b = b.on_ex(event_name, fn(_) {
        cb()
        None
      })
    _ => ()
  }
  b
}

///|
fn[Msg, T, R] apply_payload_events(
  builder : @Ui.ViewBuilder[Msg, R],
  event_name : String,
  extract : (@Ui.DomEventPayload) -> T?,
  on_msg : ((T) -> Msg)?,
  on_unit : ((T) -> Unit)?,
  disabled : Bool?,
  msg_when_disabled~ : Bool = true,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = builder
  let is_dis = disabled.unwrap_or(false)
  match on_msg {
    Some(f) if msg_when_disabled || !is_dis =>
      b = b.on_ex(event_name, fn(p) { extract(p).map(f) })
    _ => ()
  }
  match on_unit {
    Some(cb) if !is_dis =>
      b = b.on_ex(event_name, fn(p) {
        match extract(p) {
          Some(v) => cb(v)
          None => ()
        }
        None
      })
    _ => ()
  }
  b
}

///|
/// Standalone OS-native push / glass / toolbar / accent button.
pub fn[Msg, R] button(
  title : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  bezel~ : SystemBezel = Automatic,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  symbol? : String,
  tint? : ColorToken,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  flex_grow? : Double,
  flex_shrink? : Double,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Button.tag())
    .attr("role", "button")
    .attr("aria-label", title)
    .prop_str("title", title)
    .prop_str("chrome", system_chrome_wire(Button(bezel.to_fabric()), eff_sz))
  b = apply_unit_events(b, "click", on_press, on_click, disabled)
  match bezel.to_variant_token() {
    Some(v) => b = b.prop_str("variant", v)
    None => ()
  }
  match symbol {
    Some(s) => b = b.prop_str("symbol", s)
    None => ()
  }
  match tint {
    Some(c) => b = b.prop_str("color", c.to_token())
    None => ()
  }
  b = apply_system_identity(
    apply_system_layout(
      b,
      width?,
      height?,
      min_width?,
      max_width?,
      min_height?,
      max_height?,
      grow?,
      flex_grow?,
      flex_shrink?,
    ),
    key,
    eff_tid,
    ref_,
    tooltip,
    disabled,
  )
  b.text_child(title)
}

///|
/// Standalone OS-native checkbox.
pub fn[Msg, R] checkbox(
  title : String,
  checked~ : Bool = false,
  on_change? : (Bool) -> Msg,
  on_toggle? : (Bool) -> Unit,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  tint? : ColorToken,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Checkbox.tag())
    .attr("role", "checkbox")
    .attr("aria-label", title)
    .attr("aria-checked", if checked { "true" } else { "false" })
    .prop_str("title", title)
    .prop_bool("checked", checked)
    .prop_str("chrome", system_chrome_wire(Checkbox, eff_sz))
  b = apply_payload_events(
    b,
    "change",
    fn(p) { Some(p.checked()) },
    on_change,
    on_toggle,
    disabled,
  )
  match tint {
    Some(c) => b = b.prop_str("color", c.to_token())
    None => ()
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, height?, grow?),
    key,
    eff_tid,
    ref_,
    tooltip,
    disabled,
  )
  b.text_child(title)
}

///|
/// Standalone OS-native toggle switch.
pub fn[Msg, R] switch(
  checked~ : Bool = false,
  on_change? : (Bool) -> Msg,
  on_toggle? : (Bool) -> Unit,
  title? : String,
  label~ : String = "",
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  tint? : ColorToken,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let eff_title = match title {
    Some(t) if !t.is_empty() => Some(t)
    _ => if !label.is_empty() { Some(label) } else { None }
  }
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Switch.tag())
    .attr("role", "switch")
    .attr("aria-checked", if checked { "true" } else { "false" })
    .prop_bool("checked", checked)
    .prop_str("chrome", system_chrome_wire(Switch, eff_sz))
  b = apply_payload_events(
    b,
    "change",
    fn(p) { Some(p.checked()) },
    on_change,
    on_toggle,
    disabled,
  )
  match eff_title {
    Some(t) => b = b.attr("aria-label", t).prop_str("title", t)
    None => ()
  }
  match tint {
    Some(c) => b = b.prop_str("color", c.to_token())
    None => ()
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, height?, grow?),
    key,
    eff_tid,
    ref_,
    tooltip,
    disabled,
  )
  match eff_title {
    Some(t) => b.text_child(t)
    None => b.to_node()
  }
}

///|
/// Standalone OS-native toggle switch alias (`switch_toggle`).
pub fn[Msg, R] switch_toggle(
  checked~ : Bool = false,
  on_change? : (Bool) -> Msg,
  on_toggle? : (Bool) -> Unit,
  label~ : String = "",
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  tint? : ColorToken,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  switch(
    checked~,
    on_change?,
    on_toggle?,
    label~,
    control_size?,
    size?,
    tint?,
    disabled?,
    width?,
    height?,
    grow?,
    key?,
    testid?,
    tooltip?,
    id~,
  )
}

///|
/// Standalone OS-native segmented control.
pub fn[Msg, R] segmented(
  items : ArrayView[(String, String)],
  selected~ : String = "",
  on_change? : (String) -> Msg,
  on_select? : (String) -> Unit,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  tint? : ColorToken,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Segmented.tag())
    .attr("role", "radiogroup")
    .prop_str("items", @UiHostCore.encode_items(items))
    .prop_str("selected", selected)
    .prop_str("chrome", system_chrome_wire(Segmented, eff_sz))
  b = apply_payload_events(
    b,
    "change",
    fn(p) { Some(p.value()) },
    on_change,
    on_select,
    disabled,
  )
  match tint {
    Some(c) => b = b.prop_str("color", c.to_token())
    None => ()
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, height?, min_width?, max_width?, grow?),
    key,
    eff_tid,
    ref_,
    tooltip,
    disabled,
  )
  b.to_node()
}

///|
/// Standalone OS-native range slider.
pub fn[Msg, R] slider(
  value~ : Double = 0.0,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  step? : Double,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  tint? : ColorToken,
  disabled? : Bool,
  width? : Double,
  min_width? : Double,
  max_width? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Slider.tag())
    .attr("role", "slider")
    .prop_num("num_value", value)
    .prop_num("min", min)
    .prop_num("max", max)
    .prop_str("chrome", system_chrome_wire(Slider, eff_sz))
  b = apply_payload_events(
    b,
    "change",
    fn(p) { @UiHostCore.parse_double_wire(p.value()) },
    on_change,
    on_value,
    disabled,
  )
  match step {
    Some(s) => b = b.prop_num("step", s)
    None => ()
  }
  match tint {
    Some(c) => b = b.prop_str("color", c.to_token())
    None => ()
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, min_width?, max_width?, grow?),
    key,
    eff_tid,
    ref_,
    tooltip,
    disabled,
  )
  b.to_node()
}

///|
/// Standalone OS-native progress bar.
pub fn[Msg, R] progress(
  value? : Double,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  indeterminate~ : Bool = false,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  tint? : ColorToken,
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Progress.tag())
    .attr("role", "progressbar")
    .prop_num("min", min)
    .prop_num("max", max)
    .prop_bool("indeterminate", indeterminate)
    .prop_str("chrome", system_chrome_wire(Progress, eff_sz))
  match value {
    Some(v) => b = b.prop_num("num_value", v)
    None => ()
  }
  match tint {
    Some(c) => b = b.prop_str("color", c.to_token())
    None => ()
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, height?, grow?),
    key,
    eff_tid,
    ref_,
    tooltip,
    None,
  )
  b.to_node()
}

///|
/// Standalone reactive OS-native progress bar updating via signal binding.
pub fn[Msg, R] dyn_progress(
  value : () -> Double,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  indeterminate? : () -> Bool,
  control_size? : SystemControlSize,
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Progress.tag())
    .attr("role", "progressbar")
    .prop_num("min", min)
    .prop_num("max", max)
    .prop_str("chrome", system_chrome_wire(Progress, control_size))
    .dyn_attr("ui_num:num_value", fn() { value().to_string() })
  match indeterminate {
    Some(ind) =>
      b = b.dyn_attr("ui_prop:indeterminate", fn() {
        if ind() {
          "true"
        } else {
          "false"
        }
      })
    None => b = b.prop_bool("indeterminate", false)
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, height?, grow?),
    key,
    testid,
    ref_,
    tooltip,
    None,
  )
  b.to_node()
}

///|
/// Standalone OS-native spinner / activity indicator.
pub fn[Msg, R] activity_indicator(
  animating~ : Bool = true,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  progress(indeterminate=animating, control_size?, size?, key?, testid?, id~)
}

///|
/// Standalone OS-native single-line text field.
pub fn[Msg, R] text_field(
  value~ : String = "",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  placeholder? : String,
  on_submit? : (String) -> Msg,
  on_key_down? : (String) -> Msg?,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::TextField.tag())
    .attr("role", "textbox")
    .prop_str("value", value)
    .prop_str("chrome", system_chrome_wire(SearchField, eff_sz))
  b = apply_payload_events(
    b,
    "input",
    fn(p) { Some(p.value()) },
    on_edit,
    on_change,
    disabled,
  )
  b = apply_payload_events(
    b,
    "submit",
    fn(p) { Some(p.value()) },
    on_submit,
    None,
    disabled,
  )
  match placeholder {
    Some(ph) if !ph.is_empty() =>
      b = b.attr("placeholder", ph).prop_str("placeholder", ph)
    _ => ()
  }
  match on_key_down {
    Some(f) => b = b.on_key_down(f)
    None => ()
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, height?, min_width?, max_width?, grow?),
    key,
    eff_tid,
    ref_,
    tooltip,
    disabled,
  )
  b.to_node()
}

///|
/// Standalone OS-native search field.
pub fn[Msg, R] search_field(
  value~ : String = "",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  placeholder? : String,
  on_submit? : (String) -> Msg,
  on_key_down? : (String) -> Msg?,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::SearchField.tag())
    .attr("role", "searchbox")
    .prop_str("value", value)
    .prop_str("chrome", system_chrome_wire(SearchField, eff_sz))
  b = apply_payload_events(
    b,
    "input",
    fn(p) { Some(p.value()) },
    on_edit,
    on_change,
    disabled,
  )
  b = apply_payload_events(
    b,
    "submit",
    fn(p) { Some(p.value()) },
    on_submit,
    None,
    disabled,
  )
  match placeholder {
    Some(ph) if !ph.is_empty() =>
      b = b.attr("placeholder", ph).prop_str("placeholder", ph)
    _ => ()
  }
  match on_key_down {
    Some(f) => b = b.on_key_down(f)
    None => ()
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, height?, min_width?, max_width?, grow?),
    key,
    eff_tid,
    ref_,
    tooltip,
    disabled,
  )
  b.to_node()
}

///|
/// Standalone OS-native popup / dropdown menu button.
pub fn[Msg, R] menu_button(
  title : String,
  items : ArrayView[(String, String)],
  on_select? : (String) -> Msg,
  on_pick? : (String) -> Unit,
  bezel~ : SystemBezel = Automatic,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  symbol? : String,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::MenuButton.tag())
    .attr("role", "button")
    .attr("aria-label", title)
    .prop_str("title", title)
    .prop_str("items", @UiHostCore.encode_items(items))
    .prop_str("chrome", system_chrome_wire(PopUp, eff_sz))
  b = apply_payload_events(
    b,
    "select",
    fn(p) { Some(p.value()) },
    on_select,
    on_pick,
    disabled,
  )
  match bezel.to_variant_token() {
    Some(v) => b = b.prop_str("variant", v)
    None => ()
  }
  match symbol {
    Some(s) => b = b.prop_str("symbol", s)
    None => ()
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, height?, grow?),
    key,
    eff_tid,
    ref_,
    tooltip,
    disabled,
  )
  b.text_child(title)
}

///|
/// Standalone OS-native popup select alias.
pub fn[Msg, R] popup_select(
  items : ArrayView[(String, String)],
  title~ : String = "",
  on_select? : (String) -> Msg,
  on_pick? : (String) -> Unit,
  bezel~ : SystemBezel = Automatic,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  disabled? : Bool,
  width? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_title = if !title.is_empty() {
    title
  } else if items.length() > 0 {
    items[0].1
  } else {
    ""
  }
  menu_button(
    eff_title,
    items,
    on_select?,
    on_pick?,
    bezel~,
    control_size?,
    size?,
    disabled?,
    width?,
    grow?,
    key?,
    testid?,
    tooltip?,
    id~,
  )
}

///|
/// Standalone OS-native anchored popover.
pub fn[Msg, R] popover(
  open~ : Bool,
  on_toggle~ : Msg,
  on_dismiss~ : Msg,
  title? : String,
  symbol? : String,
  bezel~ : SystemBezel = Automatic,
  anchor_width? : Double,
  width? : Double,
  height? : Double,
  surface? : SurfaceToken,
  corner_radius? : Double,
  disabled? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
  children : ArrayView[@Ui.ViewNode[Msg, R]],
) -> @Ui.ViewNode[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Popover.tag())
    .attr("role", "dialog")
    .prop_bool("open", open)
    .on_click(on_toggle)
    .on("dismiss", on_dismiss)
  match title {
    Some(t) => b = b.attr("aria-label", t).prop_str("title", t)
    Option::None => ()
  }
  match symbol {
    Some(s) => b = b.prop_str("symbol", s)
    Option::None => ()
  }
  match bezel.to_variant_token() {
    Some(v) => b = b.prop_str("variant", v)
    Option::None => ()
  }
  match anchor_width {
    Some(aw) => b = b.prop_num("anchor_width", aw)
    Option::None => ()
  }
  b = apply_system_identity(
    apply_full_layout(b, width?, height?, surface?, corner_radius?),
    key,
    testid,
    ref_,
    tooltip,
    disabled,
  )
  b.children(children)
}

///|
/// Standalone OS-native pull-to-refresh control.
pub fn[Msg, R] refresh_control(
  refreshing~ : Bool = false,
  on_refresh~ : Msg,
  title? : String,
  tint? : ColorToken,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = @Ui.ViewBuilder::make(
      @UiHostCore.NativeKind::RefreshControl.tag(),
    )
    .prop_bool("checked", refreshing)
    .on("refresh", on_refresh)
  match title {
    Some(t) => b = b.prop_str("title", t)
    Option::None => ()
  }
  match tint {
    Some(c) => b = b.prop_str("color", c.to_token())
    Option::None => ()
  }
  b = apply_system_identity(
    b,
    key,
    effective_testid(testid, id),
    Option::None,
    Option::None,
    Option::None,
  )
  b.children([])
}

///|
/// Standalone OS-native hairline divider.
pub fn[Msg, R] divider(
  vertical? : Bool,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  let b = apply_system_identity(
    @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Divider.tag())
    .attr("role", "separator")
    .prop_bool("vertical", vertical.unwrap_or(false)),
    key,
    testid,
    Option::None,
    Option::None,
    Option::None,
  )
  b.to_node()
}

///|
/// Standalone OS-native hyperlink button.
pub fn[Msg, R] link(
  title : String,
  href~ : String,
  on_navigate~ : (String) -> Msg,
  disabled? : Bool,
  key? : String,
  testid? : String,
) -> @Ui.ViewNode[Msg, R] {
  button(title, on_press=on_navigate(href), disabled?, key?, testid?)
}
