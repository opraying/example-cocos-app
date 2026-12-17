///|
/// Public slot rendering primitive (spec §4 item 1): promoted from the
/// private `styled_el` in `opraying/ui-kit/UiKit` (`UiKit/lib.mbt:184`,
/// semantics copied verbatim; `UiKit` itself is not modified). `chrome` is
/// deliberately not exposed — and not stamped here either: the host /
/// realization decides how an element is chromed (the ui-host default is
/// already Styled), and the realization is chosen by the binding layer,
/// never by the component author (spec §3.5).

///|
pub fn[Msg, R] slot_el(
  tag : String,
  slot : String,
  cls : String,
  role~ : String = "",
  state~ : String = "",
  disabled~ : Bool = false,
  checked~ : Bool = false,
  testid? : String,
  key? : String,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = @Ui.ViewBuilder::make(tag)
    .attr("data-slot", slot)
    .class_name(cls)
    .prop_str("class", cls)
  if !role.is_empty() {
    b = b.attr("role", role)
  }
  if !state.is_empty() {
    b = b.attr("data-state", state).prop_str("data_state", state)
  }
  if disabled {
    b = b.bool_attr("disabled", true).prop_bool("disabled", true)
  }
  if checked {
    b = b.prop_bool("checked", true)
  }
  match testid {
    Some(id) if !id.is_empty() =>
      b = b.attr("id", id).attr("data-testid", id).prop_str("testid", id)
    _ => ()
  }
  match key {
    Some(k) => b = b.key(k)
    None => ()
  }
  b
}
