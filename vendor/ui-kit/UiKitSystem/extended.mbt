///|
/// Extended standalone OS-native system controls (`radio`, `stepper`,
/// `secure_field`, `text_area`, `date_picker`, `color_well`, `glass_view`).

///|
fn[Msg, R] custom_system_builder(
  kind : String,
  chrome : String,
  size : SystemControlSize,
  tint : ColorToken?,
  disabled : Bool?,
  width : Double?,
  height : Double?,
  grow : Bool?,
  key : String?,
  testid : String?,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::Custom(kind).tag())
    .prop_str("chrome", chrome)
    .prop_str("nativeControlSize", size.to_wire())
  match tint {
    Some(c) => b = b.prop_str("color", c.to_token())
    None => ()
  }
  apply_system_identity(
    apply_system_layout(b, width?, height?, grow?),
    key,
    testid,
    None,
    None,
    disabled,
  )
}

///|
/// Standalone OS-native radio button.
pub fn[Msg, R] radio(
  label : String,
  selected~ : Bool = false,
  on_select? : Msg,
  on_click? : () -> Unit,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  tint? : ColorToken,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size).unwrap_or(Regular)
  let eff_tid = effective_testid(testid, id)
  let mut b = custom_system_builder(
      "radio",
      "system:radio",
      eff_sz,
      tint,
      disabled,
      width,
      height,
      None,
      key,
      eff_tid,
    )
    .prop_str("title", label)
    .prop_bool("checked", selected)
  b = apply_unit_events(
    b,
    "click",
    on_select,
    on_click,
    disabled,
    msg_when_disabled=false,
  )
  b.to_node()
}

///|
/// Standalone OS-native numeric stepper.
pub fn[Msg, R] stepper(
  value~ : Double = 0.0,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step~ : Double = 1.0,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size).unwrap_or(Regular)
  let eff_tid = effective_testid(testid, id)
  let mut b = custom_system_builder(
      "stepper",
      "system:stepper",
      eff_sz,
      None,
      disabled,
      width,
      height,
      None,
      key,
      eff_tid,
    )
    .prop_num("num_value", value)
    .prop_num("min", min)
    .prop_num("max", max)
    .prop_num("step", step)
  b = apply_payload_events(
    b,
    "change",
    fn(p) { @UiHostCore.parse_double_wire(p.value()) },
    on_change,
    on_value,
    disabled,
    msg_when_disabled=false,
  )
  b.to_node()
}

///|
/// Standalone OS-native secure password field.
pub fn[Msg, R] secure_field(
  value~ : String = "",
  placeholder~ : String = "Password",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  on_submit? : (String) -> Msg,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  tooltip? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size)
  let eff_tid = effective_testid(testid, id)
  let mut b = @Ui.ViewBuilder::make(@UiHostCore.NativeKind::TextField.tag())
    .attr("role", "textbox")
    .prop_str("value", value)
    .prop_str("chrome", system_chrome_wire(SearchField, eff_sz))
    .prop_bool("__secure", true)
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
  if !placeholder.is_empty() {
    b = b.attr("placeholder", placeholder).prop_str("placeholder", placeholder)
  }
  b = apply_system_identity(
    apply_system_layout(b, width?, height?, grow?),
    key,
    eff_tid,
    None,
    tooltip,
    disabled,
  )
  b.to_node()
}

///|
/// Standalone OS-native multi-line text area.
pub fn[Msg, R] text_area(
  value~ : String = "",
  placeholder~ : String = "",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size).unwrap_or(Regular)
  let eff_tid = effective_testid(testid, id)
  let mut b = custom_system_builder(
      "text_area",
      "system:textarea",
      eff_sz,
      None,
      disabled,
      width,
      height,
      grow,
      key,
      eff_tid,
    )
    .prop_str("value", value)
    .prop_bool("multiline", true)
  if !placeholder.is_empty() {
    b = b.prop_str("placeholder", placeholder)
  }
  b = apply_payload_events(
    b,
    "input",
    fn(p) { Some(p.value()) },
    on_edit,
    on_change,
    disabled,
    msg_when_disabled=false,
  )
  b.to_node()
}

///|
/// Standalone OS-native date/time picker.
pub fn[Msg, R] date_picker(
  epoch_ms~ : Double = 0.0,
  mode~ : NativeDateMode = Date,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size).unwrap_or(Regular)
  let eff_tid = effective_testid(testid, id)
  let mut b = custom_system_builder(
      "date_picker",
      "system:datepicker",
      eff_sz,
      None,
      disabled,
      width,
      height,
      None,
      key,
      eff_tid,
    )
    .prop_num("num_value", epoch_ms)
    .prop_str("dateMode", mode.to_wire())
    .prop_num("dateModeCode", mode.to_code())
  b = apply_payload_events(
    b,
    "change",
    fn(p) { @UiHostCore.parse_double_wire(p.value()) },
    on_change,
    on_value,
    disabled,
    msg_when_disabled=false,
  )
  b.to_node()
}

///|
/// Standalone OS-native color well.
pub fn[Msg, R] color_well(
  hex~ : String = "#0a84ff",
  on_change? : (String) -> Msg,
  on_color? : (String) -> Unit,
  control_size? : SystemControlSize,
  size? : SystemControlSize,
  disabled? : Bool,
  width? : Double,
  height? : Double,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let eff_sz = effective_size(control_size, size).unwrap_or(Regular)
  let eff_tid = effective_testid(testid, id)
  let mut b = custom_system_builder(
    "color_well",
    "system:colorwell",
    eff_sz,
    None,
    disabled,
    width,
    height,
    None,
    key,
    eff_tid,
  ).prop_str("value", hex)
  b = apply_payload_events(
    b,
    "change",
    fn(p) { Some(p.value()) },
    on_change,
    on_color,
    disabled,
    msg_when_disabled=false,
  )
  b.to_node()
}

///|
/// Native OS translucency / Liquid Glass material container.
pub fn[Msg, R] glass_view(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  corner_radius~ : Double = 16.0,
  padding~ : Double = 16.0,
  gap~ : Double = 12.0,
  material~ : String = "regular",
  width? : Double,
  height? : Double,
  grow? : Bool,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  custom_view(
    "glass_view",
    props=[("chrome", Str("system:glass")), ("material", Str(material))],
    spacing=gap,
    padding=@UiHostCore.Insets::all(padding),
    corner_radius~,
    width?,
    height?,
    grow?,
    key?,
    testid?=effective_testid(testid, id),
    children~,
  )
}
