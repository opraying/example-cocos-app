///|
/// Headless Combobox / TokenField controller with IME composing lock and
/// fuzzy scoring (`fuzzy_score`).

///|
/// Case-insensitive subsequence fuzzy scorer returning `Some(score)` on match
/// (higher is better) or `None` when `query` is not a subsequence of `text`.
pub fn fuzzy_score(query : String, text : String) -> Int32? {
  let q = query.trim().to_owned().to_lower()
  if q == "" {
    return Some(0)
  }
  let t = text.to_lower()
  if t == q {
    return Some(1000)
  }
  if t.has_prefix(q) {
    return Some(800 - t.length())
  }
  let q_chars = q.to_array()
  let t_chars = t.to_array()
  let mut qi = 0
  let mut score = 100
  let mut prev_match = -2
  for ti in 0..<t_chars.length() {
    if qi >= q_chars.length() {
      break
    }
    if t_chars[ti] == q_chars[qi] {
      if ti == 0 ||
        t_chars[ti - 1] == ' ' ||
        t_chars[ti - 1] == '-' ||
        t_chars[ti - 1] == '_' ||
        t_chars[ti - 1] == '.' ||
        t_chars[ti - 1] == '/' {
        score += 20
      }
      if ti == prev_match + 1 {
        score += 15
      }
      prev_match = ti
      qi += 1
    } else {
      score -= 1
    }
  }
  if qi == q_chars.length() {
    Some(score.max(1))
  } else {
    None
  }
}

///|
pub struct ComboboxState {
  options : Array[SelectOption]
  mut query : String
  mut committed_query : String
  mut composing : Bool
  mut selected : Array[String]
  multiple : Bool
  mut open : Bool
  mut highlighted : Int32
}

///|
pub fn ComboboxState::new(
  options : Array[SelectOption],
  selected~ : Array[String] = [],
  multiple~ : Bool = false,
  query~ : String = "",
) -> ComboboxState {
  let st : ComboboxState = {
    options: options.copy(),
    query,
    committed_query: query,
    composing: false,
    selected: selected.copy(),
    multiple,
    open: false,
    highlighted: -1,
  }
  st.highlighted = st.first_enabled_filtered()
  st
}

///|
fn ComboboxState::first_enabled_filtered(self : ComboboxState) -> Int32 {
  let filtered = self.filtered_options()
  for i in 0..<filtered.length() {
    if !filtered[i].0.disabled {
      return i
    }
  }
  -1
}

///|
fn ComboboxState::normalize_highlight(self : ComboboxState) -> Unit {
  let filtered = self.filtered_options()
  if self.highlighted >= 0 &&
    self.highlighted < filtered.length() &&
    !filtered[self.highlighted].0.disabled {
    return
  }
  self.highlighted = self.first_enabled_filtered()
}

///|
pub fn ComboboxState::set_open(self : ComboboxState, open : Bool) -> Unit {
  self.open = open
  if open {
    self.normalize_highlight()
  }
}

///|
pub fn ComboboxState::composition_start(self : ComboboxState) -> Unit {
  self.composing = true
}

///|
pub fn ComboboxState::composition_end(
  self : ComboboxState,
  final_query : String,
) -> Unit {
  self.composing = false
  self.query = final_query
  self.committed_query = final_query
  self.open = true
  self.highlighted = self.first_enabled_filtered()
}

///|
/// Update query while respecting the IME composing lock: during composition,
/// `query` buffers raw text without mutating `committed_query` filter state.
pub fn ComboboxState::set_query(self : ComboboxState, next : String) -> Unit {
  self.query = next
  if !self.composing {
    self.committed_query = next
    self.open = true
    self.highlighted = self.first_enabled_filtered()
  }
}

///|
pub fn ComboboxState::filtered_options(
  self : ComboboxState,
) -> Array[(SelectOption, Int32)] {
  let q = self.committed_query.trim().to_owned()
  let scored : Array[(SelectOption, Int32)] = []
  for opt in self.options {
    match fuzzy_score(q, opt.label) {
      Some(s) => scored.push((opt, s))
      None =>
        match fuzzy_score(q, opt.value) {
          Some(s) => scored.push((opt, s / 2))
          None => ()
        }
    }
  }
  if q != "" {
    scored.sort_by(fn(a, b) { b.1.compare(a.1) })
  }
  scored
}

///|
pub fn ComboboxState::move_highlight(
  self : ComboboxState,
  delta : Int32,
) -> Int32 {
  let filtered = self.filtered_options()
  let n = filtered.length()
  if n == 0 {
    self.highlighted = -1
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
    if !filtered[cur].0.disabled {
      self.highlighted = cur
      return cur
    }
  }
  self.highlighted = -1
  -1
}

///|
pub fn ComboboxState::toggle_value(
  self : ComboboxState,
  value : String,
) -> Bool {
  for opt in self.options {
    if opt.value == value && opt.disabled {
      return false
    }
  }
  if self.multiple {
    if self.selected.contains(value) {
      self.selected.retain(fn(v) { v != value })
    } else {
      self.selected.push(value)
    }
  } else {
    self.selected = [value]
    for opt in self.options {
      if opt.value == value {
        self.query = opt.label
        self.committed_query = opt.label
        break
      }
    }
    self.open = false
  }
  true
}

///|
pub fn ComboboxState::commit_highlighted(self : ComboboxState) -> String? {
  if self.composing {
    return None
  }
  let filtered = self.filtered_options()
  if self.highlighted >= 0 && self.highlighted < filtered.length() {
    let opt = filtered[self.highlighted].0
    if !opt.disabled && self.toggle_value(opt.value) {
      return Some(opt.value)
    }
  }
  None
}

///|
pub fn ComboboxState::remove_last_token(self : ComboboxState) -> String? {
  if self.selected.length() == 0 {
    return None
  }
  self.selected.pop()
}
