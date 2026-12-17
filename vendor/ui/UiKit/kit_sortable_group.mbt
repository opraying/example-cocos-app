/// - **Overlay**: builder-values — Multi-list `SortableGroup` state machine and headless ARIA parts for cross-list pointer/touch/keyboard reordering (`#11393`, `native + js`).

///|
/// A row position inside a `SortableGroup` (`list` id + 0-based `index`).
#derive(Eq, Debug)
pub(all) struct SortablePlace {
  list : String
  index : Int32
}

///|
/// Move event emitted when a row moves within or between lists in a `SortableGroup`.
#derive(Eq, Debug)
pub(all) struct SortableMove {
  id : String
  from : SortablePlace
  to : SortablePlace
}

///|
/// Pure state machine coordinating multi-list reordering (including dropping into empty lists)
/// by pointer, touch, keyboard, or handle taps (`#11393`).
#derive(Eq, Debug)
pub struct SortableGroupState {
  priv lists_arr : Array[(String, Array[String])]
  priv horizontal : Bool
  priv dragging_id_val : String?
  priv target_place_val : SortablePlace?
  priv grabbed_id_val : String?
}

///|
/// Construct a `SortableGroupState` from ordered `(list_id, item_ids)` columns/lists.
pub fn SortableGroupState::make(
  lists : ArrayView[(String, Array[String])],
  horizontal~ : Bool = false,
) -> SortableGroupState {
  let copied : Array[(String, Array[String])] = Array(capacity=lists.length())
  for pair in lists {
    copied.push((pair.0, pair.1.copy()))
  }
  {
    lists_arr: copied,
    horizontal,
    dragging_id_val: None,
    target_place_val: None,
    grabbed_id_val: None,
  }
}

///|
/// Return a copy of all `(list_id, item_ids)` entries in order.
pub fn SortableGroupState::lists(
  self : SortableGroupState,
) -> Array[(String, Array[String])] {
  self.lists_arr.map(fn(p) { (p.0, p.1.copy()) })
}

///|
/// Return the item ids currently in `list_id`, or `[]` if not found.
pub fn SortableGroupState::list_items(
  self : SortableGroupState,
  list_id : String,
) -> Array[String] {
  for p in self.lists_arr {
    if p.0 == list_id {
      return p.1.copy()
    }
  }
  []
}

///|
/// Locate the `(list_index, item_index)` of `item_id`, if present.
fn SortableGroupState::find_item(
  self : SortableGroupState,
  item_id : String,
) -> (Int32, Int32)? {
  for li, pair in self.lists_arr {
    for ii, id in pair.1 {
      if id == item_id {
        return Some((li, ii))
      }
    }
  }
  None
}

///|
fn SortableGroupState::find_list(
  self : SortableGroupState,
  list_id : String,
) -> Int32? {
  for li, pair in self.lists_arr {
    if pair.0 == list_id {
      return Some(li)
    }
  }
  None
}

///|
/// Return the id of the row currently being dragged or keyboard-grabbed, if any.
pub fn SortableGroupState::active_id(self : SortableGroupState) -> String? {
  match self.dragging_id_val {
    Some(id) => Some(id)
    None => self.grabbed_id_val
  }
}

///|
/// Return the current landing target `SortablePlace` during an active drag, if any.
pub fn SortableGroupState::target_place(
  self : SortableGroupState,
) -> SortablePlace? {
  self.target_place_val
}

///|
/// Move `item_id` to `(target_list, target_index)` (supports moving into an empty list).
/// Returns `(next_state, Some(SortableMove))` when the item moved, or `(self, None)` if unchanged/invalid.
pub fn SortableGroupState::move_item(
  self : SortableGroupState,
  item_id : String,
  target_list : String,
  target_index : Int32,
) -> (SortableGroupState, SortableMove?) {
  let (from_li, from_ii) = match self.find_item(item_id) {
    Some(pos) => pos
    None => return (self, None)
  }
  let to_li = match self.find_list(target_list) {
    Some(i) => i
    None => return (self, None)
  }
  let next_lists = self.lists_arr.map(fn(p) { (p.0, p.1.copy()) })
  let from_list_id = next_lists[from_li].0
  let moved = next_lists[from_li].1.remove(from_ii)
  let dest = next_lists[to_li].1
  let clamped = if target_index < 0 {
    0
  } else if target_index > dest.length() {
    dest.length()
  } else {
    target_index
  }
  if from_li == to_li && clamped == from_ii {
    return (self, None)
  }
  dest.insert(clamped, moved)
  let ev : SortableMove = {
    id: item_id,
    from: { list: from_list_id, index: from_ii, },
    to: { list: target_list, index: clamped, },
  }
  ({ ..self, lists_arr: next_lists, }, Some(ev))
}

///|
/// Begin a pointer/touch drag for `item_id`.
pub fn SortableGroupState::start_drag(
  self : SortableGroupState,
  item_id : String,
) -> SortableGroupState {
  match self.find_item(item_id) {
    Some((li, ii)) =>
      {
        ..self,
        dragging_id_val: Some(item_id),
        target_place_val: Some({ list: self.lists_arr[li].0, index: ii, }),
      }
    None => self
  }
}

///|
/// Update the drag landing target to `(list_id, index)` (valid even when `list_id` is empty).
pub fn SortableGroupState::drag_over(
  self : SortableGroupState,
  list_id : String,
  index : Int32,
) -> SortableGroupState {
  if self.dragging_id_val is None {
    return self
  }
  match self.find_list(list_id) {
    Some(li) => {
      let max_i = self.lists_arr[li].1.length()
      let clamped = if index < 0 {
        0
      } else if index > max_i {
        max_i
      } else {
        index
      }
      { ..self, target_place_val: Some({ list: list_id, index: clamped, }), }
    }
    None => self
  }
}

///|
/// Commit an active pointer/touch drag, returning `(next_state, SortableMove?)`.
pub fn SortableGroupState::drop(
  self : SortableGroupState,
) -> (SortableGroupState, SortableMove?) {
  match (self.dragging_id_val, self.target_place_val) {
    (Some(id), Some(place)) => {
      let (moved_st, ev) = self.move_item(id, place.list, place.index)
      ({ ..moved_st, dragging_id_val: None, target_place_val: None, }, ev)
    }
    _ => ({ ..self, dragging_id_val: None, target_place_val: None, }, None)
  }
}

///|
/// Cancel an active drag or keyboard grab without modifying lists.
pub fn SortableGroupState::cancel_drag(
  self : SortableGroupState,
) -> SortableGroupState {
  {
    ..self,
    dragging_id_val: None,
    target_place_val: None,
    grabbed_id_val: None,
  }
}

///|
/// Handle accessible keyboard reordering within and across lists (`#11393`):
/// `Space` toggles grab, `Escape` cancels, within-list arrows reorder, and cross-axis arrows
/// (`ArrowRight`/`ArrowLeft` for vertical lists; `ArrowDown`/`ArrowUp` for horizontal lists)
/// move the grabbed row into the adjacent list (including an empty list!).
pub fn SortableGroupState::handle_key(
  self : SortableGroupState,
  item_id : String,
  key : String,
) -> (SortableGroupState, SortableMove?, Bool) {
  let (li, ii) = match self.find_item(item_id) {
    Some(pos) => pos
    None => return (self, None, false)
  }
  match key {
    " " | "Space" =>
      match self.grabbed_id_val {
        Some(g) if g == item_id =>
          ({ ..self, grabbed_id_val: None, }, None, true)
        _ => ({ ..self, grabbed_id_val: Some(item_id), }, None, true)
      }
    "Escape" =>
      match self.grabbed_id_val {
        Some(_) => ({ ..self, grabbed_id_val: None, }, None, true)
        None => (self, None, false)
      }
    _ => {
      if self.grabbed_id_val != Some(item_id) {
        return (self, None, false)
      }
      let prev_in = if self.horizontal { "ArrowLeft" } else { "ArrowUp" }
      let next_in = if self.horizontal { "ArrowRight" } else { "ArrowDown" }
      let prev_list = if self.horizontal { "ArrowUp" } else { "ArrowLeft" }
      let next_list = if self.horizontal { "ArrowDown" } else { "ArrowRight" }
      let cur_list_id = self.lists_arr[li].0
      let cur_len = self.lists_arr[li].1.length()
      if key == prev_in && ii > 0 {
        let (st, ev) = self.move_item(item_id, cur_list_id, ii - 1)
        ({ ..st, grabbed_id_val: Some(item_id), }, ev, true)
      } else if key == next_in && ii + 1 < cur_len {
        let (st, ev) = self.move_item(item_id, cur_list_id, ii + 1)
        ({ ..st, grabbed_id_val: Some(item_id), }, ev, true)
      } else if key == prev_list && li > 0 {
        let target_list_id = self.lists_arr[li - 1].0
        let target_len = self.lists_arr[li - 1].1.length()
        let idx = if ii < target_len { ii } else { target_len }
        let (st, ev) = self.move_item(item_id, target_list_id, idx)
        ({ ..st, grabbed_id_val: Some(item_id), }, ev, true)
      } else if key == next_list && li + 1 < self.lists_arr.length() {
        let target_list_id = self.lists_arr[li + 1].0
        let target_len = self.lists_arr[li + 1].1.length()
        let idx = if ii < target_len { ii } else { target_len }
        let (st, ev) = self.move_item(item_id, target_list_id, idx)
        ({ ..st, grabbed_id_val: Some(item_id), }, ev, true)
      } else {
        (self, None, false)
      }
    }
  }
}

///|
/// Headless parts handle for `sortable_group` (`#11393`).
pub struct SortableGroupParts[Msg, R] {
  priv state : SortableGroupState
  priv on_state_change : (SortableGroupState, SortableMove?) -> Msg
  priv phantom : R?
}

///|
/// Decorate the outer sortable group container.
pub fn[Msg, R] SortableGroupParts::root(
  self : SortableGroupParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  el.attr("data-sortable-group", "")
}

///|
/// Decorate an individual list container `list_id` (supports dropping into empty lists).
pub fn[Msg, R] SortableGroupParts::list(
  self : SortableGroupParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  list_id : String,
) -> @Ui.ViewBuilder[Msg, R] {
  let is_target = match self.state.target_place_val {
    Some(p) => p.list == list_id
    None => false
  }
  el
  .attr("role", "list")
  .attr("data-list-id", list_id)
  .bool_attr("data-drop-target", is_target)
}

///|
/// Decorate a sortable item with id `item_id` and cross-list keyboard handlers.
pub fn[Msg, R] SortableGroupParts::item(
  self : SortableGroupParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  item_id : String,
) -> @Ui.ViewBuilder[Msg, R] {
  let grabbed = self.state.grabbed_id_val == Some(item_id) ||
    self.state.dragging_id_val == Some(item_id)
  let st = self.state
  let cb = self.on_state_change
  el
  .attr("role", "listitem")
  .attr("data-item-id", item_id)
  .attr("data-grabbed", if grabbed { "true" } else { "false" })
  .attr("tabindex", "0")
  .on_key_down(
    fn(key) {
      let (next, ev, handled) = st.handle_key(item_id, key)
      if handled {
        Some(cb(next, ev))
      } else {
        None
      }
    },
    prevent_default=true,
  )
}

///|
/// Decorate the drag handle button for `item_id`.
pub fn[Msg, R] SortableGroupParts::handle(
  self : SortableGroupParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  item_id : String,
) -> @Ui.ViewBuilder[Msg, R] {
  let grabbed = self.state.grabbed_id_val == Some(item_id)
  let st = self.state
  let cb = self.on_state_change
  el
  .attr("type", "button")
  .attr("aria-pressed", if grabbed { "true" } else { "false" })
  .on_click(cb(st.handle_key(item_id, " ").0, None))
}

///|
/// Render a headless accessible multi-list `sortable_group` (`#11393`).
pub fn[Props, Msg, R] sortable_group(
  h : @Ui.ViewCtx[Props],
  state~ : SortableGroupState,
  on_state_change~ : (SortableGroupState, SortableMove?) -> Msg,
  view~ : (SortableGroupParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({ state, on_state_change, phantom: None, })
}
