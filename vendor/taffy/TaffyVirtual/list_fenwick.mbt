/// - **Overlay**: c-procedural — O(log N) Fenwick (Binary Indexed) tree for variable-height virtualized list prefix sums and offset lookup.

///|
/// 1-indexed Binary Indexed Tree (Fenwick tree) over variable row extents
/// supporting O(log N) prefix sums, point updates, and lower-bound offset search.
#derive(Eq, Debug)
pub(all) struct Fenwick {
  /// 1-indexed BIT storage; `tree.length() == len + 1`.
  tree : Array[Double]
  /// Current element count.
  len : Int32
}

///|
/// Format `Fenwick` using its debug representation.
pub impl Show for Fenwick with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Create an empty Fenwick tree with zero elements.
pub fn Fenwick::empty() -> Fenwick {
  { tree: [0.0], len: 0, }
}

///|
/// Build a Fenwick tree from initial row extents in O(N).
pub fn Fenwick::from_sizes(sizes : ArrayView[Double]) -> Fenwick {
  let n = sizes.length()
  let tree = Array::make(n + 1, 0.0)
  for i in 0..<n {
    let j = i + 1
    tree[j] = tree[j] + sizes[i]
    let parent = j + (j & -j)
    if parent <= n {
      tree[parent] = tree[parent] + tree[j]
    }
  }
  { tree, len: n, }
}

///|
/// Return the number of tracked elements.
pub fn Fenwick::length(self : Fenwick) -> Int32 {
  self.len
}

///|
/// Sum of elements in `[0, i)` (0-based exclusive end).
pub fn Fenwick::prefix(self : Fenwick, i : Int32) -> Double {
  if self.len <= 0 || self.tree.length() <= self.len {
    return 0.0
  }
  let mut idx = @TaffyKernel.fenwick_clamp_index(i, self.len)
  let mut sum = 0.0
  while idx > 0 {
    // SAFETY: `fenwick_clamp_index` ensures `0 <= idx <= self.len < self.tree.length()`.
    sum = sum + self.tree.unsafe_get(idx)
    idx = idx - (idx & -idx)
  }
  sum
}

///|
/// Total sum of all elements in the tree.
pub fn Fenwick::total(self : Fenwick) -> Double {
  self.prefix(self.len)
}

///|
/// Add `delta` to element at 0-based index `i` in O(log N).
pub fn Fenwick::add(self : Fenwick, i : Int32, delta : Double) -> Unit {
  let n = self.len
  if i < 0 || i >= n || self.tree.length() <= n {
    return
  }
  let mut j = i + 1
  while j <= n {
    // SAFETY: `1 <= j <= n < self.tree.length()`.
    self.tree.unsafe_set(j, self.tree.unsafe_get(j) + delta)
    j = j + (j & -j)
  }
}

///|
/// First 0-based index `i` such that `prefix(i + 1) > value` in O(log N).
/// Returns `len` when `value` is at or past the total.
pub fn Fenwick::find(self : Fenwick, value : Double) -> Int32 {
  let n = self.len
  if n <= 0 || self.tree.length() <= n {
    return 0
  }
  let mut idx = 0
  let mut bit = 1
  while bit <= n {
    bit = bit << 1
  }
  bit = bit >> 1
  let mut remain = value
  while bit > 0 {
    let next = idx + bit
    // SAFETY: `next <= n < self.tree.length()`.
    if next <= n && self.tree.unsafe_get(next) <= remain {
      remain = remain - self.tree.unsafe_get(next)
      idx = next
    }
    bit = bit >> 1
  }
  idx
}
