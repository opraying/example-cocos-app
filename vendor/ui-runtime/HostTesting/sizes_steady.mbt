///|
/// Which resolved layout box dimension triggered a `SizesSteadyAudit` fault.
#derive(Eq, Debug)
pub(all) enum SizesAxis {
  Width
  Height
  Left
  Top
}

///|
pub impl Show for SizesAxis with fn output(self, logger) {
  match self {
    Width => logger.write_string("Width")
    Height => logger.write_string("Height")
    Left => logger.write_string("Left")
    Top => logger.write_string("Top")
  }
}

///|
/// Category of layout geometry instability caught by `SizesSteadyAudit`.
#derive(Eq, Debug)
pub(all) enum SizesFaultKind {
  Jump
  VelocitySpike
  Reversal
}

///|
pub impl Show for SizesFaultKind with fn output(self, logger) {
  match self {
    Jump => logger.write_string("Jump")
    VelocitySpike => logger.write_string("VelocitySpike")
    Reversal => logger.write_string("Reversal")
  }
}

///|
/// Structured geometry stability fault emitted when a laid-out node jumps,
/// spikes in velocity, or reverses direction outside active input/exemptions.
#derive(Eq, Debug)
pub(all) struct SizesFault {
  kind : SizesFaultKind
  axis : SizesAxis
  node_id : Int32
  testid : String
  prev_val : Double
  curr_val : Double
  dt_ms : Double
  detail : String
}

///|
pub impl Show for SizesFault with fn output(self, logger) {
  logger.write_string(
    "SizesFault(\{self.kind}, \{self.axis}, node=\{self.node_id}, testid=\{self.testid}, prev=\{self.prev_val}, curr=\{self.curr_val}, dt_ms=\{self.dt_ms}: \{self.detail})",
  )
}

///|
priv struct SizesAxisSample {
  mut last_val : Double
  mut last_t_ms : Double
  mut prev_delta : Double
  mut prev_delta_ms : Double
  mut has_prev_delta : Bool
}

///|
priv struct SizesNodeSamples {
  w : SizesAxisSample
  h : SizesAxisSample
  x : SizesAxisSample
  y : SizesAxisSample
}

///|
fn SizesAxisSample::init(val : Double, t_ms : Double) -> SizesAxisSample {
  {
    last_val: val,
    last_t_ms: t_ms,
    prev_delta: 0.0,
    prev_delta_ms: t_ms,
    has_prev_delta: false,
  }
}

///|
fn sizes_abs(v : Double) -> Double {
  if v < 0.0 {
    -v
  } else {
    v
  }
}

///|
/// Frame-to-frame layout box stability gate inspired by `sizes_steady.pion`.
///
/// Tracks rendered layout boxes (`Width`, `Height`, `Left`, `Top`) across
/// settled frames (`t_ms`) to catch single-frame jumps (`Jump`), velocity
/// spikes (`VelocitySpike`), and back-and-forth sawtooth oscillation (`Reversal`)
/// while honoring explicitly `exempt` nodes and active drag/input grace windows.
pub struct SizesSteadyAudit {
  jump_tol_px : Double
  max_vel_px_per_s : Double
  min_reversal_px : Double
  reversal_window_ms : Double
  input_grace_ms : Double
  exempt_ids : Map[Int32, Bool]
  priv seen : Map[Int32, SizesNodeSamples]
  priv recorded : Array[SizesFault]
  priv mut last_input_ms : Double?
}

///|
pub fn SizesSteadyAudit::new(
  jump_tol_px~ : Double = 24.0,
  max_vel_px_per_s~ : Double = 4000.0,
  min_reversal_px~ : Double = 2.0,
  reversal_window_ms~ : Double = 120.0,
  input_grace_ms~ : Double = 0.0,
) -> SizesSteadyAudit {
  {
    jump_tol_px,
    max_vel_px_per_s,
    min_reversal_px,
    reversal_window_ms,
    input_grace_ms,
    exempt_ids: Map([]),
    seen: Map([]),
    recorded: [],
    last_input_ms: None,
  }
}

///|
/// Exempt `node_id` from stability fault reporting (for intentional transitions
/// such as animated indicators or live virtualized items).
pub fn SizesSteadyAudit::exempt(
  self : SizesSteadyAudit,
  node_id : Int32,
) -> Unit {
  self.exempt_ids[node_id] = true
  self.seen.remove(node_id)
}

///|
/// Return a copy of all stability faults accumulated so far.
pub fn SizesSteadyAudit::faults(self : SizesSteadyAudit) -> Array[SizesFault] {
  self.recorded.copy()
}

///|
/// Clear tracked frame history and accumulated faults while keeping exemptions
/// (unless `clear_exempt=true`).
pub fn SizesSteadyAudit::reset(
  self : SizesSteadyAudit,
  clear_exempt~ : Bool = false,
) -> Unit {
  self.seen.clear()
  self.recorded.clear()
  self.last_input_ms = None
  if clear_exempt {
    self.exempt_ids.clear()
  }
}

///|
fn SizesSteadyAudit::in_input_grace(
  self : SizesSteadyAudit,
  t_ms : Double,
  input_active : Bool,
) -> Bool {
  if input_active {
    self.last_input_ms = Some(t_ms)
    return true
  }
  if self.input_grace_ms <= 0.0 {
    return false
  }
  match self.last_input_ms {
    Some(prev_ms) => t_ms >= prev_ms && t_ms - prev_ms <= self.input_grace_ms
    None => false
  }
}

///|
fn SizesSteadyAudit::check_axis(
  self : SizesSteadyAudit,
  node_id : Int32,
  testid : String,
  axis : SizesAxis,
  sample : SizesAxisSample,
  curr_val : Double,
  t_ms : Double,
  grace : Bool,
  step_faults : Array[SizesFault],
) -> Unit {
  if grace {
    sample.last_val = curr_val
    sample.last_t_ms = t_ms
    sample.prev_delta = 0.0
    sample.prev_delta_ms = t_ms
    sample.has_prev_delta = false
    return
  }
  let dt_ms = t_ms - sample.last_t_ms
  let prev_val = sample.last_val
  let delta = curr_val - prev_val
  let abs_delta = sizes_abs(delta)

  if abs_delta > self.jump_tol_px {
    let fault : SizesFault = {
      kind: Jump,
      axis,
      node_id,
      testid,
      prev_val,
      curr_val,
      dt_ms,
      detail: "delta \{delta}px exceeded jump_tol \{self.jump_tol_px}px",
    }
    self.recorded.push(fault)
    step_faults.push(fault)
  }

  if dt_ms > 0.0 && abs_delta >= self.min_reversal_px {
    let vel = abs_delta / (dt_ms / 1000.0)
    if vel > self.max_vel_px_per_s {
      let fault : SizesFault = {
        kind: VelocitySpike,
        axis,
        node_id,
        testid,
        prev_val,
        curr_val,
        dt_ms,
        detail: "velocity \{vel}px/s exceeded max \{self.max_vel_px_per_s}px/s",
      }
      self.recorded.push(fault)
      step_faults.push(fault)
    }
  }

  if abs_delta >= self.min_reversal_px {
    if sample.has_prev_delta &&
      sample.prev_delta * delta < 0.0 &&
      t_ms >= sample.prev_delta_ms &&
      t_ms - sample.prev_delta_ms <= self.reversal_window_ms {
      let fault : SizesFault = {
        kind: Reversal,
        axis,
        node_id,
        testid,
        prev_val,
        curr_val,
        dt_ms,
        detail: "sawtooth reversal \{sample.prev_delta}px -> \{delta}px within \{t_ms - sample.prev_delta_ms}ms",
      }
      self.recorded.push(fault)
      step_faults.push(fault)
    }
    sample.prev_delta = delta
    sample.prev_delta_ms = t_ms
    sample.has_prev_delta = true
  }

  sample.last_val = curr_val
  sample.last_t_ms = t_ms
}

///|
/// Sample current rendered layout rects from `session` at timestamp `t_ms`
/// and return any faults detected on this frame transition.
pub fn[Node] SizesSteadyAudit::step(
  self : SizesSteadyAudit,
  session : @UiHost.UiHostSession[Node],
  t_ms : Double,
  input_active~ : Bool = false,
) -> Array[SizesFault] {
  let step_faults : Array[SizesFault] = []
  let grace = self.in_input_grace(t_ms, input_active)
  let rects = session.snapshot_layout_rects()
  let ids : Array[Int32] = []
  rects.each(fn(id, _rect) { ids.push(id) })
  ids.sort()

  let live_ids : Map[Int32, Bool] = Map([])
  for id in ids {
    if self.exempt_ids.get(id).unwrap_or(false) {
      continue
    }
    match session.get_node(id) {
      Some(live) => if is_craft_node_hidden(live) { continue }
      None => continue
    }
    let rect = match rects.get(id) {
      Some(r) => r
      None => continue
    }
    if !(is_finite_num(rect.x) &&
      is_finite_num(rect.y) &&
      is_finite_num(rect.w) &&
      is_finite_num(rect.h)) {
      continue
    }
    live_ids[id] = true
    let testid = session.node_testid_of(id).unwrap_or("")
    match self.seen.get(id) {
      None =>
        self.seen[id] = {
          w: SizesAxisSample::init(rect.w, t_ms),
          h: SizesAxisSample::init(rect.h, t_ms),
          x: SizesAxisSample::init(rect.x, t_ms),
          y: SizesAxisSample::init(rect.y, t_ms),
        }
      Some(samples) => {
        self.check_axis(
          id,
          testid,
          Width,
          samples.w,
          rect.w,
          t_ms,
          grace,
          step_faults,
        )
        self.check_axis(
          id,
          testid,
          Height,
          samples.h,
          rect.h,
          t_ms,
          grace,
          step_faults,
        )
        self.check_axis(
          id,
          testid,
          Left,
          samples.x,
          rect.x,
          t_ms,
          grace,
          step_faults,
        )
        self.check_axis(
          id,
          testid,
          Top,
          samples.y,
          rect.y,
          t_ms,
          grace,
          step_faults,
        )
      }
    }
  }

  let stale : Array[Int32] = []
  self.seen.each(fn(id, _samples) {
    if !live_ids.get(id).unwrap_or(false) {
      stale.push(id)
    }
  })
  for id in stale {
    self.seen.remove(id)
  }

  step_faults
}
