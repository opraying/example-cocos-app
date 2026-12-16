///|
/// Single-frame cooperative preparation scheduler (`FrameBudgetScheduler`) with
/// multi-lane round-robin within `budget_ms`, `starved` anti-starvation promotion,
/// generation superseding, and owner-alive checks (`native+js`, zero FFI).

///|
/// Incremental preparation step result returned by scheduled lane work.
#derive(Eq, @debug.Debug)
pub(all) enum PrepStep[T] {
  More
  Ready(T)
}

///|
/// Terminal outcome reason when preparation finishes without delivering `Ready(T)`.
#derive(Eq, @debug.Debug)
pub(all) enum PrepEnd {
  Superseded
  Cancelled
  Gone
  OverLimit
}

///|
priv enum TaskRunOutcome {
  OutcomeMore
  OutcomeReady
  OutcomeEnded(PrepEnd)
}

///|
/// Handle to a scheduled preparation task allowing explicit cancellation.
#derive(Eq, @debug.Debug)
pub(all) struct PrepHandle {
  task_id : Int32
}

///|
priv struct PrepTask {
  id : Int32
  priority : Int32
  generation : Int64
  max_steps : Int32
  mut steps_taken : Int32
  mut cancelled : Bool
  mut active : Bool
  mut starved : Bool
  mut stepped_this_frame : Bool
  current_generation : () -> Int64
  owner_alive : () -> Bool
  run_step : () -> TaskRunOutcome
  notify_end : (PrepEnd) -> Unit
}

///|
/// Per-frame execution summary emitted by `FrameBudgetScheduler::run_frame`.
#derive(Eq, @debug.Debug)
pub(all) struct FrameBudgetReport {
  steps_executed : Int32
  completed_count : Int32
  superseded_count : Int32
  cancelled_count : Int32
  gone_count : Int32
  over_limit_count : Int32
  starved_promoted : Int32
  starved_remaining : Int32
  elapsed_ms : Double
  budget_exhausted : Bool
}

///|
/// Cooperative multi-lane frame budget scheduler preventing UI hydration/prep
/// jank, low-priority starvation, and stale generation or dead-owner commits.
pub struct FrameBudgetScheduler {
  priv clock : () -> Double
  priv default_budget_ms : Double
  priv mut next_task_id : Int32
  priv tasks : Array[PrepTask]
  priv mut rr_cursor : Int32
  priv mut starved_cursor : Int32
  priv mut total_steps : Int64
  priv mut total_completed : Int64
  priv mut total_superseded : Int64
  priv mut total_cancelled : Int64
  priv mut total_gone : Int64
  priv mut total_over_limit : Int64
  priv mut total_starved_promoted : Int64
  priv mut run_steps : Int32
  priv mut run_superseded : Int32
  priv mut run_cancelled : Int32
  priv mut run_gone : Int32
  priv mut run_over_limit : Int32
  priv mut run_completed : Int32
}

///|
/// Construct a `FrameBudgetScheduler` with optional `default_budget_ms` and injectable `clock` (in ms).
pub fn FrameBudgetScheduler::new(
  default_budget_ms~ : Double = 4.0,
  clock~ : () -> Double = fn() { 0.0 },
) -> FrameBudgetScheduler {
  let b = if default_budget_ms > 0.0 { default_budget_ms } else { 4.0 }
  {
    clock,
    default_budget_ms: b,
    next_task_id: 1,
    tasks: [],
    rr_cursor: 0,
    starved_cursor: 0,
    total_steps: 0L,
    total_completed: 0L,
    total_superseded: 0L,
    total_cancelled: 0L,
    total_gone: 0L,
    total_over_limit: 0L,
    total_starved_promoted: 0L,
    run_steps: 0,
    run_superseded: 0,
    run_cancelled: 0,
    run_gone: 0,
    run_over_limit: 0,
    run_completed: 0,
  }
}

///|
/// Return the number of currently active (pending/running) tasks.
pub fn FrameBudgetScheduler::active_count(self : FrameBudgetScheduler) -> Int32 {
  let mut n = 0
  for t in self.tasks {
    if t.active {
      n += 1
    }
  }
  n
}

///|
/// Return the number of currently active tasks currently flagged `starved`.
pub fn FrameBudgetScheduler::starved_count(
  self : FrameBudgetScheduler,
) -> Int32 {
  let mut n = 0
  for t in self.tasks {
    if t.active && t.starved {
      n += 1
    }
  }
  n
}

///|
/// Return cumulative cooperative steps executed across all frames.
pub fn FrameBudgetScheduler::total_steps(self : FrameBudgetScheduler) -> Int64 {
  self.total_steps
}

///|
/// Return cumulative completed (`Ready`) task count.
pub fn FrameBudgetScheduler::total_completed(
  self : FrameBudgetScheduler,
) -> Int64 {
  self.total_completed
}

///|
/// Return cumulative `Superseded` task count.
pub fn FrameBudgetScheduler::total_superseded(
  self : FrameBudgetScheduler,
) -> Int64 {
  self.total_superseded
}

///|
/// Return cumulative `Cancelled` task count.
pub fn FrameBudgetScheduler::total_cancelled(
  self : FrameBudgetScheduler,
) -> Int64 {
  self.total_cancelled
}

///|
/// Return cumulative `Gone` task count.
pub fn FrameBudgetScheduler::total_gone(self : FrameBudgetScheduler) -> Int64 {
  self.total_gone
}

///|
/// Return cumulative `OverLimit` task count.
pub fn FrameBudgetScheduler::total_over_limit(
  self : FrameBudgetScheduler,
) -> Int64 {
  self.total_over_limit
}

///|
/// Return cumulative anti-starvation lane promotions executed across frames.
pub fn FrameBudgetScheduler::total_starved_promoted(
  self : FrameBudgetScheduler,
) -> Int64 {
  self.total_starved_promoted
}

///|
/// Cancel a scheduled task by handle; cancelled tasks never step or commit `on_ready`.
pub fn FrameBudgetScheduler::cancel(
  self : FrameBudgetScheduler,
  handle : PrepHandle,
) -> Bool {
  for t in self.tasks {
    if t.id == handle.task_id && t.active {
      t.cancelled = true
      return true
    }
  }
  false
}

///|
/// Enqueue an incremental task onto the scheduler.
///
/// Both before each step and immediately before committing `on_ready(val)`,
/// the scheduler checks `cancelled`, `owner_alive()`, and `current_generation() == generation`
/// so superseded or unmounted work is never delivered.
pub fn[T] FrameBudgetScheduler::enqueue(
  self : FrameBudgetScheduler,
  priority~ : Int32 = 0,
  generation~ : Int64 = 0L,
  current_generation~ : () -> Int64 = fn() { generation },
  owner_alive~ : () -> Bool = fn() { true },
  max_steps~ : Int32 = 0,
  step~ : () -> PrepStep[T],
  on_ready~ : (T) -> Unit,
  on_end~ : (PrepEnd) -> Unit = fn(_) { () },
) -> PrepHandle {
  let id = self.next_task_id
  self.next_task_id += 1
  let task_idx = self.tasks.length()
  let mut slot_ref : PrepTask? = None
  let is_still_valid = fn() -> PrepEnd? {
    match slot_ref {
      Some(s) => if s.cancelled { return Some(Cancelled) }
      None => ()
    }
    if !owner_alive() {
      return Some(Gone)
    }
    if current_generation() != generation {
      return Some(Superseded)
    }
    None
  }
  let task : PrepTask = {
    id,
    priority,
    generation,
    max_steps: if max_steps > 0 {
      max_steps
    } else {
      0
    },
    steps_taken: 0,
    cancelled: false,
    active: true,
    starved: false,
    stepped_this_frame: false,
    current_generation,
    owner_alive,
    run_step: fn() {
      match is_still_valid() {
        Some(reason) => return OutcomeEnded(reason)
        None => ()
      }
      match step() {
        More =>
          // Re-check validity even on `More` so an immediately superseded/gone step terminates cleanly.
          match is_still_valid() {
            Some(reason) => OutcomeEnded(reason)
            None => OutcomeMore
          }
        Ready(value) =>
          match is_still_valid() {
            Some(reason) => OutcomeEnded(reason)
            None => {
              on_ready(value)
              OutcomeReady
            }
          }
      }
    },
    notify_end: on_end,
  }
  slot_ref = Some(task)
  ignore(task_idx)
  self.tasks.push(task)
  { task_id: id, }
}

///|
fn FrameBudgetScheduler::finalize_end(
  self : FrameBudgetScheduler,
  task : PrepTask,
  reason : PrepEnd,
) -> Unit {
  task.active = false
  task.starved = false
  match reason {
    Superseded => {
      self.total_superseded += 1L
      self.run_superseded += 1
    }
    Cancelled => {
      self.total_cancelled += 1L
      self.run_cancelled += 1
    }
    Gone => {
      self.total_gone += 1L
      self.run_gone += 1
    }
    OverLimit => {
      self.total_over_limit += 1L
      self.run_over_limit += 1
    }
  }
  (task.notify_end)(reason)
}

///|
fn FrameBudgetScheduler::try_step_task(
  self : FrameBudgetScheduler,
  idx : Int32,
) -> Bool {
  let task = self.tasks[idx]
  if !task.active {
    return false
  }
  if task.cancelled {
    self.finalize_end(task, Cancelled)
    return false
  }
  if !(task.owner_alive)() {
    self.finalize_end(task, Gone)
    return false
  }
  if (task.current_generation)() != task.generation {
    self.finalize_end(task, Superseded)
    return false
  }
  // Proved saturation (`runtime_steps_remaining`): `0` remaining iff a
  // bounded task has already taken `max_steps` steps (`-1` = unlimited).
  if @FabricKernel.runtime_steps_remaining(task.max_steps, task.steps_taken) ==
    0 {
    self.finalize_end(task, OverLimit)
    return false
  }
  task.starved = false
  task.steps_taken += 1
  task.stepped_this_frame = true
  self.total_steps += 1L
  self.run_steps += 1
  match (task.run_step)() {
    OutcomeMore =>
      if @FabricKernel.runtime_steps_remaining(task.max_steps, task.steps_taken) ==
        0 {
        self.finalize_end(task, OverLimit)
      }
    OutcomeReady => {
      task.active = false
      task.starved = false
      self.total_completed += 1L
      self.run_completed += 1
    }
    OutcomeEnded(reason) => self.finalize_end(task, reason)
  }
  true
}

///|
fn FrameBudgetScheduler::compact_inactive(self : FrameBudgetScheduler) -> Unit {
  let mut has_inactive = false
  for t in self.tasks {
    if !t.active {
      has_inactive = true
      break
    }
  }
  if !has_inactive {
    return
  }
  self.tasks.retain(fn(t) { t.active })
  let n = self.tasks.length()
  if n == 0 {
    self.rr_cursor = 0
    self.starved_cursor = 0
  } else {
    self.rr_cursor = self.rr_cursor % n
    self.starved_cursor = self.starved_cursor % n
  }
}

///|
/// Execute one cooperative frame within `budget_ms` (or `default_budget_ms` if omitted).
///
/// Phase 1 promotes any lane flagged `starved` from the previous frame for at
/// least one guaranteed catch-up step before high-priority preemption runs again.
/// Phase 2 dispatches active lanes by highest priority with round-robin within
/// ties until the budget expires. Any active lane receiving 0 steps is marked
/// `starved` for the next frame.
pub fn FrameBudgetScheduler::run_frame(
  self : FrameBudgetScheduler,
  budget_ms? : Double,
) -> FrameBudgetReport {
  let start_ms = (self.clock)()
  let budget = match budget_ms {
    Some(b) => if b > 0.0 { b } else { self.default_budget_ms }
    None => self.default_budget_ms
  }
  let n = self.tasks.length()
  if n == 0 {
    return {
      steps_executed: 0,
      completed_count: 0,
      superseded_count: 0,
      cancelled_count: 0,
      gone_count: 0,
      over_limit_count: 0,
      starved_promoted: 0,
      starved_remaining: 0,
      elapsed_ms: 0.0,
      budget_exhausted: false,
    }
  }
  self.run_steps = 0
  self.run_superseded = 0
  self.run_cancelled = 0
  self.run_gone = 0
  self.run_over_limit = 0
  self.run_completed = 0
  for t in self.tasks {
    t.stepped_this_frame = false
  }
  let mut starved_promoted = 0

  // Phase 1: Anti-starvation pass — give previously starved lanes 1 catch-up step first.
  let mut checked = 0
  let mut sc = self.starved_cursor % n
  while checked < n {
    let idx = sc
    sc = (sc + 1) % n
    checked += 1
    let t = self.tasks[idx]
    if t.active && t.starved {
      if self.try_step_task(idx) {
        starved_promoted += 1
        self.total_starved_promoted += 1L
      }
      self.starved_cursor = sc
      if (self.clock)() - start_ms >= budget {
        break
      }
    }
  }

  // Phase 2: Priority + round-robin execution within remaining frame budget.
  let mut exhausted = (self.clock)() - start_ms >= budget
  while !exhausted {
    let mut best_priority = -2147483648
    let mut has_runnable = false
    for t in self.tasks {
      if t.active && t.priority > best_priority {
        best_priority = t.priority
        has_runnable = true
      }
    }
    if !has_runnable {
      break
    }
    let mut stepped_any = false
    let mut scan = 0
    let mut cur = self.rr_cursor % n
    while scan < n {
      let idx = cur
      cur = (cur + 1) % n
      scan += 1
      let t = self.tasks[idx]
      if t.active && t.priority == best_priority {
        let did_step = self.try_step_task(idx)
        self.rr_cursor = cur
        if did_step {
          stepped_any = true
        }
        if (self.clock)() - start_ms >= budget {
          exhausted = true
          break
        }
        if did_step {
          break
        }
      }
    }
    if !stepped_any {
      // Only terminated tasks were pruned in this pass; keep scanning remaining active tasks.
      let mut any_left = false
      for t in self.tasks {
        if t.active {
          any_left = true
          break
        }
      }
      if !any_left {
        break
      }
    }
  }

  // Phase 3: Mark active un-stepped lanes as starved for the next frame.
  let mut starved_remaining = 0
  for i in 0..<n {
    let t = self.tasks[i]
    if t.active {
      if !t.stepped_this_frame {
        t.starved = true
      }
      if t.starved {
        starved_remaining += 1
      }
    }
  }

  let elapsed_ms = ((self.clock)() - start_ms).max(0.0)
  self.compact_inactive()
  {
    steps_executed: self.run_steps,
    completed_count: self.run_completed,
    superseded_count: self.run_superseded,
    cancelled_count: self.run_cancelled,
    gone_count: self.run_gone,
    over_limit_count: self.run_over_limit,
    starved_promoted,
    starved_remaining,
    elapsed_ms,
    budget_exhausted: exhausted || elapsed_ms >= budget,
  }
}
