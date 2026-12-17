///|
/// Pure virtual timer book (timeouts, intervals, frame/flush/answer job queues)
/// and pauseable `Countdown` helper (`native+js`, zero host dependencies).

///|
priv struct TimerEntry {
  id : Int32
  mut at : Double
  period : Double
  run : () -> Unit
  mut live : Bool
}

///|
#derive(Eq)
priv enum JobPoint {
  Frame
  Flush
  Answer
}

///|
priv struct Job {
  id : Int32
  point : JobPoint
  run : () -> Unit
  mut live : Bool
  mut armed : Bool
}

///|
pub struct TimerBook {
  priv entries : Array[TimerEntry]
  priv jobs : Array[Job]
  priv mut next_id : Int32
  priv mut now : Double
  priv mut clock : (() -> Double)?
}

///|
pub fn TimerBook::new() -> TimerBook {
  { entries: [], jobs: [], next_id: 0, now: 0.0, clock: None, }
}

///|
pub struct Timer {
  priv book : TimerBook
  priv id : Int32
}

///|
pub fn Timer::cancel(self : Timer) -> Unit {
  for e in self.book.entries {
    if e.id == self.id {
      e.live = false
    }
  }
  for j in self.book.jobs {
    if j.id == self.id {
      j.live = false
    }
  }
}

///|
pub fn Timer::pending(self : Timer) -> Bool {
  for e in self.book.entries {
    if e.id == self.id {
      return e.live
    }
  }
  for j in self.book.jobs {
    if j.id == self.id {
      return j.live
    }
  }
  false
}

///|
pub fn TimerBook::set_clock(self : TimerBook, f : () -> Double) -> Unit {
  self.clock = Some(f)
}

///|
pub fn TimerBook::now(self : TimerBook) -> Double {
  match self.clock {
    Some(f) => {
      let t = f()
      if t > self.now {
        self.now = t
      }
    }
    None => ()
  }
  self.now
}

///|
fn TimerBook::start(
  self : TimerBook,
  delay : Double,
  period : Double,
  run : () -> Unit,
) -> Timer {
  self.next_id += 1
  let id = self.next_id
  let wait = if delay > 0.0 { delay } else { 0.0 }
  self.entries.push({ id, at: self.now() + wait, period, run, live: true, })
  { book: self, id, }
}

///|
pub fn TimerBook::set_timeout(
  self : TimerBook,
  delay_ms : Double,
  run : () -> Unit,
) -> Timer {
  self.start(delay_ms, 0.0, run)
}

///|
pub fn TimerBook::set_interval(
  self : TimerBook,
  period_ms : Double,
  run : () -> Unit,
) -> Timer {
  let period = if period_ms < 1.0 { 1.0 } else { period_ms }
  self.start(period, period, run)
}

///|
pub fn TimerBook::tick(self : TimerBook, now_ms : Double) -> Int32 {
  if now_ms > self.now {
    self.now = now_ms
  }
  let now = self.now
  let due = self.entries.filter(e => e.live && e.at <= now)
  due.sort_by((a, b) => a.at.compare(b.at))
  let mut ran = 0
  for e in due {
    if !e.live {
      continue
    }
    if e.period > 0.0 {
      let next = e.at + e.period
      e.at = if next > now { next } else { now + e.period }
    } else {
      e.live = false
    }
    ran += 1
    (e.run)()
  }
  self.prune()
  ran
}

///|
fn TimerBook::prune(self : TimerBook) -> Unit {
  let keep = self.entries.filter(e => e.live)
  self.entries.clear()
  self.entries.append(keep)
}

///|
pub fn TimerBook::wait_ms(self : TimerBook, now_ms : Double) -> Double? {
  let mut best : Double? = None
  for e in self.entries {
    if !e.live {
      continue
    }
    let d = e.at - now_ms
    let d = if d < 0.0 { 0.0 } else { d }
    best = match best {
      Some(b) if b <= d => Some(b)
      _ => Some(d)
    }
  }
  best
}

///|
pub fn TimerBook::pending(self : TimerBook) -> Int32 {
  let mut n = 0
  for e in self.entries {
    if e.live {
      n += 1
    }
  }
  n
}

///|
pub fn TimerBook::clear(self : TimerBook) -> Unit {
  for e in self.entries {
    e.live = false
  }
  self.entries.clear()
  for j in self.jobs {
    j.live = false
  }
  self.jobs.clear()
}

///|
fn TimerBook::queue(
  self : TimerBook,
  point : JobPoint,
  run : () -> Unit,
) -> Timer {
  self.next_id += 1
  let id = self.next_id
  self.jobs.push({ id, point, run, live: true, armed: false, })
  { book: self, id, }
}

///|
fn TimerBook::run_jobs(self : TimerBook, point : JobPoint) -> Int32 {
  let due = self.jobs.filter(j => {
    j.live && j.point == point && (point != Answer || j.armed)
  })
  for j in due {
    j.live = false
  }
  self.jobs.retain(j => j.live)
  let mut ran = 0
  for j in due {
    ran += 1
    (j.run)()
  }
  ran
}

///|
pub fn TimerBook::queue_frame(self : TimerBook, run : () -> Unit) -> Timer {
  self.queue(Frame, run)
}

///|
pub fn TimerBook::queue_flush(self : TimerBook, run : () -> Unit) -> Timer {
  self.queue(Flush, run)
}

///|
pub fn TimerBook::queue_answer(self : TimerBook, run : () -> Unit) -> Timer {
  self.queue(Answer, run)
}

///|
pub fn TimerBook::run_frame_jobs(self : TimerBook) -> Int32 {
  self.run_jobs(Frame)
}

///|
pub fn TimerBook::run_flush_jobs(self : TimerBook) -> Int32 {
  self.run_jobs(Flush)
}

///|
pub fn TimerBook::arm_answer_jobs(self : TimerBook) -> Unit {
  for j in self.jobs {
    if j.point == Answer {
      j.armed = true
    }
  }
}

///|
pub fn TimerBook::run_answer_jobs(self : TimerBook) -> Int32 {
  self.run_jobs(Answer)
}

///|
pub fn TimerBook::jobs_pending(self : TimerBook) -> Bool {
  self.jobs.iter().any(j => j.live)
}

///|
/// A one-shot timer that can pause and resume while preserving remaining time.
pub struct Countdown {
  priv book : TimerBook
  priv fire : () -> Unit
  priv mut left : Double
  priv mut started : Double
  priv mut timer : Timer?
}

///|
pub fn Countdown::new(book : TimerBook, fire : () -> Unit) -> Countdown {
  { book, fire, left: -1.0, started: 0.0, timer: None, }
}

///|
pub fn Countdown::reset(self : Countdown, ms : Double) -> Unit {
  self.stop()
  if ms > 0.0 && ms < 1.0e300 {
    self.left = ms
  }
}

///|
pub fn Countdown::resume_countdown(self : Countdown) -> Unit {
  if self.left < 0.0 || self.timer is Some(_) {
    return
  }
  self.started = self.book.now()
  self.timer = Some(
    self.book.set_timeout(self.left, () => {
      self.timer = None
      self.left = -1.0
      (self.fire)()
    }),
  )
}

///|
pub fn Countdown::pause(self : Countdown) -> Unit {
  match self.timer {
    None => ()
    Some(t) => {
      t.cancel()
      self.timer = None
      let left = self.left - (self.book.now() - self.started)
      self.left = if left > 0.0 { left } else { 0.0 }
    }
  }
}

///|
pub fn Countdown::stop(self : Countdown) -> Unit {
  match self.timer {
    Some(t) => t.cancel()
    None => ()
  }
  self.timer = None
  self.left = -1.0
}

///|
pub fn Countdown::running(self : Countdown) -> Bool {
  self.timer is Some(_)
}

///|
pub fn Countdown::left(self : Countdown) -> Double? {
  if self.left < 0.0 {
    return None
  }
  match self.timer {
    Some(_) => {
      let left = self.left - (self.book.now() - self.started)
      Some(if left > 0.0 { left } else { 0.0 })
    }
    None => Some(self.left)
  }
}
