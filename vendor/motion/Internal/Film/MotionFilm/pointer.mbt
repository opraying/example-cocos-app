///|
/// How long a click ring stays after the press.
let ring_hold : Double = 0.25

///|
/// How long the cursor travels before each pointer event.
let travel : Double = 0.35

///|
/// The drawn cursor: it glides to each pointer event of the script, arriving
/// when the event fires, and leaves a little after the last one.
priv struct Pointer {
  events : Array[(Double, Double, Double, @MotionCore.PointerKind)]
  start : (Double, Double)
}

///|
fn Pointer::from_script(
  script : Array[@MotionCore.Event],
  width : Double,
  height : Double,
) -> Pointer {
  let events = []
  for e in script {
    if e.kind is Pointer(kind, x, y) {
      events.push((e.at, x, y, kind))
    }
  }
  let start = match events.get(0) {
    Some((_, x, y, _)) => (fmin(x + 56.0, width), fmin(y + 44.0, height))
    None => (0.0, 0.0)
  }
  { events, start, }
}

///|
fn Pointer::first(self : Pointer) -> Double? {
  self.events.get(0).map(e => e.0 - 0.45)
}

///|
fn Pointer::last(self : Pointer) -> Double? {
  self.events.last().map(e => e.0)
}

///|
fn Pointer::at(self : Pointer, t : Double) -> (Double, Double)? {
  guard self.first() is Some(first) && self.last() is Some(last) else {
    return None
  }
  if t < first || t > last + 0.7 {
    return None
  }
  let mut from = self.start
  let mut prev = first
  for k, e in self.events {
    let (at, x, y, _) = e
    if t <= at {
      let begin = if k == 0 { first } else { fmax(prev, at - travel) }
      if t < begin {
        return Some(from)
      }
      let u = ((t - begin) / (at - begin)).clamp(min=0.0, max=1.0)
      let s = u * u * (3.0 - 2.0 * u)
      return Some((from.0 + (x - from.0) * s, from.1 + (y - from.1) * s))
    }
    from = (x, y)
    prev = at
  }
  Some(from)
}

///|
fn Pointer::clicking(self : Pointer, t : Double) -> Bool {
  self.events.any(e => e.3 is Press && t >= e.0 && t < e.0 + ring_hold)
}
