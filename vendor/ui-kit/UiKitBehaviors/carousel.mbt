///|
/// Headless carousel track geometry (`CarouselTrack`) and state (`CarouselModel`)
/// supporting shared rest stops, variable slide frames, seamless period wrapping,
/// rubber-banding, fling release velocity, and keyboard navigation.

///|
pub const CAROUSEL_EPSILON : Double = 0.5

///|
pub const CAROUSEL_FLING : Double = 500.0

///|
pub const CAROUSEL_RUBBER : Double = 0.35

///|
#derive(Eq, Debug)
pub(all) struct CarouselTrack {
  snaps : Array[Double]
  max : Double
  period : Double?
  slides : Array[(Double, Double)]
  viewport : Double
}

///|
pub fn CarouselTrack::empty() -> CarouselTrack {
  { snaps: [], max: 0.0, period: None, slides: [], viewport: 0.0, }
}

///|
pub fn CarouselTrack::new(
  count : Int32,
  step : Double,
  gap : Double,
  viewport : Double,
  looping~ : Bool = false,
) -> CarouselTrack {
  if count <= 0 || !(step > 0.0) {
    return CarouselTrack::empty()
  }
  CarouselTrack::from_frames(
    Array::makei(count, i => (i.to_double() * step, step - gap)),
    viewport,
    looping~,
  )
}

///|
pub fn CarouselTrack::from_frames(
  frames : Array[(Double, Double)],
  viewport : Double,
  looping~ : Bool = false,
) -> CarouselTrack {
  let n = frames.length()
  if n == 0 {
    return CarouselTrack::empty()
  }
  let first = frames[0].0
  let (last_start, last_len) = frames[n - 1]
  let gap = if n > 1 {
    (frames[1].0 - first - frames[0].1).max(0.0)
  } else {
    0.0
  }
  let content = last_start + last_len - first
  let period = content + gap
  let mut widest = 0.0
  for f in frames {
    widest = widest.max(f.1)
  }
  let seamless = looping &&
    n > 1 &&
    viewport > 0.0 &&
    period + CAROUSEL_EPSILON >= viewport + widest
  let max = if viewport > 0.0 { (content - viewport).max(0.0) } else { content }
  let snaps = []
  let slides = []
  for f in frames {
    let at = (f.0 - first).max(0.0)
    snaps.push(if !seamless && at > max { max } else { at })
    slides.push((f.0 - first, f.1))
  }
  {
    snaps,
    max,
    period: if seamless {
      Some(period)
    } else {
      None
    },
    slides,
    viewport: viewport.max(0.0),
  }
}

///|
fn carousel_round(x : Double) -> Double {
  (x + 0.5).floor()
}

///|
fn CarouselTrack::nearest_k(
  self : CarouselTrack,
  offset : Double,
) -> (Int32, Double, Int32)? {
  let mut best : (Int32, Double, Int32)? = None
  let mut dist = 0.0
  for i, s in self.snaps {
    let k = match self.period {
      Some(p) => carousel_round((offset - s) / p)
      None => 0.0
    }
    let at = s + k * self.period.unwrap_or(0.0)
    let d = (at - offset).abs()
    if best is None || d < dist {
      best = Some((i, at, k.to_int()))
      dist = d
    }
  }
  best
}

///|
pub fn CarouselTrack::nearest_at(
  self : CarouselTrack,
  offset : Double,
) -> (Int32, Double)? {
  self.nearest_k(offset).map(n => (self.first_at(n.0), n.1))
}

///|
pub fn CarouselTrack::cycle_of(self : CarouselTrack, offset : Double) -> Int32 {
  match self.nearest_k(offset) {
    Some((_, _, k)) => k
    None => 0
  }
}

///|
pub fn CarouselTrack::rest_toward(
  self : CarouselTrack,
  index : Int32,
  from : Double,
  dir : Int32,
) -> Double? {
  guard self.snaps.get(index) is Some(s) else { return None }
  match self.period {
    None => Some(s)
    Some(p) => {
      let mut at = s + p * carousel_round((from - s) / p)
      if dir > 0 && at < from - CAROUSEL_EPSILON {
        at = at + p
      } else if dir < 0 && at > from + CAROUSEL_EPSILON {
        at = at - p
      }
      Some(at)
    }
  }
}

///|
pub fn CarouselTrack::shift(
  self : CarouselTrack,
  index : Int32,
  offset : Double,
) -> Double {
  match (self.period, self.slides.get(index)) {
    (Some(p), Some((start, len))) =>
      p *
      carousel_round((offset + self.viewport / 2.0 - (start + len / 2.0)) / p)
    _ => 0.0
  }
}

///|
pub fn CarouselTrack::first_at(self : CarouselTrack, index : Int32) -> Int32 {
  match self.snaps.get(index) {
    None => index
    Some(at) => {
      for j, s in self.snaps {
        if (s - at).abs() <= CAROUSEL_EPSILON {
          return j
        }
      }
      index
    }
  }
}

///|
pub fn CarouselTrack::rest(self : CarouselTrack, index : Int32) -> Double? {
  self.snaps.get(index)
}

///|
pub fn CarouselTrack::step_from(
  self : CarouselTrack,
  count : Int32,
  from : Int32,
  forward : Bool,
  looping : Bool,
) -> Int32? {
  if count <= 0 {
    return None
  }
  let snaps = self.snaps
  if snaps.length() != count {
    let wrap = looping && count > 1
    return if forward {
      if from + 1 < count {
        Some(from + 1)
      } else if wrap {
        Some(0)
      } else {
        None
      }
    } else if from > 0 {
      Some(from - 1)
    } else if wrap {
      Some(count - 1)
    } else {
      None
    }
  }
  let cur = if from < 0 { 0 } else if from >= count { count - 1 } else { from }
  let at = snaps[cur]
  let wrap = looping &&
    snaps.iter().any(s => (s - snaps[0]).abs() > CAROUSEL_EPSILON)
  if forward {
    for j, s in snaps {
      if s > at + CAROUSEL_EPSILON {
        return Some(j)
      }
    }
    if wrap {
      Some(0)
    } else {
      None
    }
  } else {
    for j = count - 1; j >= 0; j = j - 1 {
      if snaps[j] < at - CAROUSEL_EPSILON {
        return Some(self.first_at(j))
      }
    }
    if wrap {
      Some(self.first_at(count - 1))
    } else {
      None
    }
  }
}

///|
pub fn CarouselTrack::last_stop(self : CarouselTrack, count : Int32) -> Int32? {
  if count <= 0 {
    None
  } else if self.snaps.length() == count {
    Some(self.first_at(count - 1))
  } else {
    Some(count - 1)
  }
}

///|
pub fn CarouselTrack::nearest(self : CarouselTrack, offset : Double) -> Int32? {
  self.nearest_at(offset).map(n => n.0)
}

///|
pub fn CarouselTrack::release(
  self : CarouselTrack,
  count : Int32,
  start : Int32,
  offset : Double,
  velocity : Double,
) -> Int32? {
  self.release_at(count, start, offset, velocity).map(r => r.0)
}

///|
pub fn CarouselTrack::release_at(
  self : CarouselTrack,
  count : Int32,
  start : Int32,
  offset : Double,
  velocity : Double,
) -> (Int32, Double)? {
  match self.nearest_at(offset) {
    None => None
    Some((i, at)) => {
      let from = self.first_at(start)
      if i == from && velocity.abs() >= CAROUSEL_FLING {
        let forward = velocity > 0.0
        match self.step_from(count, from, forward, self.period is Some(_)) {
          Some(j) =>
            match self.rest_toward(j, offset, if forward { 1 } else { -1 }) {
              Some(to) => Some((j, to))
              None => Some((i, at))
            }
          None => Some((i, at))
        }
      } else {
        Some((i, at))
      }
    }
  }
}

///|
pub fn CarouselTrack::rubber(self : CarouselTrack, offset : Double) -> Double {
  if self.snaps.length() == 0 || self.period is Some(_) {
    offset
  } else if offset < 0.0 {
    offset * CAROUSEL_RUBBER
  } else if offset > self.max {
    self.max + (offset - self.max) * CAROUSEL_RUBBER
  } else {
    offset
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CarouselEvent {
  Change(Int32)
  DragStart
  DragEnd
}

///|
pub struct CarouselModel {
  track : CarouselTrack
  count : Int32
  mut index : Int32
  looping : Bool
  vertical : Bool
}

///|
pub fn CarouselModel::new(
  count~ : Int32,
  index~ : Int32 = 0,
  looping~ : Bool = false,
  vertical~ : Bool = false,
  track~ : CarouselTrack = CarouselTrack::empty(),
) -> CarouselModel {
  let c = count.max(0)
  let idx = if c == 0 { 0 } else { index.clamp(min=0, max=c - 1) }
  { track, count: c, index: idx, looping, vertical, }
}

///|
pub fn CarouselModel::can_next(self : CarouselModel) -> Bool {
  self.track.step_from(self.count, self.index, true, self.looping) is Some(_)
}

///|
pub fn CarouselModel::can_prev(self : CarouselModel) -> Bool {
  self.track.step_from(self.count, self.index, false, self.looping) is Some(_)
}

///|
pub fn CarouselModel::go_to(self : CarouselModel, next : Int32) -> Int32? {
  if self.count <= 0 {
    return None
  }
  let clamped = self.track.first_at(next.clamp(min=0, max=self.count - 1))
  if clamped == self.index {
    None
  } else {
    self.index = clamped
    Some(clamped)
  }
}

///|
pub fn CarouselModel::next(self : CarouselModel) -> Int32? {
  match self.track.step_from(self.count, self.index, true, self.looping) {
    Some(n) => {
      self.index = n
      Some(n)
    }
    None => None
  }
}

///|
pub fn CarouselModel::prev(self : CarouselModel) -> Int32? {
  match self.track.step_from(self.count, self.index, false, self.looping) {
    Some(p) => {
      self.index = p
      Some(p)
    }
    None => None
  }
}

///|
pub fn CarouselModel::release_drag(
  self : CarouselModel,
  offset : Double,
  velocity : Double,
) -> (Int32, Double)? {
  match self.track.release_at(self.count, self.index, offset, velocity) {
    Some((idx, at)) => {
      self.index = idx
      Some((idx, at))
    }
    None => None
  }
}

///|
pub fn CarouselModel::handle_key(
  self : CarouselModel,
  key : String,
  rtl~ : Bool = false,
) -> (Bool, Int32?) {
  let prev_key = if self.vertical {
    "ArrowUp"
  } else if rtl {
    "ArrowRight"
  } else {
    "ArrowLeft"
  }
  let next_key = if self.vertical {
    "ArrowDown"
  } else if rtl {
    "ArrowLeft"
  } else {
    "ArrowRight"
  }
  if key == prev_key {
    (true, self.prev())
  } else if key == next_key {
    (true, self.next())
  } else if key == "Home" {
    (true, self.go_to(0))
  } else if key == "End" {
    match self.track.last_stop(self.count) {
      Some(last) => (true, self.go_to(last))
      None => (true, None)
    }
  } else {
    (false, None)
  }
}
