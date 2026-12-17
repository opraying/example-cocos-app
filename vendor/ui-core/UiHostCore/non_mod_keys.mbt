///|
/// Fixed 32-slot physical key set capacity (matching `MB_NON_MOD_KEYS_CAP`).
pub let held_key_max_slots : Int32 = 32

///|
/// Win32 `VK_PROCESSKEY` (sent on `WM_KEYDOWN` when an IME intercepts a key).
pub let win32_vk_processkey : Int32 = 0xE5

///|
/// Sentinel-free fixed 32-slot physical key set (inspired by `non_mod_keys.h`).
///
/// Tracks slot occupancy via a parallel boolean array rather than reserving a
/// sentinel keycode such as `0`, so macOS `kVK_ANSI_A == 0` is stored safely.
/// Automatically deduplicates OS auto-repeat `down` events and exposes a
/// monotonic `seq` counter across state transitions (`down`, `up`, `clear`).
pub struct HeldKeySet {
  priv occupied : FixedArray[Bool]
  priv keys : FixedArray[Int32]
  priv mut count_val : Int32
  priv mut seq_val : UInt64
}

///|
/// Create an empty `HeldKeySet` with 32 fixed slots.
pub fn HeldKeySet::new() -> HeldKeySet {
  {
    occupied: FixedArray::make(held_key_max_slots, false),
    keys: FixedArray::make(held_key_max_slots, 0),
    count_val: 0,
    seq_val: 0UL,
  }
}

///|
/// Record physical key press `key`.
/// Returns `true` when newly inserted (incrementing `seq`), or `false` on
/// auto-repeat dedup or if all 32 slots are full.
pub fn HeldKeySet::down(self : HeldKeySet, key : Int32) -> Bool {
  let mut free_slot = -1
  for i = 0; i < held_key_max_slots; i = i + 1 {
    if self.occupied[i] {
      if self.keys[i] == key {
        return false
      }
    } else if free_slot < 0 {
      free_slot = i
    }
  }
  if free_slot < 0 {
    return false
  }
  self.occupied[free_slot] = true
  self.keys[free_slot] = key
  self.count_val += 1
  self.seq_val += 1UL
  true
}

///|
/// Release physical key `key`.
/// Returns `true` if `key` was held and removed (incrementing `seq`), else `false`.
pub fn HeldKeySet::up(self : HeldKeySet, key : Int32) -> Bool {
  for i = 0; i < held_key_max_slots; i = i + 1 {
    if self.occupied[i] && self.keys[i] == key {
      self.occupied[i] = false
      self.keys[i] = 0
      self.count_val -= 1
      self.seq_val += 1UL
      return true
    }
  }
  false
}

///|
/// Clear all held physical keys (e.g., on window blur/hide).
/// Increments `seq` if any keys were cleared.
pub fn HeldKeySet::clear(self : HeldKeySet) -> Unit {
  if self.count_val == 0 {
    return
  }
  for i = 0; i < held_key_max_slots; i = i + 1 {
    self.occupied[i] = false
    self.keys[i] = 0
  }
  self.count_val = 0
  self.seq_val += 1UL
}

///|
/// Check whether physical key `key` is currently held.
pub fn HeldKeySet::contains(self : HeldKeySet, key : Int32) -> Bool {
  for i = 0; i < held_key_max_slots; i = i + 1 {
    if self.occupied[i] && self.keys[i] == key {
      return true
    }
  }
  false
}

///|
/// Number of currently held physical keys (`0..=32`).
pub fn HeldKeySet::count(self : HeldKeySet) -> Int32 {
  self.count_val
}

///|
/// Monotonic transition sequence counter incremented on non-redundant `down`,
/// `up`, and `clear`.
pub fn HeldKeySet::seq(self : HeldKeySet) -> UInt64 {
  self.seq_val
}

///|
/// Snapshot currently held physical key codes in slot order.
pub fn HeldKeySet::keys_snapshot(self : HeldKeySet) -> Array[Int32] {
  let out : Array[Int32] = []
  for i = 0; i < held_key_max_slots; i = i + 1 {
    if self.occupied[i] {
      out.push(self.keys[i])
    }
  }
  out
}

///|
/// Return `true` when Win32 virtual key `vk` is a keyboard modifier key
/// (`VK_SHIFT`, `VK_CONTROL`, `VK_MENU`, `VK_CAPITAL`, `VK_LWIN`/`VK_RWIN`,
/// `VK_LSHIFT`..`VK_RMENU`).
pub fn win32_is_modifier_vk(vk : Int32) -> Bool {
  match vk {
    0x10
    | 0x11
    | 0x12
    | 0x14
    | 0x5B
    | 0x5C
    | 0xA0
    | 0xA1
    | 0xA2
    | 0xA3
    | 0xA4
    | 0xA5 => true
    _ => false
  }
}

///|
/// Pair Win32 key events into a stable physical key identifier.
///
/// Uses the 9-bit hardware scancode (`(extended ? 0x100 : 0) | (scancode & 0xFF)`)
/// whenever a non-zero hardware scancode is present so that an IME-intercepted
/// `WM_KEYDOWN(VK_PROCESSKEY = 0xE5)` and the corresponding `WM_KEYUP(real_vk)`
/// share the exact same physical key identity and never leave stuck keys when
/// IME toggles mid-press. Falls back to `0x10000 | (vk & 0xFFFF)` for synthetic
/// events without a scancode.
pub fn win32_phys_key(vk : Int32, scancode : Int32, extended : Bool) -> Int32 {
  let ext_bit : Int32 = if extended { 0x100 } else { 0 }
  let sc9 = (scancode & 0xFF) | ext_bit
  if sc9 != 0 {
    sc9
  } else {
    0x10000 | (vk & 0xFFFF)
  }
}
