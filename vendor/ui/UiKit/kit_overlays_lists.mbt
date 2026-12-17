/// - **Overlay**: builder-values — Headless dismissal stack, drawer, toggle, toggle group, toolbar, checkbox group, sortable list, toast provider, and Virtualizer-backed virtual list (`native + js`).

// ---------------------------------------------------------------------------
// Dismissal (shared Escape / outside-click layer stack)
// ---------------------------------------------------------------------------

///|
/// Entry in a shared `DismissalStack` representing an open overlay layer.
#derive(Eq, Debug)
pub(all) struct DismissalLayer {
  id : String
  close_on_escape : Bool
  close_on_outside : Bool
}

///|
/// Pure immutable overlay dismissal stack coordinating nested dialogs, drawers, popovers, and menus.
#derive(Eq, Debug)
pub struct DismissalStack {
  priv layers : Array[DismissalLayer]
}

///|
/// Create an empty `DismissalStack`.
pub fn DismissalStack::empty() -> DismissalStack {
  { layers: [], }
}

///|
/// Push (or promote to top) an overlay layer `id` onto the stack.
pub fn DismissalStack::push(
  self : DismissalStack,
  id : String,
  close_on_escape~ : Bool = true,
  close_on_outside~ : Bool = true,
) -> DismissalStack {
  let next : Array[DismissalLayer] = []
  for l in self.layers {
    if l.id != id {
      next.push(l)
    }
  }
  next.push({ id, close_on_escape, close_on_outside, })
  { layers: next, }
}

///|
/// Remove layer `id` from anywhere in the stack.
pub fn DismissalStack::remove(
  self : DismissalStack,
  id : String,
) -> DismissalStack {
  let next : Array[DismissalLayer] = []
  for l in self.layers {
    if l.id != id {
      next.push(l)
    }
  }
  { layers: next, }
}

///|
/// Return the topmost overlay layer id, if any.
pub fn DismissalStack::top(self : DismissalStack) -> String? {
  if self.layers.is_empty() {
    None
  } else {
    Some(self.layers[self.layers.length() - 1].id)
  }
}

///|
/// Return whether layer `id` is currently registered in the stack.
pub fn DismissalStack::contains(self : DismissalStack, id : String) -> Bool {
  for l in self.layers {
    if l.id == id {
      return true
    }
  }
  false
}

///|
/// Return the number of active overlay layers in the stack.
pub fn DismissalStack::depth(self : DismissalStack) -> Int32 {
  self.layers.length()
}

///|
/// Handle an `Escape` key press: dismisses only the topmost layer if `close_on_escape` is `true`.
pub fn DismissalStack::handle_escape(
  self : DismissalStack,
) -> (DismissalStack, String?) {
  if self.layers.is_empty() {
    return (self, None)
  }
  let top = self.layers[self.layers.length() - 1]
  if !top.close_on_escape {
    return (self, None)
  }
  let next = self.layers.copy()
  ignore(next.pop())
  ({ layers: next, }, Some(top.id))
}

///|
/// Handle an outside-click targeting `clicked_layer_id` (empty string for page background):
/// dismisses the topmost layer when `clicked_layer_id != top.id` and `close_on_outside` is `true`.
pub fn DismissalStack::handle_outside_click(
  self : DismissalStack,
  clicked_layer_id : String,
) -> (DismissalStack, String?) {
  if self.layers.is_empty() {
    return (self, None)
  }
  let top = self.layers[self.layers.length() - 1]
  if clicked_layer_id == top.id || !top.close_on_outside {
    return (self, None)
  }
  let next = self.layers.copy()
  ignore(next.pop())
  ({ layers: next, }, Some(top.id))
}

// ---------------------------------------------------------------------------
// Drawer
// ---------------------------------------------------------------------------

///|
/// Edge from which a `drawer` slides in.
#derive(Eq, Debug)
pub(all) enum DrawerSide {
  Left
  Right
  Top
  Bottom
}

///|
pub impl Show for DrawerSide with fn output(self, logger) {
  let s = match self {
    Left => "left"
    Right => "right"
    Top => "top"
    Bottom => "bottom"
  }
  logger.write_string(s)
}

///|
/// Determine whether a swipe gesture `(dx, dy)` exceeds `threshold` along the dismiss axis of `side`.
pub fn drawer_should_dismiss(
  side : DrawerSide,
  dx : Double,
  dy : Double,
  threshold~ : Double = 48.0,
) -> Bool {
  match detect_swipe(dx, dy, threshold~) {
    Some(dir) =>
      match (side, dir) {
        (Left, Left) => true
        (Right, Right) => true
        (Top, Up) => true
        (Bottom, Down) => true
        _ => false
      }
    None => false
  }
}

///|
/// Headless parts handle for `drawer`.
pub struct DrawerParts[Msg, R] {
  priv open : Bool
  priv side : DrawerSide
  priv modal : Bool
  priv is_nested_flag : Bool
  priv is_stacked_flag : Bool
  priv nested_open_count : Int32
  priv title_id : String
  priv desc_id : String
  priv on_open_change : (Bool) -> Msg
  priv phantom : R?
}

///|
/// Return `true` when this drawer is nested under an open parent drawer (`#11380`).
pub fn[Msg, R] DrawerParts::is_nested(self : DrawerParts[Msg, R]) -> Bool {
  self.is_nested_flag
}

///|
/// Return `true` when this drawer or an enclosing drawer above it is open (`#11380`).
/// Pass this value as `parent_open` to any child drawer rendered inside this drawer's view.
pub fn[Msg, R] DrawerParts::is_stacked(self : DrawerParts[Msg, R]) -> Bool {
  self.is_stacked_flag
}

///|
/// Return the number of open nested drawers inside this drawer.
pub fn[Msg, R] DrawerParts::nested_open_count(
  self : DrawerParts[Msg, R],
) -> Int32 {
  self.nested_open_count
}

///|
/// Decorate the drawer trigger button.
pub fn[Msg, R] DrawerParts::trigger(
  self : DrawerParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  el
  .attr("type", "button")
  .attr("aria-haspopup", "dialog")
  .attr("aria-expanded", if self.open { "true" } else { "false" })
  .on_click((self.on_open_change)(true))
}

///|
/// Decorate the drawer portal container; returns `None` when closed.
pub fn[Msg, R] DrawerParts::portal(
  self : DrawerParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R]? {
  if self.open {
    Some(
      el
      .attr("data-state", "open")
      .attr("data-side", Show::to_string(self.side)),
    )
  } else {
    None
  }
}

///|
/// Decorate the drawer backdrop (closes drawer on click).
pub fn[Msg, R] DrawerParts::backdrop(
  self : DrawerParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el
  .attr("data-state", if self.open { "open" } else { "closed" })
  .on_click((self.on_open_change)(false))
}

///|
/// Decorate the drawer popup surface (`role="dialog"`, `data-side`, nesting attributes `#11380`, Escape dismissal).
pub fn[Msg, R] DrawerParts::popup(
  self : DrawerParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let on_open_change = self.on_open_change
  let b0 = el
    .attr("role", "dialog")
    .attr("aria-modal", if self.modal { "true" } else { "false" })
    .attr("aria-labelledby", self.title_id)
    .attr("aria-describedby", self.desc_id)
    .attr("data-side", Show::to_string(self.side))
    .attr("data-state", if self.open { "open" } else { "closed" })
    .bool_attr("data-nested", self.is_nested_flag)
  let b1 = if self.nested_open_count > 0 {
    b0
    .attr("data-nested-drawer-open", "")
    .attr("data-nested-drawers", self.nested_open_count.to_string())
  } else {
    b0
  }
  if self.nested_open_count == 0 {
    b1.on_key_down(
      fn(key) {
        if key == "Escape" {
          Some(on_open_change(false))
        } else {
          None
        }
      },
      prevent_default=true,
    )
  } else {
    b1
  }
}

///|
/// Decorate the drawer title element.
pub fn[Msg, R] DrawerParts::title(
  self : DrawerParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el.id(self.title_id)
}

///|
/// Decorate the drawer description element.
pub fn[Msg, R] DrawerParts::description(
  self : DrawerParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el.id(self.desc_id)
}

///|
/// Decorate the drawer close button.
pub fn[Msg, R] DrawerParts::close(
  self : DrawerParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el.attr("type", "button").on_click((self.on_open_change)(false))
}

///|
/// Render a headless accessible `drawer`, nesting only under an open parent (`#11380`).
pub fn[Props, Msg, R] drawer(
  h : @Ui.ViewCtx[Props],
  open~ : Bool,
  on_open_change~ : (Bool) -> Msg,
  side~ : DrawerSide = Right,
  modal~ : Bool = true,
  parent_open~ : Bool = false,
  nested~ : Bool = true,
  nested_open_count~ : Int32 = 0,
  view~ : (DrawerParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  let is_nested_flag = parent_open && nested
  let is_stacked_flag = open || is_nested_flag
  let count = if nested_open_count > 0 { nested_open_count } else { 0 }
  view({
    open,
    side,
    modal,
    is_nested_flag,
    is_stacked_flag,
    nested_open_count: count,
    title_id: h.id("drawer-title"),
    desc_id: h.id("drawer-desc"),
    on_open_change,
    phantom: None,
  })
}

// ---------------------------------------------------------------------------
// Toggle & ToggleGroup
// ---------------------------------------------------------------------------

///|
/// Headless parts handle for `toggle`.
pub struct ToggleParts[Msg, R] {
  priv pressed : Bool
  priv disabled : Bool
  priv on_pressed_change : (Bool) -> Msg
  priv phantom : R?
}

///|
/// Decorate the toggle button with `aria-pressed` and `data-state="on"|"off"`.
pub fn[Msg, R] ToggleParts::root(
  self : ToggleParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  let b = el
    .attr("type", "button")
    .attr("aria-pressed", if self.pressed { "true" } else { "false" })
    .attr("data-state", if self.pressed { "on" } else { "off" })
    .bool_attr("disabled", self.disabled)
  if self.disabled {
    b
  } else {
    b.on_click((self.on_pressed_change)(!self.pressed))
  }
}

///|
/// Render a headless accessible `toggle` button.
pub fn[Props, Msg, R] toggle(
  h : @Ui.ViewCtx[Props],
  pressed~ : Bool,
  on_pressed_change~ : (Bool) -> Msg,
  disabled~ : Bool = false,
  view~ : (ToggleParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({ pressed, disabled, on_pressed_change, phantom: None, })
}

///|
/// Headless parts handle for `toggle_group`.
pub struct ToggleGroupParts[Msg, R] {
  priv values : Array[String]
  priv items : Array[(String, Bool)]
  priv multiple : Bool
  priv disabled : Bool
  priv on_change : (Array[String]) -> Msg
  priv phantom : R?
}

///|
/// Decorate the toggle group root container (`role="group"`).
pub fn[Msg, R] ToggleGroupParts::root(
  self : ToggleGroupParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  el
  .attr("role", "group")
  .attr("aria-disabled", if self.disabled { "true" } else { "false" })
}

///|
fn toggle_group_next_values(
  current : Array[String],
  target : String,
  multiple : Bool,
) -> Array[String] {
  let present = current.contains(target)
  if multiple {
    if present {
      let out : Array[String] = []
      for v in current {
        if v != target {
          out.push(v)
        }
      }
      out
    } else {
      let out = current.copy()
      out.push(target)
      out
    }
  } else if present {
    []
  } else {
    [target]
  }
}

///|
/// Decorate a toggle group item button for `value`.
pub fn[Msg, R] ToggleGroupParts::item(
  self : ToggleGroupParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  value : String,
) -> @Ui.ViewBuilder[Msg, R] {
  let pressed = self.values.contains(value)
  let mut item_disabled = self.disabled
  let mut my_idx = -1
  let enabled_flags : Array[Bool] = []
  for i, pair in self.items {
    enabled_flags.push(!self.disabled && !pair.1)
    if pair.0 == value {
      my_idx = i
      if pair.1 {
        item_disabled = true
      }
    }
  }
  let b = el
    .attr("type", "button")
    .attr("aria-pressed", if pressed { "true" } else { "false" })
    .attr("data-state", if pressed { "on" } else { "off" })
    .bool_attr("disabled", item_disabled)
  if item_disabled {
    b
  } else {
    let cur = self.values
    let mult = self.multiple
    let cb = self.on_change
    let items = self.items
    b
    .on_click(cb(toggle_group_next_values(cur, value, mult)))
    .on_key_down(
      fn(key) {
        if !mult && my_idx >= 0 {
          match roving_next_index(enabled_flags[:], my_idx, key) {
            Some(next_idx) => Some(cb([items[next_idx].0]))
            None => None
          }
        } else {
          None
        }
      },
      prevent_default=true,
    )
  }
}

///|
/// Render a headless accessible `toggle_group` supporting single or multiple selection.
pub fn[Props, Msg, R] toggle_group(
  h : @Ui.ViewCtx[Props],
  values~ : ArrayView[String],
  items~ : ArrayView[(String, Bool)],
  on_change~ : (Array[String]) -> Msg,
  multiple~ : Bool = false,
  disabled~ : Bool = false,
  view~ : (ToggleGroupParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({
    values: values.to_owned(),
    items: items.to_owned(),
    multiple,
    disabled,
    on_change,
    phantom: None,
  })
}

// ---------------------------------------------------------------------------
// Toolbar (roving focus)
// ---------------------------------------------------------------------------

///|
/// Headless parts handle for roving-focus `toolbar`.
pub struct ToolbarParts[Msg, R] {
  priv items : Array[(String, Bool)]
  priv active_index : Int32
  priv orientation : String
  priv on_active_change : (Int32) -> Msg
  priv phantom : R?
}

///|
/// Decorate the toolbar container (`role="toolbar"`, `aria-orientation`).
pub fn[Msg, R] ToolbarParts::root(
  self : ToolbarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  el.attr("role", "toolbar").attr("aria-orientation", self.orientation)
}

///|
/// Decorate a toolbar item at `index` with roving `tabindex` and arrow/Home/End focus navigation.
pub fn[Msg, R] ToolbarParts::item(
  self : ToolbarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  index : Int32,
) -> @Ui.ViewBuilder[Msg, R] {
  let is_active = self.active_index == index
  let disabled = if index >= 0 && index < self.items.length() {
    self.items[index].1
  } else {
    true
  }
  let enabled_flags : Array[Bool] = self.items.map(fn(p) { !p.1 })
  let b = el
    .attr("tabindex", if is_active && !disabled { "0" } else { "-1" })
    .attr("data-active", if is_active { "true" } else { "false" })
    .bool_attr("disabled", disabled)
  if disabled {
    b
  } else {
    let cb = self.on_active_change
    let horiz = self.orientation != "vertical"
    b.on_key_down(
      fn(key) {
        let valid_key = if horiz {
          key == "ArrowLeft" ||
          key == "ArrowRight" ||
          key == "Home" ||
          key == "End"
        } else {
          key == "ArrowUp" ||
          key == "ArrowDown" ||
          key == "Home" ||
          key == "End"
        }
        if !valid_key {
          return None
        }
        match roving_next_index(enabled_flags[:], index, key) {
          Some(next_idx) => Some(cb(next_idx))
          None => None
        }
      },
      prevent_default=true,
    )
  }
}

///|
/// Decorate a toolbar visual separator perpendicular to the toolbar orientation.
pub fn[Msg, R] ToolbarParts::separator(
  self : ToolbarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let sep_ori = if self.orientation == "vertical" {
    "horizontal"
  } else {
    "vertical"
  }
  el.attr("role", "separator").attr("aria-orientation", sep_ori)
}

///|
/// Render a headless roving-focus `toolbar`.
pub fn[Props, Msg, R] toolbar(
  h : @Ui.ViewCtx[Props],
  items~ : ArrayView[(String, Bool)],
  active_index~ : Int32 = 0,
  on_active_change~ : (Int32) -> Msg,
  orientation~ : String = "horizontal",
  view~ : (ToolbarParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({
    items: items.to_owned(),
    active_index,
    orientation,
    on_active_change,
    phantom: None,
  })
}

// ---------------------------------------------------------------------------
// CheckboxGroup
// ---------------------------------------------------------------------------

///|
/// Headless parts handle for `checkbox_group`.
pub struct CheckboxGroupParts[Msg, R] {
  priv values : Array[String]
  priv disabled : Bool
  priv on_change : (Array[String]) -> Msg
  priv phantom : R?
}

///|
/// Decorate the checkbox group root container (`role="group"`).
pub fn[Msg, R] CheckboxGroupParts::root(
  self : CheckboxGroupParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  el
  .attr("role", "group")
  .attr("aria-disabled", if self.disabled { "true" } else { "false" })
}

///|
/// Decorate an individual checkbox item inside the group for `value`.
pub fn[Msg, R] CheckboxGroupParts::item(
  self : CheckboxGroupParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  value : String,
  disabled~ : Bool = false,
) -> @Ui.ViewBuilder[Msg, R] {
  let checked = self.values.contains(value)
  let inactive = self.disabled || disabled
  let b = el
    .attr("type", "button")
    .attr("role", "checkbox")
    .attr("aria-checked", if checked { "true" } else { "false" })
    .attr("data-state", if checked { "checked" } else { "unchecked" })
    .bool_attr("disabled", inactive)
  if inactive {
    b
  } else {
    b.on_click(
      (self.on_change)(toggle_group_next_values(self.values, value, true)),
    )
  }
}

///|
/// Render a headless accessible `checkbox_group`.
pub fn[Props, Msg, R] checkbox_group(
  h : @Ui.ViewCtx[Props],
  values~ : ArrayView[String],
  on_change~ : (Array[String]) -> Msg,
  disabled~ : Bool = false,
  view~ : (CheckboxGroupParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({ values: values.to_owned(), disabled, on_change, phantom: None, })
}

// ---------------------------------------------------------------------------
// SortableList (reorder state machine + headless parts)
// ---------------------------------------------------------------------------

///|
/// Pure state machine for drag-and-drop and keyboard-accessible list reordering.
#derive(Eq, Debug)
pub struct SortableListState {
  priv items_arr : Array[String]
  priv dragging_val : Int32?
  priv over_val : Int32?
  priv grabbed_val : Int32?
}

///|
/// Initialize a `SortableListState` from an ordered slice of item keys.
pub fn SortableListState::make(items : ArrayView[String]) -> SortableListState {
  {
    items_arr: items.to_owned(),
    dragging_val: None,
    over_val: None,
    grabbed_val: None,
  }
}

///|
/// Return the current ordered list of item keys.
pub fn SortableListState::items(self : SortableListState) -> Array[String] {
  self.items_arr.copy()
}

///|
/// Return the index currently being dragged, if any.
pub fn SortableListState::dragging_index(self : SortableListState) -> Int32? {
  self.dragging_val
}

///|
/// Return the current hover target index during a drag, if any.
pub fn SortableListState::over_index(self : SortableListState) -> Int32? {
  self.over_val
}

///|
/// Return the index currently keyboard-grabbed (`Space`), if any.
pub fn SortableListState::keyboard_grabbed(self : SortableListState) -> Int32? {
  self.grabbed_val
}

///|
/// Move the item at `from` to `to`, returning a new `SortableListState`.
pub fn SortableListState::move_item(
  self : SortableListState,
  from : Int32,
  to : Int32,
) -> SortableListState {
  let n = self.items_arr.length()
  if from < 0 || from >= n || to < 0 || to >= n || from == to {
    return self
  }
  let next = self.items_arr.copy()
  let item = next.remove(from)
  next.insert(to, item)
  { ..self, items_arr: next, }
}

///|
/// Start dragging item at `index`.
pub fn SortableListState::start_drag(
  self : SortableListState,
  index : Int32,
) -> SortableListState {
  if index < 0 || index >= self.items_arr.length() {
    return self
  }
  { ..self, dragging_val: Some(index), over_val: Some(index), }
}

///|
/// Update the target hover index while dragging.
pub fn SortableListState::drag_over(
  self : SortableListState,
  index : Int32,
) -> SortableListState {
  if self.dragging_val is None || index < 0 || index >= self.items_arr.length() {
    return self
  }
  { ..self, over_val: Some(index), }
}

///|
/// Commit the active drag operation by moving `dragging_index` to `over_index`.
pub fn SortableListState::drop(self : SortableListState) -> SortableListState {
  match (self.dragging_val, self.over_val) {
    (Some(from), Some(to)) => {
      let moved = self.move_item(from, to)
      { ..moved, dragging_val: None, over_val: None, }
    }
    _ => { ..self, dragging_val: None, over_val: None, }
  }
}

///|
/// Cancel an active drag or keyboard grab without reordering.
pub fn SortableListState::cancel_drag(
  self : SortableListState,
) -> SortableListState {
  { ..self, dragging_val: None, over_val: None, grabbed_val: None, }
}

///|
/// Begin a pointer or touch drag on item `index` (`#11393`).
pub fn SortableListState::pointer_down(
  self : SortableListState,
  index : Int32,
) -> SortableListState {
  self.start_drag(index)
}

///|
/// Update the pointer/touch hover landing index during an active drag (`#11393`).
pub fn SortableListState::pointer_move(
  self : SortableListState,
  target_index : Int32,
) -> SortableListState {
  self.drag_over(target_index)
}

///|
/// Finish a pointer or touch drag by committing the item move (`#11393`).
pub fn SortableListState::pointer_up(
  self : SortableListState,
) -> SortableListState {
  self.drop()
}

///|
/// Cancel an active pointer or touch drag (`#11393`).
pub fn SortableListState::pointer_cancel(
  self : SortableListState,
) -> SortableListState {
  self.cancel_drag()
}

///|
/// Handle accessible keyboard reordering (`Space` to grab/drop, `ArrowUp`/`ArrowDown` to move, `Escape` to cancel).
/// Returns `(next_state, handled)`.
pub fn SortableListState::handle_key(
  self : SortableListState,
  index : Int32,
  key : String,
) -> (SortableListState, Bool) {
  let n = self.items_arr.length()
  if index < 0 || index >= n {
    return (self, false)
  }
  match key {
    " " | "Space" =>
      match self.grabbed_val {
        Some(g) if g == index => ({ ..self, grabbed_val: None, }, true)
        _ => ({ ..self, grabbed_val: Some(index), }, true)
      }
    "Escape" =>
      match self.grabbed_val {
        Some(_) => ({ ..self, grabbed_val: None, }, true)
        None => (self, false)
      }
    "ArrowUp" =>
      match self.grabbed_val {
        Some(g) if g == index && index > 0 => {
          let moved = self.move_item(index, index - 1)
          ({ ..moved, grabbed_val: Some(index - 1), }, true)
        }
        _ => (self, false)
      }
    "ArrowDown" =>
      match self.grabbed_val {
        Some(g) if g == index && index + 1 < n => {
          let moved = self.move_item(index, index + 1)
          ({ ..moved, grabbed_val: Some(index + 1), }, true)
        }
        _ => (self, false)
      }
    _ => (self, false)
  }
}

///|
/// Headless parts handle for `sortable_list`.
pub struct SortableListParts[Msg, R] {
  priv state : SortableListState
  priv on_state_change : (SortableListState) -> Msg
  priv phantom : R?
}

///|
/// Decorate the sortable list container (`role="list"`).
pub fn[Msg, R] SortableListParts::root(
  self : SortableListParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  el.attr("role", "list")
}

///|
/// Decorate sortable item at `index` with ARIA grab state and keyboard reorder handlers.
pub fn[Msg, R] SortableListParts::item(
  self : SortableListParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  index : Int32,
) -> @Ui.ViewBuilder[Msg, R] {
  let grabbed = self.state.grabbed_val == Some(index) ||
    self.state.dragging_val == Some(index)
  let st = self.state
  let cb = self.on_state_change
  el
  .attr("role", "listitem")
  .attr("data-index", index.to_string())
  .attr("data-grabbed", if grabbed { "true" } else { "false" })
  .attr("tabindex", "0")
  .on_key_down(
    fn(key) {
      let (next, handled) = st.handle_key(index, key)
      if handled {
        Some(cb(next))
      } else {
        None
      }
    },
    prevent_default=true,
  )
}

///|
/// Decorate the drag handle button for item `index`.
pub fn[Msg, R] SortableListParts::handle(
  self : SortableListParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  index : Int32,
) -> @Ui.ViewBuilder[Msg, R] {
  let grabbed = self.state.grabbed_val == Some(index)
  el
  .attr("type", "button")
  .attr("aria-pressed", if grabbed { "true" } else { "false" })
  .on_click((self.on_state_change)(self.state.handle_key(index, " ").0))
}

///|
/// Render a headless accessible `sortable_list`.
pub fn[Props, Msg, R] sortable_list(
  h : @Ui.ViewCtx[Props],
  state~ : SortableListState,
  on_state_change~ : (SortableListState) -> Msg,
  view~ : (SortableListParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({ state, on_state_change, phantom: None, })
}

// ---------------------------------------------------------------------------
// ToastProvider (queue + auto-dismiss + swipe)
// ---------------------------------------------------------------------------

///|
/// Queued toast record managed by `ToastQueueState`.
#derive(Eq, Debug)
pub(all) struct QueuedToast {
  id : String
  title : String
  description : String
  duration_ms : Int64
  created_at_ms : Int64
  urgent : Bool
}

///|
/// Pure toast queue state machine supporting visible capacity limits, auto-dismiss timers,
/// pause/resume on hover/focus, and swipe dismissal.
#derive(Eq, Debug)
pub struct ToastQueueState {
  priv next_id : Int32
  priv max_visible : Int32
  priv paused : Bool
  priv paused_at_ms : Int64
  priv visible_arr : Array[QueuedToast]
  priv queued_arr : Array[QueuedToast]
}

///|
/// Create an empty `ToastQueueState` displaying at most `max_visible` concurrent toasts.
pub fn ToastQueueState::empty(max_visible~ : Int32 = 3) -> ToastQueueState {
  let cap = if max_visible < 1 { 1 } else { max_visible }
  {
    next_id: 1,
    max_visible: cap,
    paused: false,
    paused_at_ms: 0L,
    visible_arr: [],
    queued_arr: [],
  }
}

///|
/// Enqueue a new toast; promotes immediately to `visible()` if capacity permits, otherwise queues it.
/// Returns `(next_state, toast_id)`.
pub fn ToastQueueState::enqueue(
  self : ToastQueueState,
  title : String,
  description~ : String = "",
  duration_ms~ : Int64 = 5000L,
  urgent~ : Bool = false,
  now_ms~ : Int64 = 0L,
) -> (ToastQueueState, String) {
  let id = "toast-" + self.next_id.to_string()
  let toast : QueuedToast = {
    id,
    title,
    description,
    duration_ms,
    created_at_ms: now_ms,
    urgent,
  }
  let vis = self.visible_arr.copy()
  let q = self.queued_arr.copy()
  if vis.length() < self.max_visible {
    vis.push(toast)
  } else {
    q.push(toast)
  }
  ({ ..self, next_id: self.next_id + 1, visible_arr: vis, queued_arr: q, }, id)
}

///|
/// Return currently visible toasts.
pub fn ToastQueueState::visible(self : ToastQueueState) -> Array[QueuedToast] {
  self.visible_arr.copy()
}

///|
/// Return the number of toasts waiting in the overflow queue.
pub fn ToastQueueState::queued_count(self : ToastQueueState) -> Int32 {
  self.queued_arr.length()
}

///|
fn promote_queued_toasts(
  vis : Array[QueuedToast],
  q : Array[QueuedToast],
  max_visible : Int32,
  now_ms : Int64,
) -> Unit {
  while vis.length() < max_visible && !q.is_empty() {
    let next_toast = q.remove(0)
    vis.push({ ..next_toast, created_at_ms: now_ms, })
  }
}

///|
/// Dismiss a toast by `id` (from either visible or overflow queue) and promote the next queued toast.
pub fn ToastQueueState::dismiss(
  self : ToastQueueState,
  id : String,
  now_ms~ : Int64 = 0L,
) -> ToastQueueState {
  let vis : Array[QueuedToast] = []
  for t in self.visible_arr {
    if t.id != id {
      vis.push(t)
    }
  }
  let q : Array[QueuedToast] = []
  for t in self.queued_arr {
    if t.id != id {
      q.push(t)
    }
  }
  promote_queued_toasts(vis, q, self.max_visible, now_ms)
  { ..self, visible_arr: vis, queued_arr: q, }
}

///|
/// Default swipe distance threshold in px for `toast_provider` (`#11258`).
pub const TOAST_DEFAULT_SWIPE_DISTANCE : Double = 40.0

///|
/// Default swipe release velocity threshold in px/ms for `toast_provider` (`#11258`).
pub const TOAST_DEFAULT_SWIPE_VELOCITY : Double = 0.5

///|
/// Minimum swipe distance in px required for a velocity-based toast dismissal (`#11258`).
pub const TOAST_MIN_VELOCITY_DISTANCE : Double = 10.0

///|
fn swipe_travel_along(
  direction : SwipeDirection,
  dx : Double,
  dy : Double,
) -> Double {
  let abs_x = if dx < 0.0 { -dx } else { dx }
  let abs_y = if dy < 0.0 { -dy } else { dy }
  match direction {
    Right => if abs_x >= abs_y && dx > 0.0 { dx } else { 0.0 }
    Left => if abs_x >= abs_y && dx < 0.0 { -dx } else { 0.0 }
    Down => if abs_y > abs_x && dy > 0.0 { dy } else { 0.0 }
    Up => if abs_y > abs_x && dy < 0.0 { -dy } else { 0.0 }
  }
}

///|
/// Dismiss toast `id` if the swipe gesture `(dx, dy)` along `direction` exceeds `swipe_distance`
/// (default `40.0`px) or travels at least `10.0`px while moving at `velocity >= swipe_velocity`
/// (default `0.5`px/ms) (`#11258`).
pub fn ToastQueueState::dismiss_by_swipe(
  self : ToastQueueState,
  id : String,
  dx : Double,
  dy : Double,
  direction~ : SwipeDirection = Right,
  threshold~ : Double = TOAST_DEFAULT_SWIPE_DISTANCE,
  swipe_distance? : Double,
  swipe_velocity~ : Double = TOAST_DEFAULT_SWIPE_VELOCITY,
  velocity~ : Double = 0.0,
  now_ms~ : Int64 = 0L,
) -> ToastQueueState {
  let dist_limit = swipe_distance.unwrap_or(threshold)
  let travel = swipe_travel_along(direction, dx, dy)
  let by_distance = travel >= dist_limit
  let by_velocity = travel >= TOAST_MIN_VELOCITY_DISTANCE &&
    velocity >= swipe_velocity &&
    swipe_velocity > 0.0
  if by_distance || by_velocity {
    self.dismiss(id, now_ms~)
  } else {
    self
  }
}

///|
/// Advance timers to `now_ms`, auto-dismissing expired visible toasts (when not paused) and promoting queued toasts.
/// Returns `(next_state, dismissed_ids)`.
pub fn ToastQueueState::tick(
  self : ToastQueueState,
  now_ms : Int64,
) -> (ToastQueueState, Array[String]) {
  if self.paused {
    return (self, [])
  }
  let vis : Array[QueuedToast] = []
  let dismissed : Array[String] = []
  for t in self.visible_arr {
    if t.duration_ms > 0L && now_ms - t.created_at_ms >= t.duration_ms {
      dismissed.push(t.id)
    } else {
      vis.push(t)
    }
  }
  let q = self.queued_arr.copy()
  promote_queued_toasts(vis, q, self.max_visible, now_ms)
  ({ ..self, visible_arr: vis, queued_arr: q, }, dismissed)
}

///|
/// Pause auto-dismiss timers (e.g. on pointer hover or focus within the toast viewport).
pub fn ToastQueueState::pause_all(
  self : ToastQueueState,
  now_ms~ : Int64 = 0L,
) -> ToastQueueState {
  if self.paused {
    self
  } else {
    { ..self, paused: true, paused_at_ms: now_ms, }
  }
}

///|
/// Resume auto-dismiss timers, extending active toast deadlines by the paused duration.
pub fn ToastQueueState::resume_all(
  self : ToastQueueState,
  now_ms~ : Int64 = 0L,
) -> ToastQueueState {
  if !self.paused {
    return self
  }
  let delta = if now_ms > self.paused_at_ms {
    now_ms - self.paused_at_ms
  } else {
    0L
  }
  let vis = self.visible_arr.map(fn(t) {
    { ..t, created_at_ms: t.created_at_ms + delta, }
  })
  { ..self, paused: false, paused_at_ms: 0L, visible_arr: vis, }
}

///|
/// Clear all visible and queued toasts.
pub fn ToastQueueState::clear(self : ToastQueueState) -> ToastQueueState {
  { ..self, visible_arr: [], queued_arr: [], }
}

///|
/// Headless parts handle for `toast_provider`.
pub struct ToastProviderParts[Msg, R] {
  priv state : ToastQueueState
  priv swipe_distance_val : Double
  priv swipe_velocity_val : Double
  priv on_dismiss : (String) -> Msg
  priv phantom : R?
}

///|
/// Return the configured swipe dismissal distance threshold in px (`#11258`).
pub fn[Msg, R] ToastProviderParts::swipe_distance(
  self : ToastProviderParts[Msg, R],
) -> Double {
  self.swipe_distance_val
}

///|
/// Return the configured swipe dismissal velocity threshold in px/ms (`#11258`).
pub fn[Msg, R] ToastProviderParts::swipe_velocity(
  self : ToastProviderParts[Msg, R],
) -> Double {
  self.swipe_velocity_val
}

///|
/// Return currently visible toasts to render inside the viewport.
pub fn[Msg, R] ToastProviderParts::visible(
  self : ToastProviderParts[Msg, R],
) -> Array[QueuedToast] {
  let _ = self.phantom
  self.state.visible()
}

///|
/// Decorate the toast viewport region (`role="region"`, `aria-label="Notifications"`).
pub fn[Msg, R] ToastProviderParts::viewport(
  self : ToastProviderParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el
  .attr("role", "region")
  .attr("aria-label", "Notifications")
  .attr("data-toast-count", self.state.visible_arr.length().to_string())
  .attr("data-queued-count", self.state.queued_arr.length().to_string())
}

///|
/// Decorate a queued toast item with ARIA live region semantics.
pub fn[Msg, R] ToastProviderParts::toast(
  self : ToastProviderParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  item : QueuedToast,
) -> @Ui.ViewBuilder[Msg, R] {
  ignore(self)
  el
  .attr("role", if item.urgent { "alert" } else { "status" })
  .attr("aria-live", if item.urgent { "assertive" } else { "polite" })
  .attr("data-toast-id", item.id)
}

///|
/// Decorate a toast's dismiss button for `id`.
pub fn[Msg, R] ToastProviderParts::dismiss_button(
  self : ToastProviderParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  id : String,
) -> @Ui.ViewBuilder[Msg, R] {
  el
  .attr("type", "button")
  .attr("aria-label", "Dismiss notification")
  .on_click((self.on_dismiss)(id))
}

///|
/// Render a headless accessible `toast_provider` with configurable `swipe_distance` and `swipe_velocity` (`#11258`).
pub fn[Props, Msg, R] toast_provider(
  h : @Ui.ViewCtx[Props],
  state~ : ToastQueueState,
  on_dismiss~ : (String) -> Msg,
  swipe_distance~ : Double = TOAST_DEFAULT_SWIPE_DISTANCE,
  swipe_velocity~ : Double = TOAST_DEFAULT_SWIPE_VELOCITY,
  view~ : (ToastProviderParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({
    state,
    swipe_distance_val: swipe_distance,
    swipe_velocity_val: swipe_velocity,
    on_dismiss,
    phantom: None,
  })
}

// ---------------------------------------------------------------------------
// Virtualizer-backed VirtualList (`@Ui.Virtualizer`)
// ---------------------------------------------------------------------------

///|
/// Headless parts handle for `@Ui.Virtualizer`-backed `virtual_list`.
pub struct VirtualListParts[Msg, R] {
  priv plan_val : @Ui.VirtualPlan
  priv props_val : @Ui.VirtualizerProps
  priv on_msg : (@Ui.VirtualizerMsg) -> Msg
  priv phantom : R?
}

///|
/// Return the underlying `@Ui.VirtualPlan` computed for this render.
pub fn[Msg, R] VirtualListParts::plan(
  self : VirtualListParts[Msg, R],
) -> @Ui.VirtualPlan {
  let _ = self.phantom
  self.plan_val
}

///|
/// Return the ordered list of item indices to mount (including sticky headers and focused items).
pub fn[Msg, R] VirtualListParts::items(
  self : VirtualListParts[Msg, R],
) -> Array[Int32] {
  self.plan_val.items
}

///|
/// Decorate the scrollable viewport container (disables native scroll anchoring via `overflow-anchor:none`, `#11210`).
pub fn[Msg, R] VirtualListParts::viewport(
  self : VirtualListParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el
  .attr("role", "list")
  .attr("data-virtual-epoch", self.plan_val.epoch.to_string())
  .attr(
    "data-orientation",
    if self.props_val.horizontal {
      "horizontal"
    } else {
      "vertical"
    },
  )
  .style("overflow-anchor:none")
}

///|
/// Decorate the inner content container sized to the virtualized total length (`overflow-anchor:none`, `#11210`).
pub fn[Msg, R] VirtualListParts::content(
  self : VirtualListParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let axis = if self.props_val.horizontal { "width" } else { "height" }
  el
  .attr("data-virtual-total", self.plan_val.total.to_string())
  .style(
    axis +
    ":" +
    self.plan_val.total.to_string() +
    "px;position:relative;overflow-anchor:none",
  )
}

///|
/// Decorate the leading spacer (`reserve_start + before`).
pub fn[Msg, R] VirtualListParts::leading_spacer(
  self : VirtualListParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let axis = if self.props_val.horizontal { "width" } else { "height" }
  let sz = self.plan_val.leading_spacer()
  el
  .attr("aria-hidden", "true")
  .attr("data-spacer", "leading")
  .style(axis + ":" + sz.to_string() + "px")
}

///|
/// Decorate an optional inter-range gap spacer inserted immediately before `index`, if any.
pub fn[Msg, R] VirtualListParts::gap_spacer(
  self : VirtualListParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  index : Int32,
) -> @Ui.ViewBuilder[Msg, R]? {
  match self.plan_val.gap_before(index) {
    Some(sz) => {
      let axis = if self.props_val.horizontal { "width" } else { "height" }
      Some(
        el
        .attr("aria-hidden", "true")
        .attr("data-spacer", "gap")
        .style(axis + ":" + sz.to_string() + "px"),
      )
    }
    None => None
  }
}

///|
/// Decorate the trailing spacer (`after`).
pub fn[Msg, R] VirtualListParts::trailing_spacer(
  self : VirtualListParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let axis = if self.props_val.horizontal { "width" } else { "height" }
  el
  .attr("aria-hidden", "true")
  .attr("data-spacer", "trailing")
  .style(axis + ":" + self.plan_val.after.to_string() + "px")
}

///|
/// Decorate a mounted virtualized item at `index` with key, sticky metadata, and focus tracking.
pub fn[Msg, R] VirtualListParts::item(
  self : VirtualListParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  index : Int32,
) -> @Ui.ViewBuilder[Msg, R] {
  let key_opt = @Ui.Virtualizer::key_of(self.props_val, index)
  let dom_key = match key_opt {
    Some(k) => k
    None => index.to_string()
  }
  let is_pinned = self.plan_val.pinned_sticky == Some(index)
  let on_msg = self.on_msg
  el
  .key(dom_key)
  .attr("role", "listitem")
  .attr("data-virtual-index", index.to_string())
  .attr("data-virtual-offset", self.plan_val.offset_of(index).to_string())
  .attr("data-sticky-pinned", if is_pinned { "true" } else { "false" })
  .on("focus", on_msg(@Ui.FocusedItem(index~, key=key_opt)))
  .on("blur", on_msg(@Ui.BlurredItems))
}

///|
/// Render a headless `@Ui.Virtualizer`-backed `virtual_list`.
pub fn[Props, Msg, R] virtual_list(
  h : @Ui.ViewCtx[Props],
  model~ : @Ui.VirtualizerModel,
  props~ : @Ui.VirtualizerProps,
  on_msg~ : (@Ui.VirtualizerMsg) -> Msg,
  view~ : (VirtualListParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  let plan_val = @Ui.Virtualizer::plan(model, props)
  view({ plan_val, props_val: props, on_msg, phantom: None, })
}
