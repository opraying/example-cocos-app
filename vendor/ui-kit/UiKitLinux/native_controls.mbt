///|
/// Standalone Linux GTK4 / Libadwaita native controls exported from `opraying/ui-kit/linux` (`verx/linux`).

///|
pub fn[Msg, R] gtk_button(
  label : String,
  on_press? : Msg,
  on_click? : () -> Unit,
  bezel~ : @UiKitSystem.NativeBezel = Push,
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
    disabled~,
    width?,
    grow~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] gtk_switch(
  checked~ : Bool = false,
  on_change? : (Bool) -> Msg,
  on_toggle? : (Bool) -> Unit,
  disabled~ : Bool = false,
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  @UiKitSystem.switch_toggle(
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
pub fn[Msg, R] gtk_check_button(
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
pub fn[Msg, R] gtk_scale(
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
pub fn[Msg, R] gtk_spin_button(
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
pub fn[Msg, R] gtk_drop_down(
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
pub fn[Msg, R] gtk_search_entry(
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
pub fn[Msg, R] gtk_entry(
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
pub fn[Msg, R] gtk_password_entry(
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
pub fn[Msg, R] gtk_progress_bar(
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
