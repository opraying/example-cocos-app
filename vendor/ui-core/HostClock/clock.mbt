///|
/// Ring-0 deterministic virtual clock (`Int64` microseconds), `(due_us, seq)`
/// min-heap `TimerQueue`, and FIFO `IoCompletionQueue` (`native+js`, zero FFI).

///|
const MAX_I64 : Int64 = 9223372036854775807L

///|
const MIN_I64 : Int64 = -9223372036854775807L - 1L

///|
/// Opaque monotonic timer handle returned by `HostClock::schedule_after` and
/// `HostClock::schedule_every`.
#derive(Eq, Compare, Hash, @debug.Debug)
pub struct TimerId(Int64)

///|
/// Return the underlying monotonic sequence ID.
pub fn TimerId::raw(self : TimerId) -> Int64 {
  self.0
}

///|
/// Convert a millisecond timestamp (`Double`) to integer microseconds (`Int64`),
/// rounding half away from zero and clamping `NaN` / out-of-range values safely.
pub fn ms_to_us(ms : Double) -> Int64 {
  if ms != ms {
    return 0L
  }
  let scaled = ms * 1000.0
  if scaled >= 9223372036854775808.0 {
    return MAX_I64
  }
  if scaled <= -9223372036854775808.0 {
    return MIN_I64
  }
  if scaled >= 0.0 {
    (scaled + 0.5).to_int64()
  } else {
    (scaled - 0.5).to_int64()
  }
}

///|
fn saturating_add_i64(a : Int64, b : Int64) -> Int64 {
  if b <= 0L {
    return a
  }
  if a > MAX_I64 - b {
    MAX_I64
  } else {
    a + b
  }
}

///|
priv struct TimerEntry {
  id : TimerId
  due_us : Int64
  seq : Int64
  interval_us : Int64
  cb : () -> Unit
}

///|
fn timer_entry_less(a : TimerEntry, b : TimerEntry) -> Bool {
  a.due_us < b.due_us || (a.due_us == b.due_us && a.seq < b.seq)
}

///|
fn heap_sift_up(heap : Array[TimerEntry], idx_in : Int32) -> Unit {
  let mut idx = idx_in
  while idx > 0 {
    let parent = (idx - 1) / 2
    if timer_entry_less(heap[idx], heap[parent]) {
      let tmp = heap[idx]
      heap[idx] = heap[parent]
      heap[parent] = tmp
      idx = parent
    } else {
      break
    }
  }
}

///|
fn heap_sift_down(heap : Array[TimerEntry], idx_in : Int32) -> Unit {
  let len = heap.length()
  let mut idx = idx_in
  for ;; {
    let left = idx * 2 + 1
    if left >= len {
      break
    }
    let right = left + 1
    let mut smallest = left
    if right < len && timer_entry_less(heap[right], heap[left]) {
      smallest = right
    }
    if timer_entry_less(heap[smallest], heap[idx]) {
      let tmp = heap[idx]
      heap[idx] = heap[smallest]
      heap[smallest] = tmp
      idx = smallest
    } else {
      break
    }
  }
}

///|
fn heap_push(heap : Array[TimerEntry], entry : TimerEntry) -> Unit {
  heap.push(entry)
  heap_sift_up(heap, heap.length() - 1)
}

///|
fn heap_pop(heap : Array[TimerEntry]) -> TimerEntry {
  let top = heap[0]
  let last = heap.unsafe_pop()
  if !heap.is_empty() {
    heap[0] = last
    heap_sift_down(heap, 0)
  }
  top
}

///|
/// Unified deterministic host clock combining monotonic `virtual_now_us`,
/// `(due_us, seq)`-ordered timer heap, and frame-boundary FIFO `IoCompletionQueue`.
pub struct HostClock {
  priv mut virtual_now_us : Int64
  priv mut next_seq : Int64
  priv mut generation : Int64
  priv heap : Array[TimerEntry]
  priv active_timers : Map[Int64, Bool]
  priv completions : Array[() -> Unit]
}

///|
/// Create a new `HostClock` initialized at `initial_us` (default `0L`).
pub fn HostClock::new(initial_us~ : Int64 = 0L) -> HostClock {
  {
    virtual_now_us: initial_us,
    next_seq: 1L,
    generation: 0L,
    heap: [],
    active_timers: Map([]),
    completions: [],
  }
}

///|
/// Current monotonic virtual timestamp in microseconds.
pub fn HostClock::now_us(self : HostClock) -> Int64 {
  self.virtual_now_us
}

///|
/// Current monotonic virtual timestamp in milliseconds.
pub fn HostClock::now_ms(self : HostClock) -> Double {
  self.virtual_now_us.to_double() / 1000.0
}

///|
fn HostClock::prune_cancelled_top(self : HostClock) -> Unit {
  while !self.heap.is_empty() {
    if self.active_timers.contains(self.heap[0].id.0) {
      break
    }
    ignore(heap_pop(self.heap))
  }
}

///|
/// Schedule a one-shot callback after `delay_us` microseconds from `now_us()`.
pub fn HostClock::schedule_after(
  self : HostClock,
  delay_us : Int64,
  cb : () -> Unit,
) -> TimerId {
  let clamped_delay = if delay_us < 0L { 0L } else { delay_us }
  let due_us = saturating_add_i64(self.virtual_now_us, clamped_delay)
  let seq = self.next_seq
  self.next_seq += 1L
  let id = TimerId(seq)
  self.active_timers.set(seq, true)
  heap_push(self.heap, { id, due_us, seq, interval_us: 0L, cb, })
  id
}

///|
/// Schedule a repeating callback every `interval_us` microseconds.
/// Non-positive intervals (`interval_us <= 0L`) safely fire once at `now_us()`
/// without entering an infinite loop.
pub fn HostClock::schedule_every(
  self : HostClock,
  interval_us : Int64,
  cb : () -> Unit,
) -> TimerId {
  let (due_us, effective_interval) = if interval_us <= 0L {
    (self.virtual_now_us, 0L)
  } else {
    (saturating_add_i64(self.virtual_now_us, interval_us), interval_us)
  }
  let seq = self.next_seq
  self.next_seq += 1L
  let id = TimerId(seq)
  self.active_timers.set(seq, true)
  heap_push(self.heap, { id, due_us, seq, interval_us: effective_interval, cb, })
  id
}

///|
/// Cancel a previously scheduled timer. Returns `true` if the timer was still active.
pub fn HostClock::cancel(self : HostClock, id : TimerId) -> Bool {
  if self.active_timers.contains(id.0) {
    self.active_timers.remove(id.0)
    if self.active_timers.is_empty() {
      self.heap.clear()
    }
    true
  } else {
    false
  }
}

///|
/// Enqueue an external async I/O completion callback onto the FIFO `IoCompletionQueue`.
pub fn HostClock::enqueue_completion(
  self : HostClock,
  task : () -> Unit,
) -> Unit {
  self.completions.push(task)
}

///|
/// Return `true` when one or more completions are queued for the next frame boundary.
pub fn HostClock::has_pending_completions(self : HostClock) -> Bool {
  !self.completions.is_empty()
}

///|
/// Drain all currently queued `IoCompletionQueue` tasks in FIFO order.
/// Newly enqueued completions emitted by callbacks are deferred to the next drain.
pub fn HostClock::drain_completions(self : HostClock) -> Int32 {
  if self.completions.is_empty() {
    return 0
  }
  let gen = self.generation
  let batch = self.completions.copy()
  self.completions.clear()
  let mut count = 0
  for task in batch {
    if self.generation != gen {
      break
    }
    task()
    count += 1
  }
  count
}

///|
/// Number of currently active (non-cancelled, un-fired) timers.
pub fn HostClock::pending_timer_count(self : HostClock) -> Int32 {
  self.active_timers.length()
}

///|
/// Earliest pending timer deadline in microseconds, or `None` if idle.
pub fn HostClock::next_due_us(self : HostClock) -> Int64? {
  self.prune_cancelled_top()
  if self.heap.is_empty() {
    None
  } else {
    Some(self.heap[0].due_us)
  }
}

///|
/// Compute earliest wakeup delay in milliseconds relative to `now_ms`.
/// Returns `Some(0.0)` when completions are queued or a timer is already due,
/// `Some(delta_ms)` for the next future timer, or `None` when completely idle.
pub fn HostClock::next_wake_ms(self : HostClock, now_ms : Double) -> Double? {
  if self.has_pending_completions() {
    return Some(0.0)
  }
  match self.next_due_us() {
    None => None
    Some(due_us) => {
      let ref_ms = if now_ms != now_ms { self.now_ms() } else { now_ms }
      let delta = due_us.to_double() / 1000.0 - ref_ms
      Some(if delta <= 0.0 { 0.0 } else { delta })
    }
  }
}

///|
/// Monotonically advance `virtual_now_us` to `max(virtual_now_us, target_us)`,
/// drain `IoCompletionQueue` FIFO first, then fire all due timers with
/// `due_us <= virtual_now_us` strictly in `(due_us, seq)` ascending order.
/// Returns total completion + timer callbacks executed.
pub fn HostClock::advance_to(self : HostClock, target_us : Int64) -> Int32 {
  if target_us > self.virtual_now_us {
    self.virtual_now_us = target_us
  }
  let gen = self.generation
  let mut executed = self.drain_completions()
  while self.generation == gen {
    self.prune_cancelled_top()
    if self.heap.is_empty() || self.heap[0].due_us > self.virtual_now_us {
      break
    }
    let entry = heap_pop(self.heap)
    if entry.interval_us <= 0L {
      self.active_timers.remove(entry.id.0)
    }
    (entry.cb)()
    executed += 1
    if entry.interval_us > 0L &&
      self.generation == gen &&
      self.active_timers.contains(entry.id.0) {
      let next_due = saturating_add_i64(entry.due_us, entry.interval_us)
      if next_due > entry.due_us {
        let seq = self.next_seq
        self.next_seq += 1L
        heap_push(self.heap, {
          id: entry.id,
          due_us: next_due,
          seq,
          interval_us: entry.interval_us,
          cb: entry.cb,
        })
      } else {
        self.active_timers.remove(entry.id.0)
      }
    }
  }
  executed
}

///|
/// Reset clock state, cancelling all pending timers and discarding queued completions.
pub fn HostClock::reset(self : HostClock, initial_us~ : Int64 = 0L) -> Unit {
  self.virtual_now_us = initial_us
  self.next_seq = 1L
  self.generation += 1L
  self.heap.clear()
  self.active_timers.clear()
  self.completions.clear()
}
