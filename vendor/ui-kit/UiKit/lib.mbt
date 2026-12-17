///|
/// Unified public facade and portable `@Ui.ViewNode` component kit (`opraying/ui-kit/UiKit`).
/// Components are 100% driven by `DesignSystemSpec` + `UiKitSkinCore` semantic Tailwind part classes
/// (zero hardcoded RGB) and emit `UiKitSpec`-aligned `data-slot`, `data-state`, and ARIA roles.

///|
pub using @skin {
  type Skin,
  type SkinPalette,
  type SemanticPalette,
  part_class,
  compile_part,
  default_skin,
  default_design,
  resolve_palette,
  with_base_parts,
  family_palette,
  palette_from_tokens,
}

///|
pub using @spec {
  type ValueType,
  type PropSpec,
  type EventSpec,
  type ActionSpec,
  type SlotSpec,
  type ComponentMeta,
  type ComponentLayer,
  type ComponentSpec,
  type NativeControlSpec,
  type ActionSource,
  type AgentNodeSnapshot,
  type AgentActionResult,
  type AgentTarget,
  type AgentRegistry,
  type NativeWidgetKind,
  STATE_NONE,
  STATE_DISABLED,
  STATE_CHECKED,
  STATE_INDETERMINATE,
  STATE_SELECTED,
  STATE_FOCUSED,
  STATE_FOCUS_WITHIN,
  STATE_FOCUS_VISIBLE,
  STATE_HOVERED,
  STATE_PRESSED,
  STATE_EXPANDED,
  STATE_HIGHLIGHTED,
  state_mask_to_data_attrs,
  core_component_specs,
  nav_component_specs,
  widget_component_specs,
  native_control_specs,
  all_component_specs,
  all_canonical_actions,
  find_component_spec,
  component_catalog_json,
}

///|
pub using @behaviors {
  type TableAxis,
  type TableColumns,
  type TableSelection,
  type ComboboxState,
  type CommandPaletteState,
  type DockPanelState,
  type MenuAimState,
  type OtpState,
  type SelectState,
  type SidebarShellState,
  type SplitNode,
  type TooltipGroup,
  type TreeFlat,
  type OverlayKind,
  type OpenChangeReason,
  type OpenTransition,
  type OpenState,
  type PresencePhase,
  type PresenceState,
  type OverlaySide,
  type OverlayAlign,
  type OverlayRect,
  type OverlayPlacement,
  type RovingOrientation,
  type RovingItem,
  type RovingFocus,
  type TypeaheadItem,
  type TypeaheadState,
  type KeyWhen,
  type KeyEnv,
  type KeyEvent,
  type KeyStroke,
  type VirtualListModel,
  type NumericScale,
  type NumericRange,
  type CalendarDate,
  type CalendarMarks,
  type DateMatcher,
  type CalendarMode,
  type CalendarModelConfig,
  type CalendarModel,
  type TimePrecision,
  type HourCycle,
  type TimeSegment,
  type SegmentEditor,
  type DateAt,
  type DateTime,
  type DatePreset,
  type DatePickerModel,
  type NumberInputModel,
  type SliderValue,
  type SliderThumb,
  type SliderAxis,
  type SliderModel,
  type StepperModel,
  type CarouselTrack,
  type CarouselEvent,
  type CarouselModel,
  type PaginationItem,
  type PaginationModel,
  type ScrollState,
  type ScrollConfig,
  type ScrollbarMode,
  type ScrollbarModel,
  type ResizableModel,
  type TimerBook,
  type Timer,
  type Countdown,
  type ToastItem,
  type ToastQueue,
  overlay_place,
  place_overlay,
}

///|
/// Return the semantic version string of `opraying/ui-kit`.
pub fn version() -> String {
  "0.7.33"
}

///|
/// Canonical semantic primitive tags matching the cross-platform `ui:*` protocol.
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
let tag_slider : String = "ui:slider"

///|
let tag_progress : String = "ui:progress"

///|
let tag_divider : String = "ui:divider"

///|
let tag_scroll : String = "ui:scroll"

///|
fn[Msg, R] styled_el(
  tag : String,
  slot : String,
  cls : String,
  role~ : String = "",
  state~ : String = "",
  disabled~ : Bool = false,
  checked~ : Bool = false,
  testid? : String,
  key? : String,
) -> @ui.ViewBuilder[Msg, R] {
  let mut b = @ui.ViewBuilder::make(tag)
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
fn[Msg, R] with_click(
  b : @ui.ViewBuilder[Msg, R],
  disabled : Bool,
  on_msg : Msg?,
  on_cb : (() -> Unit)?,
) -> @ui.ViewBuilder[Msg, R] {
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
fn[Msg, R, T] with_mapped_click(
  b : @ui.ViewBuilder[Msg, R],
  disabled : Bool,
  val : T,
  on_msg : ((T) -> Msg)?,
  on_cb : ((T) -> Unit)?,
) -> @ui.ViewBuilder[Msg, R] {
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
fn[Msg, R] styled_text(
  slot : String,
  cls : String,
  text : String,
  role~ : String = "",
  state~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  styled_el(tag_label, slot, cls, role~, state~, testid?, key?)
  .prop_str("text", text)
  .text_child(text)
}

///|
/// Portable styled Button (`variant`: `"primary"|"secondary"|"outline"|"ghost"|"danger"|"destructive"|"success"|"warning"|"info"`,
/// `size`: `"sm"|"md"|"lg"|"icon"`).
pub fn[Msg, R] button(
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
) -> @ui.ViewNode[Msg, R] {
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
  let root_cls = part_class(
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
  let label_cls = part_class(design, label_key, extra=label_class)
  let b = with_click(
    styled_el(
      tag_row_button,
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
  let children : Array[@ui.ViewNode[Msg, R]] = [
    styled_text("button-label", label_cls, label),
  ]
  if !trailing.is_empty() {
    children.push(styled_text("button-trailing", label_cls, trailing))
  }
  b.children(children)
}

///|
/// Portable styled Badge (`tone`: `"neutral"|"primary"|"info"|"success"|"warning"|"destructive"|"secondary"|"outline"|"success-soft"|"warning-soft"|"destructive-soft"|"info-soft"`, optional leading status dot).
pub fn[Msg, R] badge(
  label : String,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  tone~ : String = "neutral",
  dot~ : Bool = false,
  label_class~ : String = "",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "badge.root.\{tone}", extra=extra_class)
  let label_cls = part_class(design, "badge.label.\{tone}", extra=label_class)
  let items : Array[@ui.ViewNode[Msg, R]] = []
  if dot {
    let dot_cls = part_class(design, "badge.dot.\{tone}")
    items.push(styled_el(tag_vstack, "badge-dot", dot_cls).to_node())
  }
  items.push(styled_text("badge-label", label_cls, label))
  styled_el(tag_hstack, "badge-root", root_cls, role="status", testid?, key?).children(
    items,
  )
}

///|
/// Portable styled Card surface with optional title and detail subtitle.
pub fn[Msg, R] card(
  children : ArrayView[@ui.ViewNode[Msg, R]],
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  title~ : String = "",
  detail~ : String = "",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "card.root", extra=extra_class)
  let items : Array[@ui.ViewNode[Msg, R]] = []
  if !title.is_empty() {
    let title_cls = part_class(design, "card.title")
    items.push(styled_text("card-title", title_cls, title))
  }
  if !detail.is_empty() {
    let detail_cls = part_class(design, "card.description")
    items.push(styled_text("card-description", detail_cls, detail))
  }
  for child in children {
    items.push(child)
  }
  styled_el(tag_vstack, "card-root", root_cls, role="region", testid?, key?).children(
    items,
  )
}

///|
/// Portable styled Switch toggle.
pub fn[Msg, R] switch_toggle(
  checked~ : Bool,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  disabled~ : Bool = false,
  label~ : String = "",
  on_toggle? : Msg,
  on_toggle_cb? : () -> Unit,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let base_track = part_class(design, "switch.track", extra=extra_class)
  let track_cls = base_track +
    (if checked { " justify-end" } else { " justify-start" })
  let thumb_cls = part_class(design, "switch.thumb")
  let state = if checked { "checked" } else { "unchecked" }
  let mut b = styled_el(
    tag_row_button,
    "switch-track",
    track_cls,
    role="switch",
    state~,
    disabled~,
    checked~,
    testid?,
    key?,
  ).attr("aria-checked", if checked { "true" } else { "false" })
  if !label.is_empty() {
    b = b.attr("aria-label", label)
  }
  b = with_click(b, disabled, on_toggle, on_toggle_cb)
  b.children([
    styled_el(tag_vstack, "switch-thumb", thumb_cls, state~, checked~).to_node(),
  ])
}

///|
/// Portable styled Checkbox row (`checkbox-root` wraps `[checkbox-indicator, checkbox-label]`).
pub fn[Msg, R] checkbox(
  checked~ : Bool,
  label~ : String,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  disabled~ : Bool = false,
  on_toggle? : Msg,
  on_toggle_cb? : () -> Unit,
  label_class~ : String = "",
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let root_cls = part_class(design, "checkbox.root", extra=extra_class)
  let box_cls = part_class(design, "checkbox.indicator")
  let mark_cls = part_class(design, "checkbox.mark")
  let label_cls = part_class(
    design,
    "label.regular.label.sm",
    extra=label_class,
  )
  let state = if checked { "checked" } else { "unchecked" }
  let b = with_click(
    styled_el(
      tag_row_button,
      "checkbox-root",
      root_cls,
      role="checkbox",
      state~,
      disabled~,
      checked~,
      testid?,
      key?,
    ).attr("aria-checked", if checked { "true" } else { "false" }),
    disabled,
    on_toggle,
    on_toggle_cb,
  )
  let ind = styled_el(
    tag_hstack,
    "checkbox-indicator",
    box_cls,
    state~,
    disabled~,
    checked~,
  ).children(
    if checked {
      [styled_text("checkbox-mark", mark_cls, "✓", state~)]
    } else {
      []
    },
  )
  b.children([ind, styled_text("checkbox-label", label_cls, label)])
}

///|
/// Portable styled Tabs strip (`items`: `(id, label)` pairs).
pub fn[Msg, R] tabs(
  items : ArrayView[(String, String)],
  active~ : String,
  design~ : @tw.DesignSystemSpec = @skin.default_design(),
  on_select? : (String) -> Msg,
  on_select_cb? : (String) -> Unit,
  extra_class~ : String = "",
  testid? : String,
  key? : String,
) -> @ui.ViewNode[Msg, R] {
  let list_cls = part_class(design, "tabs.track", extra=extra_class)
  let tab_cls = part_class(design, "tab.root")
  let label_cls = part_class(design, "tab.label")
  let triggers : Array[@ui.ViewNode[Msg, R]] = []
  for item in items {
    let (id, label) = item
    let selected = id == active
    let state = if selected { "selected" } else { "idle" }
    let t = with_mapped_click(
      styled_el(
        tag_row_button,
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
      t.children([styled_text("tab-label", label_cls, label, state~)]),
    )
  }
  styled_el(tag_hstack, "tabs-track", list_cls, role="tablist", testid?, key?).children(
    triggers,
  )
}
