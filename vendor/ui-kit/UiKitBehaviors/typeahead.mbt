///|
/// Incremental prefix typeahead matcher for `Menu`, `Select`, `Listbox`, and `Tree`.
/// Supports buffered multi-character queries with inactivity timeout and repeated-letter cycling.

///|
#derive(Eq, Debug)
pub(all) struct TypeaheadItem {
  id : String
  label : String
  disabled : Bool
}

///|
pub fn TypeaheadItem::new(
  id : String,
  label : String,
  disabled~ : Bool = false,
) -> TypeaheadItem {
  { id, label, disabled, }
}

///|
pub struct TypeaheadState {
  timeout_ms : Double
  priv mut buffer : String
  priv mut last_ms : Double
}

///|
pub fn TypeaheadState::new(timeout_ms~ : Double = 500.0) -> TypeaheadState {
  { timeout_ms, buffer: "", last_ms: -1.0e9, }
}

///|
pub fn TypeaheadState::buffer(self : TypeaheadState) -> String {
  self.buffer
}

///|
pub fn TypeaheadState::reset(self : TypeaheadState) -> Unit {
  self.buffer = ""
}

///|
/// Feed a printable character `ch` at timestamp `now_ms`.
/// Returns the matched item's `id` if an enabled item matches the prefix.
pub fn TypeaheadState::push(
  self : TypeaheadState,
  ch : String,
  now_ms : Double,
  items : ArrayView[TypeaheadItem],
  current_id? : String,
) -> String? {
  let trimmed = ch.trim().to_owned()
  if trimmed.is_empty() || trimmed.length() > 1 {
    return None
  }
  let lowered = trimmed.to_lower()
  let expired = now_ms - self.last_ms > self.timeout_ms
  let same_single = !expired && self.buffer == lowered
  let query = if expired || same_single {
    lowered
  } else {
    self.buffer + lowered
  }
  self.buffer = query
  self.last_ms = now_ms

  let n = items.length()
  if n == 0 {
    return None
  }
  let mut start = 0
  if same_single || query.length() == 1 {
    match current_id {
      Some(cid) =>
        for i = 0; i < n; i = i + 1 {
          if items[i].id == cid {
            start = (i + 1) % n
            break
          }
        }
      None => ()
    }
  }
  for offset = 0; offset < n; offset = offset + 1 {
    let idx = (start + offset) % n
    let item = items[idx]
    if !item.disabled && item.label.to_lower().has_prefix(query) {
      return Some(item.id)
    }
  }
  None
}
