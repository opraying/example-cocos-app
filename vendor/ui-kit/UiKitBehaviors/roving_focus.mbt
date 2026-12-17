///|
/// Single-tab-stop roving focus controller (`Tabs`, `RadioGroup`, `ToggleGroup`, `Toolbar`)
/// with RTL arrow mirroring, Home/End jumps, wrap-around, and disabled-item skipping.

///|
#derive(Eq, Debug)
pub(all) enum RovingOrientation {
  Horizontal
  Vertical
  Both
}

///|
#derive(Eq, Debug)
pub(all) struct RovingItem {
  id : String
  disabled : Bool
}

///|
pub fn RovingItem::new(id : String, disabled~ : Bool = false) -> RovingItem {
  { id, disabled, }
}

///|
pub struct RovingFocus {
  orientation : RovingOrientation
  wrap : Bool
  home_end : Bool
  priv mut current : String?
}

///|
pub fn RovingFocus::new(
  orientation~ : RovingOrientation = Horizontal,
  wrap~ : Bool = true,
  home_end~ : Bool = true,
  initial? : String,
) -> RovingFocus {
  { orientation, wrap, home_end, current: initial, }
}

///|
pub fn RovingFocus::current(self : RovingFocus) -> String? {
  self.current
}

///|
pub fn RovingFocus::set_current(self : RovingFocus, id : String?) -> Unit {
  self.current = id
}

///|
fn find_first_enabled(items : ArrayView[RovingItem]) -> Int32? {
  for i = 0; i < items.length(); i = i + 1 {
    if !items[i].disabled {
      return Some(i)
    }
  }
  None
}

///|
fn find_last_enabled(items : ArrayView[RovingItem]) -> Int32? {
  for i = items.length() - 1; i >= 0; i = i - 1 {
    if !items[i].disabled {
      return Some(i)
    }
  }
  None
}

///|
fn find_item_index(items : ArrayView[RovingItem], id : String) -> Int32? {
  for i = 0; i < items.length(); i = i + 1 {
    if items[i].id == id {
      return Some(i)
    }
  }
  None
}

///|
/// Return the effective tab-stop id (the remembered enabled item, or the first enabled item).
pub fn RovingFocus::active_stop(
  self : RovingFocus,
  items : ArrayView[RovingItem],
) -> String? {
  match self.current {
    Some(id) =>
      match find_item_index(items, id) {
        Some(idx) if !items[idx].disabled => Some(id)
        _ => find_first_enabled(items).map(fn(i) { items[i].id })
      }
    None => find_first_enabled(items).map(fn(i) { items[i].id })
  }
}

///|
pub fn RovingFocus::is_tab_stop(
  self : RovingFocus,
  id : String,
  items : ArrayView[RovingItem],
) -> Bool {
  self.active_stop(items) == Some(id)
}

///|
fn RovingFocus::step(
  self : RovingFocus,
  items : ArrayView[RovingItem],
  delta : Int32,
) -> String? {
  let n = items.length()
  if n == 0 {
    return None
  }
  let start = match self.active_stop(items) {
    Some(id) => find_item_index(items, id).unwrap_or(0)
    None => return None
  }
  let mut idx = start
  for _step = 0; _step < n; _step = _step + 1 {
    idx = idx + delta
    if idx < 0 {
      if self.wrap {
        idx = n - 1
      } else {
        return None
      }
    } else if idx >= n {
      if self.wrap {
        idx = 0
      } else {
        return None
      }
    }
    if !items[idx].disabled {
      self.current = Some(items[idx].id)
      return self.current
    }
  }
  None
}

///|
/// Handle a navigation key (`ArrowLeft`, `ArrowRight`, `ArrowUp`, `ArrowDown`, `Home`, `End`).
/// Returns `Some(next_id)` when focus moved, or `None` when the key is unhandled.
pub fn RovingFocus::handle_key(
  self : RovingFocus,
  key : String,
  items : ArrayView[RovingItem],
  rtl~ : Bool = false,
) -> String? {
  let horiz = self.orientation == Horizontal || self.orientation == Both
  let vert = self.orientation == Vertical || self.orientation == Both
  match key {
    "ArrowRight" if horiz => self.step(items, if rtl { -1 } else { 1 })
    "ArrowLeft" if horiz => self.step(items, if rtl { 1 } else { -1 })
    "ArrowDown" if vert => self.step(items, 1)
    "ArrowUp" if vert => self.step(items, -1)
    "Home" if self.home_end =>
      match find_first_enabled(items) {
        Some(i) => {
          self.current = Some(items[i].id)
          self.current
        }
        None => None
      }
    "End" if self.home_end =>
      match find_last_enabled(items) {
        Some(i) => {
          self.current = Some(items[i].id)
          self.current
        }
        None => None
      }
    _ => None
  }
}
