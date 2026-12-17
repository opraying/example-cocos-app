///|
/// Private semantic primitive renderers backing `UiKitComponents/catalog.mbt`
/// so `UiKitComponents` has zero dependency on frozen `opraying/ui-kit/UiKit`.

///|
let prim_tag_vstack : String = "ui:vstack"

///|
let prim_tag_hstack : String = "ui:hstack"

///|
let prim_tag_row_button : String = "ui:row_button"

///|
let prim_tag_label : String = "ui:label"

///|
let prim_tag_text_field : String = "ui:text_field"

///|
let prim_tag_slider : String = "ui:slider"

///|
let prim_tag_progress : String = "ui:progress"

///|
let prim_tag_divider : String = "ui:divider"

///|
fn[Msg, R] prim_styled_el(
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
    .prop_str("chrome", "styled")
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

///|
fn[Msg, R] prim_with_click(
  b : @Ui.ViewBuilder[Msg, R],
  disabled : Bool,
  on_msg : Msg?,
  on_cb : (() -> Unit)?,
) -> @Ui.ViewBuilder[Msg, R] {
  if disabled {
    return b
  }
  let mut out = b
  match on_msg {
    Some(msg) => out = out.on_click(msg)
    None => ()
  }
  match on_cb {
    Some(cb) =>
      out = out.on_ex("click", fn(_) {
        cb()
        None
      })
    None => ()
  }
  out
}

///|
fn[Msg, R, T] prim_with_mapped_click(
  b : @Ui.ViewBuilder[Msg, R],
  disabled : Bool,
  val : T,
  on_msg : ((T) -> Msg)?,
  on_cb : ((T) -> Unit)?,
) -> @Ui.ViewBuilder[Msg, R] {
  if disabled {
    return b
  }
  let mut out = b
  match on_msg {
    Some(f) => out = out.on_click(f(val))
    None => ()
  }
  match on_cb {
    Some(cb) =>
      out = out.on_ex("click", fn(_) {
        cb(val)
        None
      })
    None => ()
  }
  out
}

///|
fn[Msg, R] prim_styled_text(
  slot : String,
  cls : String,
  text : String,
  role~ : String = "",
  state~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  prim_styled_el(prim_tag_label, slot, cls, role~, state~, testid?, key?)
  .prop_str("text", text)
  .text_child(text)
}

///|
fn[Msg, R] prim_button(
  label : String,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  variant~ : String = "primary",
  size~ : String = "md",
  disabled~ : Bool = false,
  on_press? : Msg,
  on_press_cb? : () -> Unit,
  label_class~ : String = "",
  trailing~ : String = "",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let motion = if disabled {
    ""
  } else {
    "hover:[translate:var(--lift-x)_var(--lift-y)] active:[translate:var(--press-x)_var(--press-y)] active:[scale:var(--press-scale)]"
  }
  let merged_extra = if motion.is_empty() {
    extra_class
  } else if extra_class.is_empty() {
    motion
  } else {
    motion + " " + extra_class
  }
  let root_cls = @skin.part_class(
    design,
    "button.root.\{variant}.\{size}",
    extra=merged_extra,
  )
  let label_key = match size {
    "sm" => "button.label.\{variant}.sm"
    "lg" => "button.label.\{variant}.lg"
    "icon" => "button.label.\{variant}.icon"
    _ => "button.label.\{variant}"
  }
  let label_cls = @skin.part_class(design, label_key, extra=label_class)
  let b = prim_with_click(
    prim_styled_el(
      prim_tag_row_button,
      "button-root",
      root_cls,
      role="button",
      state=if disabled { "disabled" } else { "idle" },
      disabled~,
      testid?,
      key?,
    ),
    disabled,
    on_press,
    on_press_cb,
  )
  let children : Array[@Ui.ViewNode[Msg, R]] = [
    prim_styled_text("button-label", label_cls, label),
  ]
  if !trailing.is_empty() {
    children.push(prim_styled_text("button-trailing", label_cls, trailing))
  }
  b.children(children)
}

///|
fn[Msg, R] prim_badge(
  label : String,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  tone~ : String = "neutral",
  dot~ : Bool = false,
  label_class~ : String = "",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = @skin.part_class(
    design,
    "badge.root.\{tone}",
    extra=extra_class,
  )
  let label_cls = @skin.part_class(
    design,
    "badge.label.\{tone}",
    extra=label_class,
  )
  let items : Array[@Ui.ViewNode[Msg, R]] = []
  if dot {
    let dot_cls = @skin.part_class(design, "badge.dot.\{tone}")
    items.push(prim_styled_el(prim_tag_vstack, "badge-dot", dot_cls).to_node())
  }
  items.push(prim_styled_text("badge-label", label_cls, label))
  prim_styled_el(
    prim_tag_hstack,
    "badge-root",
    root_cls,
    role="status",
    testid?,
    key?,
  ).children(items)
}

///|
fn[Msg, R] prim_tabs(
  items : ArrayView[(String, String)],
  active~ : String,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_select? : (String) -> Msg,
  on_select_cb? : (String) -> Unit,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let list_cls = @skin.part_class(design, "tabs.track", extra=extra_class)
  let tab_cls = @skin.part_class(design, "tab.root")
  let label_cls = @skin.part_class(design, "tab.label")
  let triggers : Array[@Ui.ViewNode[Msg, R]] = []
  for item in items {
    let (id, label) = item
    let selected = id == active
    let state = if selected { "selected" } else { "idle" }
    let t = prim_with_mapped_click(
      prim_styled_el(
        prim_tag_row_button,
        "tab-trigger",
        tab_cls,
        role="tab",
        state~,
        testid="tabs-\{id}",
        key=id,
      )
      .attr("aria-selected", if selected { "true" } else { "false" })
      .prop_str("selected", if selected { id } else { "" }),
      false,
      id,
      on_select,
      on_select_cb,
    )
    triggers.push(
      t.children([prim_styled_text("tab-label", label_cls, label, state~)]),
    )
  }
  prim_styled_el(
    prim_tag_hstack,
    "tabs-track",
    list_cls,
    role="tablist",
    testid?,
    key?,
  ).children(triggers)
}

///|
fn[Msg, R] prim_separator(
  vertical~ : Bool = false,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let part = if vertical { "separator.vertical" } else { "separator.root" }
  let cls = @skin.part_class(design, part, extra=extra_class)
  prim_styled_el(
    prim_tag_divider,
    "separator-root",
    cls,
    role="separator",
    testid?,
    key?,
  )
  .attr("aria-orientation", if vertical { "vertical" } else { "horizontal" })
  .to_node()
}

///|
fn[Msg, R] prim_callout(
  children : ArrayView[@Ui.ViewNode[Msg, R]],
  title~ : String = "",
  tone~ : String = "neutral",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = @skin.part_class(design, "callout.\{tone}", extra=extra_class)
  let items : Array[@Ui.ViewNode[Msg, R]] = []
  if !title.is_empty() {
    let title_cls = @skin.part_class(design, "callout.title.\{tone}")
    items.push(prim_styled_text("callout-title", title_cls, title))
  }
  for child in children {
    items.push(child)
  }
  prim_styled_el(
    prim_tag_vstack,
    "callout-root",
    root_cls,
    role="note",
    testid?,
    key?,
  ).children(items)
}

///|
fn[Msg, R] prim_skeleton(
  variant~ : String = "block",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let cls = @skin.part_class(design, "skeleton.\{variant}", extra=extra_class)
  prim_styled_el(
    prim_tag_vstack,
    "skeleton-root",
    cls,
    role="presentation",
    testid?,
    key?,
  )
  .attr("aria-hidden", "true")
  .to_node()
}

///|
fn[Msg, R] prim_avatar(
  initials : String,
  size~ : String = "md",
  tone~ : String = "accent",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = @skin.part_class(
    design,
    "avatar.root.\{size}.\{tone}",
    extra=extra_class,
  )
  let text_cls = @skin.part_class(design, "avatar.initials")
  prim_styled_el(
    prim_tag_hstack,
    "avatar-root",
    root_cls,
    role="img",
    testid?,
    key?,
  )
  .attr("aria-label", initials)
  .children([prim_styled_text("avatar-initials", text_cls, initials)])
}

///|
fn[Msg, R] prim_kbd(
  text : String,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  label_class~ : String = "",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = @skin.part_class(design, "kbd.root", extra=extra_class)
  let lbl_cls = @skin.part_class(design, "kbd.label", extra=label_class)
  prim_styled_el(prim_tag_hstack, "kbd-root", root_cls, testid?, key?).children([
      prim_styled_text("kbd-label", lbl_cls, text),
    ],
  )
}

///|
fn[Msg, R] prim_input(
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
) -> @Ui.ViewNode[Msg, R] {
  let inv_extra = if invalid {
    "border-destructive focus:border-destructive " + extra_class
  } else {
    extra_class
  }
  let cls = @skin.part_class(design, "input.root", extra=inv_extra)
  let state = if disabled {
    "disabled"
  } else if invalid {
    "invalid"
  } else {
    "idle"
  }
  let mut b = prim_styled_el(
      prim_tag_text_field,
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
fn[Msg, R] prim_field(
  control : @Ui.ViewNode[Msg, R],
  label~ : String = "",
  hint~ : String = "",
  error~ : String = "",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = @skin.part_class(design, "field.column", extra=extra_class)
  let items : Array[@Ui.ViewNode[Msg, R]] = []
  if !label.is_empty() {
    let lbl_cls = @skin.part_class(design, "label.bold.label.xs")
    items.push(prim_styled_text("field-label", lbl_cls, label))
  }
  items.push(control)
  if !error.is_empty() {
    let err_cls = @skin.part_class(design, "label.regular.danger.xs")
    items.push(prim_styled_text("field-error", err_cls, error, role="alert"))
  } else if !hint.is_empty() {
    let hint_cls = @skin.part_class(design, "label.regular.muted.xs")
    items.push(prim_styled_text("field-hint", hint_cls, hint))
  }
  prim_styled_el(
    prim_tag_vstack,
    "field-root",
    root_cls,
    role="group",
    testid?,
    key?,
  ).children(items)
}

///|
fn prim_clamp_unit(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn prim_parse_slider_double(raw : String) -> Double? {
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
fn[Msg, R] prim_slider(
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
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = @skin.part_class(design, "slider.root", extra=extra_class)
  let mut root = prim_styled_el(
      prim_tag_slider,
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
          match prim_parse_slider_double(p.value()) {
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
fn[Msg, R] prim_progress(
  value~ : Double = 0.0,
  indeterminate~ : Bool = false,
  label~ : String = "",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let ratio = prim_clamp_unit(value)
  let pct = (ratio * 100.0).round().to_int()
  let root_cls = @skin.part_class(design, "progress.root", extra=extra_class)
  let track_cls = @skin.part_class(design, "progress.track")
  let items : Array[@Ui.ViewNode[Msg, R]] = []
  if !label.is_empty() {
    let lbl_cls = @skin.part_class(design, "progress.label")
    items.push(prim_styled_text("progress-label", lbl_cls, label))
  }
  let bar = prim_styled_el(
      prim_tag_progress,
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
  prim_styled_el(prim_tag_vstack, "progress-root", root_cls, testid?, key?).children(
    items,
  )
}

///|
fn[Msg, R] prim_nav_header_bar(
  title~ : String = "",
  subtitle~ : String = "",
  back_label~ : String = "Back",
  can_back~ : Bool = false,
  large_title~ : Bool = false,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_back? : Msg,
  on_back_cb? : () -> Unit,
  back_testid? : String,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = if extra_class.is_empty() {
    "w-full shrink-0 flex-row items-center gap-2 px-3 py-2 border-b border-border bg-panel"
  } else {
    "w-full shrink-0 flex-row items-center gap-2 px-3 py-2 border-b border-border bg-panel " +
    extra_class
  }
  let items : Array[@Ui.ViewNode[Msg, R]] = []
  if can_back {
    items.push(
      prim_button(
        back_label,
        design~,
        variant="ghost",
        size="sm",
        on_press?=on_back,
        on_press_cb?=on_back_cb,
        testid?=back_testid,
      ),
    )
  }
  let title_cls = if large_title {
    "text-lg font-semibold text-foreground"
  } else {
    "text-sm font-semibold text-foreground"
  }
  let titles : Array[@Ui.ViewNode[Msg, R]] = [
    prim_styled_text("nav-title", title_cls, title),
  ]
  if !subtitle.is_empty() {
    titles.push(
      prim_styled_text(
        "nav-subtitle", "text-xs text-muted-foreground", subtitle,
      ),
    )
  }
  items.push(
    prim_styled_el(prim_tag_vstack, "nav-titles", "flex-1 min-w-0 flex-col").children(
      titles,
    ),
  )
  prim_styled_el(
    prim_tag_hstack,
    "nav-header-bar",
    root_cls,
    role="banner",
    testid?,
    key?,
  ).children(items)
}

///|
fn[Msg, R] prim_nav_tabs_bar(
  items : ArrayView[(String, String)],
  active~ : String = "",
  placement~ : String = "top",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_change? : (String) -> Msg,
  on_change_cb? : (String) -> Unit,
  item_testid_prefix? : String,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let edge = if placement == "bottom" {
    "border-t border-border"
  } else {
    "border-b border-border"
  }
  let base = "w-full shrink-0 flex-row items-center px-3 py-1.5 bg-panel " +
    edge
  let root_cls = if extra_class.is_empty() {
    base
  } else {
    base + " " + extra_class
  }
  let track_tid = match item_testid_prefix {
    Some(p) if !p.is_empty() => Some("\{p}-track")
    _ => None
  }
  prim_styled_el(
    prim_tag_hstack,
    "nav-tabs-bar",
    root_cls,
    role="navigation",
    testid?,
    key?,
  ).children([
    prim_tabs(
      items,
      active~,
      design~,
      on_select?=on_change,
      on_select_cb?=on_change_cb,
      testid?=track_tid,
    ),
  ])
}

///|
fn[Msg, R] prim_apply_presence_attrs(
  b : @Ui.ViewBuilder[Msg, R],
  phase : @behaviors.PresencePhase,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut out = b
  match phase {
    Starting => out = out.attr("data-starting", "true")
    Ending => out = out.attr("data-ending", "true")
    _ => ()
  }
  out
}

///|
priv struct BagAccordionItem[Msg, R] {
  id : String
  title : String
  open : Bool
  body : @Ui.ViewNode[Msg, R]
}

///|
fn[Msg, R] prim_accordion(
  items : ArrayView[BagAccordionItem[Msg, R]],
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_toggle? : (String) -> Msg,
  on_toggle_cb? : (String) -> Unit,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = @skin.part_class(design, "accordion.root", extra=extra_class)
  let item_cls = @skin.part_class(design, "accordion.item")
  let trig_cls = @skin.part_class(design, "accordion.trigger")
  let title_cls = @skin.part_class(design, "accordion.title")
  let mark_cls = @skin.part_class(design, "accordion.mark")
  let content_cls = @skin.part_class(design, "accordion.content")
  let body_cls = @skin.part_class(design, "accordion.body")
  let nodes : Array[@Ui.ViewNode[Msg, R]] = []
  for item in items {
    let state = if item.open { "open" } else { "closed" }
    let trig = prim_with_mapped_click(
      prim_styled_el(
        prim_tag_row_button,
        "accordion-trigger",
        trig_cls,
        role="button",
        state~,
      ).attr("aria-expanded", if item.open { "true" } else { "false" }),
      false,
      item.id,
      on_toggle,
      on_toggle_cb,
    )
    let children : Array[@Ui.ViewNode[Msg, R]] = [
      trig.children([
        prim_styled_text("accordion-title", title_cls, item.title),
        prim_styled_text(
          "accordion-mark",
          mark_cls,
          if item.open {
            "−"
          } else {
            "+"
          },
        ),
      ]),
    ]
    if item.open {
      children.push(
        prim_styled_el(
          prim_tag_vstack,
          "accordion-content",
          content_cls,
          state="open",
        ).children([
          prim_styled_el(prim_tag_vstack, "accordion-body", body_cls).children([
            item.body,
          ]),
        ]),
      )
    }
    nodes.push(
      prim_styled_el(
        prim_tag_vstack,
        "accordion-item",
        item_cls,
        state~,
        key=item.id,
      ).children(children),
    )
  }
  prim_styled_el(
    prim_tag_vstack,
    "accordion-root",
    root_cls,
    role="region",
    testid?,
    key?,
  ).children(nodes)
}

///|
fn[Msg, R] prim_dialog(
  children : ArrayView[@Ui.ViewNode[Msg, R]],
  open~ : Bool,
  phase? : @behaviors.PresencePhase,
  title~ : String = "",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  close_on_backdrop~ : Bool = true,
  on_dismiss? : Msg,
  on_dismiss_cb? : () -> Unit,
  on_escape_cb? : () -> Unit,
  extra_class~ : String = "",
  backdrop_extra_class~ : String = "",
  panel_testid? : String,
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let eff_phase = match phase {
    Some(p) => p
    None => if open { @behaviors.PresencePhase::Open } else { Closed }
  }
  if eff_phase == Closed {
    return @Ui.ViewNode::empty()
  }
  let state = match eff_phase {
    Starting | Open => "open"
    Ending | Closed => "closed"
  }
  let backdrop_cls = @skin.part_class(
    design,
    "dialog.backdrop",
    extra=backdrop_extra_class,
  )
  let panel_cls = @skin.part_class(design, "dialog.panel", extra=extra_class)
  let mut backdrop = prim_apply_presence_attrs(
    prim_styled_el(
      prim_tag_row_button,
      "dialog-backdrop",
      backdrop_cls,
      state~,
      testid?,
      key?,
    ),
    eff_phase,
  )
  if close_on_backdrop {
    backdrop = prim_with_click(backdrop, false, on_dismiss, on_dismiss_cb)
  }
  let body : Array[@Ui.ViewNode[Msg, R]] = []
  if !title.is_empty() {
    let title_cls = @skin.part_class(design, "card.title")
    body.push(prim_styled_text("dialog-title", title_cls, title))
  }
  for child in children {
    body.push(child)
  }
  let mut panel = prim_apply_presence_attrs(
    prim_styled_el(
      prim_tag_vstack,
      "dialog-panel",
      panel_cls,
      role="dialog",
      state~,
      testid?=panel_testid,
    ).attr("aria-modal", "true"),
    eff_phase,
  ).on_ex("click", fn(_) { None })
  match on_escape_cb {
    Some(cb) =>
      panel = panel.on_ex("keydown", fn(ev) {
        if ev.key() == "Escape" {
          cb()
        }
        None
      })
    None => ()
  }
  backdrop.children([panel.children(body)])
}

///|
fn[Msg, R] prim_sheet(
  children : ArrayView[@Ui.ViewNode[Msg, R]],
  open~ : Bool,
  side~ : String = "right",
  phase? : @behaviors.PresencePhase,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  close_on_backdrop~ : Bool = true,
  on_dismiss? : Msg,
  on_dismiss_cb? : () -> Unit,
  extra_class~ : String = "",
  backdrop_extra_class~ : String = "",
  panel_testid? : String,
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let eff_phase = match phase {
    Some(p) => p
    None => if open { @behaviors.PresencePhase::Open } else { Closed }
  }
  if eff_phase == Closed {
    return @Ui.ViewNode::empty()
  }
  let state = match eff_phase {
    Starting | Open => "open"
    Ending | Closed => "closed"
  }
  let backdrop_cls = @skin.part_class(
    design,
    "sheet.backdrop",
    extra=backdrop_extra_class,
  )
  let panel_cls = @skin.part_class(design, "sheet.panel", extra=extra_class)
  let mut backdrop = prim_apply_presence_attrs(
    prim_styled_el(
      prim_tag_row_button,
      "sheet-backdrop",
      backdrop_cls,
      state~,
      testid?,
      key?,
    ),
    eff_phase,
  )
  if close_on_backdrop {
    backdrop = prim_with_click(backdrop, false, on_dismiss, on_dismiss_cb)
  }
  let panel = prim_apply_presence_attrs(
      prim_styled_el(
        prim_tag_vstack,
        "sheet-panel",
        panel_cls,
        role="dialog",
        state~,
        testid?=panel_testid,
      )
      .attr("aria-modal", "true")
      .attr("data-side", side),
      eff_phase,
    )
    .on_ex("click", fn(_) { None })
    .children(children)
  backdrop.children([panel])
}

///|
priv struct BagMenuItem {
  id : String
  label : String
  disabled : Bool
  shortcut : String
}

///|
fn BagMenuItem::new(
  id : String,
  label : String,
  disabled~ : Bool = false,
  shortcut~ : String = "",
) -> BagMenuItem {
  { id, label, disabled, shortcut, }
}

///|
fn[Msg, R] prim_menu(
  items : ArrayView[BagMenuItem],
  open~ : Bool = true,
  highlighted~ : String = "",
  subtitles~ : Map[String, String] = Map([]),
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_select? : (String) -> Msg,
  on_select_cb? : (String) -> Unit,
  extra_class~ : String = "",
  item_extra_class~ : String = "",
  item_testid_prefix~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  if !open {
    return @Ui.ViewNode::empty()
  }
  let panel_cls = @skin.part_class(design, "menu.panel", extra=extra_class)
  let item_cls = @skin.part_class(design, "menu.item", extra=item_extra_class)
  let lbl_cls = @skin.part_class(design, "menu.itemLabel")
  let rows : Array[@Ui.ViewNode[Msg, R]] = []
  for item in items {
    let is_hi = !highlighted.is_empty() && item.id == highlighted
    let state = if item.disabled {
      "disabled"
    } else if is_hi {
      "highlighted"
    } else {
      "idle"
    }
    let item_tid = if item_testid_prefix.is_empty() {
      None
    } else {
      Some(item_testid_prefix + item.id)
    }
    let mut row = prim_styled_el(
      prim_tag_row_button,
      "menu-item",
      item_cls,
      role="menuitem",
      state~,
      disabled=item.disabled,
      testid?=item_tid,
      key=item.id,
    )
    if is_hi {
      row = row.attr("data-highlighted", "true")
    }
    row = prim_with_mapped_click(
      row,
      item.disabled,
      item.id,
      on_select,
      on_select_cb,
    )
    let lead : @Ui.ViewNode[Msg, R] = match subtitles.get(item.id) {
      Some(sub) if !sub.is_empty() =>
        prim_styled_el(prim_tag_vstack, "menu-item-text", "gap-0.5").children([
          prim_styled_text("menu-item-label", lbl_cls, item.label),
          prim_styled_text(
            "menu-item-subtitle", "text-[12px] text-muted-foreground", sub,
          ),
        ])
      _ => prim_styled_text("menu-item-label", lbl_cls, item.label)
    }
    let parts : Array[@Ui.ViewNode[Msg, R]] = [lead]
    if !item.shortcut.is_empty() {
      parts.push(prim_kbd(item.shortcut, design~))
    }
    rows.push(row.children(parts))
  }
  prim_styled_el(
    prim_tag_vstack,
    "menu-panel",
    panel_cls,
    role="menu",
    state="open",
    testid?,
    key?,
  ).children(rows)
}

///|
fn[Msg, R] prim_select_trigger(
  label~ : String,
  has_value~ : Bool = true,
  open~ : Bool = false,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  disabled~ : Bool = false,
  on_toggle? : Msg,
  on_toggle_cb? : () -> Unit,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let trig_cls = @skin.part_class(design, "select.trigger", extra=extra_class)
  let text_cls = @skin.part_class(
    design,
    if has_value {
      "select.triggerText"
    } else {
      "select.triggerTextPlaceholder"
    },
  )
  let mut trig = prim_styled_el(
    prim_tag_row_button,
    "select-trigger",
    trig_cls,
    role="combobox",
    state=if open { "open" } else { "closed" },
    disabled~,
    testid?,
    key?,
  ).attr("aria-expanded", if open { "true" } else { "false" })
  trig = prim_with_click(trig, disabled, on_toggle, on_toggle_cb)
  trig.children([
    prim_styled_text("select-trigger-text", text_cls, label),
    prim_styled_text(
      "select-chevron",
      "text-[11px] text-muted-foreground shrink-0",
      if open {
        "▴"
      } else {
        "▾"
      },
    ),
  ])
}

///|
fn[Msg, R] prim_select_panel(
  options : ArrayView[(String, String)],
  value~ : String = "",
  selected_values~ : Array[String] = [],
  highlighted~ : String = "",
  disabled_values~ : Array[String] = [],
  show_check~ : Bool = false,
  panel_part_key~ : String = "select.panel",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_select? : (String) -> Msg,
  on_select_cb? : (String) -> Unit,
  extra_class~ : String = "",
  option_extra_class~ : String = "",
  option_testid_prefix~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let panel_cls = @skin.part_class(design, panel_part_key, extra=extra_class)
  let opt_cls = @skin.part_class(
    design,
    "select.option",
    extra=option_extra_class,
  )
  let opt_text_cls = @skin.part_class(design, "select.optionText")
  let opt_sel_cls = @skin.part_class(design, "select.optionTextSelected")
  let opt_nodes : Array[@Ui.ViewNode[Msg, R]] = []
  for opt in options {
    let (id, lbl) = opt
    let is_dis = disabled_values.contains(id)
    let is_sel = id == value || selected_values.contains(id)
    let is_hi = !highlighted.is_empty() && id == highlighted
    let state = if is_dis {
      "disabled"
    } else if is_sel {
      "selected"
    } else if is_hi {
      "highlighted"
    } else {
      "idle"
    }
    let opt_tid = if option_testid_prefix.is_empty() {
      None
    } else {
      Some(option_testid_prefix + id)
    }
    let mut row = prim_styled_el(
      prim_tag_row_button,
      "select-option",
      opt_cls,
      role="option",
      state~,
      disabled=is_dis,
      testid?=opt_tid,
      key=id,
    ).attr("aria-selected", if is_sel { "true" } else { "false" })
    if is_hi {
      row = row.attr("data-highlighted", "true")
    }
    row = prim_with_mapped_click(row, is_dis, id, on_select, on_select_cb)
    let row_children : Array[@Ui.ViewNode[Msg, R]] = [
      prim_styled_text(
        "select-option-text",
        if is_sel {
          opt_sel_cls
        } else {
          opt_text_cls
        },
        lbl,
      ),
    ]
    if show_check && is_sel {
      row_children.push(
        prim_styled_text(
          "select-option-check", "text-[12px] font-bold text-primary", "✓",
        ),
      )
    }
    opt_nodes.push(row.children(row_children))
  }
  prim_styled_el(
    prim_tag_vstack,
    "select-panel",
    panel_cls,
    role="listbox",
    state="open",
    testid?,
    key?,
  ).children(opt_nodes)
}

///|
fn[Msg, R] prim_select(
  options : ArrayView[(String, String)],
  value~ : String = "",
  placeholder~ : String = "Select…",
  open~ : Bool = false,
  highlighted~ : String = "",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  disabled~ : Bool = false,
  on_toggle? : Msg,
  on_toggle_cb? : () -> Unit,
  on_select? : (String) -> Msg,
  on_select_cb? : (String) -> Unit,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let mut selected_label = ""
  for opt in options {
    if opt.0 == value {
      selected_label = opt.1
      break
    }
  }
  let has_val = !selected_label.is_empty()
  let trig_node : @Ui.ViewNode[Msg, R] = prim_select_trigger(
    label=if has_val { selected_label } else { placeholder },
    has_value=has_val,
    open~,
    design~,
    disabled~,
    on_toggle?,
    on_toggle_cb?,
    extra_class~,
  )
  let wrapper_children : Array[@Ui.ViewNode[Msg, R]] = [trig_node]
  if open {
    wrapper_children.push(
      prim_select_panel(
        options,
        value~,
        highlighted~,
        design~,
        on_select?,
        on_select_cb?,
      ),
    )
  }
  prim_styled_el(prim_tag_vstack, "select-root", "relative", testid?, key?).children(
    wrapper_children,
  )
}

///|
fn[Msg, R] prim_toast(
  title~ : String,
  body~ : String = "",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  action? : @Ui.ViewNode[Msg, R],
  on_dismiss? : Msg,
  on_dismiss_cb? : () -> Unit,
  title_extra_class~ : String = "",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = @skin.part_class(design, "toast.root", extra=extra_class)
  let title_cls = @skin.part_class(
    design,
    "toast.title",
    extra=title_extra_class,
  )
  let body_cls = @skin.part_class(design, "toast.body")
  let parts : Array[@Ui.ViewNode[Msg, R]] = [
    prim_styled_text("toast-title", title_cls, title),
  ]
  if !body.is_empty() {
    parts.push(prim_styled_text("toast-body", body_cls, body))
  }
  match action {
    Some(act) => {
      parts.push(act)
      prim_styled_el(
        prim_tag_hstack,
        "toast-root",
        root_cls,
        role="status",
        testid?,
        key?,
      ).children(parts)
    }
    None => {
      let mut root = prim_styled_el(
        prim_tag_row_button,
        "toast-root",
        root_cls,
        role="status",
        testid?,
        key?,
      )
      root = prim_with_click(root, false, on_dismiss, on_dismiss_cb)
      root.children(parts)
    }
  }
}

///|
fn[Msg, R] prim_breadcrumb(
  items : ArrayView[(String, String)],
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_navigate? : (String) -> Msg,
  on_navigate_cb? : (String) -> Unit,
  separator_text~ : String = "/",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let row_cls = @skin.part_class(design, "breadcrumb.row", extra=extra_class)
  let sep_cls = @skin.part_class(design, "breadcrumb.sep")
  let cur_cls = @skin.part_class(design, "breadcrumb.item.current")
  let idle_cls = @skin.part_class(design, "breadcrumb.item.idle")
  let cur_lbl = @skin.part_class(design, "breadcrumb.label.current")
  let idle_lbl = @skin.part_class(design, "breadcrumb.label.idle")
  let nodes : Array[@Ui.ViewNode[Msg, R]] = []
  let last = items.length() - 1
  for i = 0; i < items.length(); i = i + 1 {
    let (id, label) = items[i]
    if i > 0 {
      nodes.push(prim_styled_text("breadcrumb-sep", sep_cls, separator_text))
    }
    if i == last {
      nodes.push(
        prim_styled_el(prim_tag_hstack, "breadcrumb-current", cur_cls, key=id)
        .attr("aria-current", "page")
        .children([prim_styled_text("breadcrumb-label", cur_lbl, label)]),
      )
    } else {
      let btn = prim_with_mapped_click(
        prim_styled_el(
          prim_tag_row_button,
          "breadcrumb-item",
          idle_cls,
          role="link",
          key=id,
        ),
        false,
        id,
        on_navigate,
        on_navigate_cb,
      )
      nodes.push(
        btn.children([prim_styled_text("breadcrumb-label", idle_lbl, label)]),
      )
    }
  }
  prim_styled_el(
    prim_tag_hstack,
    "breadcrumb-row",
    row_cls,
    role="navigation",
    testid?,
    key?,
  )
  .attr("aria-label", "Breadcrumb")
  .children(nodes)
}

///|
fn[Msg, R] prim_empty_state(
  title~ : String,
  detail~ : String = "",
  icon? : @Ui.ViewNode[Msg, R],
  action? : @Ui.ViewNode[Msg, R],
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  title_extra_class~ : String = "",
  detail_extra_class~ : String = "",
  testid? : String,
  title_testid? : String,
  detail_testid? : String,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let root_cls = @skin.part_class(design, "empty.root", extra=extra_class)
  let title_cls = @skin.part_class(
    design,
    "empty.title",
    extra=title_extra_class,
  )
  let detail_cls = @skin.part_class(
    design,
    "empty.detail",
    extra=detail_extra_class,
  )
  let items : Array[@Ui.ViewNode[Msg, R]] = []
  match icon {
    Some(ic) => items.push(ic)
    None => ()
  }
  items.push(
    prim_styled_text("empty-title", title_cls, title, testid?=title_testid),
  )
  if !detail.is_empty() {
    items.push(
      prim_styled_text(
        "empty-detail",
        detail_cls,
        detail,
        testid?=detail_testid,
      ),
    )
  }
  match action {
    Some(a) => items.push(a)
    None => ()
  }
  prim_styled_el(
    prim_tag_vstack,
    "empty-root",
    root_cls,
    role="status",
    testid?,
    key?,
  ).children(items)
}
