///|
/// Headless scrollbar thumb geometry, track press / drag math, and auto-hide
/// visibility controller (`ScrollbarModel`).

///|
#derive(Eq, Debug)
pub(all) enum ScrollbarMode {
  Scrolling
  Hover
  Always
}

///|
pub fn ScrollbarMode::of_text(text : String) -> ScrollbarMode {
  match text {
    "hover" => Hover
    "always" => Always
    _ => Scrolling
  }
}

///|
pub fn scrollbar_thumb_length(
  rail : Double,
  view : Double,
  content : Double,
  min_thumb : Double,
) -> Double {
  let rail = if rail > 0.0 { rail } else { 0.0 }
  let min = if min_thumb < rail { min_thumb } else { rail }
  let c = if content > 1.0 { content } else { 1.0 }
  let t = rail * view / c
  if t < min {
    min
  } else if t > rail {
    rail
  } else {
    t
  }
}

///|
pub fn scrollbar_thumb_position(
  rail : Double,
  thumb : Double,
  offset : Double,
  range : Double,
) -> Double {
  if range <= 0.0 {
    return 0.0
  }
  let travel = if rail - thumb > 0.0 { rail - thumb } else { 0.0 }
  let f = offset / range
  let f = if f < 0.0 { 0.0 } else if f > 1.0 { 1.0 } else { f }
  travel * f
}

///|
pub fn scrollbar_offset_at(
  rail : Double,
  thumb : Double,
  position : Double,
  range : Double,
) -> Double {
  let travel = rail - thumb
  if travel <= 0.0 || range <= 0.0 {
    return 0.0
  }
  let f = (position / travel).clamp(min=0.0, max=1.0)
  f * range
}

///|
pub struct ScrollbarModel {
  horizontal : Bool
  mode : ScrollbarMode
  idle_ms : Double
  min_thumb_length : Double
  rail_length : Double
  mut metrics : ScrollState?
  mut active : Bool
  mut over_track : Bool
  mut drag_start_offset : Double?
  mut deadline_ms : Double?
}

///|
pub fn ScrollbarModel::new(
  horizontal~ : Bool = false,
  mode~ : ScrollbarMode = Scrolling,
  idle_ms~ : Double = 2000.0,
  min_thumb_length~ : Double = 48.0,
  rail_length~ : Double = 0.0,
) -> ScrollbarModel {
  {
    horizontal,
    mode,
    idle_ms: idle_ms.max(0.0),
    min_thumb_length: min_thumb_length.max(0.0),
    rail_length: rail_length.max(0.0),
    metrics: None,
    active: false,
    over_track: false,
    drag_start_offset: None,
    deadline_ms: None,
  }
}

///|
pub fn ScrollbarModel::offset(self : ScrollbarModel) -> Double {
  match self.metrics {
    Some(m) => m.offset_along(self.horizontal)
    None => 0.0
  }
}

///|
pub fn ScrollbarModel::range(self : ScrollbarModel) -> Double {
  match self.metrics {
    Some(m) => m.range_along(self.horizontal)
    None => 0.0
  }
}

///|
pub fn ScrollbarModel::scrolls(self : ScrollbarModel) -> Bool {
  self.range() > 1.0
}

///|
pub fn ScrollbarModel::thumb(self : ScrollbarModel) -> Double {
  match self.metrics {
    None => self.rail_length
    Some(m) =>
      scrollbar_thumb_length(
        self.rail_length,
        m.viewport_along(self.horizontal),
        m.content_along(self.horizontal),
        self.min_thumb_length,
      )
  }
}

///|
pub fn ScrollbarModel::position(self : ScrollbarModel) -> Double {
  scrollbar_thumb_position(
    self.rail_length,
    self.thumb(),
    self.offset(),
    self.range(),
  )
}

///|
pub fn ScrollbarModel::shown(self : ScrollbarModel) -> Bool {
  if !self.scrolls() {
    return false
  }
  self.mode == Always ||
  self.drag_start_offset is Some(_) ||
  self.over_track ||
  self.active
}

///|
pub fn ScrollbarModel::takes_pointer(
  self : ScrollbarModel,
  is_desktop~ : Bool = true,
) -> Bool {
  self.shown() || (self.mode == Hover && is_desktop)
}

///|
fn ScrollbarModel::touch(self : ScrollbarModel, now_ms : Double) -> Unit {
  self.active = true
  self.deadline_ms = Some(now_ms + self.idle_ms)
}

///|
pub fn ScrollbarModel::on_scroll(
  self : ScrollbarModel,
  state : ScrollState,
  now_ms : Double,
) -> Unit {
  let before = self.metrics
  let range = state.range_along(self.horizontal)
  let raw_effective = match before {
    Some(b) if self.drag_start_offset is Some(_) =>
      if self.horizontal {
        { ..state, offset_x: b.offset_x, }
      } else {
        { ..state, offset_y: b.offset_y, }
      }
    _ => state
  }
  let effective = if self.horizontal {
    {
      ..raw_effective,
      offset_x: raw_effective.offset_x.clamp(min=0.0, max=range),
    }
  } else {
    {
      ..raw_effective,
      offset_y: raw_effective.offset_y.clamp(min=0.0, max=range),
    }
  }
  match self.drag_start_offset {
    Some(from) => self.drag_start_offset = Some(from.clamp(min=0.0, max=range))
    None => ()
  }
  self.metrics = Some(effective)
  match before {
    Some(b) if b.offset_x != effective.offset_x ||
      b.offset_y != effective.offset_y => self.touch(now_ms)
    _ => ()
  }
}

///|
pub fn ScrollbarModel::on_hover(
  self : ScrollbarModel,
  over : Bool,
  now_ms : Double,
  is_desktop~ : Bool = true,
) -> Unit {
  if over && !self.takes_pointer(is_desktop~) {
    return
  }
  if !over && !self.over_track {
    return
  }
  self.over_track = over
  self.touch(now_ms)
}

///|
pub fn ScrollbarModel::press_track(
  self : ScrollbarModel,
  along : Double,
) -> Double? {
  if !self.scrolls() {
    return None
  }
  let offset = scrollbar_offset_at(
    self.rail_length,
    self.thumb(),
    along - self.thumb() / 2.0,
    self.range(),
  )
  self.drag_start_offset = Some(offset)
  match self.metrics {
    Some(m) =>
      self.metrics = Some(
        if self.horizontal {
          { ..m, offset_x: offset, }
        } else {
          { ..m, offset_y: offset, }
        },
      )
    None => ()
  }
  Some(offset)
}

///|
pub fn ScrollbarModel::begin_drag(self : ScrollbarModel) -> Unit {
  let range = self.range()
  let from = self.offset().clamp(min=0.0, max=range)
  self.drag_start_offset = Some(from)
}

///|
pub fn ScrollbarModel::drag_by(
  self : ScrollbarModel,
  delta : Double,
) -> Double? {
  guard self.drag_start_offset is Some(from) else { return None }
  let travel = self.rail_length - self.thumb()
  let range = self.range()
  if travel <= 0.0 || range <= 0.0 {
    return None
  }
  let next = (from + delta * range / travel).clamp(min=0.0, max=range)
  match self.metrics {
    Some(m) =>
      self.metrics = Some(
        if self.horizontal {
          { ..m, offset_x: next, }
        } else {
          { ..m, offset_y: next, }
        },
      )
    None => ()
  }
  Some(next)
}

///|
pub fn ScrollbarModel::end_drag(self : ScrollbarModel, now_ms : Double) -> Unit {
  if self.drag_start_offset is Some(_) {
    self.drag_start_offset = None
    self.touch(now_ms)
  }
}

///|
pub fn ScrollbarModel::tick(self : ScrollbarModel, now_ms : Double) -> Bool {
  match self.deadline_ms {
    Some(deadline) if now_ms >= deadline => {
      self.deadline_ms = None
      if self.active {
        self.active = false
        true
      } else {
        false
      }
    }
    _ => false
  }
}
