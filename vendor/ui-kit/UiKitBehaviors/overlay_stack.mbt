///|
/// Multi-layer overlay stack (`OverlayStack`) arbitrating ESC, outside-click,
/// top-most dismissal, parent-child cascading unmount, and modal focus/pointer
/// trapping across `Dialog`, `AlertDialog`, `Popover`, `ContextMenu`, `Sheet`,
/// and `Tooltip` layers.

///|
#derive(Eq, Hash, Debug)
pub(all) enum OverlayRole {
  Dialog
  AlertDialog
  Popover
  ContextMenu
  Sheet
  Tooltip
}

///|
#derive(Eq, Hash, Debug)
pub(all) struct OverlayEntry {
  id : String
  role : OverlayRole
  modal : Bool
  dismiss_on_escape : Bool
  dismiss_on_outside_click : Bool
  trap_focus : Bool
  parent_id : String?
}

///|
pub fn OverlayEntry::new(
  id : String,
  role~ : OverlayRole = Popover,
  modal? : Bool,
  dismiss_on_escape? : Bool,
  dismiss_on_outside_click? : Bool,
  trap_focus? : Bool,
  parent_id? : String,
) -> OverlayEntry {
  let default_modal = match role {
    Dialog | AlertDialog | Sheet => true
    Popover | ContextMenu | Tooltip => false
  }
  let default_esc = match role {
    AlertDialog => false
    _ => true
  }
  let default_outside = match role {
    AlertDialog | Tooltip => false
    _ => true
  }
  let m = modal.unwrap_or(default_modal)
  {
    id,
    role,
    modal: m,
    dismiss_on_escape: dismiss_on_escape.unwrap_or(default_esc),
    dismiss_on_outside_click: dismiss_on_outside_click.unwrap_or(
      default_outside,
    ),
    trap_focus: trap_focus.unwrap_or(m),
    parent_id,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct OverlayOutcome {
  dismissed_ids : Array[String]
  consumed : Bool
  trapped : Bool
  reason : OpenChangeReason?
}

///|
fn outcome_none() -> OverlayOutcome {
  { dismissed_ids: [], consumed: false, trapped: false, reason: None, }
}

///|
#derive(Eq, Hash, Debug)
pub(all) struct OverlayStack {
  layers : Array[OverlayEntry]
}

///|
pub fn OverlayStack::new() -> OverlayStack {
  { layers: [], }
}

///|
pub fn OverlayStack::len(self : OverlayStack) -> Int32 {
  self.layers.length()
}

///|
pub fn OverlayStack::is_empty(self : OverlayStack) -> Bool {
  self.layers.length() == 0
}

///|
pub fn OverlayStack::top(self : OverlayStack) -> OverlayEntry? {
  let n = self.layers.length()
  if n == 0 {
    None
  } else {
    Some(self.layers[n - 1])
  }
}

///|
pub fn OverlayStack::index_of(self : OverlayStack, id : String) -> Int32? {
  for i in 0..<self.layers.length() {
    if self.layers[i].id == id {
      return Some(i)
    }
  }
  None
}

///|
pub fn OverlayStack::contains(self : OverlayStack, id : String) -> Bool {
  self.index_of(id) is Some(_)
}

///|
fn OverlayStack::remove_with_descendants(
  self : OverlayStack,
  root_id : String,
) -> (OverlayStack, Array[String]) {
  let removed : Map[String, Bool] = Map([])
  removed[root_id] = true
  let next_layers : Array[OverlayEntry] = []
  let dismissed_bottom_up : Array[String] = []
  for entry in self.layers {
    let is_removed = if removed.contains(entry.id) {
      true
    } else {
      match entry.parent_id {
        Some(pid) => removed.contains(pid)
        None => false
      }
    }
    if is_removed {
      removed[entry.id] = true
      dismissed_bottom_up.push(entry.id)
    } else {
      next_layers.push(entry)
    }
  }
  // Report dismissed IDs top-to-bottom (matching unwind order).
  let dismissed : Array[String] = []
  for i = dismissed_bottom_up.length() - 1; i >= 0; i = i - 1 {
    dismissed.push(dismissed_bottom_up[i])
  }
  ({ layers: next_layers, }, dismissed)
}

///|
/// Push `entry` onto the top of the overlay stack.
/// If `entry.parent_id` refers to a closed/missing layer, the push is ignored
/// so orphan child layers never enter the stack. If `entry.id` is already open,
/// it (and any descendants) is promoted cleanly to the top without duplicates.
pub fn OverlayStack::push(
  self : OverlayStack,
  entry : OverlayEntry,
) -> OverlayStack {
  match entry.parent_id {
    Some(pid) => if pid == entry.id || !self.contains(pid) { return self }
    None => ()
  }
  let (base, _) = if self.contains(entry.id) {
    self.remove_with_descendants(entry.id)
  } else {
    ({ layers: self.layers.copy(), }, [])
  }
  match entry.parent_id {
    Some(pid) => if !base.contains(pid) { return self }
    None => ()
  }
  let next = base.layers.copy()
  next.push(entry)
  { layers: next, }
}

///|
/// Arbitrate an Escape key press against the topmost layer only.
/// A non-dismissible topmost layer blocks Escape from falling through.
pub fn OverlayStack::handle_escape(
  self : OverlayStack,
) -> (OverlayStack, OverlayOutcome) {
  match self.top() {
    None => (self, outcome_none())
    Some(top) =>
      if top.dismiss_on_escape {
        let next = self.layers.copy()
        ignore(next.pop())
        (
          { layers: next, },
          {
            dismissed_ids: [top.id],
            consumed: true,
            trapped: top.modal,
            reason: Some(Cancel),
          },
        )
      } else {
        (
          self,
          {
            dismissed_ids: [],
            consumed: top.modal,
            trapped: top.modal,
            reason: None,
          },
        )
      }
  }
}

///|
/// Arbitrate a pointer press hitting `hit_layer_id` (`None` = background
/// outside all overlays). Dismisses at most the topmost layer when clicked
/// outside `top`, and traps background/underlay clicks when a modal layer
/// blocks lower layers.
pub fn OverlayStack::handle_outside_click(
  self : OverlayStack,
  hit_layer_id : String?,
) -> (OverlayStack, OverlayOutcome) {
  match self.top() {
    None => (self, outcome_none())
    Some(top) => {
      if hit_layer_id == Some(top.id) {
        return (
          self,
          { dismissed_ids: [], consumed: true, trapped: false, reason: None, },
        )
      }
      if top.dismiss_on_outside_click {
        let next = self.layers.copy()
        ignore(next.pop())
        let reason : OpenChangeReason = if top.modal {
          BackdropPress
        } else {
          PressOutside
        }
        (
          { layers: next, },
          {
            dismissed_ids: [top.id],
            consumed: true,
            trapped: top.modal,
            reason: Some(reason),
          },
        )
      } else {
        (
          self,
          {
            dismissed_ids: [],
            consumed: top.modal,
            trapped: self.is_modal_trapped(),
            reason: None,
          },
        )
      }
    }
  }
}

///|
/// Dismiss `id` (and any child overlays linked via `parent_id`).
pub fn OverlayStack::dismiss(
  self : OverlayStack,
  id : String,
  reason~ : OpenChangeReason = Agent,
) -> (OverlayStack, OverlayOutcome) {
  if !self.contains(id) {
    return (self, outcome_none())
  }
  let (next, dismissed) = self.remove_with_descendants(id)
  (
    next,
    {
      dismissed_ids: dismissed,
      consumed: true,
      trapped: false,
      reason: Some(reason),
    },
  )
}

///|
pub fn OverlayStack::is_modal_trapped(self : OverlayStack) -> Bool {
  for entry in self.layers {
    if entry.modal {
      return true
    }
  }
  false
}

///|
/// Return the ID of the topmost layer currently trapping focus, if any.
pub fn OverlayStack::active_trap_layer(self : OverlayStack) -> String? {
  for i = self.layers.length() - 1; i >= 0; i = i - 1 {
    if self.layers[i].trap_focus {
      return Some(self.layers[i].id)
    }
  }
  None
}

///|
/// Return `true` when `target_layer_id` (`None` = background document) is not
/// made inert by a modal layer above it.
pub fn OverlayStack::can_interact(
  self : OverlayStack,
  target_layer_id : String?,
) -> Bool {
  let mut top_modal_idx : Int32? = None
  for i = self.layers.length() - 1; i >= 0; i = i - 1 {
    if self.layers[i].modal {
      top_modal_idx = Some(i)
      break
    }
  }
  match top_modal_idx {
    None => true
    Some(m_idx) =>
      match target_layer_id {
        None => false
        Some(tid) =>
          match self.index_of(tid) {
            Some(idx) => idx >= m_idx
            None => false
          }
      }
  }
}

///|
/// Verify stack structural invariants: unique layer IDs and strict ancestor
/// ordering of `parent_id` references.
pub fn OverlayStack::invariants_ok(self : OverlayStack) -> String? {
  let seen : Map[String, Int32] = Map([])
  for i in 0..<self.layers.length() {
    let entry = self.layers[i]
    if seen.contains(entry.id) {
      return Some("duplicate overlay layer id: " + entry.id)
    }
    match entry.parent_id {
      Some(pid) =>
        match seen.get(pid) {
          Some(pidx) =>
            if pidx >= i {
              return Some("parent layer must appear below child: " + pid)
            }
          None => return Some("dangling parent_id: " + pid)
        }
      None => ()
    }
    seen[entry.id] = i
  }
  None
}
