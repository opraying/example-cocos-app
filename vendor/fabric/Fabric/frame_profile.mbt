///|
/// Zero-allocation-friendly pure-MoonBit (`native+js`) frame stage telemetry
/// (`FrameSample`, `FrameProfileSummary`, and fixed-ring `FrameProfiler`).

///|
/// Default rolling ring-buffer capacity (120 frames = 1s at 120Hz / 2s at 60Hz).
pub const DEFAULT_FRAME_PROFILE_CAPACITY : Int32 = 120

///|
/// CPU frame budget for 60Hz rendering in microseconds (`8000us` = 8ms).
pub const BUDGET_60HZ_US : Int64 = 8000L

///|
/// CPU frame budget for 120Hz rendering in microseconds (`4000us` = 4ms).
pub const BUDGET_120HZ_US : Int64 = 4000L

///|
fn clamp_nonneg_i64(v : Int64) -> Int64 {
  @FabricKernel.runtime_clamp_nonneg_i64(v)
}

///|
fn clamp_nonneg_i32(v : Int32) -> Int32 {
  if v < 0 {
    0
  } else {
    v
  }
}

///|
/// Per-frame stage timings (in microseconds) and commit/recycling counters.
#derive(Eq, @debug.Debug)
pub(all) struct FrameSample {
  input_us : Int64
  reconcile_us : Int64
  style_us : Int64
  layout_us : Int64
  commit_us : Int64
  total_us : Int64
  layout_skipped : Bool
  nodes_patched : Int32
  nodes_created : Int32
  nodes_recycled : Int32
  main_instructions : UInt64
}

///|
/// Construct a zeroed `FrameSample`.
pub fn FrameSample::zero() -> FrameSample {
  {
    input_us: 0L,
    reconcile_us: 0L,
    style_us: 0L,
    layout_us: 0L,
    commit_us: 0L,
    total_us: 0L,
    layout_skipped: false,
    nodes_patched: 0,
    nodes_created: 0,
    nodes_recycled: 0,
    main_instructions: 0UL,
  }
}

///|
/// Construct a normalized `FrameSample`, clamping negative inputs to zero.
/// When `total_us` is omitted, it defaults to the sum of the five stage durations.
pub fn FrameSample::new(
  input_us~ : Int64 = 0L,
  reconcile_us~ : Int64 = 0L,
  style_us~ : Int64 = 0L,
  layout_us~ : Int64 = 0L,
  commit_us~ : Int64 = 0L,
  total_us? : Int64,
  layout_skipped~ : Bool = false,
  nodes_patched~ : Int32 = 0,
  nodes_created~ : Int32 = 0,
  nodes_recycled~ : Int32 = 0,
  main_instructions~ : UInt64 = 0UL,
) -> FrameSample {
  let inp = clamp_nonneg_i64(input_us)
  let rec = clamp_nonneg_i64(reconcile_us)
  let sty = clamp_nonneg_i64(style_us)
  let lay = clamp_nonneg_i64(layout_us)
  let com = clamp_nonneg_i64(commit_us)
  let tot = match total_us {
    Some(v) => clamp_nonneg_i64(v)
    None => inp + rec + sty + lay + com
  }
  {
    input_us: inp,
    reconcile_us: rec,
    style_us: sty,
    layout_us: lay,
    commit_us: com,
    total_us: tot,
    layout_skipped,
    nodes_patched: clamp_nonneg_i32(nodes_patched),
    nodes_created: clamp_nonneg_i32(nodes_created),
    nodes_recycled: clamp_nonneg_i32(nodes_recycled),
    main_instructions,
  }
}

///|
/// Return the sum of the five attributed pipeline stages (`input + reconcile + style + layout + commit`).
pub fn FrameSample::accounted_us(self : FrameSample) -> Int64 {
  self.input_us +
  self.reconcile_us +
  self.style_us +
  self.layout_us +
  self.commit_us
}

///|
/// Return the unattributed wall-clock residual (`max(0, total_us - accounted_us())`),
/// exposing host/OS/app time spent outside the five explicitly timed stages.
pub fn FrameSample::other_us(self : FrameSample) -> Int64 {
  clamp_nonneg_i64(self.total_us - self.accounted_us())
}

///|
/// Aggregated frame-timing percentiles, layout-skip rate, and 60Hz/120Hz budget
/// adherence over the active rolling window of `FrameProfiler`.
#derive(Eq, @debug.Debug)
pub(all) struct FrameProfileSummary {
  sample_count : Int32
  total_frames : Int64
  p50_us : Int64
  p95_us : Int64
  p99_us : Int64
  max_us : Int64
  avg_total_us : Double
  avg_input_us : Double
  avg_reconcile_us : Double
  avg_style_us : Double
  avg_layout_us : Double
  avg_commit_us : Double
  layout_skip_rate : Double
  layout_skipped_frames : Int32
  budget_60hz_rate : Double
  budget_120hz_rate : Double
  total_nodes_patched : Int64
  total_nodes_created : Int64
  total_nodes_recycled : Int64
  total_main_instructions : UInt64
  avg_main_instructions : Double
}

///|
/// Return an empty `FrameProfileSummary` with all counters and rates set to zero.
pub fn FrameProfileSummary::empty() -> FrameProfileSummary {
  {
    sample_count: 0,
    total_frames: 0L,
    p50_us: 0L,
    p95_us: 0L,
    p99_us: 0L,
    max_us: 0L,
    avg_total_us: 0.0,
    avg_input_us: 0.0,
    avg_reconcile_us: 0.0,
    avg_style_us: 0.0,
    avg_layout_us: 0.0,
    avg_commit_us: 0.0,
    layout_skip_rate: 0.0,
    layout_skipped_frames: 0,
    budget_60hz_rate: 0.0,
    budget_120hz_rate: 0.0,
    total_nodes_patched: 0L,
    total_nodes_created: 0L,
    total_nodes_recycled: 0L,
    total_main_instructions: 0UL,
    avg_main_instructions: 0.0,
  }
}

///|
/// Return the average unattributed wall-clock residual (`max(0.0, avg_total_us - sum(avg_stages))`).
pub fn FrameProfileSummary::avg_other_us(self : FrameProfileSummary) -> Double {
  let accounted = self.avg_input_us +
    self.avg_reconcile_us +
    self.avg_style_us +
    self.avg_layout_us +
    self.avg_commit_us
  let residual = self.avg_total_us - accounted
  if residual < 0.0 {
    0.0
  } else {
    residual
  }
}

///|
/// Fixed-capacity ring-buffer profiler storing frame stages in preallocated
/// structure-of-arrays `FixedArray` slots so `record()` and `summary()` perform
/// zero per-frame heap allocations on the hot path.
pub struct FrameProfiler {
  priv cap : Int32
  priv mut write_idx : Int32
  priv mut count : Int32
  priv mut total_frames : Int64
  priv input_us : FixedArray[Int64]
  priv reconcile_us : FixedArray[Int64]
  priv style_us : FixedArray[Int64]
  priv layout_us : FixedArray[Int64]
  priv commit_us : FixedArray[Int64]
  priv total_us : FixedArray[Int64]
  priv other_us : FixedArray[Int64]
  priv layout_skipped : FixedArray[Bool]
  priv nodes_patched : FixedArray[Int32]
  priv nodes_created : FixedArray[Int32]
  priv nodes_recycled : FixedArray[Int32]
  priv main_instructions : FixedArray[UInt64]
  priv scratch : FixedArray[Int64]
  priv phase_tracker : FramePhaseTracker
}

///|
/// Create a `FrameProfiler` with a fixed ring buffer of `capacity` frames
/// (clamped to `>= 1`, defaulting to `DEFAULT_FRAME_PROFILE_CAPACITY = 120`).
pub fn FrameProfiler::new(
  capacity~ : Int32 = DEFAULT_FRAME_PROFILE_CAPACITY,
) -> FrameProfiler {
  let cap = if capacity < 1 { 1 } else { capacity }
  {
    cap,
    write_idx: 0,
    count: 0,
    total_frames: 0L,
    input_us: FixedArray::make(cap, 0L),
    reconcile_us: FixedArray::make(cap, 0L),
    style_us: FixedArray::make(cap, 0L),
    layout_us: FixedArray::make(cap, 0L),
    commit_us: FixedArray::make(cap, 0L),
    total_us: FixedArray::make(cap, 0L),
    other_us: FixedArray::make(cap, 0L),
    layout_skipped: FixedArray::make(cap, false),
    nodes_patched: FixedArray::make(cap, 0),
    nodes_created: FixedArray::make(cap, 0),
    nodes_recycled: FixedArray::make(cap, 0),
    main_instructions: FixedArray::make(cap, 0UL),
    scratch: FixedArray::make(cap, 0L),
    phase_tracker: FramePhaseTracker::new(),
  }
}

///|
/// Return the fixed ring-buffer capacity of this profiler.
pub fn FrameProfiler::capacity(self : FrameProfiler) -> Int32 {
  self.cap
}

///|
/// Return the number of frames currently retained in the rolling window (`0..=capacity`).
pub fn FrameProfiler::len(self : FrameProfiler) -> Int32 {
  self.count
}

///|
/// Return the monotonic count of frames recorded since creation or last `reset()`.
pub fn FrameProfiler::total_frames(self : FrameProfiler) -> Int64 {
  self.total_frames
}

///|
/// Record a single frame's stage durations and node counters directly into the
/// preallocated ring buffer with zero heap allocations.
pub fn FrameProfiler::record(
  self : FrameProfiler,
  input_us~ : Int64 = 0L,
  reconcile_us~ : Int64 = 0L,
  style_us~ : Int64 = 0L,
  layout_us~ : Int64 = 0L,
  commit_us~ : Int64 = 0L,
  total_us? : Int64,
  layout_skipped~ : Bool = false,
  nodes_patched~ : Int32 = 0,
  nodes_created~ : Int32 = 0,
  nodes_recycled~ : Int32 = 0,
  main_instructions~ : UInt64 = 0UL,
) -> Unit {
  let inp = clamp_nonneg_i64(input_us)
  let rec = clamp_nonneg_i64(reconcile_us)
  let sty = clamp_nonneg_i64(style_us)
  let lay = clamp_nonneg_i64(layout_us)
  let com = clamp_nonneg_i64(commit_us)
  let tot = match total_us {
    Some(v) => clamp_nonneg_i64(v)
    None => inp + rec + sty + lay + com
  }
  let idx = self.write_idx
  self.input_us[idx] = inp
  self.reconcile_us[idx] = rec
  self.style_us[idx] = sty
  self.layout_us[idx] = lay
  self.commit_us[idx] = com
  self.total_us[idx] = tot
  self.other_us[idx] = clamp_nonneg_i64(tot - (inp + rec + sty + lay + com))
  self.layout_skipped[idx] = layout_skipped
  self.nodes_patched[idx] = clamp_nonneg_i32(nodes_patched)
  self.nodes_created[idx] = clamp_nonneg_i32(nodes_created)
  self.nodes_recycled[idx] = clamp_nonneg_i32(nodes_recycled)
  self.main_instructions[idx] = main_instructions
  let next_idx = idx + 1
  self.write_idx = if next_idx >= self.cap { 0 } else { next_idx }
  if self.count < self.cap {
    self.count += 1
  }
  self.total_frames += 1L
}

///|
/// Record an already-constructed `FrameSample` into the ring buffer without
/// additional heap allocations.
pub fn FrameProfiler::record_sample(
  self : FrameProfiler,
  sample : FrameSample,
) -> Unit {
  self.record(
    input_us=sample.input_us,
    reconcile_us=sample.reconcile_us,
    style_us=sample.style_us,
    layout_us=sample.layout_us,
    commit_us=sample.commit_us,
    total_us=sample.total_us,
    layout_skipped=sample.layout_skipped,
    nodes_patched=sample.nodes_patched,
    nodes_created=sample.nodes_created,
    nodes_recycled=sample.nodes_recycled,
    main_instructions=sample.main_instructions,
  )
}

///|
fn FrameProfiler::read_slot(self : FrameProfiler, slot : Int32) -> FrameSample {
  {
    input_us: self.input_us[slot],
    reconcile_us: self.reconcile_us[slot],
    style_us: self.style_us[slot],
    layout_us: self.layout_us[slot],
    commit_us: self.commit_us[slot],
    total_us: self.total_us[slot],
    layout_skipped: self.layout_skipped[slot],
    nodes_patched: self.nodes_patched[slot],
    nodes_created: self.nodes_created[slot],
    nodes_recycled: self.nodes_recycled[slot],
    main_instructions: self.main_instructions[slot],
  }
}

///|
/// Return the most recently recorded `FrameSample`, or `None` if empty.
pub fn FrameProfiler::latest(self : FrameProfiler) -> FrameSample? {
  if self.count == 0 {
    return None
  }
  let slot = if self.write_idx == 0 { self.cap - 1 } else { self.write_idx - 1 }
  Some(self.read_slot(slot))
}

///|
/// Return the sample at `index` in chronological order (`0` = oldest in window,
/// `len() - 1` = newest), or `None` when out of bounds.
pub fn FrameProfiler::sample_at(
  self : FrameProfiler,
  index : Int32,
) -> FrameSample? {
  if index < 0 || index >= self.count {
    return None
  }
  let oldest = if self.count < self.cap { 0 } else { self.write_idx }
  let raw = oldest + index
  let slot = if raw >= self.cap { raw - self.cap } else { raw }
  Some(self.read_slot(slot))
}

///|
/// Return the unattributed wall-clock residual (`other_us`) of the sample at
/// chronological `index`, or `None` when out of bounds.
pub fn FrameProfiler::other_us_at(
  self : FrameProfiler,
  index : Int32,
) -> Int64? {
  if index < 0 || index >= self.count {
    return None
  }
  let oldest = if self.count < self.cap { 0 } else { self.write_idx }
  let raw = oldest + index
  let slot = if raw >= self.cap { raw - self.cap } else { raw }
  Some(self.other_us[slot])
}

///|
/// Return the mean per-frame unattributed wall-clock residual (`other_us`)
/// across the active rolling window (`0.0` when empty).
pub fn FrameProfiler::avg_other_us(self : FrameProfiler) -> Double {
  let n = self.count
  if n == 0 {
    return 0.0
  }
  let mut sum = 0L
  for i in 0..<n {
    sum += self.other_us[i]
  }
  sum.to_double() / n.to_double()
}

///|
/// Return the maximum per-frame unattributed wall-clock residual (`other_us`)
/// in the active rolling window (`0L` when empty).
pub fn FrameProfiler::max_other_us(self : FrameProfiler) -> Int64 {
  let n = self.count
  if n == 0 {
    return 0L
  }
  let mut hi = 0L
  for i in 0..<n {
    if self.other_us[i] > hi {
      hi = self.other_us[i]
    }
  }
  hi
}

///|
/// Reset recorded frames and counters while retaining the preallocated buffers.
pub fn FrameProfiler::reset(self : FrameProfiler) -> Unit {
  self.write_idx = 0
  self.count = 0
  self.total_frames = 0L
  self.phase_tracker.reset()
}

///|
fn sift_down_i64(
  arr : FixedArray[Int64],
  start : Int32,
  end_excl : Int32,
) -> Unit {
  let mut root = start
  for ;; {
    let left = root * 2 + 1
    if left >= end_excl {
      break
    }
    let mut swap_idx = root
    if arr[swap_idx] < arr[left] {
      swap_idx = left
    }
    let right = left + 1
    if right < end_excl && arr[swap_idx] < arr[right] {
      swap_idx = right
    }
    if swap_idx == root {
      break
    }
    let tmp = arr[root]
    arr[root] = arr[swap_idx]
    arr[swap_idx] = tmp
    root = swap_idx
  }
}

///|
fn sort_i64_prefix(arr : FixedArray[Int64], n : Int32) -> Unit {
  if n <= 1 {
    return
  }
  let mut start = (n - 2) / 2
  for ;; {
    sift_down_i64(arr, start, n)
    if start == 0 {
      break
    }
    start = start - 1
  }
  let mut end_excl = n
  while end_excl > 1 {
    end_excl = end_excl - 1
    let tmp = arr[0]
    arr[0] = arr[end_excl]
    arr[end_excl] = tmp
    sift_down_i64(arr, 0, end_excl)
  }
}

///|
fn percentile_sorted_i64(
  sorted : FixedArray[Int64],
  n : Int32,
  pct : Int32,
) -> Int64 {
  if n <= 0 {
    return 0L
  }
  let rank = (pct.to_int64() * n.to_int64() + 99L) / 100L - 1L
  let idx = if rank < 0L {
    0
  } else if rank >= n.to_int64() {
    n - 1
  } else {
    rank.to_int()
  }
  sorted[idx]
}

///|
/// Compute nearest-rank p50/p95/p99 percentiles, per-stage averages, layout-skip
/// rate, and 60Hz (`<= 8000us`) / 120Hz (`<= 4000us`) budget pass rates over the
/// active rolling window using the preallocated scratch buffer.
pub fn FrameProfiler::summary(self : FrameProfiler) -> FrameProfileSummary {
  let n = self.count
  if n == 0 {
    return { ..FrameProfileSummary::empty(), total_frames: self.total_frames, }
  }
  let mut sum_input = 0L
  let mut sum_reconcile = 0L
  let mut sum_style = 0L
  let mut sum_layout = 0L
  let mut sum_commit = 0L
  let mut sum_total = 0L
  let mut skipped = 0
  let mut within_60hz = 0
  let mut within_120hz = 0
  let mut sum_patched = 0L
  let mut sum_created = 0L
  let mut sum_recycled = 0L
  let mut sum_instructions = 0UL
  for i in 0..<n {
    let tot = self.total_us[i]
    self.scratch[i] = tot
    sum_input += self.input_us[i]
    sum_reconcile += self.reconcile_us[i]
    sum_style += self.style_us[i]
    sum_layout += self.layout_us[i]
    sum_commit += self.commit_us[i]
    sum_total += tot
    if self.layout_skipped[i] {
      skipped += 1
    }
    if tot <= BUDGET_60HZ_US {
      within_60hz += 1
    }
    if tot <= BUDGET_120HZ_US {
      within_120hz += 1
    }
    sum_patched += self.nodes_patched[i].to_int64()
    sum_created += self.nodes_created[i].to_int64()
    sum_recycled += self.nodes_recycled[i].to_int64()
    sum_instructions += self.main_instructions[i]
  }
  sort_i64_prefix(self.scratch, n)
  let inv = 1.0 / n.to_double()
  {
    sample_count: n,
    total_frames: self.total_frames,
    p50_us: percentile_sorted_i64(self.scratch, n, 50),
    p95_us: percentile_sorted_i64(self.scratch, n, 95),
    p99_us: percentile_sorted_i64(self.scratch, n, 99),
    max_us: self.scratch[n - 1],
    avg_total_us: sum_total.to_double() * inv,
    avg_input_us: sum_input.to_double() * inv,
    avg_reconcile_us: sum_reconcile.to_double() * inv,
    avg_style_us: sum_style.to_double() * inv,
    avg_layout_us: sum_layout.to_double() * inv,
    avg_commit_us: sum_commit.to_double() * inv,
    layout_skip_rate: skipped.to_double() * inv,
    layout_skipped_frames: skipped,
    budget_60hz_rate: within_60hz.to_double() * inv,
    budget_120hz_rate: within_120hz.to_double() * inv,
    total_nodes_patched: sum_patched,
    total_nodes_created: sum_created,
    total_nodes_recycled: sum_recycled,
    total_main_instructions: sum_instructions,
    avg_main_instructions: sum_instructions.to_double() * inv,
  }
}
