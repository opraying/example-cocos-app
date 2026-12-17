///|
/// Generational window identifier packing a 32-bit slot index (`wid`) and a
/// 32-bit monotonic generation (`gen`) into a single unboxed `UInt64` so stale
/// delayed callbacks from closed or reused window slots are rejected in O(1).
#derive(Eq, Debug)
pub struct WindowKey(UInt64)

///|
pub impl Show for WindowKey with fn output(self, logger) {
  logger.write_string("WindowKey(wid=\{self.wid()}, gen=\{self.gen()})")
}

///|
fn next_nonzero_gen(gen : UInt32) -> UInt32 {
  let next = gen + 1U
  if next == 0U {
    1U
  } else {
    next
  }
}

///|
/// Return the sentinel invalid `WindowKey` (`wid = 0`, `gen = 0`).
pub fn WindowKey::invalid() -> WindowKey {
  WindowKey(0UL)
}

///|
/// Pack a window slot id `wid` and generation `gen` into a `WindowKey`.
/// A `gen` of `0` represents an invalid/closed key.
pub fn WindowKey::make(wid : UInt32, gen : UInt32) -> WindowKey {
  WindowKey((gen.to_uint64() << 32) | wid.to_uint64())
}

///|
/// Unpack a raw `UInt64` bit-packed key into a `WindowKey`.
pub fn WindowKey::from_raw(raw : UInt64) -> WindowKey {
  WindowKey(raw)
}

///|
/// Return the raw 64-bit packed `(gen << 32) | wid` representation.
pub fn WindowKey::raw(self : WindowKey) -> UInt64 {
  self.0
}

///|
/// Return the 32-bit window slot index (`wid`).
pub fn WindowKey::wid(self : WindowKey) -> UInt32 {
  (self.0 & 0xFFFF_FFFFUL).to_uint()
}

///|
/// Return the 32-bit monotonic generation counter (`gen`).
pub fn WindowKey::gen(self : WindowKey) -> UInt32 {
  (self.0 >> 32).to_uint()
}

///|
/// Return `true` when `self` carries a non-zero generation.
pub fn WindowKey::is_valid(self : WindowKey) -> Bool {
  self.gen() != 0U
}

///|
/// Slot allocator tracking reusable window slots with monotonic per-slot
/// generations so stale events carrying a previous `WindowKey` are rejected
/// even after the underlying `wid` slot is reused for a new window.
pub struct WindowSlotTable {
  priv gens : Array[UInt32]
  priv live : Array[Bool]
  priv mut active_slots : Int32
  priv mut rejected : Int64
}

///|
/// Create an empty `WindowSlotTable`.
pub fn WindowSlotTable::new() -> WindowSlotTable {
  { gens: [], live: [], active_slots: 0, rejected: 0L, }
}

///|
/// Allocate a live `WindowKey`, reusing the lowest closed slot with an
/// incremented monotonic `gen` when available.
pub fn WindowSlotTable::alloc(self : WindowSlotTable) -> WindowKey {
  for i in 0..<self.live.length() {
    if !self.live[i] {
      let gen = next_nonzero_gen(self.gens[i])
      self.gens[i] = gen
      self.live[i] = true
      self.active_slots += 1
      return WindowKey::make(i.reinterpret_as_uint(), gen)
    }
  }
  let wid = self.gens.length().reinterpret_as_uint()
  self.gens.push(1U)
  self.live.push(true)
  self.active_slots += 1
  WindowKey::make(wid, 1U)
}

///|
/// Close the slot identified by `key` if it is currently live with matching `gen`.
/// Returns `true` if the slot transitioned from live to closed, `false` if stale.
pub fn WindowSlotTable::close(self : WindowSlotTable, key : WindowKey) -> Bool {
  if !key.is_valid() {
    return false
  }
  let idx = key.wid().reinterpret_as_int()
  if idx < 0 || idx >= self.live.length() {
    return false
  }
  if !self.live[idx] || self.gens[idx] != key.gen() {
    return false
  }
  self.live[idx] = false
  self.gens[idx] = next_nonzero_gen(self.gens[idx])
  self.active_slots -= 1
  true
}

///|
/// Return `true` iff `key` refers to a currently open slot at its exact generation.
pub fn WindowSlotTable::is_live(
  self : WindowSlotTable,
  key : WindowKey,
) -> Bool {
  if !key.is_valid() {
    return false
  }
  let idx = key.wid().reinterpret_as_int()
  if idx < 0 || idx >= self.live.length() {
    return false
  }
  self.live[idx] && self.gens[idx] == key.gen()
}

///|
/// Validate `key` for an incoming delayed/async event. Returns `true` if live;
/// returns `false` and increments `rejected_count()` when `key` is stale/closed.
pub fn WindowSlotTable::gate_event(
  self : WindowSlotTable,
  key : WindowKey,
) -> Bool {
  if self.is_live(key) {
    true
  } else {
    self.rejected += 1L
    false
  }
}

///|
/// Number of currently open window slots.
pub fn WindowSlotTable::live_count(self : WindowSlotTable) -> Int32 {
  self.active_slots
}

///|
/// Total number of slots ever allocated in this table.
pub fn WindowSlotTable::slot_count(self : WindowSlotTable) -> Int32 {
  self.gens.length()
}

///|
/// Cumulative count of stale events rejected by `gate_event`.
pub fn WindowSlotTable::rejected_count(self : WindowSlotTable) -> Int64 {
  self.rejected
}
