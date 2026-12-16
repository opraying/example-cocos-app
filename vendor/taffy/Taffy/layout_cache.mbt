/// - **Overlay**: c-procedural — Taffy 0.16.0 9-slot bit-packed `UInt64` `LayoutCache` (1 PerformLayout + 8 Measure slots, inline slot 0 + packed overflow, per-slot packed 3-bit `CacheMode` preventing mode-change thrashing, single-axis reuse, second-chance clock eviction).

///|
#valtype
priv struct MeasureSize {
  width : Double
  height : Double
  baseline : Double
}

///|
#inline
fn MeasureSize::miss() -> MeasureSize {
  { width: 0.0 / 0.0, height: 0.0, baseline: 0.0 / 0.0, }
}

///|
#inline
fn MeasureSize::is_hit(self : MeasureSize) -> Bool {
  !self.width.is_nan()
}

///|
#inline
fn MeasureSize::from_output(out : LayoutOutput) -> MeasureSize {
  let bl = match out.first_baseline {
    Some(b) => b
    None => 0.0 / 0.0
  }
  { width: out.width, height: out.height, baseline: bl, }
}

///|
/// Number of `ComputeSize` measure slots per node (plus 1 `PerformLayout` slot = 9 total).
pub const CACHE_MEASURE_SLOTS : Int32 = 8

///|
const CACHE_F32_MAX_BITS : UInt32 = 0x7F7FFFFFU

///|
const CACHE_F32_POS_INF : UInt32 = 0x7F800000U

///|
const CACHE_F32_NEG_INF : UInt32 = 0xFF800000U

///|
const CACHE_SIGN_BIT_1 : UInt64 = 0x80000000_00000000UL

///|
const CACHE_SIGN_BIT_2 : UInt64 = 0x00000000_80000000UL

///|
const CACHE_BOTH_SIGN_BITS : UInt64 = 0x80000000_80000000UL

///|
const CACHE_NON_SIGN_MASK : UInt64 = 0x7FFFFFFF_7FFFFFFFUL

///|
let cache_empty_u64 : FixedArray[UInt64] = FixedArray::make(0, 0UL)

///|
let cache_empty_f64 : FixedArray[Double] = FixedArray::make(0, 0.0)

///|
fn f64_to_nonneg_f32_bits(v : Double) -> UInt32 {
  if v.is_nan() {
    return 0U
  }
  let clamped = if v < 0.0 { 0.0 } else { v }
  let bits = Float::from_double(clamped).reinterpret_as_uint() & 0x7FFFFFFFU
  if bits >= CACHE_F32_POS_INF {
    CACHE_F32_MAX_BITS
  } else {
    bits
  }
}

///|
fn option_f64_cache_key(v : Double?) -> UInt32 {
  match v {
    Some(x) => f64_to_nonneg_f32_bits(x)
    None => CACHE_F32_POS_INF
  }
}

///|
fn avail_space_cache_key(avs : AvailableSpace) -> UInt32 {
  match avs {
    Definite(v) => f64_to_nonneg_f32_bits(v) | 0x80000000U
    MinContent => CACHE_F32_NEG_INF
    MaxContent => CACHE_F32_POS_INF
  }
}

///|
fn mixed_axis_cache_key(kd : Double?, avs : AvailableSpace) -> UInt32 {
  match kd {
    Some(v) => f64_to_nonneg_f32_bits(v)
    None => avail_space_cache_key(avs)
  }
}

///|
/// Compute the bit-packed `(kd_available_space, parent_size_with_axis)` `UInt64` cache keys
/// for a `LayoutInput` (mirroring Taffy 0.16.0 `CacheKey`).
pub fn cache_key_bits(input : LayoutInput) -> (UInt64, UInt64) {
  (cache_kd_key(input), cache_parent_key(input))
}

///|
/// Known-dimension / available-space half of `cache_key_bits` (no tuple, used
/// by `LayoutCache::get` / `store` on every child layout).
#inline
fn cache_kd_key(input : LayoutInput) -> UInt64 {
  let kd_hi = mixed_axis_cache_key(input.known_width, input.available.width).to_uint64()
  let kd_lo = mixed_axis_cache_key(input.known_height, input.available.height).to_uint64()
  (kd_hi << 32) | kd_lo
}

///|
#inline
fn cache_axis_bits(axis : RequestedAxis) -> UInt64 {
  match axis {
    Horizontal => CACHE_SIGN_BIT_1
    Vertical => CACHE_SIGN_BIT_2
    Both => CACHE_BOTH_SIGN_BITS
  }
}

///|
/// Packed per-node flags stored in unused upper bits 24..27 of `LayoutCache.measure_modes`
/// (slots 0..7 occupy bits 0..23). Zero `.mbti` struct change.
const NODE_FLAG_STYLE_VALID : UInt32 = 0x0100_0000U

///|
const NODE_FLAG_DEPS_PARENT : UInt32 = 0x0200_0000U

///|
const NODE_FLAG_LEAF_MODE_IRREL : UInt32 = 0x0400_0000U

///|
const NODE_FLAG_LAST_SYNCED : UInt32 = 0x0800_0000U

///|
const NODE_STYLE_FLAGS_MASK : UInt32 = 0x0700_0000U

///|
const NODE_LAST_SYNCED_CLEAR_MASK : UInt32 = 0xF7FF_FFFFU

///|
#inline
fn opt_f64_cache_key(v : OptF64) -> UInt32 {
  if v.is_some() {
    f64_to_nonneg_f32_bits(v.0)
  } else {
    CACHE_F32_POS_INF
  }
}

///|
#inline
fn compact_avail_cache_key(avs : CompactAvail) -> UInt32 {
  if avs.tag == 0 {
    f64_to_nonneg_f32_bits(avs.val) | 0x80000000U
  } else if avs.tag == 1 {
    CACHE_F32_NEG_INF
  } else {
    CACHE_F32_POS_INF
  }
}

///|
#inline
fn mixed_axis_cache_key_fast(kd : OptF64, avs : CompactAvail) -> UInt32 {
  if kd.is_some() {
    f64_to_nonneg_f32_bits(kd.0)
  } else {
    compact_avail_cache_key(avs)
  }
}

///|
#inline
fn cache_kd_key_fast(
  known_width : OptF64,
  known_height : OptF64,
  avail_width : CompactAvail,
  avail_height : CompactAvail,
) -> UInt64 {
  let kd_hi = mixed_axis_cache_key_fast(known_width, avail_width).to_uint64()
  let kd_lo = mixed_axis_cache_key_fast(known_height, avail_height).to_uint64()
  (kd_hi << 32) | kd_lo
}

///|
#inline
fn cache_parent_key_fast(
  parent_width : OptF64,
  parent_height : OptF64,
  axis : RequestedAxis,
) -> UInt64 {
  let pw_hi = opt_f64_cache_key(parent_width).to_uint64()
  let ph_lo = opt_f64_cache_key(parent_height).to_uint64()
  (((pw_hi << 32) | ph_lo) & CACHE_NON_SIGN_MASK) | cache_axis_bits(axis)
}

///|
#inline
fn cache_parent_key_dropped_fast(axis : RequestedAxis) -> UInt64 {
  let none_half = CACHE_F32_POS_INF.to_uint64()
  (((none_half << 32) | none_half) & CACHE_NON_SIGN_MASK) |
  cache_axis_bits(axis)
}

///|
#inline
fn cache_mode_bits_fast(
  sizing_mode : SizingMode,
  collapsible_top : Bool,
  collapsible_bottom : Bool,
) -> UInt32 {
  @TaffyKernel.cache_pack_mode(
    sizing_mode == InherentSize,
    collapsible_top,
    collapsible_bottom,
  ).reinterpret_as_uint()
}

///|
/// Parent-size + requested-axis half of `cache_key_bits`.
#inline
fn cache_parent_key(input : LayoutInput) -> UInt64 {
  let pw_hi = option_f64_cache_key(input.parent_width).to_uint64()
  let ph_lo = option_f64_cache_key(input.parent_height).to_uint64()
  (((pw_hi << 32) | ph_lo) & CACHE_NON_SIGN_MASK) | cache_axis_bits(input.axis)
}

///|
#inline
fn cache_parent_key_dropped(input : LayoutInput) -> UInt64 {
  let none_half = CACHE_F32_POS_INF.to_uint64()
  (((none_half << 32) | none_half) & CACHE_NON_SIGN_MASK) |
  cache_axis_bits(input.axis)
}

///|
#inline
fn cache_parent_key_with_both(parent_key : UInt64) -> UInt64 {
  (parent_key & CACHE_NON_SIGN_MASK) | CACHE_BOTH_SIGN_BITS
}

///|
/// Compute the bit-packed 3-bit `CacheMode` word for a `LayoutInput` (`SizingMode` + collapsible flags).
#inline
pub fn cache_mode_bits(input : LayoutInput) -> UInt32 {
  @TaffyKernel.cache_pack_mode(
    input.sizing_mode == InherentSize,
    input.collapsible_top,
    input.collapsible_bottom,
  ).reinterpret_as_uint()
}

///|
fn cache_axis_valid_for(
  entry_parent_key : UInt64,
  query_parent_key : UInt64,
) -> Bool {
  let entry_axis = entry_parent_key & CACHE_BOTH_SIGN_BITS
  entry_axis == CACHE_BOTH_SIGN_BITS ||
  entry_axis == (query_parent_key & CACHE_BOTH_SIGN_BITS)
}

///|
/// Taffy 0.16.0 9-slot per-node layout cache:
/// - 1 `PerformLayout` slot storing the full `LayoutOutput` + its 3-bit `CacheMode`
/// - 8 `ComputeSize` measure slots (slot 0 inline scalars + slots 1..7 lazily packed into
///   2 `FixedArray`s) with per-slot 3-bit `CacheMode` packed into a single 24-bit `UInt`
///   so mixed `ContentSize`/`InherentSize` queries never evict each other
/// - Bit-packed `UInt64` keys, single-axis/dual-axis `RequestedAxis` reuse, and clock eviction.
#unsafe_cycle_free
pub(all) struct LayoutCache {
  mut is_empty_flag : Bool
  mut has_final : Bool
  mut final_mode : UInt32
  mut final_kd_key : UInt64
  mut final_parent_key : UInt64
  mut final_output : LayoutOutput?
  mut measure_valid_mask : UInt32
  mut recently_used : UInt32
  mut next_measure_entry : Int32
  mut measure_has_baseline : UInt32
  /// Per-slot 3-bit `CacheMode` packed for slots 0..7 (`(measure_modes >> (slot * 3)) & 7U`).
  mut measure_modes : UInt32
  // Inline measure slot 0 (zero heap array allocation for the common 1-measure case).
  mut m0_kd_key : UInt64
  mut m0_parent_key : UInt64
  mut m0_w : Double
  mut m0_h : Double
  mut m0_baseline : Double
  // Packed overflow slots 1..7: keys = [kd_1, par_1, ..., kd_7, par_7] (len 14),
  // vals = [w_1, h_1, bl_1, ..., w_7, h_7, bl_7] (len 21).
  mut overflow_keys : FixedArray[UInt64]
  mut overflow_vals : FixedArray[Double]
}

///|
/// Create a new empty 9-slot `LayoutCache` with zero heap array allocations.
pub fn LayoutCache::new() -> LayoutCache {
  {
    is_empty_flag: true,
    has_final: false,
    final_mode: 0U,
    final_kd_key: 0UL,
    final_parent_key: 0UL,
    final_output: None,
    measure_valid_mask: 0U,
    recently_used: 0U,
    next_measure_entry: 0,
    measure_has_baseline: 0U,
    measure_modes: 0U,
    m0_kd_key: 0UL,
    m0_parent_key: 0UL,
    m0_w: 0.0,
    m0_h: 0.0,
    m0_baseline: 0.0,
    overflow_keys: cache_empty_u64,
    overflow_vals: cache_empty_f64,
  }
}

///|
fn LayoutCache::ensure_overflow_slots(self : LayoutCache) -> Unit {
  if self.overflow_keys.length() == 0 {
    self.overflow_keys = FixedArray::make((CACHE_MEASURE_SLOTS - 1) * 2, 0UL)
    self.overflow_vals = FixedArray::make((CACHE_MEASURE_SLOTS - 1) * 3, 0.0)
  }
}

///|
/// Return `true` when neither the `PerformLayout` slot nor any of the 8 measure slots is populated.
pub fn LayoutCache::is_empty(self : LayoutCache) -> Bool {
  !self.has_final && self.measure_valid_mask == 0U
}

///|
/// Clear all 9 cache slots without reallocating backing buffers.
pub fn LayoutCache::clear(self : LayoutCache) -> Unit {
  if self.is_empty_flag {
    return
  }
  self.is_empty_flag = true
  self.has_final = false
  self.final_output = None
  self.measure_valid_mask = 0U
  self.recently_used = 0U
  self.next_measure_entry = 0
  self.measure_has_baseline = 0U
  self.measure_modes = self.measure_modes & NODE_STYLE_FLAGS_MASK
}

///|
fn LayoutCache::clear_final_only(self : LayoutCache) -> Unit {
  self.measure_modes = self.measure_modes & NODE_LAST_SYNCED_CLEAR_MASK
  if !self.has_final {
    return
  }
  self.has_final = false
  self.final_output = None
  if self.measure_valid_mask == 0U {
    self.is_empty_flag = true
  }
}

///|
/// Look up a cached `LayoutOutput` for `input` with zero heap allocation on miss or `PerformLayout` hit.
pub fn LayoutCache::get(
  self : LayoutCache,
  input : LayoutInput,
) -> LayoutOutput? {
  if self.is_empty_flag {
    return None
  }
  self.get_keys(
    input.run_mode,
    cache_mode_bits(input),
    cache_kd_key(input),
    cache_parent_key(input),
  )
}

///|
fn LayoutCache::get_keys(
  self : LayoutCache,
  run_mode : RunMode,
  mode : UInt32,
  kd_key : UInt64,
  parent_key : UInt64,
) -> LayoutOutput? {
  if self.is_empty_flag {
    return None
  }
  match run_mode {
    PerformLayout =>
      if self.has_final &&
        self.final_mode == mode &&
        self.final_kd_key == kd_key &&
        self.final_parent_key == parent_key {
        self.final_output
      } else {
        None
      }
    ComputeSize => {
      let q_parent_dims = parent_key & CACHE_NON_SIGN_MASK
      if self.has_final &&
        self.final_mode == mode &&
        self.final_kd_key == kd_key &&
        (self.final_parent_key & CACHE_NON_SIGN_MASK) == q_parent_dims {
        return self.final_output
      }
      let valid = self.measure_valid_mask
      if valid == 0U {
        return None
      }
      // Fast inline check on slot 0.
      if (valid & 1U) != 0U &&
        (self.measure_modes & 7U) == mode &&
        self.m0_kd_key == kd_key &&
        (self.m0_parent_key & CACHE_NON_SIGN_MASK) == q_parent_dims &&
        cache_axis_valid_for(self.m0_parent_key, parent_key) {
        self.recently_used = self.recently_used | 1U
        let bl : Double? = if (self.measure_has_baseline & 1U) != 0U {
          Some(self.m0_baseline)
        } else {
          None
        }
        return Some(
          LayoutOutput::with_baseline(width=self.m0_w, height=self.m0_h, bl),
        )
      }
      if (valid & 0xFEU) == 0U ||
        self.overflow_keys.length() != 14 ||
        self.overflow_vals.length() != 21 {
        return None
      }
      let mut i = 1
      while i < CACHE_MEASURE_SLOTS {
        let bit = 1U << i
        if (valid & bit) != 0U &&
          ((self.measure_modes >> @TaffyKernel.cache_mode_shift(i)) & 7U) ==
          mode {
          let ko = @TaffyKernel.cache_overflow_key_offset(i)
          // SAFETY: `1 <= i < 8` implies `0 <= ko <= 12` and `self.overflow_keys.length() == 14`.
          let e_parent = self.overflow_keys.unsafe_get(ko + 1)
          if self.overflow_keys.unsafe_get(ko) == kd_key &&
            (e_parent & CACHE_NON_SIGN_MASK) == q_parent_dims &&
            cache_axis_valid_for(e_parent, parent_key) {
            self.recently_used = self.recently_used | bit
            let vo = @TaffyKernel.cache_overflow_val_offset(i)
            // SAFETY: `1 <= i < 8` implies `0 <= vo <= 18` and `self.overflow_vals.length() == 21`.
            let bl : Double? = if (self.measure_has_baseline & bit) != 0U {
              Some(self.overflow_vals.unsafe_get(vo + 2))
            } else {
              None
            }
            return Some(
              LayoutOutput::with_baseline(
                width=self.overflow_vals.unsafe_get(vo),
                height=self.overflow_vals.unsafe_get(vo + 1),
                bl,
              ),
            )
          }
        }
        i = i + 1
      }
      None
    }
    PerformHiddenLayout => None
  }
}

///|
fn LayoutCache::get_measure_keys(
  self : LayoutCache,
  mode : UInt32,
  kd_key : UInt64,
  parent_key : UInt64,
) -> MeasureSize {
  if self.is_empty_flag {
    return MeasureSize::miss()
  }
  let q_parent_dims = parent_key & CACHE_NON_SIGN_MASK
  if self.has_final &&
    self.final_mode == mode &&
    self.final_kd_key == kd_key &&
    (self.final_parent_key & CACHE_NON_SIGN_MASK) == q_parent_dims {
    match self.final_output {
      Some(out) => return MeasureSize::from_output(out)
      None => ()
    }
  }
  let valid = self.measure_valid_mask
  if valid == 0U {
    return MeasureSize::miss()
  }
  if (valid & 1U) != 0U &&
    (self.measure_modes & 7U) == mode &&
    self.m0_kd_key == kd_key &&
    (self.m0_parent_key & CACHE_NON_SIGN_MASK) == q_parent_dims &&
    cache_axis_valid_for(self.m0_parent_key, parent_key) {
    self.recently_used = self.recently_used | 1U
    let bl = if (self.measure_has_baseline & 1U) != 0U {
      self.m0_baseline
    } else {
      0.0 / 0.0
    }
    return { width: self.m0_w, height: self.m0_h, baseline: bl, }
  }
  if (valid & 0xFEU) == 0U ||
    self.overflow_keys.length() != 14 ||
    self.overflow_vals.length() != 21 {
    return MeasureSize::miss()
  }
  let mut i = 1
  while i < CACHE_MEASURE_SLOTS {
    let bit = 1U << i
    if (valid & bit) != 0U &&
      ((self.measure_modes >> @TaffyKernel.cache_mode_shift(i)) & 7U) == mode {
      let ko = @TaffyKernel.cache_overflow_key_offset(i)
      // SAFETY: `1 <= i < 8` implies `0 <= ko <= 12` and `self.overflow_keys.length() == 14`.
      let e_parent = self.overflow_keys.unsafe_get(ko + 1)
      if self.overflow_keys.unsafe_get(ko) == kd_key &&
        (e_parent & CACHE_NON_SIGN_MASK) == q_parent_dims &&
        cache_axis_valid_for(e_parent, parent_key) {
        self.recently_used = self.recently_used | bit
        let vo = @TaffyKernel.cache_overflow_val_offset(i)
        // SAFETY: `1 <= i < 8` implies `0 <= vo <= 18` and `self.overflow_vals.length() == 21`.
        let bl = if (self.measure_has_baseline & bit) != 0U {
          self.overflow_vals.unsafe_get(vo + 2)
        } else {
          0.0 / 0.0
        }
        return {
          width: self.overflow_vals.unsafe_get(vo),
          height: self.overflow_vals.unsafe_get(vo + 1),
          baseline: bl,
        }
      }
    }
    i = i + 1
  }
  MeasureSize::miss()
}

///|
/// Store `output` for `input` into the 9-slot cache (with per-slot `CacheMode` and clock eviction).
pub fn LayoutCache::store(
  self : LayoutCache,
  input : LayoutInput,
  output : LayoutOutput,
) -> Unit {
  if input.run_mode == PerformHiddenLayout {
    return
  }
  self.store_keys(
    input.run_mode,
    cache_mode_bits(input),
    cache_kd_key(input),
    cache_parent_key(input),
    output,
  )
}

///|

///|
/// Store bare scalar measurement results into the 8-slot measure cache without
/// allocating a `LayoutOutput` or `Double?`.
fn LayoutCache::store_measure_scalars(
  self : LayoutCache,
  mode : UInt32,
  kd_key : UInt64,
  parent_key : UInt64,
  width : Double,
  height : Double,
  baseline : OptF64,
) -> Unit {
  self.is_empty_flag = false
  let valid = self.measure_valid_mask
  // Check existing exact-key + mode match on slot 0.
  if (valid & 1U) != 0U &&
    (self.measure_modes & 7U) == mode &&
    self.m0_kd_key == kd_key &&
    self.m0_parent_key == parent_key {
    self.m0_w = width
    self.m0_h = height
    if baseline.is_some() {
      self.measure_has_baseline = self.measure_has_baseline | 1U
      self.m0_baseline = baseline.0
    } else {
      self.measure_has_baseline = self.measure_has_baseline & 1U.lnot()
    }
    self.recently_used = self.recently_used | 1U
    return
  }
  // Check existing exact-key + mode match on overflow slots 1..7.
  if (valid & 0xFEU) != 0U &&
    self.overflow_keys.length() == 14 &&
    self.overflow_vals.length() == 21 {
    let mut i = 1
    while i < CACHE_MEASURE_SLOTS {
      let bit = 1U << i
      let ko = @TaffyKernel.cache_overflow_key_offset(i)
      // SAFETY: `1 <= i < 8` implies `0 <= ko <= 12` and `self.overflow_keys.length() == 14`.
      if (valid & bit) != 0U &&
        ((self.measure_modes >> @TaffyKernel.cache_mode_shift(i)) & 7U) == mode &&
        self.overflow_keys.unsafe_get(ko) == kd_key &&
        self.overflow_keys.unsafe_get(ko + 1) == parent_key {
        let vo = @TaffyKernel.cache_overflow_val_offset(i)
        // SAFETY: `1 <= i < 8` implies `0 <= vo <= 18` and `self.overflow_vals.length() == 21`.
        self.overflow_vals.unsafe_set(vo, width)
        self.overflow_vals.unsafe_set(vo + 1, height)
        if baseline.is_some() {
          self.measure_has_baseline = self.measure_has_baseline | bit
          self.overflow_vals.unsafe_set(vo + 2, baseline.0)
        } else {
          self.measure_has_baseline = self.measure_has_baseline & bit.lnot()
        }
        self.recently_used = self.recently_used | bit
        return
      }
      i = i + 1
    }
  }
  // Second-chance clock eviction over the 8 measure slots.
  while (self.recently_used & (1U << self.next_measure_entry)) != 0U {
    let bit = 1U << self.next_measure_entry
    self.recently_used = self.recently_used & bit.lnot()
    self.next_measure_entry = @TaffyKernel.cache_clock_advance(
      self.next_measure_entry,
    )
  }
  let idx = self.next_measure_entry
  let bit = 1U << idx
  let shift = @TaffyKernel.cache_mode_shift(idx)
  self.measure_modes = (self.measure_modes & (7U << shift).lnot()) |
    ((mode & 7U) << shift)
  if idx == 0 {
    self.m0_kd_key = kd_key
    self.m0_parent_key = parent_key
    self.m0_w = width
    self.m0_h = height
    if baseline.is_some() {
      self.measure_has_baseline = self.measure_has_baseline | 1U
      self.m0_baseline = baseline.0
    } else {
      self.measure_has_baseline = self.measure_has_baseline & 1U.lnot()
    }
  } else {
    self.ensure_overflow_slots()
    if self.overflow_keys.length() == 14 && self.overflow_vals.length() == 21 {
      let ko = @TaffyKernel.cache_overflow_key_offset(idx)
      let vo = @TaffyKernel.cache_overflow_val_offset(idx)
      // SAFETY: `1 <= idx < 8`, `overflow_keys.length() == 14`, `overflow_vals.length() == 21`.
      self.overflow_keys.unsafe_set(ko, kd_key)
      self.overflow_keys.unsafe_set(ko + 1, parent_key)
      self.overflow_vals.unsafe_set(vo, width)
      self.overflow_vals.unsafe_set(vo + 1, height)
      if baseline.is_some() {
        self.measure_has_baseline = self.measure_has_baseline | bit
        self.overflow_vals.unsafe_set(vo + 2, baseline.0)
      } else {
        self.measure_has_baseline = self.measure_has_baseline & bit.lnot()
      }
    }
  }
  self.measure_valid_mask = self.measure_valid_mask | bit
  self.recently_used = self.recently_used | bit
  self.next_measure_entry = @TaffyKernel.cache_clock_advance(idx)
}

///|
fn LayoutCache::store_keys(
  self : LayoutCache,
  run_mode : RunMode,
  mode : UInt32,
  kd_key : UInt64,
  parent_key : UInt64,
  output : LayoutOutput,
) -> Unit {
  if run_mode == PerformHiddenLayout {
    return
  }
  match run_mode {
    PerformLayout => {
      self.is_empty_flag = false
      self.has_final = true
      self.final_mode = mode
      self.final_kd_key = kd_key
      self.final_parent_key = parent_key
      self.final_output = Some(output)
      self.measure_modes = self.measure_modes & NODE_LAST_SYNCED_CLEAR_MASK
    }
    ComputeSize => {
      if output.margins_can_collapse_through ||
        output.top_margin_pos != 0.0 ||
        output.top_margin_neg != 0.0 ||
        output.bottom_margin_pos != 0.0 ||
        output.bottom_margin_neg != 0.0 {
        return
      }
      self.store_measure_scalars(
        mode,
        kd_key,
        parent_key,
        output.width,
        output.height,
        OptF64::from_opt(output.first_baseline),
      )
    }
    PerformHiddenLayout => ()
  }
}
