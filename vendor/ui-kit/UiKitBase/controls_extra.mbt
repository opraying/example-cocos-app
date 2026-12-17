///|
/// Additional headless input/scroll primitives over `@Ui.ViewNode[Msg, R]` (`opraying/ui-kit/UiKitBase`).

///|
pub fn[Msg, R] secure_field(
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
      "secure-field-root",
      role="textbox",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_str("placeholder", placeholder)
    .prop_bool("__secure", true)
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
pub fn[Msg, R] text_area(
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
      "textarea-root",
      role="textbox",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .prop_str("placeholder", placeholder)
    .prop_bool("multiline", true)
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
pub fn[Msg, R] link(
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  href~ : String? = None,
  open_with~ : String? = None,
  disabled~ : Bool = false,
  current~ : Bool = false,
  accessibility_label~ : String? = None,
  on_open~ : ((String) -> Unit)? = None,
  on_press~ : (() -> Unit)? = None,
  on_press_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_row_button,
    "link-root",
    role="link",
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  if current {
    b = b.attr("aria-current", "page")
  }
  match href {
    Some(u) if !u.is_empty() => b = b.attr("href", u).prop_str("href", u)
    _ => ()
  }
  match open_with {
    Some(ow) if !ow.is_empty() => b = b.attr("data-open-with", ow)
    _ => ()
  }
  if !disabled {
    b = b.on_ex("click", fn(_) {
      match on_press {
        Some(cb) => cb()
        None => ()
      }
      match (on_open, href) {
        (Some(cb), Some(u)) => cb(u)
        _ => ()
      }
      on_press_msg
    })
  }
  b.children(children)
}

///|
pub fn[Msg, R] color_well(
  value : () -> String?,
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
    tag_row_button,
    "color-well-root",
    role="button",
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  ).dyn_attr("ui_prop:value", fn() { value().unwrap_or("") })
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
pub fn[Msg, R] color_field(
  value : () -> String,
  disabled~ : Bool = false,
  on_change~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  text_field(
    value,
    disabled~,
    on_change~,
    on_change_msg?,
    class~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] time_field(
  value : () -> String,
  precision~ : String = "minute",
  hour_cycle~ : String = "h12",
  disabled~ : Bool = false,
  segment_class~ : String = "",
  separator_class~ : String = "",
  accessibility_label~ : String? = None,
  on_change~ : ((String) -> Unit)? = None,
  on_change_msg? : (String) -> Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (segment_class, separator_class)
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_text_field,
      "time-field-root",
      role="textbox",
      disabled~,
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .attr("data-precision", precision)
    .attr("data-hour-cycle", hour_cycle)
    .dyn_attr("ui_prop:value", value)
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
pub fn[Msg, R] input_otp(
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
  otp_input(
    value,
    length~,
    masked~,
    disabled~,
    cell_class~,
    group_class~,
    accessibility_label~,
    on_change~,
    on_complete~,
    on_change_msg?,
    class~,
    key?,
    testid?,
    id~,
  )
}

///|
pub fn[Msg, R] scroll_area(
  horizontal~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_scroll~ : (() -> Unit)? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_scroll,
      "scroll-area-root",
      class~,
      id~,
      testid?,
      key?,
    )
    .prop_bool("horizontal", horizontal)
    .prop_bool("vertical", !horizontal)
  match on_scroll {
    Some(cb) =>
      b = b.on_ex("scroll", fn(_) {
        cb()
        None
      })
    None => ()
  }
  b.children(children)
}

///|
pub fn[Msg, R] scrollbar(
  scroll~ : Double? = None,
  axis~ : String = "vertical",
  mode~ : String = "auto",
  min_thumb_length~ : Double = 24.0,
  thumb_class~ : String = "",
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_vstack,
      "scrollbar-root",
      role="scrollbar",
      class~,
      id~,
      testid?,
      key?,
      accessibility_label~,
    )
    .attr("data-axis", axis)
    .attr("data-mode", mode)
    .attr("data-min-thumb", min_thumb_length.to_string())
  match scroll {
    Some(v) => b = b.prop_num("scroll_offset_y", v)
    None => ()
  }
  if !thumb_class.is_empty() {
    b.children([
      headless_el(tag_vstack, "scrollbar-thumb", class=thumb_class).to_node(),
    ])
  } else {
    b.to_node()
  }
}

///|
pub fn[Msg, R] list_view(
  item_count~ : Double = 0.0,
  estimated_size~ : Double = 50.0,
  horizontal~ : Bool = false,
  gap~ : Double = 0.0,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_scroll~ : (() -> Unit)? = None,
  on_load_more~ : (() -> Unit)? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (item_count, estimated_size, on_load_more)
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
      tag_scroll,
      "list-view-root",
      role="list",
      class~,
      id~,
      testid?,
      key?,
    )
    .prop_bool("horizontal", horizontal)
    .prop_bool("vertical", !horizontal)
    .prop_num("spacing", gap)
  match on_scroll {
    Some(cb) =>
      b = b.on_ex("scroll", fn(_) {
        cb()
        None
      })
    None => ()
  }
  b.children(children)
}
