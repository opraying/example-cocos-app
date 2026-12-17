///|
/// Unstyled headless containers, overlays, navigation, calendar, progress, and
/// surfaces over `@Ui.ViewNode[Msg, R]` (`opraying/ui-kit/UiKitBase`).

///|
pub fn[Msg, R] tabs(
  value : () -> String,
  orientation~ : String = "horizontal",
  activation_mode~ : String = "automatic",
  disabled~ : Bool = false,
  indicator_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = indicator_class
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_hstack,
      "tabs-track",
      role="tablist",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .attr("aria-orientation", orientation)
    .attr("data-activation-mode", activation_mode)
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

///|
pub fn[Msg, R] tab(
  value : String,
  selected~ : Bool? = None,
  disabled~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_press~ : (() -> Unit)? = None,
  on_press_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let is_sel = selected.unwrap_or(false)
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_row_button,
      "tab-trigger",
      role="tab",
      state=if is_sel { "selected" } else { "idle" },
      disabled~,
      class~,
      id~,
      testid?,
      key=key.unwrap_or(value),
      accessibility_label~,
    )
    .prop_str("selected", if is_sel { value } else { "" })
    .attr("aria-selected", if is_sel { "true" } else { "false" })
  if !disabled {
    b = b.on_ex("click", fn(_) {
      match on_press {
        Some(cb) => cb()
        None => ()
      }
      on_press_msg
    })
  }
  b.children(children)
}

///|
pub fn[Msg, R] collapsible(
  open : () -> Bool,
  disabled~ : Bool = false,
  trigger_class~ : String = "",
  content_class~ : String = "",
  trigger~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_change~ : ((Bool) -> Unit)? = None,
  on_change_msg? : (Bool) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let is_open = open()
  let kids : Array[@Ui.ViewNode[Msg, R]] = []
  if !trigger.is_empty() {
    let mut trig_b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_row_button,
      "collapsible-trigger",
      role="button",
      state=if is_open { "open" } else { "closed" },
      disabled~,
      class=trigger_class,
    ).attr("aria-expanded", if is_open { "true" } else { "false" })
    if !disabled {
      trig_b = trig_b.on_ex("click", fn(_) {
        let next = !open()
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
    kids.push(trig_b.children(trigger))
  }
  if is_open {
    kids.push(
      headless_el(
        tag_vstack,
        "collapsible-content",
        state="open",
        class=content_class,
      ).children(children),
    )
  }
  headless_el(
    tag_vstack,
    "collapsible-root",
    state=if is_open { "open" } else { "closed" },
    disabled~,
    class~,
    id~,
    testid?,
    key?,
  ).children(kids)
}

///|
pub fn[Msg, R] accordion(
  value : () -> String,
  multiple~ : Bool = false,
  collapsible~ : Bool = true,
  disabled~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_change~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_vstack,
      "accordion-root",
      role="region",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
    )
    .attr("data-multiple", if multiple { "true" } else { "false" })
    .attr("data-collapsible", if collapsible { "true" } else { "false" })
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

///|
pub fn[Msg, R] accordion_item(
  value : String,
  disabled~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_vstack,
    "accordion-item",
    disabled~,
    class~,
    id~,
    testid?,
    key=key.unwrap_or(value),
  )
  .attr("data-value", value)
  .children(children)
}

///|
pub fn[Msg, R] dialog(
  open : () -> Bool,
  close_on_escape~ : Bool = true,
  close_on_backdrop_press~ : Bool = true,
  panel_class~ : String = "",
  backdrop_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_open_change~ : ((Bool) -> Unit)? = None,
  on_cancel~ : (() -> Unit)? = None,
  on_dismiss_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = close_on_escape
  if !open() {
    return @Ui.ViewNode::empty()
  }
  let mut backdrop : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_row_button,
    "dialog-backdrop",
    state="open",
    class=if backdrop_class.is_empty() { class } else { backdrop_class },
    id~,
    testid?,
    key?,
  )
  if close_on_backdrop_press {
    backdrop = backdrop.on_ex("click", fn(_) {
      match on_open_change {
        Some(cb) => cb(false)
        None => ()
      }
      match on_cancel {
        Some(cb) => cb()
        None => ()
      }
      on_dismiss_msg
    })
  }
  let panel = headless_el(
      tag_vstack,
      "dialog-panel",
      role="dialog",
      state="open",
      class=panel_class,
      accessibility_label~,
    )
    .attr("aria-modal", "true")
    .children(children)
  backdrop.children([panel])
}

///|
pub fn[Msg, R] alert_dialog(
  open : () -> Bool,
  title~ : String = "",
  description~ : String = "",
  presentation~ : String = "dialog",
  close_on_escape~ : Bool = true,
  close_on_backdrop_press~ : Bool = true,
  panel_class~ : String = "",
  backdrop_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_open_change~ : ((Bool) -> Unit)? = None,
  on_dismiss_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = presentation
  let items : Array[@Ui.ViewNode[Msg, R]] = []
  if !title.is_empty() {
    items.push(base_label(title))
  }
  if !description.is_empty() {
    items.push(base_label(description))
  }
  for c in children {
    items.push(c)
  }
  dialog(
    open,
    close_on_escape~,
    close_on_backdrop_press~,
    panel_class~,
    backdrop_class~,
    children=items,
    on_open_change~,
    on_dismiss_msg?,
    class~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] popover(
  open : () -> Bool,
  placement~ : String = "bottom",
  align~ : String = "start",
  offset~ : Double = 4.0,
  popup_class~ : String = "",
  trigger~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_open_change~ : ((Bool) -> Unit)? = None,
  on_dismiss_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let is_open = open()
  let b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_popover,
      "popover-root",
      role="dialog",
      state=if is_open { "open" } else { "closed" },
      class~,
      id~,
      testid?,
      key?,
    )
    .prop_bool("open", is_open)
    .attr("data-placement", placement)
    .attr("data-align", align)
    .attr("data-offset", offset.to_string())
    .on_ex("dismiss", fn(_) {
      match on_open_change {
        Some(cb) => cb(false)
        None => ()
      }
      on_dismiss_msg
    })
  let kids : Array[@Ui.ViewNode[Msg, R]] = []
  for t in trigger {
    kids.push(t)
  }
  if is_open {
    kids.push(
      headless_el(tag_vstack, "popover-panel", state="open", class=popup_class).children(
        children,
      ),
    )
  }
  b.children(kids)
}

///|
pub fn[Msg, R] tooltip(
  open : () -> Bool,
  placement~ : String = "top",
  delay~ : Double = 300.0,
  content_class~ : String = "",
  content~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_open_change~ : ((Bool) -> Unit)? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (delay, on_open_change)
  let kids : Array[@Ui.ViewNode[Msg, R]] = children.to_owned()
  if open() {
    kids.push(
      headless_el(
        tag_hstack,
        "tooltip-panel",
        role="tooltip",
        state="open",
        class=content_class,
      )
      .attr("data-placement", placement)
      .children(content),
    )
  }
  headless_el(tag_vstack, "tooltip-root", class~, id~, testid?, key?).children(
    kids,
  )
}

///|
pub fn[Msg, R] menu(
  open : () -> Bool,
  popup_class~ : String = "",
  backdrop_class~ : String = "",
  trigger~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_open_change~ : ((Bool) -> Unit)? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (backdrop_class, on_open_change)
  let kids : Array[@Ui.ViewNode[Msg, R]] = trigger.to_owned()
  if open() {
    kids.push(
      headless_el(
        tag_vstack,
        "menu-panel",
        role="menu",
        state="open",
        class=popup_class,
      ).children(children),
    )
  }
  headless_el(tag_vstack, "menu-root", class~, id~, testid?, key?).children(
    kids,
  )
}

///|
pub fn[Msg, R] menu_item(
  label : String,
  disabled~ : Bool = false,
  on_select~ : (() -> Unit)? = None,
  on_select_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_row_button,
    "menu-item",
    role="menuitem",
    state=if disabled { "disabled" } else { "idle" },
    disabled~,
    class~,
    id~,
    testid?,
    key?,
  )
  if !disabled {
    b = b.on_ex("click", fn(_) {
      match on_select {
        Some(cb) => cb()
        None => ()
      }
      on_select_msg
    })
  }
  b.children([base_label(label)])
}

///|
pub fn[Msg, R] calendar(
  value : () -> String?,
  first_day_of_week~ : Int32 = 0,
  header_class~ : String = "",
  body_class~ : String = "",
  month_class~ : String = "",
  row_class~ : String = "",
  item_class~ : String = "",
  on_change~ : ((String?) -> Unit)? = None,
  on_change_msg? : (String?) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (header_class, body_class, month_class, row_class, item_class)
  headless_el(
    tag_vstack,
    "calendar-root",
    role="grid",
    class~,
    id~,
    testid?,
    key?,
  )
  .attr("data-first-day-of-week", first_day_of_week.to_string())
  .dyn_attr("ui_prop:value", fn() { value().unwrap_or("") })
  .on_ex("change", fn(p) {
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
  .to_node()
}

///|
pub fn[Msg, R] date_picker(
  value : () -> String?,
  open~ : (() -> Bool)? = None,
  popup_class~ : String = "",
  calendar_class~ : String = "",
  trigger~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_change~ : ((String?) -> Unit)? = None,
  on_open_change~ : ((Bool) -> Unit)? = None,
  on_change_msg? : (String?) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (popup_class, on_open_change)
  let kids : Array[@Ui.ViewNode[Msg, R]] = trigger.to_owned()
  let is_open = match open {
    Some(f) => f()
    None => false
  }
  if is_open {
    kids.push(calendar(value, on_change~, on_change_msg?, class=calendar_class))
  }
  headless_el(
    tag_vstack,
    "date-picker-root",
    state=if is_open { "open" } else { "closed" },
    class~,
    id~,
    testid?,
    key?,
  )
  .dyn_attr("ui_prop:value", fn() { value().unwrap_or("") })
  .children(kids)
}

///|
pub fn[Msg, R] progress(
  value : () -> Double,
  indeterminate~ : Bool = false,
  track_class~ : String = "",
  indicator_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (track_class, indicator_class, children)
  headless_el(
    tag_progress,
    "progress-bar",
    role="progressbar",
    state=if indeterminate { "indeterminate" } else { "determinate" },
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  .attr("aria-valuemin", "0")
  .attr("aria-valuemax", "1")
  .prop_num("min", 0.0)
  .prop_num("max", 1.0)
  .prop_bool("indeterminate", indeterminate)
  .dyn_attr("ui_prop:num_value", fn() { value().to_string() })
  .dyn_attr("aria-valuenow", fn() { value().to_string() })
  .to_node()
}

///|
pub fn[Msg, R] avatar(
  name~ : String = "",
  src~ : String = "",
  show_initials~ : Bool = true,
  image_class~ : String = "",
  fallback_class~ : String = "",
  initials_class~ : String = "",
  fallback~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (src, image_class, fallback_class)
  let kids : Array[@Ui.ViewNode[Msg, R]] = []
  if !fallback.is_empty() {
    for c in fallback {
      kids.push(c)
    }
  } else if show_initials && !name.is_empty() {
    kids.push(
      headless_el(tag_label, "avatar-initials", class=initials_class)
      .prop_str("text", name)
      .text_child(name),
    )
  }
  for c in children {
    kids.push(c)
  }
  let eff_label = match accessibility_label {
    Some(_) => accessibility_label
    None => if name.is_empty() { None } else { Some(name) }
  }
  headless_el(
    tag_hstack,
    "avatar-root",
    role="img",
    class~,
    id~,
    testid?,
    key?,
    accessibility_label=eff_label,
  ).children(kids)
}

///|
pub fn[Msg, R] badge(
  label : String,
  label_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let kids : Array[@Ui.ViewNode[Msg, R]] = [
    headless_el(tag_label, "badge-label", class=label_class)
    .prop_str("text", label)
    .text_child(label),
  ]
  for c in children {
    kids.push(c)
  }
  let eff_label = match accessibility_label {
    Some(_) => accessibility_label
    None => Some(label)
  }
  headless_el(
    tag_hstack,
    "badge-root",
    role="status",
    class~,
    id~,
    testid?,
    key?,
    accessibility_label=eff_label,
  ).children(kids)
}

///|
pub fn[Msg, R] separator(
  vertical~ : Bool = false,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el(
    tag_divider,
    "separator-root",
    role="separator",
    class~,
    id~,
    testid?,
    key?,
  )
  .prop_bool("vertical", vertical)
  .to_node()
}

///|
pub fn[Msg, R] glass(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  headless_el("ui:custom:glass_view", "glass-root", class~, id~, testid?, key?)
  .prop_str("chrome", "system:glass")
  .children(children)
}
