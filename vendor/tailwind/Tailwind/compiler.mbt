/// - **Overlay**: builder-values — O(1) arena doubly-linked LRU `TailwindCompiler` and shared `compile_tw_classes` entrypoint.

///|
const DEFAULT_CACHE_MAX : Int32 = 4096

///|
priv struct ArenaLru {
  max_entries : Int32
  index : Map[StringView, Int32]
  keys : Array[String]
  vals : Array[CompiledClassList]
  prev : Array[Int32]
  next : Array[Int32]
  free_slots : Array[Int32]
  mut head : Int32
  mut tail : Int32
}

///|
fn ArenaLru::new(max_entries : Int32) -> ArenaLru {
  let cap = if max_entries > 0 { max_entries } else { DEFAULT_CACHE_MAX }
  {
    max_entries: cap,
    index: Map([]),
    keys: [],
    vals: [],
    prev: [],
    next: [],
    free_slots: [],
    head: -1,
    tail: -1,
  }
}

///|
fn ArenaLru::clear(self : ArenaLru) -> Unit {
  self.index.clear()
  self.keys.clear()
  self.vals.clear()
  self.prev.clear()
  self.next.clear()
  self.free_slots.clear()
  self.head = -1
  self.tail = -1
}

///|
#inline
fn ArenaLru::len(self : ArenaLru) -> Int32 {
  self.index.length()
}

///|
#inline
fn ArenaLru::move_to_head(self : ArenaLru, slot : Int32) -> Unit {
  if self.head == slot {
    return
  }
  let n_len = self.prev.length()
  guard slot >= 0 && slot < n_len else { return }
  // SAFETY: `slot` is bounds-checked against `self.prev.length()` (`prev`/`next` share identical arena length).
  let p = self.prev.unsafe_get(slot)
  // SAFETY: `slot` is bounds-checked and `next` has the same arena length as `prev`.
  let n = self.next.unsafe_get(slot)
  if p >= 0 && p < n_len {
    // SAFETY: `p` is explicitly bounds-checked.
    self.next.unsafe_set(p, n)
  }
  if n >= 0 && n < n_len {
    // SAFETY: `n` is explicitly bounds-checked.
    self.prev.unsafe_set(n, p)
  } else if n < 0 {
    self.tail = p
  }
  let old_head = self.head
  // SAFETY: `slot` is bounds-checked above.
  self.prev.unsafe_set(slot, -1)
  // SAFETY: `slot` is bounds-checked above.
  self.next.unsafe_set(slot, old_head)
  if old_head >= 0 && old_head < n_len {
    // SAFETY: `old_head` is explicitly bounds-checked.
    self.prev.unsafe_set(old_head, slot)
  }
  self.head = slot
  if self.tail < 0 {
    self.tail = slot
  }
}

///|
#inline
fn ArenaLru::get(self : ArenaLru, key : StringView) -> CompiledClassList? {
  match self.index.get(key) {
    Some(slot) => {
      self.move_to_head(slot)
      if slot >= 0 && slot < self.vals.length() {
        // SAFETY: `slot` is explicitly bounds-checked against `self.vals.length()`.
        Some(self.vals.unsafe_get(slot))
      } else {
        None
      }
    }
    None => None
  }
}

///|
fn ArenaLru::put(
  self : ArenaLru,
  key_view : StringView,
  val : CompiledClassList,
) -> Unit {
  match self.index.get(key_view) {
    Some(slot) => {
      self.vals[slot] = val
      self.move_to_head(slot)
      return
    }
    None => ()
  }
  let key = key_view.to_owned()
  if self.index.length() >= self.max_entries && self.tail >= 0 {
    // Evict LRU tail in O(1) and reuse its arena slot directly
    let victim = self.tail
    let old_key = self.keys[victim]
    ignore(self.index.remove(old_key))
    self.keys[victim] = key
    self.vals[victim] = val
    self.index[key] = victim
    self.move_to_head(victim)
    return
  }
  match self.free_slots.pop() {
    Some(slot) => {
      let old_head = self.head
      self.keys[slot] = key
      self.vals[slot] = val
      self.prev[slot] = -1
      self.next[slot] = old_head
      if old_head >= 0 {
        self.prev[old_head] = slot
      }
      self.head = slot
      if self.tail < 0 {
        self.tail = slot
      }
      self.index[key] = slot
      return
    }
    None => ()
  }
  let slot = self.keys.length()
  let old_head = self.head
  self.keys.push(key)
  self.vals.push(val)
  self.prev.push(-1)
  self.next.push(old_head)
  if old_head >= 0 {
    self.prev[old_head] = slot
  }
  self.head = slot
  if self.tail < 0 {
    self.tail = slot
  }
  self.index[key] = slot
}

///|
/// Bounded-LRU Tailwind v4 compiler with O(1) arena doubly-linked eviction, parameterized by a `DesignSystemSpec`.
pub struct TailwindCompiler {
  mut design : DesignSystemSpec
  priv mut design_key : String
  priv mut design_structure_fp : String
  priv lru : ArenaLru
  mut hit_count : Int64
  mut miss_count : Int64
}

///|
/// Construct a `TailwindCompiler` with an optional `design` and `max_entries` LRU capacity (default 4096).
pub fn TailwindCompiler::new(
  design~ : DesignSystemSpec = default_design_system(),
  max_entries~ : Int32 = DEFAULT_CACHE_MAX,
) -> TailwindCompiler {
  {
    design,
    design_key: design.cache_key(),
    design_structure_fp: design.structure_fingerprint(),
    lru: ArenaLru::new(max_entries),
    hit_count: 0L,
    miss_count: 0L,
  }
}

///|
/// Return the currently configured `DesignSystemSpec`.
pub fn TailwindCompiler::design(self : TailwindCompiler) -> DesignSystemSpec {
  self.design
}

///|
/// Update the compiler's `DesignSystemSpec`, invalidating the cache when it changes.
/// Color-only changes that preserve `structure_fingerprint()` keep all parsed LRU entries in O(1).
pub fn TailwindCompiler::set_design(
  self : TailwindCompiler,
  design : DesignSystemSpec,
) -> Unit {
  if physical_equal(self.design, design) {
    return
  }
  let next_key = design.cache_key()
  if next_key == self.design_key {
    self.design = design
    return
  }
  let next_struct = design.structure_fingerprint()
  self.design = design
  self.design_key = next_key
  if next_struct != self.design_structure_fp {
    self.design_structure_fp = next_struct
    self.lru.clear()
  }
}

///|
/// Clear all cached compilations without resetting cumulative hit/miss counters.
pub fn TailwindCompiler::clear_cache(self : TailwindCompiler) -> Unit {
  self.lru.clear()
}

///|
/// Return the number of entries currently stored in the bounded LRU cache.
#inline
pub fn TailwindCompiler::cache_len(self : TailwindCompiler) -> Int32 {
  self.lru.len()
}

///|
/// Return the cumulative number of LRU cache hits.
#inline
pub fn TailwindCompiler::hits(self : TailwindCompiler) -> Int64 {
  self.hit_count
}

///|
/// Return the cumulative number of LRU cache misses.
#inline
pub fn TailwindCompiler::misses(self : TailwindCompiler) -> Int64 {
  self.miss_count
}

///|
/// Compile a Tailwind v4 class string using this compiler's O(1) bounded LRU cache.
#inline
pub fn TailwindCompiler::compile(
  self : TailwindCompiler,
  cls : StringView,
) -> CompiledClassList {
  match self.lru.get(cls) {
    Some(hit) => {
      self.hit_count = self.hit_count + 1L
      hit
    }
    None => {
      self.miss_count = self.miss_count + 1L
      let compiled = parse_tw_classes(cls, design=self.design)
      self.lru.put(cls, compiled)
      compiled
    }
  }
}

///|
/// Compile and immediately evaluate a class string into a `ResolvedStyle` for `ctx`.
pub fn TailwindCompiler::resolve(
  self : TailwindCompiler,
  cls : StringView,
  ctx : TwContext,
) -> ResolvedStyle {
  self.compile(cls).resolve(ctx, design=self.design)
}

///|
const MAX_CUSTOM_DESIGN_CACHES : Int32 = 32

///|
let default_global_tw_lru : ArenaLru = ArenaLru::new(DEFAULT_CACHE_MAX)

///|
let default_design_key : String = default_design_system().cache_key()

///|
let custom_design_lrus : Map[String, ArenaLru] = Map([])

///|
let custom_design_order : Array[String] = []

///|
priv struct LastDesignLruSlot {
  mut spec : DesignSystemSpec?
  mut lru : ArenaLru
}

///|
let last_design_lru : LastDesignLruSlot = {
  spec: None,
  lru: default_global_tw_lru,
}

///|
fn get_design_lru(design : DesignSystemSpec) -> ArenaLru {
  if physical_equal(design, default_design_system()) {
    return default_global_tw_lru
  }
  match last_design_lru.spec {
    Some(last_spec) =>
      if physical_equal(design, last_spec) {
        return last_design_lru.lru
      }
    None => ()
  }
  let dkey = design.cache_key()
  let lru = if dkey == default_design_key {
    default_global_tw_lru
  } else {
    match custom_design_lrus.get(dkey) {
      Some(hit) => hit
      None => {
        if custom_design_lrus.length() >= MAX_CUSTOM_DESIGN_CACHES &&
          custom_design_order.length() > 0 {
          let oldest = custom_design_order.remove(0)
          ignore(custom_design_lrus.remove(oldest))
          last_design_lru.spec = None
        }
        let created = ArenaLru::new(DEFAULT_CACHE_MAX)
        custom_design_lrus[dkey] = created
        custom_design_order.push(dkey)
        created
      }
    }
  }
  last_design_lru.spec = Some(design)
  last_design_lru.lru = lru
  lru
}

///|
/// Compile a Tailwind v4 class string against `design` using a shared O(1) bounded LRU cache (4096 entries).
pub fn compile_tw_classes(
  cls : StringView,
  design~ : DesignSystemSpec = default_design_system(),
) -> CompiledClassList {
  let lru = get_design_lru(design)
  match lru.get(cls) {
    Some(hit) => hit
    None => {
      let compiled = parse_tw_classes(cls, design~)
      lru.put(cls, compiled)
      compiled
    }
  }
}
