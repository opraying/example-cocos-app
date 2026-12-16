///|
/// Zero-allocation exclusive nested frame-phase accounting (`FramePhase`,
/// `FramePhaseTracker`), modeled on RN-Loom `LoomFramePhase`: entering an inner
/// phase pauses the outer phase so overlapping scopes never double-count and
/// unattributed wall-clock time is exposed cleanly via `FrameSample::other_us()`.

///|
/// Maximum exclusive phase nesting depth tracked without heap allocation.
pub const MAX_FRAME_PHASE_DEPTH : Int32 = 16

///|
/// Exclusive frame stage categories tracked by `FramePhaseTracker` and `FrameProfiler`.
#derive(Eq, @debug.Debug)
pub(all) enum FramePhase {
  Input
  Reconcile
  Style
  Layout
  Commit
}

///|
/// Preallocated, zero-allocation exclusive nested phase stack for a single frame.
/// When an inner phase begins while an outer phase is active, elapsed time up to
/// the transition is attributed to the outer phase, which resumes cleanly when
/// the inner phase ends.
pub struct FramePhaseTracker {
  priv stack_phase : FixedArray[FramePhase]
  priv stack_start_us : FixedArray[Int64]
  priv mut depth : Int32
  priv mut overflow_depth : Int32
  priv mut frame_active : Bool
  priv mut frame_start_us : Int64
  priv mut input_us : Int64
  priv mut reconcile_us : Int64
  priv mut style_us : Int64
  priv mut layout_us : Int64
  priv mut commit_us : Int64
}

///|
/// Create an idle `FramePhaseTracker` with a fixed-depth preallocated stack.
pub fn FramePhaseTracker::new() -> FramePhaseTracker {
  {
    stack_phase: FixedArray::make(MAX_FRAME_PHASE_DEPTH, Input),
    stack_start_us: FixedArray::make(MAX_FRAME_PHASE_DEPTH, 0L),
    depth: 0,
    overflow_depth: 0,
    frame_active: false,
    frame_start_us: 0L,
    input_us: 0L,
    reconcile_us: 0L,
    style_us: 0L,
    layout_us: 0L,
    commit_us: 0L,
  }
}

///|
/// Reset all in-flight frame state and phase accumulators without heap allocation.
pub fn FramePhaseTracker::reset(self : FramePhaseTracker) -> Unit {
  self.depth = 0
  self.overflow_depth = 0
  self.frame_active = false
  self.frame_start_us = 0L
  self.input_us = 0L
  self.reconcile_us = 0L
  self.style_us = 0L
  self.layout_us = 0L
  self.commit_us = 0L
}

///|
/// Return `true` while a frame measurement window is active (`begin_frame` called).
pub fn FramePhaseTracker::is_active(self : FramePhaseTracker) -> Bool {
  self.frame_active
}

///|
/// Return the current exclusive phase nesting depth (`0` when no phase is active).
pub fn FramePhaseTracker::depth(self : FramePhaseTracker) -> Int32 {
  self.depth + self.overflow_depth
}

///|
/// Return the currently active (innermost) `FramePhase`, or `None` when idle.
pub fn FramePhaseTracker::active_phase(self : FramePhaseTracker) -> FramePhase? {
  if self.depth > 0 {
    Some(self.stack_phase[self.depth - 1])
  } else {
    None
  }
}

///|
fn FramePhaseTracker::add_phase_us(
  self : FramePhaseTracker,
  phase : FramePhase,
  delta_us : Int64,
) -> Unit {
  let d = clamp_nonneg_i64(delta_us)
  match phase {
    Input => self.input_us += d
    Reconcile => self.reconcile_us += d
    Style => self.style_us += d
    Layout => self.layout_us += d
    Commit => self.commit_us += d
  }
}

///|
/// Begin a new frame measurement window at wall-clock timestamp `now_us`.
pub fn FramePhaseTracker::begin_frame(
  self : FramePhaseTracker,
  now_us : Int64,
) -> Unit {
  self.reset()
  self.frame_active = true
  self.frame_start_us = now_us
}

///|
/// Enter `phase` at `now_us`, pausing any enclosing outer phase so nested stages
/// never double-count.
pub fn FramePhaseTracker::begin_phase(
  self : FramePhaseTracker,
  phase : FramePhase,
  now_us : Int64,
) -> Unit {
  if !self.frame_active {
    self.frame_active = true
    self.frame_start_us = now_us
  }
  // Proved transition (`runtime_phase_after_begin`): credit the tracked top
  // only when no overflow phase is already open, so time spent inside
  // untracked overflow nesting is never double-counted into a tracked phase.
  let step = @FabricKernel.runtime_phase_after_begin(
    self.depth,
    self.overflow_depth,
    MAX_FRAME_PHASE_DEPTH,
  )
  if step.credit_top == 1 && self.depth > 0 {
    let top = self.depth - 1
    self.add_phase_us(self.stack_phase[top], now_us - self.stack_start_us[top])
    self.stack_start_us[top] = now_us
  }
  if step.tracked > self.depth {
    let idx = self.depth
    self.stack_phase[idx] = phase
    self.stack_start_us[idx] = now_us
  }
  self.depth = step.tracked
  self.overflow_depth = step.overflow
}

///|
/// Exit the innermost active phase at `now_us` and resume any enclosing outer phase.
pub fn FramePhaseTracker::end_phase(
  self : FramePhaseTracker,
  now_us : Int64,
) -> Unit {
  if self.depth + self.overflow_depth <= 0 {
    return
  }
  // Proved transition (`runtime_phase_after_end`): closing an overflow phase
  // resumes the tracked top at `now_us` instead of leaking overflow time
  // into the tracked phase when it eventually closes.
  let step = @FabricKernel.runtime_phase_after_end(
    self.depth,
    self.overflow_depth,
    MAX_FRAME_PHASE_DEPTH,
  )
  if self.overflow_depth > 0 {
    if step.resume_top == 1 && self.depth > 0 {
      self.stack_start_us[self.depth - 1] = now_us
    }
    self.overflow_depth = step.overflow
    return
  }
  let top = self.depth - 1
  self.add_phase_us(self.stack_phase[top], now_us - self.stack_start_us[top])
  self.depth = step.tracked
  if step.tracked > 0 {
    self.stack_start_us[step.tracked - 1] = now_us
  }
}

///|
/// Execute `f` inside an exclusive `phase` scope, automatically resuming any outer
/// phase on normal return or error unwind.
pub fn[T] FramePhaseTracker::with_phase(
  self : FramePhaseTracker,
  phase : FramePhase,
  now_us : () -> Int64,
  f : () -> T raise?,
) -> T raise? {
  self.begin_phase(phase, now_us())
  defer self.end_phase(now_us())
  f()
}

///|
/// Finish the active frame at `now_us`, unwinding any still-open phases, and
/// return the normalized `FrameSample` whose `other_us()` equals the unattributed
/// wall-clock residual (`total_us - sum(phases)`).
pub fn FramePhaseTracker::finish_frame(
  self : FramePhaseTracker,
  now_us : Int64,
  layout_skipped~ : Bool = false,
  nodes_patched~ : Int32 = 0,
  nodes_created~ : Int32 = 0,
  nodes_recycled~ : Int32 = 0,
  main_instructions~ : UInt64 = 0UL,
) -> FrameSample {
  self.overflow_depth = 0
  while self.depth > 0 {
    self.end_phase(now_us)
  }
  let accounted = self.input_us +
    self.reconcile_us +
    self.style_us +
    self.layout_us +
    self.commit_us
  let wall_us = if self.frame_active {
    clamp_nonneg_i64(now_us - self.frame_start_us)
  } else {
    accounted
  }
  let total_us = if wall_us > accounted { wall_us } else { accounted }
  let sample = FrameSample::new(
    input_us=self.input_us,
    reconcile_us=self.reconcile_us,
    style_us=self.style_us,
    layout_us=self.layout_us,
    commit_us=self.commit_us,
    total_us~,
    layout_skipped~,
    nodes_patched~,
    nodes_created~,
    nodes_recycled~,
    main_instructions~,
  )
  self.reset()
  sample
}

///|
/// Begin an exclusive-phase frame window at `now_us` on this profiler.
pub fn FrameProfiler::begin_frame(self : FrameProfiler, now_us : Int64) -> Unit {
  self.phase_tracker.begin_frame(now_us)
}

///|
/// Enter an exclusive `phase` at `now_us`, pausing any enclosing outer phase.
pub fn FrameProfiler::begin_phase(
  self : FrameProfiler,
  phase : FramePhase,
  now_us : Int64,
) -> Unit {
  self.phase_tracker.begin_phase(phase, now_us)
}

///|
/// Exit the innermost active phase at `now_us` and resume any outer phase.
pub fn FrameProfiler::end_phase(self : FrameProfiler, now_us : Int64) -> Unit {
  self.phase_tracker.end_phase(now_us)
}

///|
/// Run `f` inside an exclusive `phase` scope on this profiler's phase tracker.
pub fn[T] FrameProfiler::with_phase(
  self : FrameProfiler,
  phase : FramePhase,
  now_us : () -> Int64,
  f : () -> T raise?,
) -> T raise? {
  self.phase_tracker.with_phase(phase, now_us, f)
}

///|
/// Finish the active exclusive-phase frame at `now_us`, record the resulting
/// `FrameSample` into the rolling ring buffer, and return it.
pub fn FrameProfiler::end_frame(
  self : FrameProfiler,
  now_us : Int64,
  layout_skipped~ : Bool = false,
  nodes_patched~ : Int32 = 0,
  nodes_created~ : Int32 = 0,
  nodes_recycled~ : Int32 = 0,
  main_instructions~ : UInt64 = 0UL,
) -> FrameSample {
  let sample = self.phase_tracker.finish_frame(
    now_us,
    layout_skipped~,
    nodes_patched~,
    nodes_created~,
    nodes_recycled~,
    main_instructions~,
  )
  self.record_sample(sample)
  sample
}
