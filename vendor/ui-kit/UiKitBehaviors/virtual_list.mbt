///|
/// O(log N) Fenwick-tree (Binary Indexed Tree) dynamic variable-height virtual list model.
/// Powers virtualized `List`, `Select`, `Combobox`, `DataTable`, and `TreeView` across Native and Web.

///|
pub struct VirtualListModel {
  priv mut count : Int32
  default_height : Double
  priv mut heights : Array[Double]
  priv mut bit : Array[Double]
}

///|
pub fn VirtualListModel::new(
  count : Int32,
  default_height~ : Double = 36.0,
) -> VirtualListModel {
  let n = if count < 0 { 0 } else { count }
  let dh = if default_height > 0.0 { default_height } else { 1.0 }
  let heights = Array::make(n, dh)
  let bit = Array::make(n + 1, 0.0)
  for i = 1; i <= n; i = i + 1 {
    bit[i] = bit[i] + dh
    let parent = i + (i & -i)
    if parent <= n {
      bit[parent] = bit[parent] + bit[i]
    }
  }
  { count: n, default_height: dh, heights, bit, }
}

///|
pub fn VirtualListModel::count(self : VirtualListModel) -> Int32 {
  self.count
}

///|
pub fn VirtualListModel::height_of(
  self : VirtualListModel,
  index : Int32,
) -> Double {
  if index < 0 || index >= self.count {
    self.default_height
  } else {
    self.heights[index]
  }
}

///|
fn VirtualListModel::bit_add(
  self : VirtualListModel,
  index0 : Int32,
  delta : Double,
) -> Unit {
  let mut i = index0 + 1
  while i <= self.count {
    self.bit[i] = self.bit[i] + delta
    i = i + (i & -i)
  }
}

///|
fn VirtualListModel::bit_prefix(
  self : VirtualListModel,
  count : Int32,
) -> Double {
  let mut i = if count > self.count { self.count } else { count }
  let mut sum = 0.0
  while i > 0 {
    sum = sum + self.bit[i]
    i = i - (i & -i)
  }
  sum
}

///|
/// Update the measured height of item `index` in O(log N).
pub fn VirtualListModel::set_height(
  self : VirtualListModel,
  index : Int32,
  height : Double,
) -> Unit {
  if index < 0 || index >= self.count {
    return
  }
  let h = if height > 0.0 { height } else { 0.0 }
  let delta = h - self.heights[index]
  if delta != 0.0 {
    self.heights[index] = h
    self.bit_add(index, delta)
  }
}

///|
/// Resize the list while preserving previously measured heights for existing indices.
pub fn VirtualListModel::set_count(
  self : VirtualListModel,
  next_count : Int32,
) -> Unit {
  let n = if next_count < 0 { 0 } else { next_count }
  if n == self.count {
    return
  }
  let next_heights = Array::make(n, self.default_height)
  let keep = if n < self.count { n } else { self.count }
  for i = 0; i < keep; i = i + 1 {
    next_heights[i] = self.heights[i]
  }
  let next_bit = Array::make(n + 1, 0.0)
  for i = 1; i <= n; i = i + 1 {
    next_bit[i] = next_bit[i] + next_heights[i - 1]
    let parent = i + (i & -i)
    if parent <= n {
      next_bit[parent] = next_bit[parent] + next_bit[i]
    }
  }
  self.count = n
  self.heights = next_heights
  self.bit = next_bit
}

///|
/// Return the cumulative Y offset of item `index` in O(log N).
pub fn VirtualListModel::offset_of(
  self : VirtualListModel,
  index : Int32,
) -> Double {
  if index <= 0 {
    0.0
  } else {
    self.bit_prefix(index)
  }
}

///|
pub fn VirtualListModel::total_height(self : VirtualListModel) -> Double {
  self.bit_prefix(self.count)
}

///|
/// Return the item index covering scroll offset `y` in O(log N).
pub fn VirtualListModel::index_at_offset(
  self : VirtualListModel,
  y : Double,
) -> Int32 {
  if self.count == 0 || y <= 0.0 {
    return 0
  }
  let mut idx = 0
  let mut acc = 0.0
  let mut step = 1
  while step << 1 <= self.count {
    step = step << 1
  }
  while step > 0 {
    let next = idx + step
    if next <= self.count && acc + self.bit[next] <= y {
      acc = acc + self.bit[next]
      idx = next
    }
    step = step >> 1
  }
  if idx >= self.count {
    self.count - 1
  } else {
    idx
  }
}

///|
/// Compute the inclusive-start, exclusive-end visible range `[start, end)` for
/// `(scroll_top, viewport_height)` expanded by `overscan` items on each side.
pub fn VirtualListModel::visible_range(
  self : VirtualListModel,
  scroll_top : Double,
  viewport_height : Double,
  overscan~ : Int32 = 3,
) -> (Int32, Int32) {
  if self.count == 0 || viewport_height <= 0.0 {
    return (0, 0)
  }
  let os = if overscan < 0 { 0 } else { overscan }
  let top = if scroll_top < 0.0 { 0.0 } else { scroll_top }
  let first = self.index_at_offset(top)
  let last = self.index_at_offset(top + viewport_height - 0.001)
  let start = if first - os > 0 { first - os } else { 0 }
  let end_ = if last + 1 + os < self.count { last + 1 + os } else { self.count }
  (start, end_)
}
