///|
/// Headless toast swipe dismissal math, stacked deck layout height/distance math,
/// and timer-backed pauseable `ToastQueue` (`native+js`).

///|
pub const TOAST_SWIPE_SLOP : Double = 10.0

///|
pub const TOAST_FLICK : Double = 500.0

///|
pub fn toast_swipe_direction(placement : String, align : String) -> String {
  match align {
    "start" => "left"
    "end" => "right"
    _ => if placement == "top" { "up" } else { "down" }
  }
}

///|
pub fn toast_swipe_offset(dir : String, distance : Double) -> (Double, Double) {
  match dir {
    "left" => (-distance, 0.0)
    "right" => (distance, 0.0)
    "up" => (0.0, -distance)
    "down" => (0.0, distance)
    _ => (0.0, 0.0)
  }
}

///|
pub fn toast_swipe_along(dir : String, dx : Double, dy : Double) -> Double {
  match dir {
    "right" => dx
    "left" => -dx
    "down" => dy
    "up" => -dy
    _ => 0.0
  }
}

///|
pub fn toast_swipe_across(dir : String, dx : Double, dy : Double) -> Double {
  match dir {
    "left" | "right" => dy
    "up" | "down" => dx
    _ => 0.0
  }
}

///|
pub fn toast_swipe_enabled(dir : String) -> Bool {
  match dir {
    "left" | "right" | "up" | "down" => true
    _ => false
  }
}

///|
pub fn toast_should_dismiss(
  distance : Double,
  velocity : Double,
  threshold~ : Double = 50.0,
) -> Bool {
  distance >= threshold || velocity >= TOAST_FLICK
}

///|
pub fn toast_stack_heights(
  heights : Array[Double],
  gap : Double,
  peek : Double,
) -> (Double, Double) {
  let n = heights.length()
  if n == 0 {
    return (0.0, 0.0)
  }
  let mut expanded = gap * (n - 1).to_double()
  for h in heights {
    expanded = expanded + h
  }
  let mut collapsed = heights[n - 1] + peek * (n - 1).to_double()
  for i, h in heights {
    collapsed = collapsed.max(h + peek * (n - 1 - i).to_double())
  }
  (collapsed, expanded)
}

///|
pub fn toast_stack_distance(
  heights : Array[Double],
  index : Int32,
  gap : Double,
  peek : Double,
) -> (Double, Double) {
  let n = heights.length()
  let rank = (n - 1 - index).max(0).to_double()
  let mut newer = 0.0
  for j in (index + 1)..<n {
    newer = newer + heights[j]
  }
  (peek * rank, newer + gap * rank)
}

///|
pub struct ToastItem {
  id : String
  countdown : Countdown
  mut paused : Bool
  mut dismissed : Bool
}

///|
pub struct ToastQueue {
  book : TimerBook
  items : Array[ToastItem]
  mut expanded : Bool
  collapsed_visible : Int32
  dismissed_ids : Array[String]
}

///|
pub fn ToastQueue::new(
  book~ : TimerBook = TimerBook::new(),
  collapsed_visible~ : Int32 = 3,
) -> ToastQueue {
  {
    book,
    items: [],
    expanded: false,
    collapsed_visible: collapsed_visible.max(1),
    dismissed_ids: [],
  }
}

///|
pub fn ToastQueue::push(
  self : ToastQueue,
  id : String,
  timeout_ms~ : Double = 0.0,
) -> Unit {
  let dismissed_ids = self.dismissed_ids
  let items = self.items
  let countdown = Countdown::new(self.book, () => {
    for it in items {
      if it.id == id && !it.dismissed {
        it.dismissed = true
        dismissed_ids.push(id)
      }
    }
  })
  if timeout_ms > 0.0 {
    countdown.reset(timeout_ms)
    if !self.expanded {
      countdown.resume_countdown()
    }
  }
  self.items.push({ id, countdown, paused: false, dismissed: false, })
}

///|
pub fn ToastQueue::set_paused(
  self : ToastQueue,
  id : String,
  paused : Bool,
) -> Unit {
  for it in self.items {
    if it.id == id && !it.dismissed {
      it.paused = paused
      if paused || self.expanded {
        it.countdown.pause()
      } else {
        it.countdown.resume_countdown()
      }
    }
  }
}

///|
pub fn ToastQueue::set_expanded(self : ToastQueue, expanded : Bool) -> Unit {
  self.expanded = expanded
  for it in self.items {
    if !it.dismissed {
      if expanded || it.paused {
        it.countdown.pause()
      } else {
        it.countdown.resume_countdown()
      }
    }
  }
}

///|
pub fn ToastQueue::dismiss(self : ToastQueue, id : String) -> Bool {
  for i, it in self.items {
    if it.id == id {
      it.countdown.stop()
      ignore(self.items.remove(i))
      return true
    }
  }
  false
}

///|
pub fn ToastQueue::tick(self : ToastQueue, now_ms : Double) -> Array[String] {
  ignore(self.book.tick(now_ms))
  let out = self.dismissed_ids.copy()
  self.dismissed_ids.clear()
  self.items.retain(it => !it.dismissed)
  out
}

///|
pub fn ToastQueue::visible_ids(self : ToastQueue) -> Array[String] {
  let n = self.items.length()
  let out : Array[String] = []
  for i, it in self.items {
    let rank = n - 1 - i
    if self.expanded || rank < self.collapsed_visible {
      out.push(it.id)
    }
  }
  out
}
