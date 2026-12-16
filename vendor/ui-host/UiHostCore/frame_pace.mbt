///|
/// Frame pacing (`frame_pace.h`) and late-callback chain-break (`frame_late.h`)
/// helpers for display-link / vsync-driven animation loops (`native+js`).

///|
/// Compute the integer vsync cadence divisor for running a requested cadence
/// `req_hz` on a display whose peak refresh rate is `top_hz`.
/// Always returns `>= 1` (e.g. `(120, 60) -> 2`, `(120, 30) -> 4`, `(120, 24) -> 5`).
pub fn frame_pace_every(top_hz : Int32, req_hz : Int32) -> Int32 {
  if top_hz <= 0 || req_hz <= 0 || req_hz >= top_hz {
    return 1
  }
  let div = (top_hz + req_hz / 2) / req_hz
  if div < 1 {
    1
  } else {
    div
  }
}

///|
/// Duration in milliseconds of a single display tick at `top_hz` (defaults to 60 Hz
/// when `top_hz <= 0`).
pub fn frame_pace_tick_ms(top_hz : Int32) -> Double {
  let hz = if top_hz <= 0 { 60 } else { top_hz }
  1000.0 / hz.to_double()
}

///|
/// Effective cadence period in milliseconds (`frame_pace_every(top_hz, req_hz) * tick_ms`).
pub fn frame_pace_period_ms(top_hz : Int32, req_hz : Int32) -> Double {
  frame_pace_every(top_hz, req_hz).to_double() * frame_pace_tick_ms(top_hz)
}

///|
/// Quantize `delay_ms` up to the next integer display tick (or cadence period
/// when `req_hz > 0`), returning `0.0` for non-positive or non-finite delays.
pub fn frame_pace_wake_delay_ms(
  delay_ms : Double,
  top_hz~ : Int32 = 60,
  req_hz~ : Int32 = 0,
) -> Double {
  if delay_ms.is_nan() || delay_ms.is_inf() || delay_ms <= 0.0 {
    return 0.0
  }
  let step_ms = if req_hz > 0 {
    frame_pace_period_ms(top_hz, req_hz)
  } else {
    frame_pace_tick_ms(top_hz)
  }
  let ticks = ((delay_ms - 1.0e-6) / step_ms).ceil().max(1.0)
  ticks * step_ms
}

///|
/// Stateful vsync cadence pacer dividing `top_hz` ticks into `req_hz` steps.
pub struct FramePace {
  priv mut top_hz : Int32
  priv mut req_hz : Int32
  priv mut every_ticks : Int32
  priv mut tick_index : Int64
  priv mut last_step_ms : Double?
}

///|
/// Create a `FramePace` targeting `req_hz` on a `top_hz` display.
pub fn FramePace::new(top_hz~ : Int32 = 60, req_hz~ : Int32 = 60) -> FramePace {
  let eff_top = if top_hz <= 0 { 60 } else { top_hz }
  let eff_req = if req_hz <= 0 { eff_top } else { req_hz }
  {
    top_hz: eff_top,
    req_hz: eff_req,
    every_ticks: frame_pace_every(eff_top, eff_req),
    tick_index: 0L,
    last_step_ms: None,
  }
}

///|
/// Return the current integer cadence divisor (`>= 1`).
pub fn FramePace::every(self : FramePace) -> Int32 {
  self.every_ticks
}

///|
/// Return the quantized step period in milliseconds.
pub fn FramePace::period_ms(self : FramePace) -> Double {
  self.every_ticks.to_double() * frame_pace_tick_ms(self.top_hz)
}

///|
/// Return the timestamp (`now_ms`) of the most recently fired paced step, if any.
pub fn FramePace::last_step_ms(self : FramePace) -> Double? {
  self.last_step_ms
}

///|
/// Update display (`top_hz`) and requested (`req_hz`) cadence rates.
pub fn FramePace::set_rates(
  self : FramePace,
  top_hz~ : Int32,
  req_hz~ : Int32,
) -> Unit {
  let eff_top = if top_hz <= 0 { 60 } else { top_hz }
  let eff_req = if req_hz <= 0 { eff_top } else { req_hz }
  self.top_hz = eff_top
  self.req_hz = eff_req
  self.every_ticks = frame_pace_every(eff_top, eff_req)
}

///|
/// Reset tick phase alignment.
pub fn FramePace::reset(self : FramePace) -> Unit {
  self.tick_index = 0L
  self.last_step_ms = None
}

///|
/// Advance one hardware vsync tick at `now_ms`. Returns `true` when this tick
/// lands on the paced cadence (`tick_index % every == 0`, firing immediately on
/// the first tick).
pub fn FramePace::on_vsync(self : FramePace, now_ms : Double) -> Bool {
  let idx = self.tick_index
  self.tick_index = idx + 1L
  if idx % self.every_ticks.to_int64() == 0L {
    self.last_step_ms = Some(now_ms)
    true
  } else {
    false
  }
}

///|
/// Return the tick-quantized wake delay in milliseconds for `requested_delay_ms`.
pub fn FramePace::wake_delay_ms(
  self : FramePace,
  requested_delay_ms : Double,
) -> Double {
  frame_pace_wake_delay_ms(
    requested_delay_ms,
    top_hz=self.top_hz,
    req_hz=self.req_hz,
  )
}

///|
/// Display-link / frame-callback gate enforcing `frame_late` chain-break semantics:
/// - Coalesces duplicate `request_next` calls while a frame token is pending.
/// - Breaks the active chain (`running = false`, bumps `generation`) whenever a
///   frame callback reports `want_next == false` or `break_chain()` is called.
/// - Rejects late/stale callbacks carrying an old token without running `step`.
pub struct FrameLateGate {
  priv mut running : Bool
  priv mut gen : UInt32
  priv mut pending_token : UInt32?
  priv mut broken_count : Int64
  priv mut late_rejected : Int64
}

///|
/// Create an idle `FrameLateGate`.
pub fn FrameLateGate::new() -> FrameLateGate {
  {
    running: false,
    gen: 1U,
    pending_token: None,
    broken_count: 0L,
    late_rejected: 0L,
  }
}

///|
/// Return `true` when the frame loop chain is active.
pub fn FrameLateGate::is_running(self : FrameLateGate) -> Bool {
  self.running
}

///|
/// Return `true` when a frame callback token is currently in flight.
pub fn FrameLateGate::is_scheduled(self : FrameLateGate) -> Bool {
  self.pending_token is Some(_)
}

///|
/// Return the current monotonic chain generation.
pub fn FrameLateGate::generation(self : FrameLateGate) -> UInt32 {
  self.gen
}

///|
/// Total number of times the frame loop chain was broken (`want_next == false`
/// or `break_chain()`).
pub fn FrameLateGate::broken_count(self : FrameLateGate) -> Int64 {
  self.broken_count
}

///|
/// Total number of late or stale frame callbacks rejected after chain-break.
pub fn FrameLateGate::late_rejected_count(self : FrameLateGate) -> Int64 {
  self.late_rejected
}

///|
/// Request the next frame callback. Returns `Some(token)` when the caller
/// should schedule an OS/RAF frame callback, or `None` if one is already
/// pending.
pub fn FrameLateGate::request_next(self : FrameLateGate) -> UInt32? {
  self.running = true
  match self.pending_token {
    Some(_) => None
    None => {
      let tok = self.gen
      self.pending_token = Some(tok)
      Some(tok)
    }
  }
}

///|
/// Deliver a scheduled frame callback for `token`.
///
/// If `token` is stale (e.g. arrived after `want_next == false` or
/// `break_chain()`), increments `late_rejected_count()` and returns `false`
/// without invoking `step`.
///
/// Otherwise invokes `step() -> want_next`: if `want_next == false`, breaks the
/// chain immediately and returns `false`; if `want_next == true`, returns `true`
/// so the caller may schedule the next frame. When `step` itself requested the
/// next frame (re-entrant `request_next`, e.g. a flush inside the frame armed a
/// new transition), that request carries the chain on: returns `false` (the
/// frame is already scheduled) without breaking it, so its callback still runs.
pub fn FrameLateGate::on_frame(
  self : FrameLateGate,
  token : UInt32,
  step : () -> Bool,
) -> Bool {
  if !self.running || self.pending_token != Some(token) {
    self.late_rejected += 1L
    return false
  }
  self.pending_token = None
  let gen_before = self.gen
  let want_next = step()
  // If `step()` re-entrantly called `break_chain()`, keep the chain broken.
  if !self.running || self.gen != gen_before {
    return false
  }
  // A re-entrant `request_next` already scheduled the next frame: breaking
  // the chain here would strand that token (pending forever, every later
  // `request_next` coalesced into it, the loop never restarting).
  if self.pending_token is Some(_) {
    return false
  }
  if !want_next {
    self.running = false
    self.gen = next_nonzero_gen(self.gen)
    self.broken_count += 1L
    false
  } else {
    true
  }
}

///|
/// Explicitly break the active frame loop chain and invalidate any pending
/// in-flight frame callback token.
pub fn FrameLateGate::break_chain(self : FrameLateGate) -> Unit {
  if self.running || self.pending_token is Some(_) {
    self.broken_count += 1L
  }
  self.running = false
  self.pending_token = None
  self.gen = next_nonzero_gen(self.gen)
}
