///|
/// Unstyled headless primitives over `@Ui.ViewNode[Msg, R]`, `opraying/ui-kit`,
/// (`opraying/ui-kit/UiKitBase`, zero-FFI).

///|
pub using @UiKitSpec {
  type ComponentMeta,
  type ComponentSpec,
  type NativeWidgetKind,
  type SlotSpec,
  STATE_CHECKED,
  STATE_DISABLED,
  STATE_EXPANDED,
  STATE_FOCUSED,
  STATE_FOCUS_VISIBLE,
  STATE_FOCUS_WITHIN,
  STATE_HIGHLIGHTED,
  STATE_HOVERED,
  STATE_INDETERMINATE,
  STATE_NONE,
  STATE_PRESSED,
  STATE_SELECTED,
  all_component_specs,
  find_component_spec,
  state_mask_to_data_attrs,
}

///|
pub using @UiKitBehaviors {
  type OpenState,
  type OverlayAlign,
  type OverlayPlacement,
  type OverlayRect,
  type OverlaySide,
  type PresencePhase,
  type PresenceState,
  type RovingFocus,
  type SelectState,
  overlay_place,
  place_overlay,
}

///|
let tag_vstack : String = "ui:vstack"

///|
let tag_hstack : String = "ui:hstack"

///|
let tag_row_button : String = "ui:row_button"

///|
let tag_label : String = "ui:label"

///|
let tag_text_field : String = "ui:text_field"

///|
let tag_search_field : String = "ui:search_field"

///|
let tag_slider : String = "ui:slider"

///|
let tag_progress : String = "ui:progress"

///|
let tag_divider : String = "ui:divider"

///|
let tag_scroll : String = "ui:scroll"

///|
let tag_popover : String = "ui:popover"

///|
fn[Msg, R] base_label(text : String) -> @Ui.ViewNode[Msg, R] {
  @Ui.ViewBuilder::make("ui:label").prop_str("text", text).text_child(text)
}

///|
fn effective_testid(testid : String?, id : String) -> String? {
  match testid {
    Some(t) if !t.is_empty() => Some(t)
    _ => if !id.is_empty() { Some(id) } else { None }
  }
}

///|
fn[Msg, R] headless_el(
  tag : String,
  slot : String,
  role~ : String = "",
  state~ : String = "",
  disabled~ : Bool = false,
  class~ : String = "",
  id~ : String = "",
  testid? : String,
  key? : String,
  accessibility_label~ : String? = None,
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = @Ui.ViewBuilder::make(tag).attr(
    "data-slot", slot,
  )
  if !class.is_empty() {
    b = b.class_name(class).prop_str("class", class)
  }
  if !role.is_empty() {
    b = b.attr("role", role)
  }
  if !state.is_empty() {
    b = b.attr("data-state", state).prop_str("data_state", state)
  }
  if disabled {
    b = b.bool_attr("disabled", true).prop_bool("disabled", true)
  }
  match accessibility_label {
    Some(lbl) if !lbl.is_empty() => b = b.attr("aria-label", lbl)
    _ => ()
  }
  match effective_testid(testid, id) {
    Some(tid) => b = b.attr("data-testid", tid).prop_str("testid", tid)
    None => ()
  }
  match key {
    Some(k) if !k.is_empty() => b = b.key(k)
    _ => ()
  }
  b
}

///|
fn parse_base_double(raw : String) -> Double? {
  let s = raw.trim().to_owned()
  if s.is_empty() {
    return None
  }
  let mut neg = false
  let mut started = false
  let mut seen_dot = false
  let mut frac_div = 1.0
  let mut acc = 0.0
  for ch in s {
    if !started && ch == '-' {
      neg = true
      started = true
    } else if ch >= '0' && ch <= '9' {
      started = true
      let d = (ch.to_int() - '0'.to_int()).to_double()
      if seen_dot {
        frac_div = frac_div * 10.0
        acc = acc + d / frac_div
      } else {
        acc = acc * 10.0 + d
      }
    } else if ch == '.' && !seen_dot {
      seen_dot = true
      started = true
    } else {
      return None
    }
  }
  if !started {
    None
  } else if neg {
    Some(-acc)
  } else {
    Some(acc)
  }
}

///|
fn parse_base_int(raw : String) -> Int32? {
  parse_base_double(raw).map(fn(v) { v.round().to_int() })
}

///|
pub(all) struct SelectItemSpec {
  value : String
  title : String
  disabled : Bool
  group : String?
}

///|
pub fn SelectItemSpec::new(
  value : String,
  title : String,
  disabled~ : Bool = false,
  group~ : String? = None,
) -> SelectItemSpec {
  { value, title, disabled, group, }
}

///|
pub fn SelectItemSpec::to_json(self : SelectItemSpec) -> Json {
  let obj : Map[String, Json] = Map([
    ("value", Json::string(self.value)),
    ("title", Json::string(self.title)),
    ("disabled", Json::boolean(self.disabled)),
  ])
  match self.group {
    Some(g) => obj.set("group", Json::string(g))
    None => ()
  }
  Json::object(obj)
}

///|
pub fn select_items_json(items : Array[SelectItemSpec]) -> Json {
  Json::array(items.map(fn(it) { it.to_json() }))
}

///|
pub fn[Msg, R] button(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  disabled~ : Bool = false,
  selected~ : Bool = false,
  accessibility_label~ : String? = None,
  on_press~ : (() -> Unit)? = None,
  on_press_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let state = if disabled {
    "disabled"
  } else if selected {
    "selected"
  } else {
    "idle"
  }
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_row_button,
    "button-root",
    role="button",
    state~,
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  if selected {
    b = b.attr("aria-pressed", "true")
  }
  if !disabled {
    match on_press_msg {
      Some(msg) => b = b.on_click(msg)
      None => ()
    }
    match on_press {
      Some(cb) =>
        b = b.on_ex("click", fn(_) {
          cb()
          None
        })
      None => ()
    }
  }
  b.children(children)
}

///|
pub fn[Msg, R] checkbox(
  checked : () -> Bool,
  disabled~ : Bool = false,
  indeterminate~ : Bool = false,
  indicator_class~ : String = "",
  indicator~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((Bool) -> Unit)? = None,
  on_change_msg? : (Bool) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_row_button,
      "checkbox-root",
      role="checkbox",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_bool("indeterminate", indeterminate)
    .dyn_attr("aria-checked", fn() {
      if indeterminate {
        "mixed"
      } else if checked() {
        "true"
      } else {
        "false"
      }
    })
    .dyn_attr("data-state", fn() {
      if disabled {
        "disabled"
      } else if indeterminate {
        "indeterminate"
      } else if checked() {
        "checked"
      } else {
        "unchecked"
      }
    })
    .dyn_attr("ui_prop:checked", fn() {
      if checked() {
        "true"
      } else {
        "false"
      }
    })
  if !disabled {
    let fire = fn(next : Bool) -> Msg? {
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(next))
        None => None
      }
    }
    b = b
      .on_ex("change", fn(p) { fire(p.checked()) })
      .on_ex("click", fn(_) { fire(!checked()) })
  }
  let all_children : Array[@Ui.ViewNode[Msg, R]] = []
  if !indicator.is_empty() || !indicator_class.is_empty() {
    let ind : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_hstack,
      "checkbox-indicator",
      class=indicator_class,
      disabled~,
    )
    all_children.push(ind.children(indicator))
  }
  for c in children {
    all_children.push(c)
  }
  b.children(all_children)
}

///|
pub fn[Msg, R] switch_toggle(
  checked : () -> Bool,
  disabled~ : Bool = false,
  track_class~ : String = "",
  thumb_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((Bool) -> Unit)? = None,
  on_change_msg? : (Bool) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_row_button,
      "switch-root",
      role="switch",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .dyn_attr("aria-checked", fn() { if checked() { "true" } else { "false" } })
    .dyn_attr("data-state", fn() {
      if disabled {
        "disabled"
      } else if checked() {
        "checked"
      } else {
        "unchecked"
      }
    })
    .dyn_attr("ui_prop:checked", fn() {
      if checked() {
        "true"
      } else {
        "false"
      }
    })
  if !disabled {
    let fire = fn(next : Bool) -> Msg? {
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(next))
        None => None
      }
    }
    b = b
      .on_ex("change", fn(p) { fire(p.checked()) })
      .on_ex("click", fn(_) { fire(!checked()) })
  }
  let all_children : Array[@Ui.ViewNode[Msg, R]] = []
  if !track_class.is_empty() || !thumb_class.is_empty() {
    let thumb : @Ui.ViewNode[Msg, R] = headless_el(
      tag_vstack,
      "switch-thumb",
      class=thumb_class,
    ).to_node()
    let track : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_hstack,
      "switch-track",
      class=track_class,
    ).dyn_attr("class", fn() {
      let align_cls = if checked() { "justify-end" } else { "justify-start" }
      if track_class.is_empty() {
        align_cls
      } else {
        "\{track_class} \{align_cls}"
      }
    })
    all_children.push(track.children([thumb]))
  }
  for c in children {
    all_children.push(c)
  }
  b.children(all_children)
}

///|
pub fn[Msg, R] radio_group(
  value : () -> String,
  disabled~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_vstack,
    "radio-root",
    role="radiogroup",
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  ).dyn_attr("ui_prop:selected", value)
  if !disabled {
    b = b.on_ex("change", fn(p) {
      let next = p.value()
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(next))
        None => None
      }
    })
  }
  b.children(children)
}

///|
pub fn[Msg, R] radio_item(
  value : String,
  checked~ : Bool? = None,
  disabled~ : Bool = false,
  indicator_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_select~ : (() -> Unit)? = None,
  on_select_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let is_checked = checked.unwrap_or(false)
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_row_button,
      "radio-option",
      role="radio",
      state=if is_checked { "checked" } else { "unchecked" },
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_str("value", value)
    .prop_bool("checked", is_checked)
    .attr("aria-checked", if is_checked { "true" } else { "false" })
  if !disabled {
    b = b.on_ex("click", fn(_) {
      match on_select {
        Some(cb) => cb()
        None => ()
      }
      on_select_msg
    })
  }
  let all_children : Array[@Ui.ViewNode[Msg, R]] = []
  if !indicator_class.is_empty() {
    all_children.push(
      headless_el(tag_hstack, "radio-control", class=indicator_class).to_node(),
    )
  }
  for c in children {
    all_children.push(c)
  }
  b.children(all_children)
}

///|
pub fn[Msg, R] slider(
  value : () -> Double,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step~ : Double = 1.0,
  disabled~ : Bool = false,
  track_class~ : String = "",
  indicator_class~ : String = "",
  range_class~ : String = "",
  thumb_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((Double) -> Unit)? = None,
  on_change_msg? : (Double) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = children
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_slider,
      "slider-root",
      role="slider",
      state=if disabled { "disabled" } else { "idle" },
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_num("min", min)
    .prop_num("max", max)
    .prop_num("step", step)
    .attr("aria-valuemin", min.to_string())
    .attr("aria-valuemax", max.to_string())
    .dyn_attr("aria-valuenow", fn() { value().to_string() })
    .dyn_attr("ui_prop:num_value", fn() { value().to_string() })
  if !track_class.is_empty() {
    b = b.attr("data-track-class", track_class)
  }
  if !indicator_class.is_empty() {
    b = b.attr("data-indicator-class", indicator_class)
  }
  if !range_class.is_empty() {
    b = b.attr("data-range-class", range_class)
  }
  if !thumb_class.is_empty() {
    b = b.attr("data-thumb-class", thumb_class)
  }
  if !disabled {
    b = b.on_ex("change", fn(p) {
      match parse_base_double(p.value()) {
        Some(next) => {
          match on_change {
            Some(cb) => cb(next)
            None => ()
          }
          match on_change_msg {
            Some(f) => Some(f(next))
            None => None
          }
        }
        None => None
      }
    })
  }
  b.to_node()
}

///|
pub fn[Msg, R] stepper(
  value : () -> Double,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step~ : Double = 1.0,
  disabled~ : Bool = false,
  decrement_class~ : String = "",
  increment_class~ : String = "",
  decrement~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  increment~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((Double) -> Unit)? = None,
  on_change_msg? : (Double) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let fire = fn(next : Double) -> Msg? {
    let clamped = if next < min { min } else if next > max { max } else { next }
    match on_change {
      Some(cb) => cb(clamped)
      None => ()
    }
    match on_change_msg {
      Some(f) => Some(f(clamped))
      None => None
    }
  }
  let mut dec_btn : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_row_button,
    "stepper-decrement",
    role="button",
    disabled~,
    class=decrement_class,
  )
  let mut inc_btn : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_row_button,
    "stepper-increment",
    role="button",
    disabled~,
    class=increment_class,
  )
  if !disabled {
    dec_btn = dec_btn.on_ex("click", fn(_) { fire(value() - step) })
    inc_btn = inc_btn.on_ex("click", fn(_) { fire(value() + step) })
  }
  let dec_kids : Array[@Ui.ViewNode[Msg, R]] = if decrement.is_empty() {
    [base_label("-")]
  } else {
    decrement.to_owned()
  }
  let inc_kids : Array[@Ui.ViewNode[Msg, R]] = if increment.is_empty() {
    [base_label("+")]
  } else {
    increment.to_owned()
  }
  headless_el(
    tag_hstack,
    "stepper-root",
    role="group",
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  .prop_num("min", min)
  .prop_num("max", max)
  .prop_num("step", step)
  .dyn_attr("ui_prop:num_value", fn() { value().to_string() })
  .children([dec_btn.children(dec_kids), inc_btn.children(inc_kids)])
}

///|
pub fn[Msg, R] number_input(
  value : () -> Double?,
  min~ : Double? = None,
  max~ : Double? = None,
  step~ : Double = 1.0,
  disabled~ : Bool = false,
  read_only~ : Bool = false,
  placeholder~ : String? = None,
  input_class~ : String = "",
  decrement_class~ : String = "",
  increment_class~ : String = "",
  accessibility_label~ : String? = None,
  on_change~ : ((Double?) -> Unit)? = None,
  on_change_msg? : (Double?) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (decrement_class, increment_class)
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_text_field,
      "number-input-root",
      role="spinbutton",
      disabled~,
      class=if input_class.is_empty() {
        class
      } else {
        "\{class} \{input_class}"
      },
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_num("step", step)
    .prop_bool("readonly", read_only)
    .dyn_attr("ui_prop:value", fn() {
      match value() {
        Some(n) => n.to_string()
        None => ""
      }
    })
  match min {
    Some(m) => b = b.prop_num("min", m)
    None => ()
  }
  match max {
    Some(m) => b = b.prop_num("max", m)
    None => ()
  }
  match placeholder {
    Some(ph) if !ph.is_empty() =>
      b = b.attr("placeholder", ph).prop_str("placeholder", ph)
    _ => ()
  }
  if !disabled && !read_only {
    b = b.on_ex("input", fn(p) {
      let parsed = parse_base_double(p.value())
      match on_change {
        Some(cb) => cb(parsed)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(parsed))
        None => None
      }
    })
  }
  b.to_node()
}

///|
pub fn[Msg, R] otp_input(
  value : () -> String,
  length~ : Int32 = 6,
  masked~ : Bool = false,
  disabled~ : Bool = false,
  cell_class~ : String = "",
  group_class~ : String = "",
  accessibility_label~ : String? = None,
  on_change~ : ((String) -> Unit)? = None,
  on_complete~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (cell_class, group_class)
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_text_field,
      "otp-input-root",
      role="textbox",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_num("length", length.to_double())
    .prop_bool("masked", masked)
    .dyn_attr("ui_prop:value", value)
  if !disabled {
    b = b.on_ex("input", fn(p) {
      let s = p.value()
      match on_change {
        Some(cb) => cb(s)
        None => ()
      }
      if s.length() >= length {
        match on_complete {
          Some(cb) => cb(s)
          None => ()
        }
      }
      match on_change_msg {
        Some(f) => Some(f(s))
        None => None
      }
    })
  }
  b.to_node()
}

///|
pub fn[Msg, R] select(
  items : Array[SelectItemSpec],
  value : () -> String?,
  open~ : (() -> Bool)? = None,
  searchable~ : Bool = false,
  disabled~ : Bool = false,
  popup_class~ : String = "",
  list_class~ : String = "",
  item_class~ : String = "",
  trigger~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((String?) -> Unit)? = None,
  on_open_change~ : ((Bool) -> Unit)? = None,
  on_change_msg? : (String?) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (popup_class, list_class)
  let is_open = match open {
    Some(f) => f()
    None => false
  }
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_vstack,
      "select-root",
      role="combobox",
      state=if is_open { "open" } else { "closed" },
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_bool("searchable", searchable)
    .prop_str("items", select_items_json(items).stringify())
    .dyn_attr("ui_prop:selected", fn() { value().unwrap_or("") })
    .dyn_attr("aria-expanded", fn() {
      match open {
        Some(f) => if f() { "true" } else { "false" }
        None => "false"
      }
    })
  let kids : Array[@Ui.ViewNode[Msg, R]] = []
  for t in trigger {
    kids.push(t)
  }
  if is_open {
    let opt_nodes : Array[@Ui.ViewNode[Msg, R]] = []
    let cur_val = value()
    for it in items {
      let selected = cur_val == Some(it.value)
      let mut opt_b : @Ui.ViewBuilder[Msg, R] = headless_el(
        tag_row_button,
        "select-option",
        role="option",
        state=if selected { "selected" } else { "idle" },
        disabled=it.disabled,
        class=item_class,
        key=it.value,
      ).attr("aria-selected", if selected { "true" } else { "false" })
      if !it.disabled {
        opt_b = opt_b.on_ex("click", fn(_) {
          match on_change {
            Some(cb) => cb(Some(it.value))
            None => ()
          }
          match on_open_change {
            Some(cb) => cb(false)
            None => ()
          }
          match on_change_msg {
            Some(f) => Some(f(Some(it.value)))
            None => None
          }
        })
      }
      opt_nodes.push(opt_b.children([base_label(it.title)]))
    }
    kids.push(
      headless_el(tag_vstack, "select-panel", role="listbox", state="open").children(
        opt_nodes,
      ),
    )
  }
  b = b.on_ex("select", fn(p) {
    let next : String? = if p.value().is_empty() {
      None
    } else {
      Some(p.value())
    }
    match on_change {
      Some(cb) => cb(next)
      None => ()
    }
    match on_change_msg {
      Some(f) => Some(f(next))
      None => None
    }
  })
  b.children(kids)
}

///|
pub fn[Msg, R] combobox(
  items : Array[SelectItemSpec],
  value : () -> Array[String],
  multiple~ : Bool = false,
  placeholder~ : String = "Search...",
  disabled~ : Bool = false,
  popup_class~ : String = "",
  item_class~ : String = "",
  input_class~ : String = "",
  accessibility_label~ : String? = None,
  on_change~ : ((Array[String]) -> Unit)? = None,
  on_change_msg? : (Array[String]) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (popup_class, item_class)
  let mut inp : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_text_field,
      "combobox-input",
      role="textbox",
      disabled~,
      class=input_class,
    )
    .attr("placeholder", placeholder)
    .prop_str("placeholder", placeholder)
  if !disabled {
    inp = inp.on_ex("input", fn(p) {
      let next = [p.value()]
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(next))
        None => None
      }
    })
  }
  headless_el(
    tag_vstack,
    "combobox-root",
    role="combobox",
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  .prop_bool("multiple", multiple)
  .prop_str("items", select_items_json(items).stringify())
  .dyn_attr("data-value", fn() { value().join(",") })
  .children([inp.to_node()])
}

///|
pub fn[Msg, R] text_field(
  value : () -> String,
  placeholder~ : String = "",
  disabled~ : Bool = false,
  accessibility_label~ : String? = None,
  on_change~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_text_field,
      "input-root",
      role="textbox",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_str("placeholder", placeholder)
    .dyn_attr("ui_prop:value", value)
  if !placeholder.is_empty() {
    b = b.attr("placeholder", placeholder)
  }
  if !disabled {
    b = b.on_ex("input", fn(p) {
      let next = p.value()
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(next))
        None => None
      }
    })
  }
  b.to_node()
}

///|
pub fn[Msg, R] search_field(
  value : () -> String,
  placeholder~ : String = "Search...",
  disabled~ : Bool = false,
  accessibility_label~ : String? = None,
  on_change~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_search_field,
      "search-field-root",
      role="searchbox",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_str("placeholder", placeholder)
    .dyn_attr("ui_prop:value", value)
  if !placeholder.is_empty() {
    b = b.attr("placeholder", placeholder)
  }
  if !disabled {
    b = b.on_ex("input", fn(p) {
      let next = p.value()
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(next))
        None => None
      }
    })
  }
  b.to_node()
}

///|
pub fn[Msg, R] toggle(
  pressed : () -> Bool,
  value~ : String = "",
  disabled~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((Bool) -> Unit)? = None,
  on_change_msg? : (Bool) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_row_button,
      "toggle-root",
      role="button",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .dyn_attr("aria-pressed", fn() { if pressed() { "true" } else { "false" } })
    .dyn_attr("data-state", fn() {
      if disabled {
        "disabled"
      } else if pressed() {
        "on"
      } else {
        "off"
      }
    })
  if !value.is_empty() {
    b = b.prop_str("value", value)
  }
  if !disabled {
    b = b.on_ex("click", fn(_) {
      let next = !pressed()
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(next))
        None => None
      }
    })
  }
  b.children(children)
}

///|
pub fn[Msg, R] toggle_group(
  value : () -> String,
  multiple~ : Bool = false,
  disabled~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_hstack,
      "toggle-row",
      role="group",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_bool("multiple", multiple)
    .dyn_attr("ui_prop:selected", value)
  if !disabled {
    b = b.on_ex("change", fn(p) {
      let next = p.value()
      match on_change {
        Some(cb) => cb(next)
        None => ()
      }
      match on_change_msg {
        Some(f) => Some(f(next))
        None => None
      }
    })
  }
  b.children(children)
}
