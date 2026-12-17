///|
/// Standalone AppKit native controls exported from `opraying/ui-kit/macos` (`verx/macos`).
/// Delegates standalone OS-native controls directly to `opraying/ui-kit/UiKitSystem`.

///|
pub fn[Msg, R] ns_button(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  bezel~ : @UiKitSystem.NativeBezel = Push,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  tint? : @UiKitSystem.ColorToken,
  disabled~ : Bool = false,
  width? : Double,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.button(
    label,
    on_press?,
    on_click?,
    bezel~,
    size~,
    tint?,
    disabled~,
    width?,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_glass_button(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  tint? : @UiKitSystem.ColorToken,
  disabled~ : Bool = false,
  width? : Double,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.button(
    label,
    on_press?,
    on_click?,
    bezel=Glass,
    size~,
    tint?,
    disabled~,
    width?,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_toolbar_button(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.button(
    label,
    on_press?,
    on_click?,
    bezel=Toolbar,
    size~,
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_switch(
  checked~ : Bool = false,
  on_change? : (Bool) -> Msg,
  on_toggle? : (Bool) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.switch_toggle(
    checked~,
    on_change?,
    on_toggle?,
    size~,
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_checkbox(
  label : String,
  checked~ : Bool = false,
  on_change? : (Bool) -> Msg,
  on_toggle? : (Bool) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.checkbox(
    label,
    checked~,
    on_change?,
    on_toggle?,
    size~,
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_radio(
  label : String,
  selected~ : Bool = false,
  on_select? : Msg,
  on_click? : () -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.radio(
    label,
    selected~,
    on_select?,
    on_click?,
    size~,
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_slider(
  value~ : Double = 0.0,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  width? : Double,
  grow~ : Bool = false,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.slider(
    value~,
    min~,
    max~,
    on_change?,
    on_value?,
    size~,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_segmented(
  items : ArrayView[(String, String)],
  selected~ : String = "",
  on_change? : (String) -> Msg,
  on_select? : (String) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  width? : Double,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.segmented(
    items,
    selected~,
    on_change?,
    on_select?,
    size~,
    disabled~,
    width?,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_pop_up_button(
  items : ArrayView[(String, String)],
  title~ : String = "",
  on_select? : (String) -> Msg,
  on_pick? : (String) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  width? : Double,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.popup_select(
    items,
    title~,
    on_select?,
    on_pick?,
    size~,
    disabled~,
    width?,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_search_field(
  value~ : String = "",
  placeholder~ : String = "Search",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  on_submit? : (String) -> Msg,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  width? : Double,
  grow~ : Bool = false,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.search_field(
    value~,
    placeholder~,
    on_edit?,
    on_change?,
    on_submit?,
    size~,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_text_field(
  value~ : String = "",
  placeholder~ : String = "",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  on_submit? : (String) -> Msg,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  width? : Double,
  grow~ : Bool = false,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.text_field(
    value~,
    placeholder~,
    on_edit?,
    on_change?,
    on_submit?,
    size~,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_secure_field(
  value~ : String = "",
  placeholder~ : String = "Password",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  on_submit? : (String) -> Msg,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  width? : Double,
  grow~ : Bool = false,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.secure_field(
    value~,
    placeholder~,
    on_edit?,
    on_change?,
    on_submit?,
    size~,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_stepper(
  value~ : Double = 0.0,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step~ : Double = 1.0,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.stepper(
    value~,
    min~,
    max~,
    step~,
    on_change?,
    on_value?,
    size~,
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_progress_indicator(
  value? : Double,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  indeterminate~ : Bool = false,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  width? : Double,
  grow~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.progress(
    value?,
    min~,
    max~,
    indeterminate~,
    size~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_date_picker(
  epoch_ms~ : Double = 0.0,
  mode~ : @UiKitSystem.NativeDateMode = Date,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.date_picker(
    epoch_ms~,
    mode~,
    on_change?,
    on_value?,
    size~,
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_color_well(
  hex~ : String = "#0a84ff",
  on_change? : (String) -> Msg,
  on_color? : (String) -> Unit,
  size~ : @UiKitSystem.NativeControlSize = Regular,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.color_well(
    hex~,
    on_change?,
    on_color?,
    size~,
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ns_glass_effect_view(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  corner_radius~ : Double = 16.0,
  padding~ : Double = 16.0,
  gap~ : Double = 12.0,
  width? : Double,
  height? : Double,
  grow~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.glass_view(
    children~,
    corner_radius~,
    padding~,
    gap~,
    width?,
    height?,
    grow~,
    key?,
    testid?,
    id~,
  )
}
