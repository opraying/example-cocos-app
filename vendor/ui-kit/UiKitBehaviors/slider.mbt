///|
/// Headless single & dual-thumb range slider model (`SliderValue`, `SliderAxis`,
/// `SliderModel`) with non-crossing thumb clamping, pointer track jump / drag,
/// and WAI-ARIA keyboard stepping.

///|
pub const SLIDER_FALLBACK_LENGTH : Double = 100.0

///|
#derive(Eq, Debug)
pub(all) enum SliderValue {
  Single(Double)
  Range(Double, Double)
}

///|
#derive(Eq, Debug)
pub(all) enum SliderThumb {
  Start
  End
}

///|
pub fn SliderValue::is_range(self : SliderValue) -> Bool {
  self is Range(_, _)
}

///|
pub fn SliderValue::start(self : SliderValue) -> Double {
  match self {
    Single(v) | Range(v, _) => v
  }
}

///|
pub fn SliderValue::end(self : SliderValue) -> Double {
  match self {
    Single(v) | Range(_, v) => v
  }
}

///|
pub fn SliderValue::of(self : SliderValue, thumb : SliderThumb) -> Double {
  match thumb {
    Start => self.start()
    End => self.end()
  }
}

///|
pub fn SliderValue::held(
  self : SliderValue,
  range : NumericRange,
) -> SliderValue {
  match self {
    Single(v) => Single(range.clamp(v))
    Range(a, b) => {
      let a = range.clamp(a)
      let b = range.clamp(b)
      if a <= b {
        Range(a, b)
      } else {
        Range(b, a)
      }
    }
  }
}

///|
pub fn SliderValue::set(
  self : SliderValue,
  thumb : SliderThumb,
  v : Double,
) -> SliderValue {
  match (self, thumb) {
    (Single(_), _) => Single(v)
    (Range(_, end), Start) => Range(if v < end { v } else { end }, end)
    (Range(start, _), End) => Range(start, if v > start { v } else { start })
  }
}

///|
pub fn SliderValue::to_json(self : SliderValue) -> Json {
  match self {
    Single(v) => Json::number(v)
    Range(a, b) => Json::array([Json::number(a), Json::number(b)])
  }
}

///|
pub fn SliderValue::from_json(j : Json) -> Result[SliderValue, String] {
  match j {
    Number(n, ..) => Ok(Single(n))
    [Number(a, ..), Number(b, ..)] => Ok(Range(a, b))
    _ => Err("expected a number or `[start, end]`")
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SliderAxis {
  Horizontal
  Vertical
}

///|
pub fn SliderAxis::of_text(text : String) -> SliderAxis {
  if text == "vertical" {
    Vertical
  } else {
    Horizontal
  }
}

///|
pub struct SliderModel {
  range : NumericRange
  axis : SliderAxis
  mut value : SliderValue
  disabled : Bool
  mut dragging : SliderThumb?
  mut drag_moved : Bool
}

///|
pub fn SliderModel::new(
  value~ : SliderValue = Single(0.0),
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step~ : Double = 1.0,
  scale~ : NumericScale = Linear,
  axis~ : SliderAxis = Horizontal,
  disabled~ : Bool = false,
) -> SliderModel {
  let range = NumericRange::new(min, max, step, scale)
  {
    range,
    axis,
    value: value.held(range),
    disabled,
    dragging: None,
    drag_moved: false,
  }
}

///|
pub fn SliderModel::shown(self : SliderModel) -> SliderValue {
  self.value.held(self.range)
}

///|
pub fn SliderModel::fraction(self : SliderModel, thumb : SliderThumb) -> Double {
  self.range.fraction(self.shown().of(thumb))
}

///|
pub fn SliderModel::ax_range(
  self : SliderModel,
  thumb : SliderThumb,
) -> (Double, Double) {
  match (self.shown(), thumb) {
    (Range(_, end), Start) => (self.range.min(), end)
    (Range(start, _), End) => (start, self.range.max())
    (Single(_), _) => (self.range.min(), self.range.max())
  }
}

///|
pub fn SliderModel::nearest_thumb(
  self : SliderModel,
  fraction : Double,
) -> SliderThumb {
  match self.shown() {
    Single(_) => End
    Range(_, _) => {
      let s = self.fraction(Start)
      let e = self.fraction(End)
      if fraction < (s + e) / 2.0 {
        Start
      } else {
        End
      }
    }
  }
}

///|
pub fn SliderModel::press_at_fraction(
  self : SliderModel,
  fraction : Double,
) -> SliderValue? {
  if self.disabled {
    return None
  }
  let now = self.shown()
  let thumb = self.nearest_thumb(fraction)
  let v = self.range.snap(self.range.value_at(fraction))
  let next = now.set(thumb, v)
  self.dragging = Some(thumb)
  if next != now {
    self.value = next
    self.drag_moved = true
    Some(next)
  } else {
    self.drag_moved = false
    None
  }
}

///|
pub fn SliderModel::drag_to_fraction(
  self : SliderModel,
  fraction : Double,
  thumb? : SliderThumb,
) -> SliderValue? {
  if self.disabled {
    return None
  }
  let target_thumb = match thumb {
    Some(t) => t
    None =>
      match self.dragging {
        Some(t) => t
        None => self.nearest_thumb(fraction)
      }
  }
  self.dragging = Some(target_thumb)
  let now = self.shown()
  let v = self.range.snap(self.range.value_at(fraction))
  let next = now.set(target_thumb, v)
  self.drag_moved = self.drag_moved || next != now
  if next != now {
    self.value = next
    Some(next)
  } else {
    None
  }
}

///|
pub fn SliderModel::end_drag(self : SliderModel) -> SliderValue? {
  let out = if self.drag_moved { Some(self.shown()) } else { None }
  self.dragging = None
  self.drag_moved = false
  out
}

///|
/// Handle a WAI-ARIA slider key on `thumb`. Returns `(handled, changed_value)`.
pub fn SliderModel::handle_key(
  self : SliderModel,
  key : String,
  thumb~ : SliderThumb = End,
) -> (Bool, SliderValue?) {
  if self.disabled {
    return (false, None)
  }
  let now = self.shown()
  let v = now.of(thumb)
  let to = match key {
    "ArrowRight" | "ArrowUp" => self.range.step_by(v, 1.0)
    "ArrowLeft" | "ArrowDown" => self.range.step_by(v, -1.0)
    "PageUp" => self.range.page(v, 1.0)
    "PageDown" => self.range.page(v, -1.0)
    "Home" => self.range.min()
    "End" => self.range.max()
    _ => return (false, None)
  }
  let next = now.set(thumb, to)
  if next != now {
    self.value = next
    (true, Some(next))
  } else {
    (true, None)
  }
}
