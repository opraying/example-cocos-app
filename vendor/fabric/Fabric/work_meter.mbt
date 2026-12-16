///|
/// Zero-allocation monotone performance counters (`WorkMeter`), re-entry-safe
/// exclusive segment nesting, cursor-based delta reading (`WorkCursor`),
/// injectable test clock, and zero-overhead disabled mode (`native+js`, zero FFI).

///|
/// Number of distinct monotone counters tracked by `WorkMeter`.
pub const WORK_COUNTER_COUNT : Int32 = 9

///|
/// Maximum segment nesting depth tracked on the fixed stack before overflow counting.
pub const MAX_WORK_SEG_DEPTH : Int32 = 16

///|
/// Monotone work counter categories tracked by `WorkMeter` and `WorkCursor`.
#derive(Eq, @debug.Debug)
pub(all) enum WorkCounter {
  Segs
  Effects
  LayoutPasses
  RebuildFrames
  RepaintFrames
  VisualOnlyFrames
  QuietFrames
  ListReconciles
  Reentered
}

///|
/// Return the fixed slot index (`0..<WORK_COUNTER_COUNT`) for this counter.
pub fn WorkCounter::index(self : WorkCounter) -> Int32 {
  match self {
    Segs => 0
    Effects => 1
    LayoutPasses => 2
    RebuildFrames => 3
    RepaintFrames => 4
    VisualOnlyFrames => 5
    QuietFrames => 6
    ListReconciles => 7
    Reentered => 8
  }
}

///|
/// Immutable snapshot or cursor delta of all `WorkMeter` monotone counters and
/// non-overlapping active segment time.
#derive(Eq, @debug.Debug)
pub(all) struct WorkSnapshot {
  segs : Int64
  effects : Int64
  layout_passes : Int64
  rebuild_frames : Int64
  repaint_frames : Int64
  visual_only_frames : Int64
  quiet_frames : Int64
  list_reconciles : Int64
  reentered : Int64
  seg_time : Int64
}

///|
/// Construct a zeroed `WorkSnapshot`.
pub fn WorkSnapshot::zero() -> WorkSnapshot {
  {
    segs: 0L,
    effects: 0L,
    layout_passes: 0L,
    rebuild_frames: 0L,
    repaint_frames: 0L,
    visual_only_frames: 0L,
    quiet_frames: 0L,
    list_reconciles: 0L,
    reentered: 0L,
    seg_time: 0L,
  }
}

///|
/// Read the value of `counter` from this snapshot.
pub fn WorkSnapshot::get(self : WorkSnapshot, counter : WorkCounter) -> Int64 {
  match counter {
    Segs => self.segs
    Effects => self.effects
    LayoutPasses => self.layout_passes
    RebuildFrames => self.rebuild_frames
    RepaintFrames => self.repaint_frames
    VisualOnlyFrames => self.visual_only_frames
    QuietFrames => self.quiet_frames
    ListReconciles => self.list_reconciles
    Reentered => self.reentered
  }
}

///|
/// Return `true` when every counter and `seg_time` in this snapshot is `0L`.
pub fn WorkSnapshot::is_zero(self : WorkSnapshot) -> Bool {
  self.segs == 0L &&
  self.effects == 0L &&
  self.layout_passes == 0L &&
  self.rebuild_frames == 0L &&
  self.repaint_frames == 0L &&
  self.visual_only_frames == 0L &&
  self.quiet_frames == 0L &&
  self.list_reconciles == 0L &&
  self.reentered == 0L &&
  self.seg_time == 0L
}

///|
/// Zero-allocation monotone performance meter with re-entry-safe segment
/// nesting, injectable test clock, and zero overhead when disabled.
pub struct WorkMeter {
  priv mut enabled : Bool
  priv clock : () -> Int64
  priv counters : FixedArray[Int64]
  priv seg_starts : FixedArray[Int64]
  priv mut seg_depth : Int32
  priv mut overflow_depth : Int32
  priv mut last_tick : Int64
  priv mut seg_time : Int64
}

///|
/// Construct a `WorkMeter` with optional `enabled` flag and injectable `clock`.
pub fn WorkMeter::new(
  enabled~ : Bool = true,
  clock~ : () -> Int64 = fn() { 0L },
) -> WorkMeter {
  {
    enabled,
    clock,
    counters: FixedArray::make(WORK_COUNTER_COUNT, 0L),
    seg_starts: FixedArray::make(MAX_WORK_SEG_DEPTH, 0L),
    seg_depth: 0,
    overflow_depth: 0,
    last_tick: 0L,
    seg_time: 0L,
  }
}

///|
/// Construct a disabled `WorkMeter` (all operations execute with zero overhead).
pub fn WorkMeter::disabled() -> WorkMeter {
  WorkMeter::new(enabled=false)
}

///|
/// Return `true` when instrumentation is currently enabled on this meter.
pub fn WorkMeter::is_enabled(self : WorkMeter) -> Bool {
  self.enabled
}

///|
/// Enable or disable instrumentation at runtime.
pub fn WorkMeter::set_enabled(self : WorkMeter, enabled : Bool) -> Unit {
  self.enabled = enabled
}

///|
/// Read the current monotone value of `counter`.
pub fn WorkMeter::count(self : WorkMeter, counter : WorkCounter) -> Int64 {
  self.counters[counter.index()]
}

///|
/// Return total non-overlapping active segment time accumulated by this meter.
pub fn WorkMeter::seg_time(self : WorkMeter) -> Int64 {
  self.seg_time
}

///|
/// Return the current segment nesting depth (`0` when idle).
pub fn WorkMeter::seg_depth(self : WorkMeter) -> Int32 {
  self.seg_depth + self.overflow_depth
}

///|
/// Increment `counter` by `delta` (clamped to positive deltas; zero-overhead no-op when disabled).
pub fn WorkMeter::bump(
  self : WorkMeter,
  counter : WorkCounter,
  delta~ : Int64 = 1L,
) -> Unit {
  if !self.enabled {
    return
  }
  let idx = counter.index()
  // Proved monotone bump (`runtime_counter_bump`): non-positive deltas
  // are ignored, positive deltas add exactly.
  self.counters[idx] = @FabricKernel.runtime_counter_bump(
    self.counters[idx],
    delta,
  )
}

///|
/// Enter a segment at explicit timestamp `now`, recording re-entry when already
/// inside an active segment and attributing outer elapsed time without double counting.
pub fn WorkMeter::begin_seg_at(self : WorkMeter, now : Int64) -> Unit {
  if !self.enabled {
    return
  }
  let seg_idx = Segs.index()
  self.counters[seg_idx] += 1L
  let total_depth = self.seg_depth + self.overflow_depth
  if total_depth > 0 {
    self.counters[Reentered.index()] += 1L
    let dt = clamp_nonneg_i64(now - self.last_tick)
    self.seg_time += dt
  }
  self.last_tick = now
  if self.seg_depth < MAX_WORK_SEG_DEPTH {
    self.seg_starts[self.seg_depth] = now
    self.seg_depth += 1
  } else {
    self.overflow_depth += 1
  }
}

///|
/// Enter a segment using the injected clock (does not invoke `clock` when disabled).
pub fn WorkMeter::begin_seg(self : WorkMeter) -> Unit {
  if !self.enabled {
    return
  }
  self.begin_seg_at((self.clock)())
}

///|
/// Exit the innermost active segment at explicit timestamp `now`, returning that
/// segment's inclusive duration (`0L` when disabled or unmatched).
pub fn WorkMeter::end_seg_at(self : WorkMeter, now : Int64) -> Int64 {
  if !self.enabled {
    return 0L
  }
  if self.overflow_depth > 0 {
    let dt = clamp_nonneg_i64(now - self.last_tick)
    self.seg_time += dt
    self.last_tick = now
    self.overflow_depth -= 1
    return dt
  }
  if self.seg_depth <= 0 {
    return 0L
  }
  let dt = clamp_nonneg_i64(now - self.last_tick)
  self.seg_time += dt
  let top = self.seg_depth - 1
  let start = self.seg_starts[top]
  self.seg_depth = top
  if top > 0 {
    self.last_tick = now
  }
  clamp_nonneg_i64(now - start)
}

///|
/// Exit the innermost active segment using the injected clock (`0L` when disabled).
pub fn WorkMeter::end_seg(self : WorkMeter) -> Int64 {
  if !self.enabled {
    return 0L
  }
  self.end_seg_at((self.clock)())
}

///|
/// Execute `f` inside a re-entry-safe segment scope (zero overhead when disabled).
pub fn[T] WorkMeter::with_seg(self : WorkMeter, f : () -> T raise?) -> T raise? {
  if !self.enabled {
    return f()
  }
  self.begin_seg()
  defer ignore(self.end_seg())
  f()
}

///|
/// Record a quiet zero-diff frame (0 layout passes, 0 repaints).
pub fn WorkMeter::record_quiet_frame(self : WorkMeter) -> Unit {
  if !self.enabled {
    return
  }
  self.counters[QuietFrames.index()] += 1L
}

///|
/// Record a visual-only frame (0 layout passes; increments `VisualOnlyFrames` and optionally `RepaintFrames`).
pub fn WorkMeter::record_visual_only_frame(
  self : WorkMeter,
  repainted~ : Bool = true,
) -> Unit {
  if !self.enabled {
    return
  }
  self.counters[VisualOnlyFrames.index()] += 1L
  if repainted {
    self.counters[RepaintFrames.index()] += 1L
  }
}

///|
/// Record a layout frame (increments `LayoutPasses`, and optionally `RebuildFrames` and `RepaintFrames`).
pub fn WorkMeter::record_layout_frame(
  self : WorkMeter,
  rebuilt~ : Bool = false,
  repainted~ : Bool = true,
) -> Unit {
  if !self.enabled {
    return
  }
  self.counters[LayoutPasses.index()] += 1L
  if rebuilt {
    self.counters[RebuildFrames.index()] += 1L
  }
  if repainted {
    self.counters[RepaintFrames.index()] += 1L
  }
}

///|
/// Classify and record a frame from `ViewPropsPatch` + `rebuilt` flag:
/// - `rebuilt == true`: `RebuildFrames` + `LayoutPasses` + `RepaintFrames`
/// - `patch.is_empty()`: `QuietFrames` (0 layout, 0 repaint)
/// - `patch.is_visual_only()`: `VisualOnlyFrames` + `RepaintFrames` (0 layout)
/// - otherwise: `LayoutPasses` + `RepaintFrames`.
pub fn WorkMeter::record_patch_frame(
  self : WorkMeter,
  patch : ViewPropsPatch,
  rebuilt~ : Bool = false,
) -> Unit {
  if !self.enabled {
    return
  }
  if rebuilt {
    self.record_layout_frame(rebuilt=true, repainted=true)
  } else if patch.is_empty() {
    self.record_quiet_frame()
  } else if patch.is_visual_only() {
    self.record_visual_only_frame(repainted=true)
  } else {
    self.record_layout_frame(rebuilt=false, repainted=true)
  }
}

///|
/// Capture a point-in-time `WorkSnapshot` of all counters and active segment time.
pub fn WorkMeter::snapshot(self : WorkMeter) -> WorkSnapshot {
  {
    segs: self.counters[0],
    effects: self.counters[1],
    layout_passes: self.counters[2],
    rebuild_frames: self.counters[3],
    repaint_frames: self.counters[4],
    visual_only_frames: self.counters[5],
    quiet_frames: self.counters[6],
    list_reconciles: self.counters[7],
    reentered: self.counters[8],
    seg_time: self.seg_time,
  }
}

///|
/// Reusable cursor for zero-allocation delta reading against a `WorkMeter`.
pub struct WorkCursor {
  priv baseline : FixedArray[Int64]
  priv mut baseline_seg_time : Int64
}

///|
/// Create a `WorkCursor` initialized to the current readings of `meter`.
pub fn WorkCursor::new(meter : WorkMeter) -> WorkCursor {
  let baseline = FixedArray::make(WORK_COUNTER_COUNT, 0L)
  for i in 0..<WORK_COUNTER_COUNT {
    baseline[i] = meter.counters[i]
  }
  { baseline, baseline_seg_time: meter.seg_time, }
}

///|
/// Create a `WorkCursor` initialized at `0L` for all counters.
pub fn WorkCursor::zero() -> WorkCursor {
  { baseline: FixedArray::make(WORK_COUNTER_COUNT, 0L), baseline_seg_time: 0L, }
}

///|
/// Create a `WorkCursor` anchored at this meter's current counter values.
pub fn WorkMeter::cursor(self : WorkMeter) -> WorkCursor {
  WorkCursor::new(self)
}

///|
/// Reset this cursor's baseline to `meter`'s current counter values without allocation.
pub fn WorkCursor::reset(self : WorkCursor, meter : WorkMeter) -> Unit {
  for i in 0..<WORK_COUNTER_COUNT {
    self.baseline[i] = meter.counters[i]
  }
  self.baseline_seg_time = meter.seg_time
}

///|
/// Read the monotone delta since this cursor's baseline without advancing it.
pub fn WorkCursor::peek(self : WorkCursor, meter : WorkMeter) -> WorkSnapshot {
  {
    segs: clamp_nonneg_i64(meter.counters[0] - self.baseline[0]),
    effects: clamp_nonneg_i64(meter.counters[1] - self.baseline[1]),
    layout_passes: clamp_nonneg_i64(meter.counters[2] - self.baseline[2]),
    rebuild_frames: clamp_nonneg_i64(meter.counters[3] - self.baseline[3]),
    repaint_frames: clamp_nonneg_i64(meter.counters[4] - self.baseline[4]),
    visual_only_frames: clamp_nonneg_i64(meter.counters[5] - self.baseline[5]),
    quiet_frames: clamp_nonneg_i64(meter.counters[6] - self.baseline[6]),
    list_reconciles: clamp_nonneg_i64(meter.counters[7] - self.baseline[7]),
    reentered: clamp_nonneg_i64(meter.counters[8] - self.baseline[8]),
    seg_time: clamp_nonneg_i64(meter.seg_time - self.baseline_seg_time),
  }
}

///|
/// Read the monotone delta since this cursor's baseline and advance the cursor
/// to `meter`'s current values in a single zero-allocation pass.
pub fn WorkCursor::take(self : WorkCursor, meter : WorkMeter) -> WorkSnapshot {
  let delta = self.peek(meter)
  self.reset(meter)
  delta
}
