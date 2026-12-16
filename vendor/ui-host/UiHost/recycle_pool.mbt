///|
/// Surface lifecycle visibility and activity mode for `UiHostSession`
/// (modeled on React Native `SurfaceHandler` / `DisplayMode`).
#derive(Eq, Debug)
pub(all) enum DisplayMode {
  /// Normal active mode: styles, layout, animations, and host commits run normally.
  Visible
  /// Paused mode: retained tree stays mounted, animations/frame ticks pause,
  /// and host commits are deferred until restored to `Visible`.
  Suspended
  /// Stopped/hidden mode: animations pause, mounted OS views are detached and
  /// destroyed (0 live OS views remain), recycle pool is drained, and active
  /// focus/press/pan states are cleared. Restoring to `Visible` re-materializes
  /// the retained tree.
  Hidden
}

///|
pub impl Show for DisplayMode with fn output(self, logger) {
  logger.write_string(
    match self {
      Visible => "Visible"
      Suspended => "Suspended"
      Hidden => "Hidden"
    },
  )
}

///|
/// Telemetry snapshot for `UiHostSession`'s session-scoped per-`NativeKind` view recycle pool.
#derive(Eq, Debug)
pub(all) struct RecyclePoolStats {
  hits : Int64
  misses : Int64
  recycled : Int64
  evicted : Int64
  pooled : Int32
}

///|
pub impl Show for RecyclePoolStats with fn output(self, logger) {
  logger.write_string(
    "RecyclePoolStats(hits=\{self.hits}, misses=\{self.misses}, recycled=\{self.recycled}, evicted=\{self.evicted}, pooled=\{self.pooled})",
  )
}

///|
const DEFAULT_HOST_POOL_MAX_PER_KIND : Int32 = 256

///|
priv struct HostViewRecyclePool[Node] {
  buckets : Map[String, Array[(@UiHostCore.NativeKind, Node)]]
  mut max_per_kind : Int32
  mut hits : Int64
  mut misses : Int64
  mut recycled : Int64
  mut evicted : Int64
  mut pooled : Int32
}

///|
fn[Node] HostViewRecyclePool::new(
  max_per_kind~ : Int32 = DEFAULT_HOST_POOL_MAX_PER_KIND,
) -> HostViewRecyclePool[Node] {
  {
    buckets: Map([]),
    max_per_kind: if max_per_kind > 0 {
      max_per_kind
    } else {
      0
    },
    hits: 0L,
    misses: 0L,
    recycled: 0L,
    evicted: 0L,
    pooled: 0,
  }
}

///|
fn[Node] HostViewRecyclePool::acquire(
  self : HostViewRecyclePool[Node],
  kind : @UiHostCore.NativeKind,
) -> Node? {
  let tag = kind.tag()
  match self.buckets.get(tag) {
    Some(bucket) =>
      match bucket.pop() {
        Some((_, node)) => {
          self.hits += 1L
          self.pooled -= 1
          Some(node)
        }
        None => {
          self.misses += 1L
          None
        }
      }
    None => {
      self.misses += 1L
      None
    }
  }
}

///|
/// Attempt to push `(kind, node)` into the LIFO pool. Returns `true` when pooled,
/// or `false` when the bucket is at capacity (`max_per_kind`) so caller destroys it.
fn[Node] HostViewRecyclePool::try_push(
  self : HostViewRecyclePool[Node],
  kind : @UiHostCore.NativeKind,
  node : Node,
) -> Bool {
  if self.max_per_kind <= 0 {
    self.evicted += 1L
    return false
  }
  let tag = kind.tag()
  let bucket = match self.buckets.get(tag) {
    Some(b) => b
    None => {
      let b : Array[(@UiHostCore.NativeKind, Node)] = []
      self.buckets[tag] = b
      b
    }
  }
  if bucket.length() >= self.max_per_kind {
    self.evicted += 1L
    return false
  }
  bucket.push((kind, node))
  self.recycled += 1L
  self.pooled += 1
  true
}

///|
fn[Node] HostViewRecyclePool::drain_all(
  self : HostViewRecyclePool[Node],
) -> Array[(@UiHostCore.NativeKind, Node)] {
  let out : Array[(@UiHostCore.NativeKind, Node)] = []
  for _, bucket in self.buckets {
    for item in bucket {
      out.push(item)
    }
    bucket.clear()
  }
  self.buckets.clear()
  self.pooled = 0
  out
}

///|
fn[Node] HostViewRecyclePool::set_max_per_kind(
  self : HostViewRecyclePool[Node],
  max_per_kind : Int32,
) -> Array[(@UiHostCore.NativeKind, Node)] {
  let eff = if max_per_kind > 0 { max_per_kind } else { 0 }
  self.max_per_kind = eff
  let overflow : Array[(@UiHostCore.NativeKind, Node)] = []
  for _, bucket in self.buckets {
    while bucket.length() > eff {
      match bucket.pop() {
        Some(item) => {
          overflow.push(item)
          self.pooled -= 1
          self.evicted += 1L
        }
        None => break
      }
    }
  }
  overflow
}

///|
fn[Node] HostViewRecyclePool::stats(
  self : HostViewRecyclePool[Node],
) -> RecyclePoolStats {
  {
    hits: self.hits,
    misses: self.misses,
    recycled: self.recycled,
    evicted: self.evicted,
    pooled: self.pooled,
  }
}
