///|
/// Standalone Windows Win32 / CommonControls native widgets exported from `opraying/ui-kit/windows` (`verx/windows`).

///|
pub fn[Msg, R] win32_button(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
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
    bezel=Push,
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] win32_check_box(
  label : String,
  checked~ : Bool = false,
  on_change? : (Bool) -> Msg,
  on_toggle? : (Bool) -> Unit,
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
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] win32_radio_button(
  label : String,
  selected~ : Bool = false,
  on_select? : Msg,
  on_click? : () -> Unit,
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
    disabled~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] win32_track_bar(
  value~ : Double = 0.0,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  on_change? : (Double) -> Msg,
  on_value? : (Double) -> Unit,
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
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] win32_up_down(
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
pub fn[Msg, R] win32_combo_box(
  items : ArrayView[(String, String)],
  title~ : String = "",
  on_select? : (String) -> Msg,
  on_pick? : (String) -> Unit,
  disabled~ : Bool = false,
  width? : Double,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.popup_select(
    items,
    title~,
    on_select?,
    on_pick?,
    disabled~,
    width?,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] win32_edit(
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
pub fn[Msg, R] win32_progress_bar(
  value? : Double,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  indeterminate~ : Bool = false,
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
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}
