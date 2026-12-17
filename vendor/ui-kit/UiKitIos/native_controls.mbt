///|
/// Standalone iOS UIKit native controls exported from `opraying/ui-kit/ios` (`verx/ios`).
/// Delegates standalone OS-native controls directly to `opraying/ui-kit/UiKitSystem`.

///|
pub fn[Msg, R] ui_button(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  bezel~ : @UiKitSystem.NativeBezel = Plain,
  tint? : @UiKitSystem.ColorToken,
  disabled~ : Bool = false,
  width? : Double,
  grow~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.button(
    label,
    on_press?,
    on_click?,
    bezel~,
    tint?,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_filled_button(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  tint? : @UiKitSystem.ColorToken,
  disabled~ : Bool = false,
  width? : Double,
  grow~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.button(
    label,
    on_press?,
    on_click?,
    bezel=Filled,
    tint?,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_tinted_button(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  tint? : @UiKitSystem.ColorToken,
  disabled~ : Bool = false,
  width? : Double,
  grow~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.button(
    label,
    on_press?,
    on_click?,
    bezel=Tinted,
    tint?,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_switch(
  checked~ : Bool = false,
  on_change? : (Bool) -> Msg,
  on_toggle? : (Bool) -> Unit,
  tint? : @UiKitSystem.ColorToken,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.switch_toggle(
    checked~,
    on_change?,
    on_toggle?,
    tint?,
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_slider(
  value~ : Double = 0.0,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
  tint? : @UiKitSystem.ColorToken,
  disabled~ : Bool = false,
  width? : Double,
  grow~ : Bool = false,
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
    tint?,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_segmented_control(
  items : ArrayView[(String, String)],
  selected~ : String = "",
  on_change? : (String) -> Msg,
  on_select? : (String) -> Unit,
  tint? : @UiKitSystem.ColorToken,
  disabled~ : Bool = false,
  width? : Double,
  grow~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.segmented(
    items,
    selected~,
    on_change?,
    on_select?,
    tint?,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_stepper(
  value~ : Double = 0.0,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step~ : Double = 1.0,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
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
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_search_bar(
  value~ : String = "",
  placeholder~ : String = "Search",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  on_submit? : (String) -> Msg,
  disabled~ : Bool = false,
  width? : Double,
  grow~ : Bool = false,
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
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_text_field(
  value~ : String = "",
  placeholder~ : String = "",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  on_submit? : (String) -> Msg,
  disabled~ : Bool = false,
  width? : Double,
  grow~ : Bool = false,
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
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_secure_field(
  value~ : String = "",
  placeholder~ : String = "Password",
  on_edit? : (String) -> Msg,
  on_change? : (String) -> Unit,
  on_submit? : (String) -> Msg,
  disabled~ : Bool = false,
  width? : Double,
  grow~ : Bool = false,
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
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_progress_view(
  value? : Double,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  tint? : @UiKitSystem.ColorToken,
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
    tint?,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_activity_indicator(
  animating~ : Bool = true,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.activity_indicator(animating~, key?, testid?, id~)
}

///|
pub fn[Msg, R] ui_date_picker(
  epoch_ms~ : Double = 0.0,
  mode~ : @UiKitSystem.NativeDateMode = Date,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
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
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_color_well(
  hex~ : String = "#0a84ff",
  on_change? : (String) -> Msg,
  on_color? : (String) -> Unit,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.color_well(
    hex~,
    on_change?,
    on_color?,
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] ui_blur_view(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  corner_radius~ : Double = 16.0,
  padding~ : Double = 16.0,
  gap~ : Double = 12.0,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.glass_view(
    children~,
    corner_radius~,
    padding~,
    gap~,
    key?,
    testid?,
    id~,
  )
}
