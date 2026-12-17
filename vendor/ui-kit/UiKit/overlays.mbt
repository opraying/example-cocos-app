///|
/// Tier 2 Compound Overlays & Navigation (`accordion`, `dialog`, `sheet`,
/// `popover`, `tooltip`, `menu`, `select`, `toast`, `toast_region`).
/// Integrates `PresencePhase` (`data-starting`/`data-ending`) and ARIA active-descendant states.

///|
fn[Msg, R] apply_presence_attrs(
  b : @ui.ViewBuilder[Msg, R],
  phase : @behaviors.PresencePhase,
) -> @ui.ViewBuilder[Msg, R] {
  let mut out = b
  match phase {
    Starting => out = out.attr("data-starting", "true")
    Ending => out = out.attr("data-ending", "true")
    _ => ()
  }
  out
}

///|
/// Accordion item specification (`id`, `title`, `body`, `open`).
pub(all) struct AccordionItem[Msg, R] {
  id : String
  title : String
  open : Bool
  body : @ui.ViewNode[Msg, R]
}

///|
/// Portable Accordion compound component.
pub fn[Msg, R] accordion(
  items : ArrayView[AccordionItem[Msg, R]],
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_toggle? : (String) -> Msg,
  on_toggle_cb? : (String) -> Unit,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "accordion.root", extra=extra_class)
  let item_cls = part_class(design, "accordion.item")
  let trig_cls = part_class(design, "accordion.trigger")
  let title_cls = part_class(design, "accordion.title")
  let mark_cls = part_class(design, "accordion.mark")
  let content_cls = part_class(design, "accordion.content")
  let body_cls = part_class(design, "accordion.body")
  let nodes : Array[@ui.ViewNode[Msg, R]] = []
  for item in items {
    let state = if item.open { "open" } else { "closed" }
    let trig = with_mapped_click(
      styled_el(
        tag_row_button,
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
    let children : Array[@ui.ViewNode[Msg, R]] = [
      trig.children([
        styled_text("accordion-title", title_cls, item.title),
        styled_text(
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
        styled_el(tag_vstack, "accordion-content", content_cls, state="open").children([
            styled_el(tag_vstack, "accordion-body", body_cls).children([
              item.body,
            ]),
          ],
        ),
      )
    }
    nodes.push(
      styled_el(tag_vstack, "accordion-item", item_cls, state~, key=item.id).children(
        children,
      ),
    )
  }
  styled_el(
    tag_vstack,
    "accordion-root",
    root_cls,
    role="region",
    testid?,
    key?,
  ).children(nodes)
}

///|
/// Modal Dialog overlay with backdrop, `PresencePhase` hooks, and dismiss click on backdrop.
pub fn[Msg, R] dialog(
  children : ArrayView[@ui.ViewNode[Msg, R]],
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
) -> @ui.ViewNode[Msg, R] {
  let eff_phase = match phase {
    Some(p) => p
    None => if open { @behaviors.PresencePhase::Open } else { Closed }
  }
  if eff_phase == Closed {
    return @ui.ViewNode::empty()
  }
  let state = match eff_phase {
    Starting | Open => "open"
    Ending | Closed => "closed"
  }
  let backdrop_cls = part_class(
    design,
    "dialog.backdrop",
    extra=backdrop_extra_class,
  )
  let panel_cls = part_class(design, "dialog.panel", extra=extra_class)
  let mut backdrop = apply_presence_attrs(
    styled_el(
      tag_row_button,
      "dialog-backdrop",
      backdrop_cls,
      state~,
      testid?,
      key?,
    ),
    eff_phase,
  )
  if close_on_backdrop {
    backdrop = with_click(backdrop, false, on_dismiss, on_dismiss_cb)
  }
  let body : Array[@ui.ViewNode[Msg, R]] = []
  if !title.is_empty() {
    let title_cls = part_class(design, "card.title")
    body.push(styled_text("dialog-title", title_cls, title))
  }
  for child in children {
    body.push(child)
  }
  let mut panel = apply_presence_attrs(
    styled_el(
      tag_vstack,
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
/// Edge Sheet overlay (`side`: `"top"|"bottom"|"left"|"right"`).
pub fn[Msg, R] sheet(
  children : ArrayView[@ui.ViewNode[Msg, R]],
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
) -> @ui.ViewNode[Msg, R] {
  let eff_phase = match phase {
    Some(p) => p
    None => if open { @behaviors.PresencePhase::Open } else { Closed }
  }
  if eff_phase == Closed {
    return @ui.ViewNode::empty()
  }
  let state = match eff_phase {
    Starting | Open => "open"
    Ending | Closed => "closed"
  }
  let backdrop_cls = part_class(
    design,
    "sheet.backdrop",
    extra=backdrop_extra_class,
  )
  let panel_cls = part_class(design, "sheet.panel", extra=extra_class)
  let mut backdrop = apply_presence_attrs(
    styled_el(
      tag_row_button,
      "sheet-backdrop",
      backdrop_cls,
      state~,
      testid?,
      key?,
    ),
    eff_phase,
  )
  if close_on_backdrop {
    backdrop = with_click(backdrop, false, on_dismiss, on_dismiss_cb)
  }
  let panel = apply_presence_attrs(
      styled_el(
        tag_vstack,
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
/// Anchored Popover panel.
pub fn[Msg, R] popover(
  children : ArrayView[@ui.ViewNode[Msg, R]],
  open~ : Bool,
  phase? : @behaviors.PresencePhase,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let eff_phase = match phase {
    Some(p) => p
    None => if open { @behaviors.PresencePhase::Open } else { Closed }
  }
  if eff_phase == Closed {
    return @ui.ViewNode::empty()
  }
  let state = match eff_phase {
    Starting | Open => "open"
    Ending | Closed => "closed"
  }
  let cls = part_class(design, "popover.panel", extra=extra_class)
  apply_presence_attrs(
    styled_el(
      tag_vstack,
      "popover-panel",
      cls,
      role="dialog",
      state~,
      testid?,
      key?,
    ),
    eff_phase,
  ).children(children)
}

///|
/// Tooltip hint panel.
pub fn[Msg, R] tooltip(
  text : String,
  open~ : Bool = true,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  if !open {
    return @ui.ViewNode::empty()
  }
  let panel_cls = part_class(design, "tooltip.panel", extra=extra_class)
  let lbl_cls = part_class(design, "tooltip.label")
  styled_el(
    tag_hstack,
    "tooltip-panel",
    panel_cls,
    role="tooltip",
    state="open",
    testid?,
    key?,
  ).children([styled_text("tooltip-label", lbl_cls, text)])
}

///|
/// Menu item descriptor (`id`, `label`, `disabled`, `shortcut`).
pub(all) struct MenuItemSpec {
  id : String
  label : String
  disabled : Bool
  shortcut : String
}

///|
pub fn MenuItemSpec::new(
  id : String,
  label : String,
  disabled~ : Bool = false,
  shortcut~ : String = "",
) -> MenuItemSpec {
  { id, label, disabled, shortcut, }
}

///|
/// Portable Menu popup (`highlighted` drives ARIA active-descendant `data-highlighted`).
pub fn[Msg, R] menu(
  items : ArrayView[MenuItemSpec],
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
) -> @ui.ViewNode[Msg, R] {
  if !open {
    return @ui.ViewNode::empty()
  }
  let panel_cls = part_class(design, "menu.panel", extra=extra_class)
  let item_cls = part_class(design, "menu.item", extra=item_extra_class)
  let lbl_cls = part_class(design, "menu.itemLabel")
  let rows : Array[@ui.ViewNode[Msg, R]] = []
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
    let mut row = styled_el(
      tag_row_button,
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
    row = with_mapped_click(
      row,
      item.disabled,
      item.id,
      on_select,
      on_select_cb,
    )
    let lead : @ui.ViewNode[Msg, R] = match subtitles.get(item.id) {
      Some(sub) if !sub.is_empty() =>
        styled_el(tag_vstack, "menu-item-text", "gap-0.5").children([
          styled_text("menu-item-label", lbl_cls, item.label),
          styled_text(
            "menu-item-subtitle", "text-[12px] text-muted-foreground", sub,
          ),
        ])
      _ => styled_text("menu-item-label", lbl_cls, item.label)
    }
    let parts : Array[@ui.ViewNode[Msg, R]] = [lead]
    if !item.shortcut.is_empty() {
      parts.push(kbd(item.shortcut, design~))
    }
    rows.push(row.children(parts))
  }
  styled_el(
    tag_vstack,
    "menu-panel",
    panel_cls,
    role="menu",
    state="open",
    testid?,
    key?,
  ).children(rows)
}

///|
/// Portable Select trigger button (`role="combobox"`).
pub fn[Msg, R] select_trigger(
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
) -> @ui.ViewNode[Msg, R] {
  let trig_cls = part_class(design, "select.trigger", extra=extra_class)
  let text_cls = part_class(
    design,
    if has_value {
      "select.triggerText"
    } else {
      "select.triggerTextPlaceholder"
    },
  )
  let mut trig = styled_el(
    tag_row_button,
    "select-trigger",
    trig_cls,
    role="combobox",
    state=if open { "open" } else { "closed" },
    disabled~,
    testid?,
    key?,
  ).attr("aria-expanded", if open { "true" } else { "false" })
  trig = with_click(trig, disabled, on_toggle, on_toggle_cb)
  trig.children([
    styled_text("select-trigger-text", text_cls, label),
    styled_text(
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
/// Portable Select listbox panel (`role="listbox"`).
pub fn[Msg, R] select_panel(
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
) -> @ui.ViewNode[Msg, R] {
  let panel_cls = part_class(design, panel_part_key, extra=extra_class)
  let opt_cls = part_class(design, "select.option", extra=option_extra_class)
  let opt_text_cls = part_class(design, "select.optionText")
  let opt_sel_cls = part_class(design, "select.optionTextSelected")
  let opt_nodes : Array[@ui.ViewNode[Msg, R]] = []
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
    let mut row = styled_el(
      tag_row_button,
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
    row = with_mapped_click(row, is_dis, id, on_select, on_select_cb)
    let row_children : Array[@ui.ViewNode[Msg, R]] = [
      styled_text(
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
        styled_text(
          "select-option-check", "text-[12px] font-bold text-primary", "✓",
        ),
      )
    }
    opt_nodes.push(row.children(row_children))
  }
  styled_el(
    tag_vstack,
    "select-panel",
    panel_cls,
    role="listbox",
    state="open",
    testid?,
    key?,
  ).children(opt_nodes)
}

///|
/// Portable Select trigger + optional dropdown listbox (`options`: `(value, label)` pairs).
pub fn[Msg, R] select(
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
) -> @ui.ViewNode[Msg, R] {
  let mut selected_label = ""
  for opt in options {
    if opt.0 == value {
      selected_label = opt.1
      break
    }
  }
  let has_val = !selected_label.is_empty()
  let trig_node : @ui.ViewNode[Msg, R] = select_trigger(
    label=if has_val { selected_label } else { placeholder },
    has_value=has_val,
    open~,
    design~,
    disabled~,
    on_toggle?,
    on_toggle_cb?,
    extra_class~,
  )
  let wrapper_children : Array[@ui.ViewNode[Msg, R]] = [trig_node]
  if open {
    wrapper_children.push(
      select_panel(
        options,
        value~,
        highlighted~,
        design~,
        on_select?,
        on_select_cb?,
      ),
    )
  }
  styled_el(tag_vstack, "select-root", "relative", testid?, key?).children(
    wrapper_children,
  )
}

///|
/// Single Toast notification card.
pub fn[Msg, R] toast(
  title~ : String,
  body~ : String = "",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  action? : @ui.ViewNode[Msg, R],
  on_dismiss? : Msg,
  on_dismiss_cb? : () -> Unit,
  title_extra_class~ : String = "",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "toast.root", extra=extra_class)
  let title_cls = part_class(design, "toast.title", extra=title_extra_class)
  let body_cls = part_class(design, "toast.body")
  let parts : Array[@ui.ViewNode[Msg, R]] = [
    styled_text("toast-title", title_cls, title),
  ]
  if !body.is_empty() {
    parts.push(styled_text("toast-body", body_cls, body))
  }
  match action {
    Some(act) => {
      parts.push(act)
      styled_el(
        tag_hstack,
        "toast-root",
        root_cls,
        role="status",
        testid?,
        key?,
      ).children(parts)
    }
    None => {
      let mut root = styled_el(
        tag_row_button,
        "toast-root",
        root_cls,
        role="status",
        testid?,
        key?,
      )
      root = with_click(root, false, on_dismiss, on_dismiss_cb)
      root.children(parts)
    }
  }
}

///|
/// Positioned Toast viewport container (`placement`: `"top"|"bottom"|"top-start"|"top-end"|"bottom-start"|"bottom-end"`).
pub fn[Msg, R] toast_region(
  toasts : ArrayView[@ui.ViewNode[Msg, R]],
  placement~ : String = "bottom-end",
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let cls = part_class(design, "toast.region.\{placement}", extra=extra_class)
  styled_el(tag_vstack, "toast-region", cls, role="region", testid?, key?)
  .attr("aria-live", "polite")
  .children(toasts)
}
