///|
/// Tier 1 Form & Input Controls (`input`, `textarea`, `field`, `slider`,
/// `progress`, `radio_group`, `toggle_group`) — 100% DesignSystemSpec + semantic Tailwind.

///|
/// Single-line text input (`input_type`: `"text"|"search"|"password"|"email"|"number"`).
pub fn[Msg, R] input(
  value~ : String = "",
  placeholder~ : String = "",
  input_type~ : String = "text",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  disabled~ : Bool = false,
  invalid~ : Bool = false,
  on_input? : (String) -> Msg,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let inv_extra = if invalid {
    "border-destructive focus:border-destructive " + extra_class
  } else {
    extra_class
  }
  let cls = part_class(design, "input.root", extra=inv_extra)
  let state = if disabled {
    "disabled"
  } else if invalid {
    "invalid"
  } else {
    "idle"
  }
  let mut b = styled_el(
      tag_text_field,
      "input-root",
      cls,
      role="textbox",
      state~,
      disabled~,
      testid?,
      key?,
    )
    .attr("type", input_type)
    .attr("value", value)
    .prop_str("value", value)
  if invalid {
    b = b.attr("aria-invalid", "true")
  }
  if !placeholder.is_empty() {
    b = b.attr("placeholder", placeholder).prop_str("placeholder", placeholder)
  }
  if !disabled {
    match on_input {
      Some(f) => b = b.on_input(f)
      None => ()
    }
  }
  b.to_node()
}

///|
/// Multi-line text area (`field.multi`).
pub fn[Msg, R] textarea(
  value~ : String = "",
  placeholder~ : String = "",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  disabled~ : Bool = false,
  on_input? : (String) -> Msg,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let cls = part_class(design, "field.multi", extra=extra_class)
  let mut b = styled_el(
    tag_text_field,
    "textarea-root",
    cls,
    role="textbox",
    state=if disabled { "disabled" } else { "idle" },
    disabled~,
    testid?,
    key?,
  ).prop_str("value", value)
  if !placeholder.is_empty() {
    b = b.attr("placeholder", placeholder).prop_str("placeholder", placeholder)
  }
  if !disabled {
    match on_input {
      Some(f) => b = b.on_input(f)
      None => ()
    }
  }
  b.text_child(value)
}

///|
/// Form field wrapper combining label, control slot, and optional hint/error text.
pub fn[Msg, R] field(
  control : @ui.ViewNode[Msg, R],
  label~ : String = "",
  hint~ : String = "",
  error~ : String = "",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "field.column", extra=extra_class)
  let items : Array[@ui.ViewNode[Msg, R]] = []
  if !label.is_empty() {
    let lbl_cls = part_class(design, "label.bold.label.xs")
    items.push(styled_text("field-label", lbl_cls, label))
  }
  items.push(control)
  if !error.is_empty() {
    let err_cls = part_class(design, "label.regular.danger.xs")
    items.push(styled_text("field-error", err_cls, error, role="alert"))
  } else if !hint.is_empty() {
    let hint_cls = part_class(design, "label.regular.muted.xs")
    items.push(styled_text("field-hint", hint_cls, hint))
  }
  styled_el(tag_vstack, "field-root", root_cls, role="group", testid?, key?).children(
    items,
  )
}

///|
fn clamp_unit(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn parse_slider_double(raw : String) -> Double? {
  let s = raw.trim().to_owned()
  if s.is_empty() {
    return None
  }
  let mut i = 0
  let len = s.length()
  let mut sign = 1.0
  let first = s.code_unit_at(0).to_int()
  if first == '-'.to_int() {
    sign = -1.0
    i = 1
  } else if first == '+'.to_int() {
    i = 1
  }
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_div = 1.0
  let mut seen_dot = false
  let mut digits = 0
  while i < len {
    let cu = s.code_unit_at(i).to_int()
    if cu >= '0'.to_int() && cu <= '9'.to_int() {
      let d = (cu - '0'.to_int()).to_double()
      if seen_dot {
        frac_div = frac_div * 10.0
        frac_part = frac_part + d / frac_div
      } else {
        int_part = int_part * 10.0 + d
      }
      digits += 1
    } else if cu == '.'.to_int() && !seen_dot {
      seen_dot = true
    } else {
      return None
    }
    i += 1
  }
  if digits == 0 {
    None
  } else {
    Some(sign * (int_part + frac_part))
  }
}

///|
/// Portable Slider (`value` in `[min, max]`, emits `ui:slider` primitive with ARIA slider attrs).
pub fn[Msg, R] slider(
  value~ : Double,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step? : Double,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  disabled~ : Bool = false,
  label~ : String = "",
  on_change? : (Double) -> Msg,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "slider.root", extra=extra_class)
  let mut root = styled_el(
      tag_slider,
      "slider-root",
      root_cls,
      role="slider",
      state=if disabled { "disabled" } else { "idle" },
      disabled~,
      testid?,
      key?,
    )
    .attr("aria-valuemin", min.to_string())
    .attr("aria-valuemax", max.to_string())
    .attr("aria-valuenow", value.to_string())
    .prop_num("num_value", value)
    .prop_num("min", min)
    .prop_num("max", max)
  match step {
    Some(s) => root = root.prop_num("step", s)
    None => ()
  }
  if !label.is_empty() {
    root = root.attr("aria-label", label)
  }
  if !disabled {
    match on_change {
      Some(f) =>
        root = root.on_with("change", fn(p) {
          match parse_slider_double(p.value()) {
            Some(v) => Some(f(v))
            None => None
          }
        })
      None => ()
    }
  }
  root.to_node()
}

///|
/// Portable Progress bar (determinate `[0.0, 1.0]` or `indeterminate`).
pub fn[Msg, R] progress(
  value~ : Double = 0.0,
  indeterminate~ : Bool = false,
  label~ : String = "",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let ratio = clamp_unit(value)
  let pct = (ratio * 100.0).round().to_int()
  let root_cls = part_class(design, "progress.root", extra=extra_class)
  let track_cls = part_class(design, "progress.track")
  let items : Array[@ui.ViewNode[Msg, R]] = []
  if !label.is_empty() {
    let lbl_cls = part_class(design, "progress.label")
    items.push(styled_text("progress-label", lbl_cls, label))
  }
  let bar = styled_el(
      tag_progress,
      "progress-bar",
      track_cls,
      role="progressbar",
      state=if indeterminate { "indeterminate" } else { "determinate" },
    )
    .attr("aria-valuemin", "0")
    .attr("aria-valuemax", "100")
    .prop_num("num_value", ratio)
    .prop_num("min", 0.0)
    .prop_num("max", 1.0)
    .prop_bool("indeterminate", indeterminate)
  let bar_node = if !indeterminate {
    bar.attr("aria-valuenow", pct.to_string()).to_node()
  } else {
    bar.to_node()
  }
  items.push(bar_node)
  styled_el(tag_vstack, "progress-root", root_cls, testid?, key?).children(
    items,
  )
}

///|
/// Portable RadioGroup (`items`: `(value, label)` pairs).
pub fn[Msg, R] radio_group(
  items : ArrayView[(String, String)],
  value~ : String,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  disabled~ : Bool = false,
  on_change? : (String) -> Msg,
  on_change_cb? : (String) -> Unit,
  item_testid_prefix? : String,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "radio.root", extra=extra_class)
  let opt_cls = part_class(design, "radio.option")
  let ctrl_cls = part_class(design, "radio.control")
  let dot_cls = part_class(design, "radio.dot")
  let lbl_cls = part_class(design, "label.regular.label.sm")
  let rows : Array[@ui.ViewNode[Msg, R]] = []
  for item in items {
    let (id, label) = item
    let checked = id == value
    let state = if checked { "checked" } else { "unchecked" }
    let item_tid = match item_testid_prefix {
      Some(p) if !p.is_empty() => Some("\{p}-\{id}")
      _ => None
    }
    let row = with_mapped_click(
      styled_el(
        tag_row_button,
        "radio-option",
        opt_cls,
        role="radio",
        state~,
        disabled~,
        checked~,
        testid?=item_tid,
        key=id,
      ).attr("aria-checked", if checked { "true" } else { "false" }),
      disabled,
      id,
      on_change,
      on_change_cb,
    )
    let ctrl = styled_el(
      tag_hstack,
      "radio-control",
      ctrl_cls,
      state~,
      disabled~,
      checked~,
    ).children(
      if checked {
        [styled_el(tag_vstack, "radio-dot", dot_cls, state~).to_node()]
      } else {
        []
      },
    )
    rows.push(row.children([ctrl, styled_text("radio-label", lbl_cls, label)]))
  }
  styled_el(
    tag_vstack,
    "radio-root",
    root_cls,
    role="radiogroup",
    testid?,
    key?,
  ).children(rows)
}

///|
/// Portable ToggleGroup (`items`: `(id, label)` pairs; active item renders with primary emphasis).
/// Set `fill=true` to stretch the row across its container and size every segment equally.
pub fn[Msg, R] toggle_group(
  items : ArrayView[(String, String)],
  active~ : String,
  selected_ids? : ArrayView[String],
  disabled_ids? : ArrayView[String],
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  disabled~ : Bool = false,
  fill~ : Bool = false,
  on_toggle? : (String) -> Msg,
  on_toggle_cb? : (String) -> Unit,
  item_testid_prefix? : String,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let row_extra = if fill {
    "w-full flex-nowrap " + extra_class
  } else {
    extra_class
  }
  let row_cls = part_class(design, "toggle.row", extra=row_extra)
  let item_extra = if fill { "flex-1 min-w-0" } else { "" }
  let children : Array[@ui.ViewNode[Msg, R]] = []
  for item in items {
    let (id, label) = item
    let selected = match selected_ids {
      Some(ids) => ids.contains(id)
      None => id == active
    }
    let item_disabled = disabled ||
      (match disabled_ids {
        Some(dids) => dids.contains(id)
        None => false
      })
    let variant = if selected { "primary" } else { "secondary" }
    let root_cls = part_class(
      design,
      "button.root.\{variant}.sm",
      extra=item_extra,
    )
    let lbl_cls = part_class(design, "button.label.\{variant}")
    let item_tid = match item_testid_prefix {
      Some(p) if !p.is_empty() => Some("\{p}-\{id}")
      _ => None
    }
    let b = with_mapped_click(
      styled_el(
        tag_row_button,
        "toggle-item",
        root_cls,
        role="button",
        state=if selected { "selected" } else { "idle" },
        disabled=item_disabled,
        testid?=item_tid,
        key=id,
      )
      .attr("aria-pressed", if selected { "true" } else { "false" })
      .prop_str("selected", if selected { id } else { "" }),
      item_disabled,
      id,
      on_toggle,
      on_toggle_cb,
    )
    children.push(b.children([styled_text("toggle-label", lbl_cls, label)]))
  }
  styled_el(tag_hstack, "toggle-row", row_cls, role="group", testid?, key?).children(
    children,
  )
}
