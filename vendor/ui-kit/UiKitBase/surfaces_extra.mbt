///|
/// Additional headless overlay/navigation primitives over `@Ui.ViewNode[Msg, R]` (`opraying/ui-kit/UiKitBase`).

///|
pub fn[Msg, R] toolbar(
  axis~ : String = "horizontal",
  disabled~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let tag = if axis == "vertical" { tag_vstack } else { tag_hstack }
  headless_el(
    tag,
    "toolbar-root",
    role="toolbar",
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  .attr("aria-orientation", axis)
  .children(children)
}

///|
pub fn[Msg, R] toolbar_group(
  axis~ : String = "horizontal",
  disabled~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let tag = if axis == "vertical" { tag_vstack } else { tag_hstack }
  headless_el(
    tag,
    "toolbar-group",
    role="group",
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  ).children(children)
}

///|
pub fn[Msg, R] context_menu(
  open : () -> Bool,
  disabled~ : Bool = false,
  popup_class~ : String = "",
  backdrop_class~ : String = "",
  trigger~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_open_change~ : ((Bool) -> Unit)? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (disabled, backdrop_class, accessibility_label, on_open_change)
  menu(open, popup_class~, trigger~, children~, class~, key?, testid?, id~)
}

///|
pub fn[Msg, R] submenu(
  label~ : String = "",
  disabled~ : Bool = false,
  offset~ : Double = 4.0,
  popup_class~ : String = "",
  backdrop_class~ : String = "",
  trigger~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (offset, backdrop_class)
  let kids : Array[@Ui.ViewNode[Msg, R]] = trigger.to_owned()
  if !children.is_empty() {
    kids.push(
      headless_el(tag_vstack, "submenu-panel", role="menu", class=popup_class).children(
        children,
      ),
    )
  }
  let eff_label = match accessibility_label {
    Some(_) => accessibility_label
    None => if label.is_empty() { None } else { Some(label) }
  }
  headless_el(
    tag_vstack,
    "submenu-root",
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label=eff_label,
  ).children(kids)
}

///|
pub fn[Msg, R] hover_card(
  open : () -> Bool,
  disabled~ : Bool = false,
  open_delay~ : Double = 250.0,
  close_delay~ : Double = 150.0,
  placement~ : String = "bottom",
  popup_class~ : String = "",
  content~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  on_open_change~ : ((Bool) -> Unit)? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (disabled, open_delay, close_delay, placement, on_open_change)
  let kids : Array[@Ui.ViewNode[Msg, R]] = children.to_owned()
  if open() {
    kids.push(
      headless_el(
        tag_vstack,
        "hover-card-panel",
        role="dialog",
        state="open",
        class=popup_class,
      ).children(content),
    )
  }
  headless_el(tag_vstack, "hover-card-root", class~, id~, testid?, key?).children(
    kids,
  )
}

///|
pub fn[Msg, R] sheet(
  open : () -> Bool,
  side~ : String = "bottom",
  close_on_escape~ : Bool = true,
  close_on_backdrop_press~ : Bool = true,
  close_on_swipe~ : Bool = false,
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
  let _ = (close_on_escape, close_on_swipe)
  if !open() {
    return @Ui.ViewNode::empty()
  }
  let mut backdrop : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_row_button,
    "sheet-backdrop",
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
      "sheet-panel",
      role="dialog",
      state="open",
      class=panel_class,
      accessibility_label~,
    )
    .attr("aria-modal", "true")
    .attr("data-side", side)
    .children(children)
  backdrop.children([panel])
}

///|
pub fn[Msg, R] toast(
  disabled~ : Bool = false,
  swipe_direction~ : String = "right",
  timeout~ : Double = 4000.0,
  paused~ : Bool = false,
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_dismiss_request~ : ((String) -> Unit)? = None,
  on_dismiss_msg? : Msg,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (swipe_direction, timeout, paused)
  let mut b : @Ui.ViewBuilder[Msg, R] = headless_el(
    tag_row_button,
    "toast-root",
    role="status",
    disabled~,
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  if !disabled {
    b = b.on_ex("click", fn(_) {
      match on_dismiss_request {
        Some(cb) => cb(id)
        None => ()
      }
      on_dismiss_msg
    })
  }
  b.children(children)
}

///|
pub fn[Msg, R] toast_stack(
  open : () -> Bool,
  placement~ : String = "bottom",
  align~ : String = "end",
  popup_class~ : String = "",
  item_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  on_change~ : ((Bool) -> Unit)? = None,
  on_dismiss~ : ((String) -> Unit)? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = (item_class, on_change, on_dismiss)
  if !open() {
    return @Ui.ViewNode::empty()
  }
  headless_el(
    tag_vstack,
    "toast-region",
    role="region",
    class=if popup_class.is_empty() { class } else { "\{class} \{popup_class}" },
    id~,
    testid?,
    key?,
    accessibility_label~,
  )
  .attr("aria-live", "polite")
  .attr("data-placement", "\{placement}-\{align}")
  .children(children)
}

///|
pub fn[Msg, R] avatar_group(
  limit~ : Int32 = 3,
  total~ : Int32 = 0,
  item_class~ : String = "",
  overflow_class~ : String = "",
  children~ : ArrayView[@Ui.ViewNode[Msg, R]] = [],
  accessibility_label~ : String? = None,
  class~ : String = "",
  key? : String,
  testid? : String,
  id~ : String = "",
) -> @Ui.ViewNode[Msg, R] {
  let _ = item_class
  let shown : Array[@Ui.ViewNode[Msg, R]] = []
  let max_count = if limit < 0 { 0 } else { limit }
  for i in 0..<children.length() {
    if i < max_count {
      shown.push(children[i])
    }
  }
  let eff_total = if total > children.length() {
    total
  } else {
    children.length()
  }
  let extra = eff_total - shown.length()
  if extra > 0 {
    shown.push(
      headless_el(tag_label, "avatar-overflow", class=overflow_class)
      .prop_str("text", "+\{extra}")
      .text_child("+\{extra}"),
    )
  }
  headless_el(
    tag_hstack,
    "avatar-group-root",
    role="group",
    class~,
    id~,
    testid?,
    key?,
    accessibility_label~,
  ).children(shown)
}
