///|
/// Table columns controller: Left/Center/Right pinned zones, drag width
/// flex-grow distribution, sort cycling, and in-zone column reorder.

///|
#derive(Eq, Debug)
pub(all) enum ColumnPin {
  Left
  Center
  Right
}

///|
fn pin_zone(pin : ColumnPin) -> Int32 {
  match pin {
    Left => 0
    Center => 1
    Right => 2
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SortDir {
  Asc
  Desc
}

///|
#derive(Eq, Debug)
pub(all) struct ColumnSpec {
  key : String
  label : String
  width : Double
  min_width : Double
  max_width : Double
  pin : ColumnPin
  grow : Double
  sortable : Bool
  resizable : Bool
}

///|
pub fn ColumnSpec::new(
  key : String,
  label : String,
  width~ : Double = 140.0,
  min_width~ : Double = 48.0,
  max_width~ : Double = 1200.0,
  pin~ : ColumnPin = Center,
  grow~ : Double = 0.0,
  sortable~ : Bool = true,
  resizable~ : Bool = true,
) -> ColumnSpec {
  { key, label, width, min_width, max_width, pin, grow, sortable, resizable, }
}

///|
fn clamp_col_width(spec : ColumnSpec, w : Double) -> Double {
  let lo = spec.min_width.max(16.0)
  let hi = spec.max_width.max(lo)
  w.max(lo).min(hi)
}

///|
pub struct TableColumns {
  specs : Array[ColumnSpec]
  priv widths : Array[Double]
  priv bases : Array[Double]
  priv settled : Array[Bool]
  priv order : Array[Int32]
  priv shown : Array[Int32]
  priv starts : Array[Double]
  priv fixed_left : Int32
  priv fixed_right : Int32
  priv mut room : Double
  mut sort_key : String?
  mut sort_dir : SortDir?
}

///|
pub fn TableColumns::new(specs : Array[ColumnSpec]) -> TableColumns {
  let n = specs.length()
  let bases : Array[Double] = []
  let widths : Array[Double] = []
  let settled : Array[Bool] = Array::make(n, false)
  let order : Array[Int32] = []
  let mut left_n = 0
  let mut right_n = 0
  for i in 0..<n {
    let w = clamp_col_width(specs[i], specs[i].width)
    bases.push(w)
    widths.push(w)
    match specs[i].pin {
      Left => left_n += 1
      Right => right_n += 1
      Center => ()
    }
  }
  for zone in 0..<3 {
    for i in 0..<n {
      if pin_zone(specs[i].pin) == zone {
        order.push(i)
      }
    }
  }
  let cols : TableColumns = {
    specs: specs.copy(),
    widths,
    bases,
    settled,
    order,
    shown: Array::make(n, 0),
    starts: Array::make(n + 1, 0.0),
    fixed_left: left_n,
    fixed_right: right_n,
    room: 0.0,
    sort_key: None,
    sort_dir: None,
  }
  cols.reindex()
  cols.rebuild(0)
  cols
}

///|
fn TableColumns::reindex(self : TableColumns) -> Unit {
  for disp in 0..<self.order.length() {
    self.shown[self.order[disp]] = disp
  }
}

///|
fn TableColumns::rebuild(self : TableColumns, from : Int32) -> Unit {
  let mut x = if from <= 0 { 0.0 } else { self.starts[from] }
  for disp in from..<self.order.length() {
    self.starts[disp] = x
    x += self.widths[self.order[disp]]
  }
  self.starts[self.order.length()] = x
}

///|
fn TableColumns::apply_grow(self : TableColumns) -> Unit {
  let n = self.specs.length()
  let mut base_sum = 0.0
  let mut grow_sum = 0.0
  for i in 0..<n {
    self.widths[i] = self.bases[i]
    base_sum += self.bases[i]
    if !self.settled[i] && self.specs[i].grow > 0.0 {
      grow_sum += self.specs[i].grow
    }
  }
  let free = (self.room - base_sum).max(0.0)
  if free > 0.0 && grow_sum > 0.0 {
    for i in 0..<n {
      if !self.settled[i] && self.specs[i].grow > 0.0 {
        let extra = free * (self.specs[i].grow / grow_sum)
        self.widths[i] = clamp_col_width(self.specs[i], self.bases[i] + extra)
      }
    }
  }
}

///|
pub fn TableColumns::len(self : TableColumns) -> Int32 {
  self.order.length()
}

///|
pub fn TableColumns::fixed_left_len(self : TableColumns) -> Int32 {
  self.fixed_left
}

///|
pub fn TableColumns::fixed_right_len(self : TableColumns) -> Int32 {
  self.fixed_right
}

///|
pub fn TableColumns::center_start_disp(self : TableColumns) -> Int32 {
  self.fixed_left
}

///|
pub fn TableColumns::center_end_disp(self : TableColumns) -> Int32 {
  self.order.length() - self.fixed_right
}

///|
pub fn TableColumns::display_order(self : TableColumns) -> Array[Int32] {
  self.order.copy()
}

///|
pub fn TableColumns::def_at(self : TableColumns, disp : Int32) -> Int32 {
  self.order[disp]
}

///|
pub fn TableColumns::display_of(self : TableColumns, def : Int32) -> Int32? {
  if def >= 0 && def < self.shown.length() {
    Some(self.shown[def])
  } else {
    None
  }
}

///|
pub fn TableColumns::width_of(self : TableColumns, def : Int32) -> Double {
  self.widths[def]
}

///|
pub fn TableColumns::start_of_disp(self : TableColumns, disp : Int32) -> Double {
  self.starts[disp]
}

///|
pub fn TableColumns::total_width(self : TableColumns) -> Double {
  self.starts[self.order.length()]
}

///|
pub fn TableColumns::left_zone_width(self : TableColumns) -> Double {
  self.starts[self.fixed_left]
}

///|
pub fn TableColumns::right_zone_width(self : TableColumns) -> Double {
  self.total_width() - self.starts[self.center_end_disp()]
}

///|
pub fn TableColumns::set_room(self : TableColumns, room : Double) -> Unit {
  self.room = room.max(0.0)
  self.apply_grow()
  self.rebuild(0)
}

///|
pub fn TableColumns::drag_width(
  self : TableColumns,
  def : Int32,
  next_width : Double,
) -> Double {
  if def < 0 || def >= self.specs.length() || !self.specs[def].resizable {
    return if def >= 0 && def < self.widths.length() {
      self.widths[def]
    } else {
      0.0
    }
  }
  let clamped = clamp_col_width(self.specs[def], next_width)
  self.bases[def] = clamped
  self.settled[def] = true
  self.apply_grow()
  self.rebuild(0)
  self.widths[def]
}

///|
/// Reorder `from_def` to the display slot of `to_def` if both belong to the
/// same pin zone (`Left`, `Center`, or `Right`). Returns `true` if moved.
pub fn TableColumns::reorder_in_zone(
  self : TableColumns,
  from_def : Int32,
  to_def : Int32,
) -> Bool {
  if from_def < 0 ||
    from_def >= self.specs.length() ||
    to_def < 0 ||
    to_def >= self.specs.length() ||
    from_def == to_def {
    return false
  }
  if self.specs[from_def].pin != self.specs[to_def].pin {
    return false
  }
  let from_disp = self.shown[from_def]
  let to_disp = self.shown[to_def]
  let removed = self.order.remove(from_disp)
  self.order.insert(to_disp, removed)
  self.reindex()
  self.rebuild(0)
  true
}

///|
pub fn TableColumns::toggle_sort(
  self : TableColumns,
  key : String,
) -> (String?, SortDir?) {
  let mut sortable = false
  for sp in self.specs {
    if sp.key == key && sp.sortable {
      sortable = true
      break
    }
  }
  if !sortable {
    return (self.sort_key, self.sort_dir)
  }
  match (self.sort_key, self.sort_dir) {
    (Some(cur), Some(Asc)) if cur == key => self.sort_dir = Some(Desc)
    (Some(cur), Some(Desc)) if cur == key => {
      self.sort_key = None
      self.sort_dir = None
    }
    _ => {
      self.sort_key = Some(key)
      self.sort_dir = Some(Asc)
    }
  }
  (self.sort_key, self.sort_dir)
}

///|
pub fn TableColumns::column_at_x(
  self : TableColumns,
  x : Double,
  scroll_x~ : Double = 0.0,
  viewport_w~ : Double = 0.0,
) -> Int32? {
  let left_w = self.left_zone_width()
  if x >= 0.0 && x < left_w {
    for d in 0..<self.fixed_left {
      if x >= self.starts[d] && x < self.starts[d + 1] {
        return Some(self.order[d])
      }
    }
  }
  let right_w = self.right_zone_width()
  let end_start = self.center_end_disp()
  if viewport_w > 0.0 && right_w > 0.0 && x >= viewport_w - right_w {
    let rel = x - (viewport_w - right_w) + self.starts[end_start]
    for d in end_start..<self.order.length() {
      if rel >= self.starts[d] && rel < self.starts[d + 1] {
        return Some(self.order[d])
      }
    }
  }
  let content_x = x + scroll_x
  for d in self.fixed_left..<end_start {
    if content_x >= self.starts[d] && content_x < self.starts[d + 1] {
      return Some(self.order[d])
    }
  }
  None
}
