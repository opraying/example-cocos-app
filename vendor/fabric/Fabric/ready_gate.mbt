///|
/// Zero-FFI first-screen `ReadyGateTracker` state machine (`Pending -> Ready | TimedOut`)
/// and eager-list audit warning payload for atomic presentation gating.

///|
/// Default `ReadyGate` timeout in milliseconds before automatic reveal.
pub const DEFAULT_READY_GATE_TIMEOUT_MS : Double = 1000.0

///|
/// Default direct-child count threshold for unbounded eager-list audit warnings.
pub const DEFAULT_EAGER_LIST_AUDIT_THRESHOLD : Int32 = 50

///|
/// Lifecycle phase of a registered `ReadyGate`.
#derive(Eq, @debug.Debug)
pub(all) enum ReadyGatePhase {
  Pending
  Ready
  TimedOut
}

///|
priv struct ReadyGateEntry {
  timeout_ms : Double
  mut started_ms : Double
  mut has_started : Bool
  mut phase : ReadyGatePhase
}

///|
/// Point-in-time diagnostic snapshot of a registered `ReadyGate` node.
#derive(Eq, @debug.Debug)
pub(all) struct ReadyGateSnapshot {
  node_id : Int32
  phase : ReadyGatePhase
  timeout_ms : Double
  elapsed_ms : Double
  holding_presentation : Bool
}

///|
/// Diagnostic record emitted when a non-virtualized container exceeds
/// `DEFAULT_EAGER_LIST_AUDIT_THRESHOLD` direct children.
#derive(Eq, @debug.Debug)
pub(all) struct EagerListAuditWarning {
  node_id : Int32
  child_count : Int32
  threshold : Int32
  kind_name : String
  diagnostic : String
}

///|
/// Parse a non-negative decimal millisecond timeout string, falling back to
/// `DEFAULT_READY_GATE_TIMEOUT_MS` on empty or malformed input.
pub fn parse_ready_gate_timeout_ms(s : StringView) -> Double {
  if s.is_empty() {
    return DEFAULT_READY_GATE_TIMEOUT_MS
  }
  let mut whole = 0.0
  let mut frac = 0.0
  let mut frac_scale = 0.1
  let mut in_frac = false
  let mut saw_digit = false
  for ch in s {
    if ch >= '0' && ch <= '9' {
      saw_digit = true
      let d = (ch.to_int() - '0'.to_int()).to_double()
      if in_frac {
        frac += d * frac_scale
        frac_scale *= 0.1
      } else {
        whole = whole * 10.0 + d
      }
    } else if ch == '.' && !in_frac {
      in_frac = true
    } else if ch == ' ' || ch == '\t' {
      continue
    } else {
      return DEFAULT_READY_GATE_TIMEOUT_MS
    }
  }
  if !saw_digit {
    DEFAULT_READY_GATE_TIMEOUT_MS
  } else {
    whole + frac
  }
}

///|
/// Pure zero-FFI state machine managing first-screen `ReadyGate` timers and
/// atomic reveal transitions across mounted nodes.
pub struct ReadyGateTracker {
  priv entries : Map[Int32, ReadyGateEntry]
}

///|
/// Map a `ReadyGatePhase` onto the proved kernel phase codes.
fn ready_phase_code(phase : ReadyGatePhase) -> Int32 {
  if phase == Pending {
    @FabricKernel.RUNTIME_READY_PENDING
  } else if phase == Ready {
    @FabricKernel.RUNTIME_READY_READY
  } else {
    @FabricKernel.RUNTIME_READY_TIMED_OUT
  }
}

///|
/// Map a proved kernel phase code back onto `ReadyGatePhase`.
fn ready_phase_from_code(code : Int32) -> ReadyGatePhase {
  if code == @FabricKernel.RUNTIME_READY_READY {
    Ready
  } else if code == @FabricKernel.RUNTIME_READY_TIMED_OUT {
    TimedOut
  } else {
    Pending
  }
}

///|
/// Construct an empty `ReadyGateTracker`.
pub fn ReadyGateTracker::new() -> ReadyGateTracker {
  { entries: Map([]), }
}

///|
/// Return the number of currently tracked gates (pending, ready, or timed out).
pub fn ReadyGateTracker::len(self : ReadyGateTracker) -> Int32 {
  self.entries.length()
}

///|
/// Clear all tracked `ReadyGate` entries.
pub fn ReadyGateTracker::clear(self : ReadyGateTracker) -> Unit {
  self.entries.clear()
}

///|
/// Register `id` as a pending `ReadyGate` with `timeout_ms` starting at `now_ms`.
/// Returns `true` when the gate is newly holding presentation (already-settled
/// `Ready`/`TimedOut` gates are preserved and return `false`).
pub fn ReadyGateTracker::register(
  self : ReadyGateTracker,
  id : Int32,
  now_ms~ : Double = 0.0,
  timeout_ms~ : Double = DEFAULT_READY_GATE_TIMEOUT_MS,
) -> Bool {
  let eff_timeout = if timeout_ms < 0.0 { 0.0 } else { timeout_ms }
  // Proved registration latch (`runtime_register_accepts`): only a
  // previously absent gate is newly holding; re-registering any existing
  // gate (pending or settled) is rejected and preserves its timer/state.
  match self.entries.get(id) {
    Some(_) => return @FabricKernel.runtime_register_accepts(true)
    None => ()
  }
  self.entries.set(id, {
    timeout_ms: eff_timeout,
    started_ms: now_ms,
    has_started: now_ms > 0.0,
    phase: Pending,
  })
  @FabricKernel.runtime_register_accepts(false)
}

///|
/// Update the readiness state of `id`. Returns `Some(true)` if the gate
/// transitioned into holding presentation, `Some(false)` if it transitioned
/// to revealed (`Ready`), or `None` if no visibility transition occurred.
pub fn ReadyGateTracker::set_ready(
  self : ReadyGateTracker,
  id : Int32,
  ready : Bool,
  now_ms~ : Double = 0.0,
) -> Bool? {
  match self.entries.get(id) {
    Some(entry) => {
      // Proved latch transition (`runtime_ready_step`): a visibility event
      // fires only when holding/revealed actually flips, so signalling
      // ready on an already revealed (Ready/TimedOut) gate is a no-op.
      let step = @FabricKernel.runtime_ready_step(
        ready_phase_code(entry.phase),
        ready,
      )
      entry.phase = ready_phase_from_code(step.phase)
      if step.visibility == 1 {
        entry.has_started = now_ms > 0.0
        entry.started_ms = now_ms
        Some(true)
      } else if step.visibility == 2 {
        Some(false)
      } else {
        None
      }
    }
    None =>
      if !ready {
        ignore(self.register(id, now_ms~))
        Some(true)
      } else {
        None
      }
  }
}

///|
/// Remove any `ReadyGate` state associated with `id`.
pub fn ReadyGateTracker::unregister(
  self : ReadyGateTracker,
  id : Int32,
) -> Unit {
  ignore(self.entries.remove(id))
}

///|
/// Advance all pending gates against `now_ms`. Any gate whose elapsed duration
/// reaches `timeout_ms` transitions to `TimedOut`; returns the sorted list of
/// node IDs that revealed on this tick.
pub fn ReadyGateTracker::tick(
  self : ReadyGateTracker,
  now_ms : Double,
) -> Array[Int32] {
  if self.entries.is_empty() {
    return []
  }
  let revealed : Array[Int32] = []
  self.entries.each(fn(id, entry) {
    if entry.phase == Pending {
      if !entry.has_started {
        entry.has_started = true
        entry.started_ms = now_ms
      }
      if now_ms - entry.started_ms >= entry.timeout_ms {
        entry.phase = TimedOut
        revealed.push(id)
      }
    }
  })
  revealed.sort()
  revealed
}

///|
/// Return `true` while `id` is actively holding presentation (`Pending`).
pub fn ReadyGateTracker::is_holding(
  self : ReadyGateTracker,
  id : Int32,
) -> Bool {
  match self.entries.get(id) {
    Some(e) => e.phase == Pending
    None => false
  }
}

///|
/// Return `true` when at least one tracked gate is still `Pending`.
pub fn ReadyGateTracker::has_pending(self : ReadyGateTracker) -> Bool {
  let mut pending = false
  self.entries.each(fn(_, e) { if e.phase == Pending { pending = true } })
  pending
}

///|
/// Return a point-in-time `ReadyGateSnapshot` for `id` at `now_ms`.
pub fn ReadyGateTracker::snapshot(
  self : ReadyGateTracker,
  id : Int32,
  now_ms~ : Double = 0.0,
) -> ReadyGateSnapshot? {
  match self.entries.get(id) {
    Some(e) => {
      let elapsed = if e.has_started {
        (now_ms - e.started_ms).max(0.0)
      } else {
        0.0
      }
      Some({
        node_id: id,
        phase: e.phase,
        timeout_ms: e.timeout_ms,
        elapsed_ms: elapsed,
        holding_presentation: e.phase == Pending,
      })
    }
    None => None
  }
}
