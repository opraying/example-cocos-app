/// Ring-0 formally verified discrete kernels for `Fabric/` runtime state
/// machines (frame-phase depth/overflow accounting, ready-gate latch,
/// view-pool capacity, hover diff classification, virtual-window clamping,
/// work-counter monotonicity, and frame-budget step saturation).
/// All goals are proved by `moon prove` with zero axioms; `Fabric/` calls
/// these functions directly so the proved models are the executed models.

///|
/// Saturating non-negative clamp for signed microsecond/millisecond deltas:
/// negative deltas become `0`, non-negative deltas pass through unchanged.
#inline
pub fn runtime_clamp_nonneg_i64(
  v : Int64,
) -> Int64 where {
  proof_ensure: r => r >= 0L,
  proof_ensure: r => v >= 0L || r == 0L,
  proof_ensure: r => v < 0L || r == v,
} {
  if v < 0L {
    0L
  } else {
    v
  }
}

///|
/// Saturating capacity clamp: negative capacities become `0`.
#inline
pub fn runtime_clamp_cap_i32(
  cap : Int32,
) -> Int32 where {
  proof_ensure: r => r >= 0,
  proof_ensure: r => cap >= 0 || r == 0,
  proof_ensure: r => cap < 0 || r == cap,
} {
  if cap < 0 {
    0
  } else {
    cap
  }
}

///|
/// Depth transition result for the tracked/overflow frame-phase stack.
/// `credit_top` is `1` when the previously innermost tracked phase must be
/// credited up to the transition instant (only while no overflow phase is
/// open); `resume_top` is `1` when the tracked top's start stamp must be
/// reset because an overflow phase just closed.
#derive(Eq, Debug)
pub(all) struct RuntimePhaseDepth {
  tracked : Int32
  overflow : Int32
  credit_top : Int32
  resume_top : Int32
}

///|
/// Model one `begin_phase` on the fixed-capacity exclusive phase stack:
/// the tracked depth grows until `max_depth`, further nesting accumulates
/// in `overflow`, and the tracked top is credited only on the
/// tracked-to-overflow transition (never repeatedly while overflow is open).
pub fn runtime_phase_after_begin(
  depth : Int32,
  overflow : Int32,
  max_depth : Int32,
) -> RuntimePhaseDepth where {
  proof_require: depth >= 0,
  proof_require: depth <= max_depth,
  proof_require: overflow >= 0,
  proof_require: overflow == 0 || depth == max_depth,
  proof_require: max_depth > 0,
  proof_ensure: r => r.tracked >= 0 && r.tracked <= max_depth,
  proof_ensure: r => r.overflow >= 0,
  proof_ensure: r => r.tracked + r.overflow == depth + overflow + 1,
  proof_ensure: r => (overflow == 0 && depth > 0) || r.credit_top == 0,
  proof_ensure: r => (overflow > 0 || depth == 0) || r.credit_top == 1,
  proof_ensure: r => r.resume_top == 0,
  proof_ensure: r => r.overflow == 0 || r.tracked == max_depth,
  proof_ensure: r => overflow == 0 || r.overflow == overflow + 1,
  proof_ensure: r => depth < max_depth || r.tracked == depth,
  proof_ensure: r => {
    (overflow > 0 || depth >= max_depth) || r.tracked == depth + 1
  },
  proof_ensure: r => (overflow > 0 || depth >= max_depth) || r.overflow == 0,
  proof_ensure: r => (overflow > 0 || depth < max_depth) || r.overflow == 1,
} {
  if overflow > 0 {
    { tracked: depth, overflow: overflow + 1, credit_top: 0, resume_top: 0, }
  } else if depth < max_depth {
    let credit = if depth > 0 { 1 } else { 0 }
    { tracked: depth + 1, overflow: 0, credit_top: credit, resume_top: 0, }
  } else {
    let credit = if depth > 0 { 1 } else { 0 }
    {
      tracked: depth,
      overflow: overflow + 1,
      credit_top: credit,
      resume_top: 0,
    }
  }
}

///|
/// Model one `end_phase` on the fixed-capacity exclusive phase stack:
/// closing an overflow phase decrements overflow and resumes the tracked
/// top; closing a tracked phase credits it and resumes its parent; closing
/// an empty stack is a no-op.
pub fn runtime_phase_after_end(
  depth : Int32,
  overflow : Int32,
  max_depth : Int32,
) -> RuntimePhaseDepth where {
  proof_require: depth >= 0,
  proof_require: depth <= max_depth,
  proof_require: overflow >= 0,
  proof_require: overflow == 0 || depth == max_depth,
  proof_require: max_depth > 0,
  proof_ensure: r => r.tracked >= 0 && r.tracked <= max_depth,
  proof_ensure: r => r.overflow >= 0,
  proof_ensure: r => {
    depth + overflow == 0 || r.tracked + r.overflow == depth + overflow - 1
  },
  proof_ensure: r => {
    depth + overflow > 0 || r.tracked + r.overflow == depth + overflow
  },
  proof_ensure: r => (overflow > 0 && depth > 0) || r.resume_top == 0,
  proof_ensure: r => (overflow == 0 || depth == 0) || r.resume_top == 1,
  proof_ensure: r => overflow == 0 || r.tracked == depth,
  proof_ensure: r => overflow == 0 || r.overflow == overflow - 1,
  proof_ensure: r => (overflow > 0 || depth == 0) || r.tracked == depth - 1,
} {
  if overflow > 0 {
    let resume_flag = if depth > 0 { 1 } else { 0 }
    {
      tracked: depth,
      overflow: overflow - 1,
      credit_top: 0,
      resume_top: resume_flag,
    }
  } else if depth > 0 {
    { tracked: depth - 1, overflow: 0, credit_top: 1, resume_top: 0, }
  } else {
    { tracked: depth, overflow: 0, credit_top: 0, resume_top: 0, }
  }
}

///|
/// Verify begin/end round-trip conservation for the phase stack: beginning
/// then immediately ending a phase restores the exact prior tracked and
/// overflow depths, and both steps keep tracked depth within capacity.
pub fn runtime_phase_roundtrip_check(
  depth : Int32,
  overflow : Int32,
  max_depth : Int32,
) -> Bool where {
  proof_require: depth >= 0,
  proof_require: depth <= max_depth,
  proof_require: overflow >= 0,
  proof_require: overflow == 0 || depth == max_depth,
  proof_require: max_depth > 0,
  proof_ensure: r => r == true,
} {
  let begun = runtime_phase_after_begin(depth, overflow, max_depth)
  if overflow > 0 {
    proof_assert begun.tracked == depth
    proof_assert begun.overflow == overflow + 1
  } else if depth < max_depth {
    proof_assert begun.tracked == depth + 1
    proof_assert begun.overflow == 0
  } else {
    proof_assert begun.tracked == depth
    proof_assert begun.overflow == 1
  }
  let ended = runtime_phase_after_end(begun.tracked, begun.overflow, max_depth)
  begun.tracked >= 0 &&
  begun.tracked <= max_depth &&
  begun.overflow >= 0 &&
  ended.tracked == depth &&
  ended.overflow == overflow
}

///|
/// Remaining steps for a budgeted task: `max_steps == 0` is the unlimited
/// sentinel (`-1`); otherwise the remaining count saturates at `0` once
/// `steps_taken` reaches `max_steps`.
pub fn runtime_steps_remaining(
  max_steps : Int32,
  steps_taken : Int32,
) -> Int32 where {
  proof_require: max_steps >= 0,
  proof_require: steps_taken >= 0,
  proof_ensure: r => max_steps > 0 || r == -1,
  proof_ensure: r => max_steps == 0 || r >= 0,
  proof_ensure: r => max_steps == 0 || r <= max_steps,
  proof_ensure: r => (max_steps == 0 || steps_taken < max_steps) || r == 0,
  proof_ensure: r => {
    (max_steps == 0 || steps_taken >= max_steps) || r == max_steps - steps_taken
  },
} {
  if max_steps == 0 {
    -1
  } else if steps_taken >= max_steps {
    0
  } else {
    max_steps - steps_taken
  }
}

///|
/// Ready-gate phase codes matching `ReadyGatePhase` ordering used by
/// `Fabric/ready_gate.mbt`: pending holds presentation, ready and timed-out
/// both reveal it.
pub const RUNTIME_READY_PENDING : Int32 = 0

///|
/// Ready-gate phase code for an explicitly ready (revealed) gate.
pub const RUNTIME_READY_READY : Int32 = 1

///|
/// Ready-gate phase code for a timed-out (revealed) gate.
pub const RUNTIME_READY_TIMED_OUT : Int32 = 2

///|
/// Result of one `set_ready(ready)` transition: next `phase`, plus a
/// `visibility` code (`0` = no visibility change, `1` = now holding
/// presentation, `2` = now revealed).
#derive(Eq, Debug)
pub(all) struct RuntimeReadyStep {
  phase : Int32
  visibility : Int32
}

///|
/// Model `ReadyGateTracker::set_ready`: `ready == false` always lands in
/// `Pending` (holding); `ready == true` always leaves `Pending`. A
/// visibility event is reported only when holding/revealed actually flips,
/// so signalling ready on an already revealed (ready or timed-out) gate is
/// a latch no-op.
pub fn runtime_ready_step(
  phase : Int32,
  ready : Bool,
) -> RuntimeReadyStep where {
  proof_require: phase >= 0,
  proof_require: phase <= 2,
  proof_ensure: r => r.phase >= 0 && r.phase <= 2,
  proof_ensure: r => r.visibility >= 0 && r.visibility <= 2,
  proof_ensure: r => ready || r.phase == 0,
  proof_ensure: r => !ready || r.phase != 0,
  proof_ensure: r => !(ready && phase == 0) || r.visibility == 2,
  proof_ensure: r => !(!ready && phase != 0) || r.visibility == 1,
  proof_ensure: r => !(ready && phase != 0) || r.visibility == 0,
  proof_ensure: r => !(!ready && phase == 0) || r.visibility == 0,
  proof_ensure: r => r.visibility != 1 || r.phase == 0,
  proof_ensure: r => r.visibility != 2 || r.phase != 0,
} {
  if ready {
    if phase == 0 {
      { phase: 1, visibility: 2, }
    } else {
      { phase: 1, visibility: 0, }
    }
  } else if phase == 0 {
    { phase: 0, visibility: 0, }
  } else {
    { phase: 0, visibility: 1, }
  }
}

///|
/// Whether registering a gate is newly holding: only a previously absent
/// gate (`exists == false`) is newly registered; re-registering any
/// existing gate (pending or settled) is rejected without side effects.
pub fn runtime_register_accepts(
  present : Bool,
) -> Bool where {
  proof_ensure: r => r == !present,
} {
  !present
}

///|
/// Result of parking one view id in a capacity-bounded pool bucket:
/// next `len`, whether an id was `evicted` (returned for destruction), and
/// whether the bucket length grew (`accepted`).
#derive(Eq, Debug)
pub(all) struct RuntimePoolStep {
  len : Int32
  evicted : Int32
  accepted : Int32
}

///|
/// Model one `ViewRecyclePool::recycle` into a bucket holding `len` of
/// `cap` entries: duplicates keep the length, a zero-capacity bucket
/// immediately evicts the incoming id, a non-full bucket grows by one, and
/// a full bucket evicts its oldest entry while keeping its length.
pub fn runtime_pool_recycle(
  len : Int32,
  cap : Int32,
  is_dup : Bool,
) -> RuntimePoolStep where {
  proof_require: len >= 0,
  proof_require: len <= cap,
  proof_require: cap >= 0,
  proof_ensure: r => r.len >= 0 && r.len <= cap,
  proof_ensure: r => {
    !is_dup || (r.len == len && r.evicted == 0 && r.accepted == 0)
  },
  proof_ensure: r => is_dup || r.evicted == 0 || r.len == cap,
  proof_ensure: r => (is_dup || cap == 0 || len >= cap) || r.len == len + 1,
  proof_ensure: r => (is_dup || cap == 0 || len >= cap) || r.evicted == 0,
  proof_ensure: r => (is_dup || cap > 0) || r.evicted == 1,
  proof_ensure: r => r.accepted == 0 || r.len == len + 1,
} {
  if is_dup {
    { len, evicted: 0, accepted: 0, }
  } else if cap == 0 {
    { len: 0, evicted: 1, accepted: 0, }
  } else if len < cap {
    { len: len + 1, evicted: 0, accepted: 1, }
  } else {
    { len: cap, evicted: 1, accepted: 0, }
  }
}

///|
/// Hover diff event code for one node id: `0` = no event, `1` = leave
/// (was hovered, no longer is), `2` = enter (newly hovered).
pub fn runtime_hover_event(
  in_old : Bool,
  in_new : Bool,
) -> Int32 where {
  proof_ensure: r => !(in_old && !in_new) || r == 1,
  proof_ensure: r => !(!in_old && in_new) || r == 2,
  proof_ensure: r => !(in_old && in_new) || r == 0,
  proof_ensure: r => !(!in_old && !in_new) || r == 0,
  proof_ensure: r => r == 1 || !(in_old && !in_new),
  proof_ensure: r => r == 2 || !(!in_old && in_new),
} {
  if in_old {
    if in_new {
      0
    } else {
      1
    }
  } else if in_new {
    2
  } else {
    0
  }
}

///|
/// Half-open virtual window `[start, end)` clamped into `[0, count]` with
/// `start <= end` always preserved.
#derive(Eq, Debug)
pub(all) struct RuntimeWindow {
  start : Int32
  end : Int32
}

///|
/// Clamp a candidate half-open window into index bounds: `start` clamps
/// into `[0, count]`, then `end` clamps into `[start, count]`.
pub fn runtime_window_clamp(
  win_start : Int32,
  win_end : Int32,
  count : Int32,
) -> RuntimeWindow where {
  proof_require: count >= 0,
  proof_ensure: r => r.start >= 0 && r.start <= count,
  proof_ensure: r => r.end >= r.start && r.end <= count,
  proof_ensure: r => count > 0 || (r.start == 0 && r.end == 0),
} {
  let s = if win_start < 0 {
    0
  } else if win_start > count {
    count
  } else {
    win_start
  }
  let e = if win_end < s {
    s
  } else if win_end > count {
    count
  } else {
    win_end
  }
  { start: s, end: e, }
}

///|
/// Monotone work-counter bump: non-positive deltas are ignored, positive
/// deltas add exactly. Counters are bounded well below the `Int64` range
/// so the mathematical model and the executed value coincide.
pub fn runtime_counter_bump(
  value : Int64,
  delta : Int64,
) -> Int64 where {
  proof_require: value >= 0L,
  proof_require: value <= 1000000000000000000L,
  proof_require: delta <= 1000000000000000000L,
  proof_ensure: r => r >= value,
  proof_ensure: r => delta > 0L || r == value,
  proof_ensure: r => delta <= 0L || r == value + delta,
} {
  if delta <= 0L {
    value
  } else {
    value + delta
  }
}

///|
/// Verify the ready-gate latch composition: once revealed, repeated
/// `ready == true` signals keep the gate revealed with no further
/// visibility events, and once holding, repeated `ready == false` signals
/// keep it holding with no further visibility events.
pub fn runtime_ready_latch_check(
  phase : Int32,
) -> Bool where {
  proof_require: phase >= 0,
  proof_require: phase <= 2,
  proof_ensure: r => r == true,
} {
  let revealed_once = runtime_ready_step(phase, true)
  let revealed_twice = runtime_ready_step(revealed_once.phase, true)
  let held_once = runtime_ready_step(phase, false)
  let held_twice = runtime_ready_step(held_once.phase, false)
  revealed_twice.phase != 0 &&
  revealed_twice.visibility == 0 &&
  held_twice.phase == 0 &&
  held_twice.visibility == 0
}
