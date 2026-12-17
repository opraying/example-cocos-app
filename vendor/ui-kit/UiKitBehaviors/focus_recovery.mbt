///|
/// Deterministic focus fallback & restoration stack (`FocusRecovery`) handling
/// nested modal/popover scope unmounts (including out-of-order parent unmounts)
/// and list/collection active item removals.

///|
const FOCUS_HISTORY_LIMIT : Int32 = 16

///|
#derive(Eq, Hash, Debug)
pub(all) struct FocusItem {
  id : String
  focusable : Bool
}

///|
pub fn FocusItem::new(id : String, focusable~ : Bool = true) -> FocusItem {
  { id, focusable, }
}

///|
#derive(Eq, Hash, Debug)
pub(all) struct FocusScope {
  scope_id : String
  restore_to : String?
  fallback : String?
}

///|
#derive(Eq, Hash, Debug)
pub(all) struct FocusRecovery {
  active_id : String?
  scopes : Array[FocusScope]
  history : Array[String]
  last_list : Array[String]
  last_list_index : Int32?
  root_fallback : String?
}

///|
pub fn FocusRecovery::new(
  initial_focus? : String,
  root_fallback? : String,
) -> FocusRecovery {
  let history : Array[String] = match initial_focus {
    Some(id) => [id]
    None => []
  }
  {
    active_id: initial_focus,
    scopes: [],
    history,
    last_list: [],
    last_list_index: None,
    root_fallback,
  }
}

///|
pub fn FocusRecovery::active_id(self : FocusRecovery) -> String? {
  self.active_id
}

///|
pub fn FocusRecovery::scopes(self : FocusRecovery) -> Array[FocusScope] {
  self.scopes.copy()
}

///|
pub fn FocusRecovery::history(self : FocusRecovery) -> Array[String] {
  self.history.copy()
}

///|
fn is_id_focusable(available : Array[FocusItem], id : String) -> Bool {
  for item in available {
    if item.id == id && item.focusable {
      return true
    }
  }
  false
}

///|
fn find_string_index(items : Array[String], target : String) -> Int32? {
  for i in 0..<items.length() {
    if items[i] == target {
      return Some(i)
    }
  }
  None
}

///|
fn find_focus_item_index(items : Array[FocusItem], target : String) -> Int32? {
  for i in 0..<items.length() {
    if items[i].id == target {
      return Some(i)
    }
  }
  None
}

///|
fn push_bounded_history(history : Array[String], id : String) -> Array[String] {
  let out : Array[String] = []
  for h in history {
    if h != id {
      out.push(h)
    }
  }
  out.push(id)
  while out.length() > FOCUS_HISTORY_LIMIT {
    ignore(out.remove(0))
  }
  out
}

///|
/// Record focus moving to `id` (optionally within an ordered `list_ids`
/// collection so subsequent removal of `id` recovers to the next/previous
/// focusable sibling).
pub fn FocusRecovery::focus(
  self : FocusRecovery,
  id : String,
  list_ids~ : Array[String] = [],
) -> FocusRecovery {
  let next_history = push_bounded_history(self.history, id)
  let (next_list, next_idx) = if list_ids.length() > 0 {
    match find_string_index(list_ids, id) {
      Some(idx) => (list_ids.copy(), Some(idx))
      None => ([], None)
    }
  } else {
    ([], None)
  }
  {
    ..self,
    active_id: Some(id),
    history: next_history,
    last_list: next_list,
    last_list_index: next_idx,
  }
}

///|
/// Push a restoration scope (`scope_id`) capturing the current `active_id`
/// as `restore_to`. If `scope_id` is already open, preserves its existing
/// outer `restore_to` link while updating `fallback` / `initial_focus`.
pub fn FocusRecovery::push_scope(
  self : FocusRecovery,
  scope_id : String,
  initial_focus? : String,
  fallback? : String,
) -> FocusRecovery {
  let next_scopes = self.scopes.copy()
  let mut found = false
  for i in 0..<next_scopes.length() {
    if next_scopes[i].scope_id == scope_id {
      let existing = next_scopes[i]
      next_scopes[i] = {
        scope_id,
        restore_to: existing.restore_to,
        fallback: match fallback {
          Some(f) => Some(f)
          None => existing.fallback
        },
      }
      found = true
      break
    }
  }
  if !found {
    next_scopes.push({ scope_id, restore_to: self.active_id, fallback, })
  }
  let base : FocusRecovery = { ..self, scopes: next_scopes, }
  match initial_focus {
    Some(fid) => base.focus(fid)
    None => base
  }
}

///|
fn pick_from_list_snapshot(
  last_list : Array[String],
  old_idx : Int32,
  available : Array[FocusItem],
) -> String? {
  let n = last_list.length()
  if n == 0 {
    return None
  }
  let start_fwd = if old_idx + 1 < 0 { 0 } else { old_idx + 1 }
  for i = start_fwd; i < n; i = i + 1 {
    if is_id_focusable(available, last_list[i]) {
      return Some(last_list[i])
    }
  }
  let start_bwd = if old_idx - 1 >= n { n - 1 } else { old_idx - 1 }
  for i = start_bwd; i >= 0; i = i - 1 {
    if is_id_focusable(available, last_list[i]) {
      return Some(last_list[i])
    }
  }
  None
}

///|
fn pick_from_updated_list(
  new_items : Array[FocusItem],
  old_idx : Int32,
  available : Array[FocusItem],
) -> String? {
  let n = new_items.length()
  if n == 0 {
    return None
  }
  let start_fwd = if old_idx < 0 { 0 } else { old_idx }
  for i = start_fwd; i < n; i = i + 1 {
    let it = new_items[i]
    if it.focusable && is_id_focusable(available, it.id) {
      return Some(it.id)
    }
  }
  let start_bwd = if old_idx - 1 >= n { n - 1 } else { old_idx - 1 }
  for i = start_bwd; i >= 0; i = i - 1 {
    let it = new_items[i]
    if it.focusable && is_id_focusable(available, it.id) {
      return Some(it.id)
    }
  }
  None
}

///|
fn resolve_recovery(
  scopes : Array[FocusScope],
  history : Array[String],
  last_list : Array[String],
  last_list_index : Int32?,
  root_fallback : String?,
  available : Array[FocusItem],
  explicit_new_list : Array[FocusItem]?,
  popped_scope : FocusScope?,
) -> String? {
  match popped_scope {
    Some(ps) => {
      match ps.restore_to {
        Some(rt) if is_id_focusable(available, rt) => return Some(rt)
        _ => ()
      }
      match ps.fallback {
        Some(fb) if is_id_focusable(available, fb) => return Some(fb)
        _ => ()
      }
    }
    None => ()
  }
  match (explicit_new_list, last_list_index) {
    (Some(new_items), Some(old_idx)) =>
      match pick_from_updated_list(new_items, old_idx, available) {
        Some(id) => return Some(id)
        None => ()
      }
    (None, Some(old_idx)) =>
      match pick_from_list_snapshot(last_list, old_idx, available) {
        Some(id) => return Some(id)
        None => ()
      }
    _ => ()
  }
  for i = scopes.length() - 1; i >= 0; i = i - 1 {
    let sc = scopes[i]
    match sc.restore_to {
      Some(rt) if is_id_focusable(available, rt) => return Some(rt)
      _ => ()
    }
    match sc.fallback {
      Some(fb) if is_id_focusable(available, fb) => return Some(fb)
      _ => ()
    }
  }
  for i = history.length() - 1; i >= 0; i = i - 1 {
    if is_id_focusable(available, history[i]) {
      return Some(history[i])
    }
  }
  match root_fallback {
    Some(rf) if is_id_focusable(available, rf) => Some(rf)
    _ => None
  }
}

///|
fn FocusRecovery::apply_recovered(
  self : FocusRecovery,
  recovered : String?,
  new_items : Array[FocusItem]?,
) -> (FocusRecovery, String?) {
  match recovered {
    Some(id) => {
      let next_history = push_bounded_history(self.history, id)
      let (next_list, next_idx) = match new_items {
        Some(items) =>
          match find_focus_item_index(items, id) {
            Some(idx) => (items.map(fn(it) { it.id }), Some(idx))
            None => ([], None)
          }
        None =>
          match find_string_index(self.last_list, id) {
            Some(idx) => (self.last_list.copy(), Some(idx))
            None => ([], None)
          }
      }
      (
        {
          ..self,
          active_id: Some(id),
          history: next_history,
          last_list: next_list,
          last_list_index: next_idx,
        },
        Some(id),
      )
    }
    None =>
      ({ ..self, active_id: None, last_list: [], last_list_index: None, }, None)
  }
}

///|
/// Pop `scope_id` from the restoration stack and deterministically restore
/// focus against `available`. Handles both normal LIFO close and out-of-order
/// ancestor scope unmount without losing the restoration chain.
pub fn FocusRecovery::pop_scope(
  self : FocusRecovery,
  scope_id : String,
  available : Array[FocusItem],
) -> (FocusRecovery, String?) {
  let mut found_idx : Int32? = None
  for i in 0..<self.scopes.length() {
    if self.scopes[i].scope_id == scope_id {
      found_idx = Some(i)
      break
    }
  }
  let idx = match found_idx {
    Some(i) => i
    None => return self.reconcile(available)
  }
  let was_top = idx == self.scopes.length() - 1
  let next_scopes = self.scopes.copy()
  let popped = next_scopes.remove(idx)
  // If an inner/parent scope closed while a child scope remains open,
  // splice the popped scope's restoration target onto the child scope when
  // the child's own `restore_to` is no longer focusable.
  if idx < next_scopes.length() {
    let child = next_scopes[idx]
    let child_rt_valid = match child.restore_to {
      Some(rt) => is_id_focusable(available, rt)
      None => false
    }
    if !child_rt_valid {
      let inherited_rt = match popped.restore_to {
        Some(rt) if is_id_focusable(available, rt) => Some(rt)
        _ => popped.fallback
      }
      next_scopes[idx] = { ..child, restore_to: inherited_rt, }
    }
  }
  let updated : FocusRecovery = { ..self, scopes: next_scopes, }
  if !was_top {
    match updated.active_id {
      Some(cur) if is_id_focusable(available, cur) =>
        return (updated, Some(cur))
      _ => ()
    }
  }
  let recovered = resolve_recovery(
    updated.scopes,
    updated.history,
    updated.last_list,
    updated.last_list_index,
    updated.root_fallback,
    available,
    None,
    Some(popped),
  )
  updated.apply_recovered(recovered, None)
}

///|
/// Reconcile focus after DOM/tree updates (`available` is the currently mounted
/// focusable set). Keeps `active_id` untouched when still focusable; otherwise
/// recovers deterministically through list neighbors, scopes, history, and
/// `root_fallback`.
pub fn FocusRecovery::reconcile(
  self : FocusRecovery,
  available : Array[FocusItem],
) -> (FocusRecovery, String?) {
  match self.active_id {
    Some(cur) if is_id_focusable(available, cur) => return (self, Some(cur))
    _ => ()
  }
  let recovered = resolve_recovery(
    self.scopes,
    self.history,
    self.last_list,
    self.last_list_index,
    self.root_fallback,
    available,
    None,
    None,
  )
  self.apply_recovered(recovered, None)
}

///|
/// Reconcile focus after an ordered list/menu/tab collection updates (`new_items`).
/// When the focused item is removed or disabled, deterministically selects the
/// next focusable item at or after its prior index, or the nearest preceding
/// focusable item before falling back to scopes/history/`root_fallback`.
pub fn FocusRecovery::reconcile_list(
  self : FocusRecovery,
  new_items : Array[FocusItem],
  available? : Array[FocusItem],
) -> (FocusRecovery, String?) {
  let avail = match available {
    Some(a) => a
    None => new_items
  }
  match self.active_id {
    Some(cur) if is_id_focusable(avail, cur) => {
      let next_ids = new_items.map(fn(it) { it.id })
      let next_idx = find_string_index(next_ids, cur)
      let next_state : FocusRecovery = match next_idx {
        Some(i) => { ..self, last_list: next_ids, last_list_index: Some(i), }
        None => self
      }
      return (next_state, Some(cur))
    }
    _ => ()
  }
  let recovered = resolve_recovery(
    self.scopes,
    self.history,
    self.last_list,
    self.last_list_index,
    self.root_fallback,
    avail,
    Some(new_items),
    None,
  )
  self.apply_recovered(recovered, Some(new_items))
}

///|
/// Verify structural and focus-liveness invariants against `available`:
/// - `active_id` is never dangling or non-focusable
/// - `scopes` contains unique `scope_id`s
/// - `history` contains unique entries within `FOCUS_HISTORY_LIMIT`
/// - `active_id` is never `None` when a valid fallback candidate is focusable
pub fn FocusRecovery::invariants_ok(
  self : FocusRecovery,
  available : Array[FocusItem],
) -> String? {
  match self.active_id {
    Some(id) =>
      if !is_id_focusable(available, id) {
        return Some("dangling or non-focusable active_id: " + id)
      }
    None => {
      let fallback = resolve_recovery(
        self.scopes,
        self.history,
        self.last_list,
        self.last_list_index,
        self.root_fallback,
        available,
        None,
        None,
      )
      match fallback {
        Some(cand) =>
          return Some("stranded focus with live fallback available: " + cand)
        None => ()
      }
    }
  }
  let seen_scopes : Map[String, Bool] = Map([])
  for sc in self.scopes {
    if seen_scopes.contains(sc.scope_id) {
      return Some("duplicate scope_id: " + sc.scope_id)
    }
    seen_scopes[sc.scope_id] = true
  }
  if self.history.length() > FOCUS_HISTORY_LIMIT {
    return Some("history exceeds FOCUS_HISTORY_LIMIT")
  }
  let seen_hist : Map[String, Bool] = Map([])
  for h in self.history {
    if seen_hist.contains(h) {
      return Some("duplicate history id: " + h)
    }
    seen_hist[h] = true
  }
  None
}
