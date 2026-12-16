///|
/// Authoring form of time: a tree of tweens and combinators.
#derive(Eq, Debug)
pub(all) enum Clip {
  Tween(
    node~ : Int32,
    prop~ : Prop,
    from~ : Value?,
    to~ : Value,
    duration~ : Double,
    ease~ : Ease,
  )
  Wait(Double)
  Seq(Array[Clip])
  Par(Array[Clip])
  Stagger(Array[Clip], Double)
  Loop(Clip, Int32?, Bool)
  Delay(Double, Clip)
  /// Pins the child to the child's local time `Double` (seconds), while the
  /// clip still occupies the child's duration. Seconds, not frames.
  Freeze(Double, Clip)
  /// Places parts one after another; each part's `offset` (seconds) can
  /// overlap the previous part (negative) or leave a gap (positive).
  Series(Array[SeriesPart])
}

///|
/// One `<Series>` entry. `offset` is in seconds on the parent timeline.
/// `playback_rate` speeds or slows this part's content (remotion Series
/// semantics, seconds): wall span = `clip.duration() / playback_rate`.
/// Non-positive rates are treated as 1.
#derive(Eq, Debug)
pub(all) struct SeriesPart {
  clip : Clip
  offset : Double
  playback_rate : Double
}

///|
fn series_part_rate(part : SeriesPart) -> Double {
  let r = part.playback_rate
  if r.is_nan() || r.is_inf() || r <= 0.0 {
    1.0
  } else {
    r
  }
}

///|
let forever : Double = 1.0 / 0.0

///|
pub fn Clip::duration(self : Clip) -> Double {
  match self {
    Tween(duration~, ..) => duration
    Wait(d) => d
    Seq(clips) => clips.fold(init=0.0, (acc, c) => acc + c.duration())
    Par(clips) =>
      clips.fold(init=0.0, (acc, c) => {
        let d = c.duration()
        if d > acc {
          d
        } else {
          acc
        }
      })
    Stagger(clips, each) =>
      clips.foldi(init=0.0, (i, acc, c) => {
        let d = i.to_double() * each + c.duration()
        if d > acc {
          d
        } else {
          acc
        }
      })
    Loop(body, count, reverse) =>
      match count {
        None => forever
        Some(n) =>
          body.duration() * n.to_double() * (if reverse { 2.0 } else { 1.0 })
      }
    Delay(d, clip) => d + clip.duration()
    Freeze(_, clip) => clip.duration()
    Series(parts) => series_duration(parts)
  }
}

///|
/// End of a series relative to its own start, in seconds. A negative offset
/// overlaps the previous part; the duration is the furthest end, not below 0.
fn series_duration(parts : Array[SeriesPart]) -> Double {
  let mut cursor = 0.0
  let mut end = 0.0
  for p in parts {
    let wall = p.clip.duration() / series_part_rate(p)
    let start = cursor + p.offset
    let stop = start + wall
    if stop > end {
      end = stop
    }
    cursor = start + wall
  }
  if end < 0.0 {
    0.0
  } else {
    end
  }
}

///|
/// Start of each series part, in seconds from the series start.
pub fn series_starts(parts : Array[SeriesPart]) -> Array[Double] {
  let out = []
  let mut cursor = 0.0
  for p in parts {
    out.push(cursor + p.offset)
    cursor = cursor + p.offset + p.clip.duration() / series_part_rate(p)
  }
  out
}

///|
pub fn Clip::then(self : Clip, next : Clip) -> Clip {
  match self {
    Seq(clips) => Seq([..clips, next])
    _ => Seq([self, next])
  }
}

///|
pub fn Clip::delay(self : Clip, seconds : Double) -> Clip {
  Delay(seconds, self)
}

///|
/// Repeats `times` cycles (forever by default); with `reverse` each cycle
/// plays forward then backward.
pub fn Clip::repeat(
  self : Clip,
  times? : Int32,
  reverse~ : Bool = false,
) -> Clip {
  Loop(self, times, reverse)
}

///|
/// One repeat level: a `CAAnimationGroup` with `beginTime = begin`,
/// `duration = period`, `repeatCount = count`, `autoreverses = reverse`,
/// fill both.
#derive(Eq, Debug)
pub(all) struct Repeat {
  begin : Double
  period : Double
  count : Double
  reverse : Bool
}

///|
pub fn Repeat::read(self : Repeat, x : Double) -> Double {
  let y = x - self.begin
  if y <= 0.0 {
    return 0.0
  }
  let cycle = if self.reverse { 2.0 * self.period } else { self.period }
  if y >= cycle * self.count {
    return if self.reverse { 0.0 } else { self.period }
  }
  let c = y % cycle
  if self.reverse && c > self.period {
    cycle - c
  } else {
    c
  }
}

///|
/// `Start` is the property's value when the timeline starts playing.
#derive(Eq, Debug)
pub(all) enum KeyValue {
  Start
  Set(Value)
}

///|
/// A key; `ease` shapes the segment to the next key.
#derive(Eq, Debug)
pub(all) struct Key {
  at : Double
  value : KeyValue
  ease : Ease
}

///|
/// Keys of one property in one domain. `levels` (outermost first) map
/// timeline time to the domain; `begins` is the timeline time of the
/// track's first tween, where it takes over from earlier tracks.
#derive(Eq, Debug)
pub(all) struct Track {
  node : Int32
  prop : Prop
  levels : Array[Repeat]
  keys : Array[Key]
  begins : Double
  /// When set, the track reads this domain time for every timeline time.
  pin : Double?
}

///|
pub fn Track::reading(self : Track, t : Double) -> Double {
  match self.pin {
    Some(pinned) => pinned
    None => {
      let mut x = if t > 0.0 { t } else { 0.0 }
      for level in self.levels {
        x = level.read(x)
      }
      x
    }
  }
}

///|
pub fn Track::value_at(self : Track, t : Double, start : Value) -> Value {
  sample_keys(self.prop, self.keys, self.reading(t), start)
}

///|
#derive(Eq, Debug)
pub(all) struct Timeline {
  duration : Double
  tracks : Array[Track]
  index : Map[Int32, Array[Int32]]
}

///|
pub let empty_timeline : Timeline = { duration: 0.0, tracks: [], index: {}, }

///|
fn resolve(v : KeyValue, start : Value) -> Value {
  match v {
    Start => start
    Set(x) => x
  }
}

///|
/// Value of a key list at domain reading `u`: holds before the first key
/// and after the last, eases between neighbours by the earlier key's ease.
pub fn sample_keys(
  prop : Prop,
  keys : Array[Key],
  u : Double,
  start : Value,
) -> Value {
  let mut lo = 0
  let mut hi = keys.length()
  while lo < hi {
    let mid = lo + ((hi - lo) >> 1)
    if keys[mid].at <= u {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  let segment = lo - 1
  if segment < 0 {
    return resolve(keys[0].value, start)
  }
  if segment >= keys.length() - 1 {
    return resolve(keys[keys.length() - 1].value, start)
  }
  let a = keys[segment]
  let b = keys[segment + 1]
  let span = b.at - a.at
  let p = clamp((u - a.at) / span, 0.0, 1.0)
  let q = if prop.is_discrete() && !(a.ease is Hold) {
    p
  } else {
    a.ease.at(p, duration=span)
  }
  mix(resolve(a.value, start), resolve(b.value, start), q)
}

///|
/// Whether a timeline writes the property.
pub fn Timeline::touches(self : Timeline, node : Int32, prop : Prop) -> Bool {
  self.index.contains(slot(node, prop))
}

///|
/// The timeline's value for a property at timeline time `t`, or `None`
/// when it never writes it. `start` resolves `Start` keys.
pub fn Timeline::sample(
  self : Timeline,
  node : Int32,
  prop : Prop,
  t : Double,
  start : Value,
) -> Value? {
  guard self.index.get(slot(node, prop)) is Some(ids) else { return None }
  let mut pick = ids[0]
  for id in ids {
    if self.tracks[id].begins <= t {
      pick = id
    }
  }
  Some(self.tracks[pick].value_at(t, start))
}

///|
priv struct Placed {
  domain : Int32
  levels : Array[Repeat]
  pin : Double?
  node : Int32
  prop : Prop
  start : Double
  root : Double
  duration : Double
  from : Value?
  to : Value
  ease : Ease
}

///|
/// Compiles a clip to tracks. Raises on overlapping tweens of one property
/// in one domain and on loops of unbounded bodies.
pub fn compile(clip : Clip) -> Timeline raise {
  let placed : Array[Placed] = []
  let mut domains = 0
  fn walk(
    clip : Clip,
    at : Double,
    domain : Int32,
    levels : Array[Repeat],
    origin : Double,
    pin : Double?,
    rate : Double,
  ) -> Unit raise {
    let rate = if rate.is_nan() || rate.is_inf() || rate <= 0.0 {
      1.0
    } else {
      rate
    }
    match clip {
      Tween(node~, prop~, from~, to~, duration~, ease~) =>
        placed.push({
          domain,
          levels,
          pin,
          node,
          prop,
          start: at,
          root: origin + at,
          duration: duration / rate,
          from,
          to,
          ease,
        })
      Wait(_) => ()
      Seq(clips) => {
        let mut t = at
        for c in clips {
          walk(c, t, domain, levels, origin, pin, rate)
          t = t + c.duration() / rate
        }
      }
      Par(clips) =>
        for c in clips {
          walk(c, at, domain, levels, origin, pin, rate)
        }
      Stagger(clips, each) =>
        for i, c in clips {
          walk(
            c,
            at + i.to_double() * each / rate,
            domain,
            levels,
            origin,
            pin,
            rate,
          )
        }
      Delay(d, c) => walk(c, at + d, domain, levels, origin, pin, rate)
      Series(parts) => {
        let mut cursor = at
        for p in parts {
          let r = rate * series_part_rate(p)
          walk(p.clip, cursor + p.offset, domain, levels, origin, pin, r)
          cursor = cursor + p.offset + p.clip.duration() / r
        }
      }
      Freeze(frozen, body) => {
        domains += 1
        walk(body, at, domains, levels, origin, Some(at + frozen / rate), rate)
      }
      Loop(body, count, reverse) => {
        let period = body.duration() / rate
        if body.duration() == forever {
          fail("a loop body must have a finite duration")
        }
        if period <= 0.0 {
          return
        }
        domains += 1
        let level = {
          begin: at,
          period,
          count: match count {
            Some(n) => n.to_double()
            None => forever
          },
          reverse,
        }
        walk(body, 0.0, domains, [..levels, level], origin + at, pin, rate)
      }
    }
  }

  walk(clip, 0.0, 0, [], 0.0, None, 1.0)
  let groups : Map[(Int32, Int32), Array[Placed]] = Map([])
  for p in placed {
    let key = (slot(p.node, p.prop), p.domain)
    match groups.get(key) {
      Some(list) => list.push(p)
      None => groups[key] = [p]
    }
  }
  let by_slot : Map[Int32, Array[Array[Placed]]] = Map([])
  for key, list in groups {
    stable_sort(list, p => p.start)
    match by_slot.get(key.0) {
      Some(all) => all.push(list)
      None => by_slot[key.0] = [list]
    }
  }
  let tracks = []
  let index : Map[Int32, Array[Int32]] = Map([])
  for s, list in by_slot {
    stable_sort(list, g => g[0].root)
    let mut previous : KeyValue = Start
    for group in list {
      let keys : Array[Key] = []
      let mut last_end = -1.0
      let mut last_to = previous
      for p in group {
        if keys.length() > 0 && p.start < last_end - 1.0e-9 {
          fail(
            "overlapping tweens of node \{p.node} \{p.prop.name()} at \{p.start}",
          )
        }
        let from = match p.from {
          Some(v) => Set(v)
          None => last_to
        }
        if keys.length() > 0 &&
          keys[keys.length() - 1].at == p.start &&
          keys[keys.length() - 1].value == from {
          keys[keys.length() - 1] = { ..keys[keys.length() - 1], ease: p.ease, }
        } else {
          if keys.length() > 0 {
            keys[keys.length() - 1] = { ..keys[keys.length() - 1], ease: Hold, }
          }
          keys.push({ at: p.start, value: from, ease: p.ease, })
        }
        keys.push({ at: p.start + p.duration, value: Set(p.to), ease: Hold, })
        last_end = p.start + p.duration
        last_to = Set(p.to)
      }
      previous = last_to
      let id = tracks.length()
      tracks.push({
        node: group[0].node,
        prop: group[0].prop,
        levels: group[0].levels,
        keys,
        begins: group[0].root,
        pin: group[0].pin,
      })
      match index.get(s) {
        Some(ids) => ids.push(id)
        None => index[s] = [id]
      }
    }
  }
  { duration: clip.duration(), tracks, index, }
}
