///|
/// Pure-MoonBit (`native+js`) `ViewKind`-bucketed native view recycling pool
/// (`ViewRecyclePool`, `RecyclePolicy`, `ViewPoolStats`) designed to eliminate
/// view allocation/deallocation churn in large virtualized lists.

///|
/// Default maximum number of recycled views retained per `ViewKind` bucket.
pub const DEFAULT_POOL_MAX_PER_KIND : Int32 = 32

///|
const VIEW_KIND_BUCKET_COUNT : Int32 = 14

///|
fn view_kind_to_bucket(kind : ViewKind) -> Int32 {
  match kind {
    View => 0
    Text => 1
    Image => 2
    Scroll => 3
    List => 4
    Input => 5
    Stack => 6
    Screen => 7
    Modal => 8
    Canvas => 9
    GpuSurface => 10
    Svg => 11
    WebView => 12
    Video => 13
  }
}

///|
fn bucket_to_view_kind(idx : Int32) -> ViewKind {
  match idx {
    0 => View
    1 => Text
    2 => Image
    3 => Scroll
    4 => List
    5 => Input
    6 => Stack
    7 => Screen
    8 => Modal
    9 => Canvas
    10 => GpuSurface
    11 => Svg
    12 => WebView
    _ => Video
  }
}

///|
/// Selection order used by `ViewRecyclePool::acquire`.
/// Under both policies, overflowing a full bucket evicts the least-recently-recycled
/// (oldest) entry so hot views stay warm and evicted view IDs are returned to the driver
/// for deterministic destruction.
#derive(Eq, @debug.Debug)
pub(all) enum RecyclePolicy {
  /// Reuse the most recently recycled view first (best cache/compositor locality).
  Lifo
  /// Reuse the least recently recycled (oldest) view first (FIFO/LRU fairness).
  Lru
}

///|
/// Snapshot of `ViewRecyclePool` reuse hits, misses, evictions, and current occupancy.
#derive(Eq, @debug.Debug)
pub(all) struct ViewPoolStats {
  hits : Int64
  misses : Int64
  evictions : Int64
  pooled : Int32
  hit_rate : Double
}

///|
priv struct KindBucket {
  mut buf : FixedArray[Int32]
  mut max_cap : Int32
  mut head : Int32
  mut len : Int32
}

///|
fn KindBucket::new(max_cap : Int32) -> KindBucket {
  let cap = @FabricKernel.runtime_clamp_cap_i32(max_cap)
  { buf: FixedArray::make(cap, 0), max_cap: cap, head: 0, len: 0, }
}

///|
fn KindBucket::slot_at(self : KindBucket, logical_idx : Int32) -> Int32 {
  let raw = self.head + logical_idx
  if raw >= self.max_cap {
    raw - self.max_cap
  } else {
    raw
  }
}

///|
fn KindBucket::find_logical(self : KindBucket, id : Int32) -> Int32? {
  for i in 0..<self.len {
    if self.buf[self.slot_at(i)] == id {
      return Some(i)
    }
  }
  None
}

///|
fn KindBucket::pop_front(self : KindBucket) -> Int32? {
  if self.len == 0 {
    return None
  }
  let val = self.buf[self.head]
  self.len -= 1
  if self.len == 0 {
    self.head = 0
  } else {
    let next_head = self.head + 1
    self.head = if next_head >= self.max_cap { 0 } else { next_head }
  }
  Some(val)
}

///|
fn KindBucket::pop_back(self : KindBucket) -> Int32? {
  if self.len == 0 {
    return None
  }
  let val = self.buf[self.slot_at(self.len - 1)]
  self.len -= 1
  if self.len == 0 {
    self.head = 0
  }
  Some(val)
}

///|
fn KindBucket::remove_logical(self : KindBucket, logical_idx : Int32) -> Int32 {
  if logical_idx == 0 {
    return self.pop_front().unwrap()
  }
  if logical_idx == self.len - 1 {
    return self.pop_back().unwrap()
  }
  let val = self.buf[self.slot_at(logical_idx)]
  for i in logical_idx..<(self.len - 1) {
    self.buf[self.slot_at(i)] = self.buf[self.slot_at(i + 1)]
  }
  self.len -= 1
  val
}

///|
fn KindBucket::push_back_lru_evict(
  self : KindBucket,
  id : Int32,
) -> (Int32?, Bool) {
  if self.max_cap == 0 {
    return (Some(id), false)
  }
  match self.find_logical(id) {
    Some(existing_idx) => {
      if existing_idx != self.len - 1 {
        ignore(self.remove_logical(existing_idx))
        let tail = self.slot_at(self.len)
        self.buf[tail] = id
        self.len += 1
      }
      return (None, true)
    }
    None => ()
  }
  // Proved capacity model (`runtime_pool_recycle`): a full bucket evicts
  // its oldest entry and keeps its length; a non-full bucket grows by one.
  let step = @FabricKernel.runtime_pool_recycle(self.len, self.max_cap, false)
  if step.evicted == 1 {
    let evicted = self.buf[self.head]
    self.buf[self.head] = id
    let next_head = self.head + 1
    self.head = if next_head >= self.max_cap { 0 } else { next_head }
    return (Some(evicted), false)
  }
  let tail = self.slot_at(self.len)
  self.buf[tail] = id
  self.len += 1
  (None, false)
}

///|
fn KindBucket::resize(self : KindBucket, new_max : Int32) -> Array[Int32] {
  let cap = @FabricKernel.runtime_clamp_cap_i32(new_max)
  if cap == self.max_cap {
    return []
  }
  let evicted : Array[Int32] = []
  while self.len > cap {
    match self.pop_front() {
      Some(id) => evicted.push(id)
      None => break
    }
  }
  let next_buf = FixedArray::make(cap, 0)
  for i in 0..<self.len {
    next_buf[i] = self.buf[self.slot_at(i)]
  }
  self.buf = next_buf
  self.max_cap = cap
  self.head = 0
  evicted
}

///|
fn KindBucket::drain(self : KindBucket) -> Array[Int32] {
  let out : Array[Int32] = Array(capacity=self.len)
  for i in 0..<self.len {
    out.push(self.buf[self.slot_at(i)])
  }
  self.head = 0
  self.len = 0
  out
}

///|
/// `ViewKind`-bucketed view recycle pool supporting per-kind capacity limits,
/// O(1) LIFO or LRU reuse, LRU overflow eviction, duplicate-ID protection, and
/// hit/miss/eviction telemetry.
pub struct ViewRecyclePool {
  priv policy : RecyclePolicy
  priv buckets : FixedArray[KindBucket]
  priv mut total_pooled : Int32
  priv mut hits : Int64
  priv mut misses : Int64
  priv mut evictions : Int64
}

///|
/// Construct a `ViewRecyclePool` with uniform `max_per_kind` capacity per `ViewKind`
/// bucket (clamped to `>= 0`, default `DEFAULT_POOL_MAX_PER_KIND = 32`) and reuse
/// `policy` (default `RecyclePolicy::Lifo`).
pub fn ViewRecyclePool::new(
  max_per_kind~ : Int32 = DEFAULT_POOL_MAX_PER_KIND,
  policy~ : RecyclePolicy = Lifo,
) -> ViewRecyclePool {
  let cap = @FabricKernel.runtime_clamp_cap_i32(max_per_kind)
  let buckets = FixedArray::makei(VIEW_KIND_BUCKET_COUNT, fn(_i) {
    KindBucket::new(cap)
  })
  { policy, buckets, total_pooled: 0, hits: 0L, misses: 0L, evictions: 0L, }
}

///|
/// Return the active reuse selection policy (`Lifo` or `Lru`).
pub fn ViewRecyclePool::policy(self : ViewRecyclePool) -> RecyclePolicy {
  self.policy
}

///|
/// Return the configured maximum capacity for `kind`'s bucket.
pub fn ViewRecyclePool::max_per_kind(
  self : ViewRecyclePool,
  kind : ViewKind,
) -> Int32 {
  self.buckets[view_kind_to_bucket(kind)].max_cap
}

///|
/// Update the capacity limit for `kind`'s bucket (e.g. set `0` to disable pooling
/// for heavy kinds like `WebView` or `Video`). Any excess entries are evicted in
/// oldest-first (LRU) order, recorded in `evictions`, and returned for driver cleanup.
pub fn ViewRecyclePool::set_max_for_kind(
  self : ViewRecyclePool,
  kind : ViewKind,
  max : Int32,
) -> Array[Int32] {
  let bucket = self.buckets[view_kind_to_bucket(kind)]
  let evicted = bucket.resize(max)
  if !evicted.is_empty() {
    self.total_pooled -= evicted.length()
    self.evictions += evicted.length().to_int64()
  }
  evicted
}

///|
/// Park a detached view `id` into `kind`'s recycle bucket.
///
/// - If `id` is already pooled in `kind`'s bucket, refreshes it to most-recently-used
///   and returns `None` without duplicating it.
/// - If the bucket is full, evicts the least-recently-recycled (oldest) entry,
///   increments `evictions`, and returns `Some(evicted_id)` so the driver can
///   destroy that native view.
/// - If `max_per_kind(kind) == 0`, immediately increments `evictions` and returns
///   `Some(id)`.
pub fn ViewRecyclePool::recycle(
  self : ViewRecyclePool,
  kind : ViewKind,
  id : Int32,
) -> Int32? {
  let bucket = self.buckets[view_kind_to_bucket(kind)]
  let (evicted, was_dup) = bucket.push_back_lru_evict(id)
  if was_dup {
    return None
  }
  match evicted {
    Some(ev) => {
      self.evictions += 1L
      Some(ev)
    }
    None => {
      self.total_pooled += 1
      None
    }
  }
}

///|
/// Acquire a recycled view ID from `kind`'s bucket according to `self.policy()`
/// (`Lifo` pops most-recently-recycled; `Lru` pops least-recently-recycled).
/// Updates `hits` on `Some(_)` or `misses` on `None`.
pub fn ViewRecyclePool::acquire(
  self : ViewRecyclePool,
  kind : ViewKind,
) -> Int32? {
  let bucket = self.buckets[view_kind_to_bucket(kind)]
  let popped = match self.policy {
    Lifo => bucket.pop_back()
    Lru => bucket.pop_front()
  }
  match popped {
    Some(id) => {
      self.hits += 1L
      self.total_pooled -= 1
      Some(id)
    }
    None => {
      self.misses += 1L
      None
    }
  }
}

///|
/// Remove a specific pooled view `id` from `kind`'s bucket if present.
/// Returns `true` when removed.
pub fn ViewRecyclePool::remove(
  self : ViewRecyclePool,
  kind : ViewKind,
  id : Int32,
) -> Bool {
  let bucket = self.buckets[view_kind_to_bucket(kind)]
  match bucket.find_logical(id) {
    Some(idx) => {
      ignore(bucket.remove_logical(idx))
      self.total_pooled -= 1
      true
    }
    None => false
  }
}

///|
/// Return the number of views currently parked in `kind`'s bucket, or across all
/// buckets when `kind` is omitted.
pub fn ViewRecyclePool::pooled_count(
  self : ViewRecyclePool,
  kind? : ViewKind,
) -> Int32 {
  match kind {
    Some(k) => self.buckets[view_kind_to_bucket(k)].len
    None => self.total_pooled
  }
}

///|
/// Return total successful `acquire()` hits.
pub fn ViewRecyclePool::hits(self : ViewRecyclePool) -> Int64 {
  self.hits
}

///|
/// Return total `acquire()` misses.
pub fn ViewRecyclePool::misses(self : ViewRecyclePool) -> Int64 {
  self.misses
}

///|
/// Return total overflow/capacity evictions.
pub fn ViewRecyclePool::evictions(self : ViewRecyclePool) -> Int64 {
  self.evictions
}

///|
/// Return `hits / (hits + misses)` in `[0.0, 1.0]` (`0.0` before any `acquire()`).
pub fn ViewRecyclePool::hit_rate(self : ViewRecyclePool) -> Double {
  let total = self.hits + self.misses
  if total == 0L {
    0.0
  } else {
    self.hits.to_double() / total.to_double()
  }
}

///|
/// Return an immutable `ViewPoolStats` snapshot of pool counters and hit rate.
pub fn ViewRecyclePool::stats(self : ViewRecyclePool) -> ViewPoolStats {
  {
    hits: self.hits,
    misses: self.misses,
    evictions: self.evictions,
    pooled: self.total_pooled,
    hit_rate: self.hit_rate(),
  }
}

///|
/// Drain and return all parked view IDs (oldest first) from `kind`'s bucket.
pub fn ViewRecyclePool::drain_kind(
  self : ViewRecyclePool,
  kind : ViewKind,
) -> Array[Int32] {
  let bucket = self.buckets[view_kind_to_bucket(kind)]
  let out = bucket.drain()
  self.total_pooled -= out.length()
  out
}

///|
/// Drain and return all parked `(ViewKind, id)` entries across every bucket
/// (for teardown or hot-reload cleanup).
pub fn ViewRecyclePool::drain_all(
  self : ViewRecyclePool,
) -> Array[(ViewKind, Int32)] {
  let out : Array[(ViewKind, Int32)] = Array(capacity=self.total_pooled)
  for idx in 0..<VIEW_KIND_BUCKET_COUNT {
    let kind = bucket_to_view_kind(idx)
    let ids = self.buckets[idx].drain()
    for id in ids {
      out.push((kind, id))
    }
  }
  self.total_pooled = 0
  out
}

///|
/// Reset `hits`, `misses`, and `evictions` counters while keeping pooled views intact.
pub fn ViewRecyclePool::reset_stats(self : ViewRecyclePool) -> Unit {
  self.hits = 0L
  self.misses = 0L
  self.evictions = 0L
}
