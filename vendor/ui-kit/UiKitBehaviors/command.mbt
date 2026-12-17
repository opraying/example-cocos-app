///|
/// Headless Command Palette state with fuzzy ranking, recency boost, and
/// keyboard selection.

///|
#derive(Eq, Debug)
pub(all) struct CommandItem {
  id : String
  title : String
  subtitle : String
  group : String
  shortcut : String
  disabled : Bool
  keywords : Array[String]
}

///|
pub fn CommandItem::new(
  id : String,
  title : String,
  subtitle~ : String = "",
  group~ : String = "",
  shortcut~ : String = "",
  disabled~ : Bool = false,
  keywords~ : Array[String] = [],
) -> CommandItem {
  { id, title, subtitle, group, shortcut, disabled, keywords, }
}

///|
#derive(Eq, Debug)
pub(all) struct ScoredCommand {
  item : CommandItem
  score : Int32
}

///|
pub struct CommandPaletteState {
  items : Array[CommandItem]
  mut query : String
  mut open : Bool
  mut highlighted : Int32
  recent_ids : Array[String]
}

///|
fn first_enabled_command(list : Array[ScoredCommand]) -> Int32 {
  for i, sc in list {
    if !sc.item.disabled {
      return i
    }
  }
  -1
}

///|
pub fn CommandPaletteState::new(
  items : Array[CommandItem],
  open~ : Bool = false,
) -> CommandPaletteState {
  let state : CommandPaletteState = {
    items: items.copy(),
    query: "",
    open,
    highlighted: -1,
    recent_ids: [],
  }
  state.highlighted = first_enabled_command(state.filter_commands())
  state
}

///|
pub fn CommandPaletteState::set_query(
  self : CommandPaletteState,
  query : String,
) -> Unit {
  self.query = query
  self.highlighted = first_enabled_command(self.filter_commands())
}

///|
pub fn CommandPaletteState::filter_commands(
  self : CommandPaletteState,
) -> Array[ScoredCommand] {
  let q = self.query.trim().to_owned()
  let out : Array[ScoredCommand] = []
  for item in self.items {
    let mut best : Int32? = fuzzy_score(q, item.title)
    if best is None && item.subtitle != "" {
      best = fuzzy_score(q, item.subtitle).map(fn(s) { s / 2 })
    }
    if best is None {
      for kw in item.keywords {
        match fuzzy_score(q, kw) {
          Some(s) => {
            best = Some(s / 2)
            break
          }
          None => ()
        }
      }
    }
    match best {
      Some(base_score) => {
        let boost = if self.recent_ids.contains(item.id) { 50 } else { 0 }
        out.push({ item, score: base_score + boost, })
      }
      None => ()
    }
  }
  if q != "" {
    out.sort_by(fn(a, b) { b.score.compare(a.score) })
  }
  out
}

///|
pub fn CommandPaletteState::move_highlight(
  self : CommandPaletteState,
  delta : Int32,
) -> Int32 {
  let list = self.filter_commands()
  let n = list.length()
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
    if !list[cur].item.disabled {
      self.highlighted = cur
      return cur
    }
  }
  self.highlighted = -1
  -1
}

///|
pub fn CommandPaletteState::record_recent(
  self : CommandPaletteState,
  id : String,
) -> Unit {
  self.recent_ids.retain(fn(x) { x != id })
  self.recent_ids.insert(0, id)
  if self.recent_ids.length() > 16 {
    ignore(self.recent_ids.pop())
  }
}

///|
pub fn CommandPaletteState::execute_highlighted(
  self : CommandPaletteState,
) -> CommandItem? {
  let list = self.filter_commands()
  if self.highlighted >= 0 && self.highlighted < list.length() {
    let it = list[self.highlighted].item
    if !it.disabled {
      self.record_recent(it.id)
      self.open = false
      return Some(it)
    }
  }
  None
}
