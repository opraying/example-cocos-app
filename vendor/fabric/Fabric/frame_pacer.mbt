///|
/// ProMotion 120Hz anti-ping-pong `FramePacer` using Holt double-exponential
/// smoothing with outlier clamping, zero-allocation 64-frame `UInt64` late/hot
/// bitmaps, explicit demote/promote hysteresis, exponential relapse cooldown,
/// and 16-frame promotion probe verification.

///|
/// Default maximum display refresh rate (120Hz ProMotion).
pub const PACER_DEFAULT_MAX_FPS : Int32 = 120

///|
/// Minimum clock divisor (`1` = native refresh rate).
pub const PACER_MIN_DIVISOR : Int32 = 1

///|
/// Maximum clock divisor (`5` = 24Hz on a 120Hz panel).
pub const PACER_MAX_DIVISOR : Int32 = 5

///|
/// Holt double-exponential smoothing level gain (`alpha`).
pub const PACER_LEVEL_GAIN : Double = 0.3

///|
/// Holt double-exponential smoothing trend gain (`beta`).
pub const PACER_TREND_GAIN : Double = 0.1

///|
/// Single-frame outlier clamp multiplier over current smoothed level.
pub const PACER_OUTLIER_FACTOR : Double = 2.0

///|
/// Lookahead horizon in milliseconds for trend projection.
pub const PACER_LOOKAHEAD_MS : Double = 150.0

///|
/// Damping factor (`phi`) applied per lookahead frame step.
pub const PACER_TREND_DAMPING : Double = 0.7

///|
/// Headroom safety margin reserved below each frame interval (`18%`).
pub const PACER_SAFETY_MARGIN : Double = 0.18

///|
/// Consecutive over-budget frames required before demoting to a slower divisor.
pub const PACER_DEMOTE_CONSECUTIVE : Int32 = 3

///|
/// Consecutive under-budget frames required before probing a faster divisor.
pub const PACER_PROMOTE_CONSECUTIVE : Int32 = 30

///|
/// Number of clean frames required to confirm a promotion probe.
pub const PACER_PROBE_FRAMES : Int32 = 16

///|
/// Initial cooldown in milliseconds after demotion before re-probing promotion.
pub const PACER_INITIAL_COOLDOWN_MS : Double = 2000.0

///|
/// Upper bound on exponential relapse cooldown in milliseconds.
pub const PACER_MAX_COOLDOWN_MS : Double = 8000.0

///|
/// Relapse window in milliseconds during which a demotion doubles cooldown.
pub const PACER_RELAPSE_WINDOW_MS : Double = 4000.0

///|
/// Maximum plausible frame duration or inter-frame wall gap in milliseconds
/// before discarding a sleep/background/debugger-pause spike (`10_000.0ms`).
pub const PACER_SLEEP_SPIKE_MS : Double = 10000.0

///|
/// Discrete pacing tier derived from active divisor and idle state.
#derive(Eq, @debug.Debug)
pub(all) enum FramePacerTier {
  ProMotion120
  Standard60
  Divided(Int32)
  Idle
}

///|
/// Current verification phase of `FramePacer`.
#derive(Eq, @debug.Debug)
pub(all) enum FramePacerPhase {
  Steady
  Probe(Int32)
  Idle
}

///|
/// Immutable pacing output emitted after each `FramePacer::record_frame` or `set_idle`.
#derive(Eq, @debug.Debug)
pub(all) struct FramePacerDecision {
  target_fps : Int32
  divisor : Int32
  frame_interval_ms : Double
  tier : FramePacerTier
  phase : FramePacerPhase
  changed : Bool
  predicted_ms : Double
}

///|
/// Zero-allocation ProMotion frame-rate pacer state machine.
pub struct FramePacer {
  priv mut max_fps : Int32
  priv mut divisor : Int32
  priv mut idle : Bool
  priv mut initialized : Bool
  priv mut holt_level : Double
  priv mut holt_trend : Double
  priv mut last_predicted_ms : Double
  priv mut late_mask : UInt64
  priv mut hot_mask : UInt64
  priv mut sample_count : Int32
  priv mut consecutive_over : Int32
  priv mut consecutive_under : Int32
  priv mut probe_remaining : Int32
  priv mut probe_prev_divisor : Int32
  priv mut cooldown_ms : Double
  priv mut cooldown_until_ms : Double
  priv mut last_promote_ms : Double
  priv mut has_promoted : Bool
  priv mut demote_count : Int32
  priv mut promote_count : Int32
  priv mut probe_abort_count : Int32
  priv mut last_frame_ms : Double
  priv mut has_last_frame_ms : Bool
  priv mut dropped_spike_count : Int32
}

///|
fn pacer_popcount_u64(x : UInt64) -> Int32 {
  let mut v = x
  let mut count = 0
  while v != 0UL {
    v = v & (v - 1UL)
    count += 1
  }
  count
}

///|
fn pacer_tier_for(
  max_fps : Int32,
  divisor : Int32,
  idle : Bool,
) -> FramePacerTier {
  if idle {
    return Idle
  }
  let fps = if divisor > 0 { (max_fps / divisor).max(1) } else { max_fps }
  if fps >= 100 {
    ProMotion120
  } else if fps >= 55 && fps <= 65 {
    Standard60
  } else {
    Divided(fps)
  }
}

///|
/// Construct a `FramePacer` targeting `max_fps` (default `120` Hz).
pub fn FramePacer::new(max_fps~ : Int32 = PACER_DEFAULT_MAX_FPS) -> FramePacer {
  let clamped_fps = if max_fps <= 0 { PACER_DEFAULT_MAX_FPS } else { max_fps }
  {
    max_fps: clamped_fps,
    divisor: PACER_MIN_DIVISOR,
    idle: false,
    initialized: false,
    holt_level: 0.0,
    holt_trend: 0.0,
    last_predicted_ms: 0.0,
    late_mask: 0UL,
    hot_mask: 0UL,
    sample_count: 0,
    consecutive_over: 0,
    consecutive_under: 0,
    probe_remaining: 0,
    probe_prev_divisor: PACER_MIN_DIVISOR,
    cooldown_ms: PACER_INITIAL_COOLDOWN_MS,
    cooldown_until_ms: 0.0,
    last_promote_ms: 0.0,
    has_promoted: false,
    demote_count: 0,
    promote_count: 0,
    probe_abort_count: 0,
    last_frame_ms: 0.0,
    has_last_frame_ms: false,
    dropped_spike_count: 0,
  }
}

///|
/// Reset all smoothing, hysteresis, bitmap, and cooldown state back to divisor `1`.
pub fn FramePacer::reset(self : FramePacer) -> Unit {
  self.divisor = PACER_MIN_DIVISOR
  self.idle = false
  self.initialized = false
  self.holt_level = 0.0
  self.holt_trend = 0.0
  self.last_predicted_ms = 0.0
  self.late_mask = 0UL
  self.hot_mask = 0UL
  self.sample_count = 0
  self.consecutive_over = 0
  self.consecutive_under = 0
  self.probe_remaining = 0
  self.probe_prev_divisor = PACER_MIN_DIVISOR
  self.cooldown_ms = PACER_INITIAL_COOLDOWN_MS
  self.cooldown_until_ms = 0.0
  self.last_promote_ms = 0.0
  self.has_promoted = false
  self.demote_count = 0
  self.promote_count = 0
  self.probe_abort_count = 0
  self.last_frame_ms = 0.0
  self.has_last_frame_ms = false
  self.dropped_spike_count = 0
}

///|
/// Re-anchor the wall-clock frame baseline after returning from background,
/// display sleep, or a debugger pause so the next frame starts a fresh interval
/// without spanning idle/suspended wall time or triggering spurious demotions.
pub fn FramePacer::reset_frame_clock(self : FramePacer) -> Unit {
  self.has_last_frame_ms = false
  self.consecutive_over = 0
}

///|
/// Update the display's maximum refresh rate in Hz (ignored if `<= 0`).
pub fn FramePacer::set_max_fps(self : FramePacer, max_fps : Int32) -> Unit {
  if max_fps > 0 {
    self.max_fps = max_fps
  }
}

///|
/// Return the base frame interval (`1000.0 / max_fps`) in milliseconds.
pub fn FramePacer::base_interval_ms(self : FramePacer) -> Double {
  1000.0 / self.max_fps.to_double()
}

///|
/// Return the active target refresh rate in Hz (`0` when idle).
pub fn FramePacer::target_fps(self : FramePacer) -> Int32 {
  if self.idle {
    0
  } else {
    (self.max_fps / self.divisor).max(1)
  }
}

///|
/// Return the current clock divisor (`1..=PACER_MAX_DIVISOR`).
pub fn FramePacer::divisor(self : FramePacer) -> Int32 {
  self.divisor
}

///|
/// Return the active target frame interval in milliseconds (`0.0` when idle).
pub fn FramePacer::frame_interval_ms(self : FramePacer) -> Double {
  if self.idle {
    0.0
  } else {
    self.base_interval_ms() * self.divisor.to_double()
  }
}

///|
/// Return `true` when the pacer is in `Idle` (`0 Hz`) mode.
pub fn FramePacer::is_idle(self : FramePacer) -> Bool {
  self.idle
}

///|
/// Return `true` when verifying a promotion probe window.
pub fn FramePacer::is_probing(self : FramePacer) -> Bool {
  !self.idle && self.probe_remaining > 0
}

///|
/// Return the latest damped Holt lookahead predicted frame work time in ms.
pub fn FramePacer::predicted_ms(self : FramePacer) -> Double {
  self.last_predicted_ms
}

///|
/// Return the current exponential relapse cooldown duration in ms.
pub fn FramePacer::cooldown_ms(self : FramePacer) -> Double {
  self.cooldown_ms
}

///|
/// Return the number of late frames in the rolling 64-frame window.
pub fn FramePacer::late_count(self : FramePacer) -> Int32 {
  pacer_popcount_u64(self.late_mask)
}

///|
/// Return the number of hot (above safety-margin) frames in the rolling 64-frame window.
pub fn FramePacer::hot_count(self : FramePacer) -> Int32 {
  pacer_popcount_u64(self.hot_mask)
}

///|
/// Return the total number of demotions performed since creation/reset.
pub fn FramePacer::demote_count(self : FramePacer) -> Int32 {
  self.demote_count
}

///|
/// Return the total number of promotion probes initiated since creation/reset.
pub fn FramePacer::promote_count(self : FramePacer) -> Int32 {
  self.promote_count
}

///|
/// Return the total number of aborted promotion probes since creation/reset.
pub fn FramePacer::probe_abort_count(self : FramePacer) -> Int32 {
  self.probe_abort_count
}

///|
/// Return the total number of `>10_000.0ms` sleep/pause spikes dropped since creation/reset.
pub fn FramePacer::dropped_spike_count(self : FramePacer) -> Int32 {
  self.dropped_spike_count
}

///|
/// Return the current `FramePacerTier`.
pub fn FramePacer::tier(self : FramePacer) -> FramePacerTier {
  pacer_tier_for(self.max_fps, self.divisor, self.idle)
}

///|
/// Return the current `FramePacerPhase`.
pub fn FramePacer::phase(self : FramePacer) -> FramePacerPhase {
  if self.idle {
    Idle
  } else if self.probe_remaining > 0 {
    Probe(self.probe_remaining)
  } else {
    Steady
  }
}

///|
/// Snapshot the current `FramePacerDecision`.
pub fn FramePacer::decision(
  self : FramePacer,
  changed~ : Bool = false,
) -> FramePacerDecision {
  {
    target_fps: self.target_fps(),
    divisor: self.divisor,
    frame_interval_ms: self.frame_interval_ms(),
    tier: self.tier(),
    phase: self.phase(),
    changed,
    predicted_ms: self.last_predicted_ms,
  }
}

///|
/// Enter or exit `Idle` mode (`0 Hz`), returning the resulting `FramePacerDecision`.
pub fn FramePacer::set_idle(
  self : FramePacer,
  idle : Bool,
) -> FramePacerDecision {
  let changed = self.idle != idle
  self.idle = idle
  if idle {
    self.consecutive_over = 0
    self.has_last_frame_ms = false
  }
  self.decision(changed~)
}

///|
fn FramePacer::select_feasible_divisor(
  self : FramePacer,
  work_ms : Double,
  predicted_ms : Double,
) -> Int32 {
  let base = self.base_interval_ms()
  let demand = work_ms.max(predicted_ms)
  let mut d = self.divisor + 1
  while d <= PACER_MAX_DIVISOR {
    let budget = base * d.to_double() * (1.0 - PACER_SAFETY_MARGIN)
    if demand <= budget {
      return d
    }
    d += 1
  }
  PACER_MAX_DIVISOR
}

///|
/// Feed one completed frame's wall-clock timestamp `now_ms` and CPU/commit
/// work duration `frame_work_ms`, returning the updated `FramePacerDecision`.
pub fn FramePacer::record_frame(
  self : FramePacer,
  now_ms : Double,
  frame_work_ms : Double,
  active~ : Bool = true,
) -> FramePacerDecision {
  if !active {
    return self.set_idle(true)
  }
  let mut changed = false
  if self.idle {
    self.idle = false
    self.consecutive_over = 0
    self.has_last_frame_ms = false
    changed = true
  }
  let now_valid = !now_ms.is_nan() &&
    now_ms != @double.infinity &&
    now_ms != @double.neg_infinity
  let work_spike = frame_work_ms.is_nan() ||
    frame_work_ms > PACER_SLEEP_SPIKE_MS
  let wall_gap_spike = self.has_last_frame_ms &&
    now_valid &&
    now_ms - self.last_frame_ms > PACER_SLEEP_SPIKE_MS
  if work_spike || wall_gap_spike {
    if now_valid {
      self.last_frame_ms = now_ms
      self.has_last_frame_ms = true
    }
    self.dropped_spike_count += 1
    self.consecutive_over = 0
    return self.decision(changed~)
  }
  if now_valid {
    self.last_frame_ms = now_ms
    self.has_last_frame_ms = true
  }
  let work = if frame_work_ms < 0.0 { 0.0 } else { frame_work_ms }
  let base = self.base_interval_ms()
  let cur_interval = base * self.divisor.to_double()
  let safe_budget = cur_interval * (1.0 - PACER_SAFETY_MARGIN)
  // 1. Holt double-exponential smoothing with outlier clamping (2.0x)
  if !self.initialized {
    self.initialized = true
    self.holt_level = work
    self.holt_trend = 0.0
  } else {
    let outlier_cap = if self.holt_level > 0.1 {
      self.holt_level * PACER_OUTLIER_FACTOR
    } else {
      work
    }
    let filtered = if work > outlier_cap { outlier_cap } else { work }
    let prev_level = self.holt_level
    self.holt_level = PACER_LEVEL_GAIN * filtered +
      (1.0 - PACER_LEVEL_GAIN) * (prev_level + self.holt_trend)
    self.holt_trend = PACER_TREND_GAIN * (self.holt_level - prev_level) +
      (1.0 - PACER_TREND_GAIN) * self.holt_trend
  }
  let lookahead_steps = (PACER_LOOKAHEAD_MS / cur_interval)
    .round()
    .to_int()
    .max(1)
    .min(18)
  // Damped Holt lookahead weight: sum_{k=1..h} phi^k (zero-allocation, no FFI)
  let mut phi_pow = 1.0
  let mut damped_horizon = 0.0
  for _ in 0..<lookahead_steps {
    phi_pow = phi_pow * PACER_TREND_DAMPING
    damped_horizon = damped_horizon + phi_pow
  }
  let predicted = (self.holt_level + self.holt_trend * damped_horizon).max(0.0)
  self.last_predicted_ms = predicted
  // 2. Update 64-frame zero-allocation bitmaps
  let is_late = work > cur_interval
  let is_hot = work > safe_budget
  self.late_mask = (self.late_mask << 1) | (if is_late { 1UL } else { 0UL })
  self.hot_mask = (self.hot_mask << 1) | (if is_hot { 1UL } else { 0UL })
  if self.sample_count < 64 {
    self.sample_count += 1
  }
  // 3. Probe verification window after promotion
  if self.probe_remaining > 0 {
    if is_late || is_hot {
      let fallback = self.probe_prev_divisor
        .max(self.divisor + 1)
        .min(PACER_MAX_DIVISOR)
      self.divisor = fallback
      self.probe_remaining = 0
      self.probe_abort_count += 1
      self.demote_count += 1
      self.cooldown_ms = (self.cooldown_ms * 2.0).min(PACER_MAX_COOLDOWN_MS)
      self.cooldown_until_ms = now_ms + self.cooldown_ms
      self.consecutive_over = 0
      self.consecutive_under = 0
      return self.decision(changed=true)
    }
    self.probe_remaining -= 1
    self.consecutive_under += 1
    self.consecutive_over = 0
    if self.probe_remaining == 0 &&
      self.has_promoted &&
      now_ms - self.last_promote_ms > PACER_RELAPSE_WINDOW_MS {
      self.cooldown_ms = PACER_INITIAL_COOLDOWN_MS
    }
    return self.decision(changed~)
  }
  // 4. Hysteresis tracking in steady state
  if is_late || (is_hot && predicted > cur_interval) {
    self.consecutive_over += 1
    self.consecutive_under = 0
  } else {
    self.consecutive_over = 0
    if self.divisor > PACER_MIN_DIVISOR {
      let faster_interval = base * (self.divisor - 1).to_double()
      let faster_safe = faster_interval * (1.0 - PACER_SAFETY_MARGIN)
      if work <= faster_safe && predicted <= faster_safe {
        self.consecutive_under += 1
      } else {
        self.consecutive_under = 0
      }
    } else {
      self.consecutive_under += 1
      if self.has_promoted &&
        now_ms - self.last_promote_ms > PACER_RELAPSE_WINDOW_MS {
        self.cooldown_ms = PACER_INITIAL_COOLDOWN_MS
      }
    }
  }
  // 5. Demote only after consecutive over-budget frames
  if self.consecutive_over >= PACER_DEMOTE_CONSECUTIVE &&
    self.divisor < PACER_MAX_DIVISOR {
    let next_div = self.select_feasible_divisor(work, predicted)
    if next_div != self.divisor {
      if self.has_promoted &&
        now_ms - self.last_promote_ms <= PACER_RELAPSE_WINDOW_MS {
        self.cooldown_ms = (self.cooldown_ms * 2.0).min(PACER_MAX_COOLDOWN_MS)
      }
      self.divisor = next_div
      self.demote_count += 1
      self.cooldown_until_ms = now_ms + self.cooldown_ms
      self.consecutive_over = 0
      self.consecutive_under = 0
      changed = true
    }
    return self.decision(changed~)
  }
  // 6. Promote only after cooldown + >=30 consecutive under-budget frames
  //    with <=10% warm ratio in the last 30 frames, entering 16-frame probe.
  if self.divisor > PACER_MIN_DIVISOR &&
    now_ms >= self.cooldown_until_ms &&
    self.consecutive_under >= PACER_PROMOTE_CONSECUTIVE {
    let window_mask : UInt64 = (1UL << 30) - 1UL
    let warm_in_30 = pacer_popcount_u64(self.hot_mask & window_mask)
    if warm_in_30 <= 3 {
      self.probe_prev_divisor = self.divisor
      self.divisor = self.divisor - 1
      self.probe_remaining = PACER_PROBE_FRAMES
      self.last_promote_ms = now_ms
      self.has_promoted = true
      self.promote_count += 1
      self.consecutive_under = 0
      self.consecutive_over = 0
      changed = true
    }
  }
  self.decision(changed~)
}
