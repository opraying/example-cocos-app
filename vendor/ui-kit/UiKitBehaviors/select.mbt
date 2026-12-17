///|
/// Headless single/multi Select controller with highlight movement, disabled
/// skipping, and typeahead prefix matching.

///|
#derive(Eq, Debug)
pub(all) struct SelectOption {
  value : String
  label : String
  group : String
  disabled : Bool
}

///|
pub fn SelectOption::new(
  value : String,
  label : String,
  group~ : String = "",
  disabled~ : Bool = false,
) -> SelectOption {
  { value, label, group, disabled, }
}

///|
pub struct SelectState {
  options : Array[SelectOption]
  mut selected : Array[String]
  multiple : Bool
  mut open : Bool
  mut highlighted : Int32
  mut typeahead : String
  mut last_type_ms : Double
}

///|
pub fn SelectState::new(
  options : Array[SelectOption],
  selected~ : Array[String] = [],
  multiple~ : Bool = false,
) -> SelectState {
  let st : SelectState = {
    options: options.copy(),
    selected: selected.copy(),
    multiple,
    open: false,
    highlighted: -1,
    typeahead: "",
    last_type_ms: -10000.0,
  }
  st.highlighted = st.first_enabled()
  st
}

///|
pub fn SelectState::first_enabled(self : SelectState) -> Int32 {
  for i in 0..<self.options.length() {
    if !self.options[i].disabled {
      return i
    }
  }
  -1
}

///|
pub fn SelectState::last_enabled(self : SelectState) -> Int32 {
  let n = self.options.length()
  for rev in 0..<n {
    let i = n - 1 - rev
    if !self.options[i].disabled {
      return i
    }
  }
  -1
}

///|
pub fn SelectState::open_menu(self : SelectState) -> Unit {
  self.open = true
  for i in 0..<self.options.length() {
    if !self.options[i].disabled &&
      self.selected.contains(self.options[i].value) {
      self.highlighted = i
      return
    }
  }
  if self.highlighted < 0 || self.highlighted >= self.options.length() {
    self.highlighted = self.first_enabled()
  }
}

///|
pub fn SelectState::close_menu(self : SelectState) -> Unit {
  self.open = false
  self.typeahead = ""
}

///|
pub fn SelectState::toggle_open(self : SelectState) -> Bool {
  if self.open {
    self.close_menu()
  } else {
    self.open_menu()
  }
  self.open
}

///|
pub fn SelectState::select_value(self : SelectState, value : String) -> Bool {
  let mut found = false
  for i in 0..<self.options.length() {
    if self.options[i].value == value && !self.options[i].disabled {
      found = true
      self.highlighted = i
      break
    }
  }
  if !found {
    return false
  }
  if self.multiple {
    if self.selected.contains(value) {
      self.selected.retain(fn(v) { v != value })
    } else {
      self.selected.push(value)
    }
  } else {
    self.selected = [value]
    self.open = false
  }
  true
}

///|
pub fn SelectState::select_highlighted(self : SelectState) -> Bool {
  if self.highlighted >= 0 && self.highlighted < self.options.length() {
    self.select_value(self.options[self.highlighted].value)
  } else {
    false
  }
}

///|
pub fn SelectState::move_highlight(self : SelectState, delta : Int32) -> Int32 {
  let n = self.options.length()
  if n == 0 {
    return -1
  }
  let step = if delta >= 0 { 1 } else { -1 }
  let mut cur = if self.highlighted < 0 || self.highlighted >= n {
    if step > 0 {
      -1
    } else {
      n
    }
  } else {
    self.highlighted
  }
  for _ in 0..<n {
    cur = ((cur + step) % n + n) % n
    if !self.options[cur].disabled {
      self.highlighted = cur
      return cur
    }
  }
  self.highlighted
}

///|
pub fn SelectState::handle_typeahead(
  self : SelectState,
  ch : String,
  now_ms : Double,
  timeout_ms~ : Double = 700.0,
) -> Int32 {
  if ch == "" {
    return self.highlighted
  }
  if now_ms - self.last_type_ms > timeout_ms {
    self.typeahead = ch.to_lower()
  } else {
    self.typeahead = self.typeahead + ch.to_lower()
  }
  self.last_type_ms = now_ms
  let n = self.options.length()
  if n == 0 {
    return -1
  }
  let start = if self.highlighted >= 0 { (self.highlighted + 1) % n } else { 0 }
  for k in 0..<n {
    let idx = (start + k) % n
    if !self.options[idx].disabled &&
      self.options[idx].label.to_lower().has_prefix(self.typeahead) {
      self.highlighted = idx
      return idx
    }
  }
  self.highlighted
}

///|
pub fn SelectState::selected_labels(self : SelectState) -> Array[String] {
  let out : Array[String] = []
  for opt in self.options {
    if self.selected.contains(opt.value) {
      out.push(opt.label)
    }
  }
  out
}
