///|
/// Key claiming, slider/text input delivery, and Tab/scope focus traversal for `ElementDeliveryRouter`.

///|
/// Offer an unmodified keystroke to the focused semantic control `node_id`.
pub fn ElementDeliveryRouter::claim_key(
  self : ElementDeliveryRouter,
  node_id : Int32,
  key_name : String,
  repeat~ : Bool = false,
  rtl~ : Bool = false,
) -> KeyClaimStatus {
  let _ = repeat
  let root = match self.owner_of(node_id) {
    Some(r) => r
    None => return NotComponent
  }
  let c = match self.controls.get(root) {
    Some(v) => v
    None => return NotComponent
  }
  if c.disabled {
    return Declined
  }
  match c.kind {
    CtrlSlider => {
      let forward = if rtl { "ArrowLeft" } else { "ArrowRight" }
      let backward = if rtl { "ArrowRight" } else { "ArrowLeft" }
      let next_opt : Double? = if key_name == forward || key_name == "ArrowUp" {
        Some((c.value + c.step).clamp(min=c.min_val, max=c.max_val))
      } else if key_name == backward || key_name == "ArrowDown" {
        Some((c.value - c.step).clamp(min=c.min_val, max=c.max_val))
      } else if key_name == "Home" {
        Some(c.min_val)
      } else if key_name == "End" {
        Some(c.max_val)
      } else {
        None
      }
      match next_opt {
        None => Declined
        Some(next) => {
          if !c.controlled {
            c.value = next
          }
          self.pending_events.push(
            ComponentEvent(
              root_id=root,
              name="change",
              checked=None,
              number=Some(next),
              string_val=None,
            ),
          )
          Claimed
        }
      }
    }
    CtrlButton
    | CtrlCheckbox
    | CtrlSwitch
    | CtrlRadio
    | CtrlTab
    | CtrlMenuItem =>
      if key_name == "Enter" || key_name == "Space" {
        ignore(self.deliver_press(root))
        Claimed
      } else {
        Declined
      }
    CtrlTextField => Declined
  }
}

///|
/// Deliver a normalized `[0.0, 1.0]` slider pan ratio to `node_id`.
pub fn ElementDeliveryRouter::deliver_slider_pan(
  self : ElementDeliveryRouter,
  node_id : Int32,
  ratio : Double,
) -> Bool {
  let root = match self.owner_of(node_id) {
    Some(r) => r
    None => return false
  }
  let c = match self.controls.get(root) {
    Some(v) if v.kind == CtrlSlider && !v.disabled => v
    _ => return false
  }
  let r = ratio.clamp(min=0.0, max=1.0)
  let next = c.min_val + (c.max_val - c.min_val) * r
  if !c.controlled {
    c.value = next
  }
  self.pending_events.push(
    ComponentEvent(
      root_id=root,
      name="change",
      checked=None,
      number=Some(next),
      string_val=None,
    ),
  )
  true
}

///|
fn ime_edit_ends_without_commit(
  was_composing : Bool,
  composing : Bool,
  edit_count : Int32,
) -> Bool {
  was_composing && !composing && edit_count <= 0
}

///|
/// Route native/IME text edit with stale `edit_count` and active composition protection.
pub fn ElementDeliveryRouter::deliver_input_text(
  self : ElementDeliveryRouter,
  node_id : Int32,
  text : String,
  edit_count : Int32,
  composing~ : Bool = false,
) -> Bool {
  let root = self.owner_of(node_id).unwrap_or(node_id)
  match self.controls.get(root) {
    Some(c) => {
      if c.disabled {
        return false
      }
      if edit_count > 0 && edit_count < c.edit_count {
        return false
      }
      c.composing = composing
      if composing {
        return false
      }
      c.edit_count = edit_count
      c.text = text
      self.pending_events.push(InputTextEvent(id=node_id, text~, edit_count~))
      self.pending_events.push(
        ComponentEvent(
          root_id=root,
          name="change",
          checked=None,
          number=None,
          string_val=Some(text),
        ),
      )
      true
    }
    None => {
      let was_composing = self.composing_nodes.contains(node_id)
      if composing {
        self.composing_nodes.set(node_id, true)
        return false
      }
      self.composing_nodes.remove(node_id)
      if ime_edit_ends_without_commit(was_composing, composing, edit_count) {
        return false
      }
      self.pending_events.push(InputTextEvent(id=node_id, text~, edit_count~))
      true
    }
  }
}

///|
/// Guest-originated programmatic input write (`setInputValueCounted`): drops stale
/// counts and rejects overwrites during active IME composition.
pub fn[D : ToolkitDriver] ElementDeliveryRouter::apply_guest_input_value(
  self : ElementDeliveryRouter,
  node_id : Int32,
  text : String,
  edit_count : Int32,
  driver : D,
) -> Bool {
  let root = self.owner_of(node_id).unwrap_or(node_id)
  match self.controls.get(root) {
    Some(c) => {
      if c.composing || (edit_count > 0 && edit_count < c.edit_count) {
        return false
      }
      c.text = text
      if edit_count > 0 {
        c.edit_count = edit_count
      }
      driver.patch_node_props(node_id, {
        ..ViewPropsPatch::empty(),
        input_value: Some(text),
      })
      true
    }
    None => false
  }
}

///|
/// Record and emit a text input selection change `(start, end)`.
pub fn ElementDeliveryRouter::deliver_input_selection(
  self : ElementDeliveryRouter,
  node_id : Int32,
  start : Int32,
  end : Int32,
) -> Unit {
  let root = self.owner_of(node_id).unwrap_or(node_id)
  match self.controls.get(root) {
    Some(c) => {
      c.selection_start = start
      c.selection_end = end
    }
    None => ()
  }
  self.pending_events.push(InputSelectionEvent(id=node_id, start~, end~))
}

///|
/// Emit text input submission events for `node_id`.
pub fn ElementDeliveryRouter::deliver_input_submit(
  self : ElementDeliveryRouter,
  node_id : Int32,
) -> Unit {
  let root = self.owner_of(node_id).unwrap_or(node_id)
  let text = match self.controls.get(root) {
    Some(c) => c.text
    None => ""
  }
  self.pending_events.push(InputSubmitEvent(id=node_id, text~))
  self.pending_events.push(
    ComponentEvent(
      root_id=root,
      name="submit",
      checked=None,
      number=None,
      string_val=Some(text),
    ),
  )
}

///|
fn ElementDeliveryRouter::node_within(
  self : ElementDeliveryRouter,
  id : Int32,
  ancestor : Int32,
) -> Bool {
  if ancestor <= 1 {
    return true
  }
  let mut cur = id
  for _ in 0..<64 {
    if cur == ancestor {
      return true
    }
    match self.focus_nodes.get(cur) {
      Some(rec) if rec.parent > 0 && rec.parent != cur => cur = rec.parent
      _ => return false
    }
  }
  false
}

///|
fn ElementDeliveryRouter::node_effectively_enabled(
  self : ElementDeliveryRouter,
  id : Int32,
) -> Bool {
  let mut cur = id
  for _ in 0..<64 {
    match self.focus_nodes.get(cur) {
      None => return true
      Some(rec) => {
        if rec.disabled || rec.hidden {
          return false
        }
        if rec.parent <= 1 || rec.parent == cur {
          return true
        }
        cur = rec.parent
      }
    }
  }
  true
}

///|
/// Return ordered focusable tab stops within optional `scope_root`.
/// Positive `tab_index > 0` stops rank before `tab_index == 0` in ascending
/// numeric then mount order; `tab_index < 0` stops are skipped by Tab.
pub fn ElementDeliveryRouter::tab_stops(
  self : ElementDeliveryRouter,
  scope_root~ : Int32 = 0,
) -> Array[Int32] {
  let positive : Array[(Int32, Int32, Int32)] = []
  let zero : Array[Int32] = []
  for ord, id in self.mount_order {
    if id <= 1 {
      continue
    }
    match self.focus_nodes.get(id) {
      Some(rec) if rec.focusable &&
        rec.tab_index >= 0 &&
        self.node_within(id, scope_root) &&
        self.node_effectively_enabled(id) =>
        if rec.tab_index > 0 {
          positive.push((rec.tab_index, ord, id))
        } else {
          zero.push(id)
        }
      _ => ()
    }
  }
  positive.sort_by(fn(a, b) {
    if a.0 != b.0 {
      a.0.compare(b.0)
    } else {
      a.1.compare(b.1)
    }
  })
  let out : Array[Int32] = Array(capacity=positive.length() + zero.length())
  for entry in positive {
    out.push(entry.2)
  }
  for id in zero {
    out.push(id)
  }
  out
}

///|
/// Return the focus ancestor chain `[focused_id, parent, ...]` for keymap routing.
pub fn ElementDeliveryRouter::focus_path(
  self : ElementDeliveryRouter,
) -> Array[Int32] {
  let path : Array[Int32] = []
  if self.focused_id <= 0 {
    return path
  }
  let mut cur = self.focused_id
  for _ in 0..<64 {
    path.push(cur)
    match self.focus_nodes.get(cur) {
      Some(rec) if rec.parent > 0 && rec.parent != cur => cur = rec.parent
      _ => break
    }
  }
  path
}

///|
/// Move keyboard/programmatic focus to `id` (or blur when `id <= 1`).
pub fn[D : ToolkitDriver] ElementDeliveryRouter::focus_node(
  self : ElementDeliveryRouter,
  id : Int32,
  visible~ : Bool = true,
  focus_scope~ : Int32 = 0,
  keymap_count~ : Int32 = 0,
  driver : D,
) -> Bool {
  let prev = self.focused_id
  if id <= 1 {
    if prev > 1 {
      driver.patch_node_props(prev, {
        ..ViewPropsPatch::empty(),
        focused_visual: Some(false),
      })
      self.pending_events.push(FocusChanged(id=prev, focused=false))
    }
    self.focused_id = 0
    self.focus_visible = false
    driver.configure_input_and_focus(0, focus_scope, keymap_count)
    return true
  }
  match self.focus_nodes.get(id) {
    Some(rec) if !self.node_effectively_enabled(id) ||
      (focus_scope > 1 && !self.node_within(id, focus_scope)) ||
      !rec.focusable => return false
    None => return false
    Some(_) => ()
  }
  if prev == id && self.focus_visible == visible {
    return true
  }
  if prev > 1 && prev != id {
    driver.patch_node_props(prev, {
      ..ViewPropsPatch::empty(),
      focused_visual: Some(false),
    })
    self.pending_events.push(FocusChanged(id=prev, focused=false))
  }
  self.focused_id = id
  self.focus_visible = visible
  driver.patch_node_props(id, {
    ..ViewPropsPatch::empty(),
    focused_visual: Some(visible),
  })
  driver.configure_input_and_focus(id, focus_scope, keymap_count)
  if prev != id {
    self.pending_events.push(FocusChanged(id~, focused=true))
  }
  true
}

///|
/// Advance focus forward (`FocusNext`) or backward (`FocusPrev`) within `focus_scope`.
pub fn[D : ToolkitDriver] ElementDeliveryRouter::move_focus(
  self : ElementDeliveryRouter,
  dir : FocusMoveDir,
  focus_scope~ : Int32 = 0,
  wrap~ : Bool = true,
  keymap_count~ : Int32 = 0,
  driver : D,
) -> Int32 {
  let stops = self.tab_stops(scope_root=focus_scope)
  if stops.is_empty() {
    return 0
  }
  let mut cur_idx : Int32? = None
  for i, sid in stops {
    if sid == self.focused_id {
      cur_idx = Some(i)
      break
    }
  }
  let target = match (cur_idx, dir) {
    (None, FocusNext) => stops[0]
    (None, FocusPrev) => stops[stops.length() - 1]
    (Some(i), FocusNext) =>
      if i + 1 < stops.length() {
        stops[i + 1]
      } else if wrap {
        stops[0]
      } else {
        return self.focused_id
      }
    (Some(i), FocusPrev) =>
      if i > 0 {
        stops[i - 1]
      } else if wrap {
        stops[stops.length() - 1]
      } else {
        return self.focused_id
      }
  }
  if self.focus_node(target, visible=true, focus_scope~, keymap_count~, driver) {
    target
  } else {
    0
  }
}

///|
/// Drain pending semantic control and focus `GuestEvent`s.
pub fn ElementDeliveryRouter::take_events(
  self : ElementDeliveryRouter,
) -> Array[GuestEvent] {
  let out = self.pending_events
  self.pending_events = []
  out
}
