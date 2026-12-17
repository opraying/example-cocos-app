///|
/// Headless lightweight comma-separated resizable panel weight model (`ResizableModel`),
/// complementing hierarchical `SplitNode` layout in `split.mbt`.

///|
pub fn resizable_parse_sizes(text : String) -> Array[Double] {
  let out : Array[Double] = []
  for part in text.split(",") {
    match parse_number(part.to_owned()) {
      None => ()
      Some(v) => if !(v.is_nan() || v.is_inf()) { out.push(v) }
    }
  }
  if out.length() < 2 {
    [1.0, 1.0]
  } else {
    out
  }
}

///|
pub fn resizable_format_sizes(sizes : Array[Double]) -> String {
  let sb = StringBuilder()
  for i, v in sizes {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(number_text(v))
  }
  sb.to_string()
}

///|
fn resizable_clamp_pair(
  a : Double,
  b : Double,
  min_v : Double,
) -> (Double, Double) {
  let floor = if min_v.is_nan() || min_v < 0.0 { 0.0 } else { min_v }
  let pair = a + b
  if pair < floor + floor {
    (pair / 2.0, pair / 2.0)
  } else {
    let lo = floor
    let hi = pair - floor
    let a2 = if a < lo { lo } else if a > hi { hi } else { a }
    (a2, pair - a2)
  }
}

///|
pub fn resizable_drag(
  sizes : Array[Double],
  delta : Double,
  track : Double,
  min_v : Double,
) -> Array[Double] {
  if sizes.length() < 2 {
    return resizable_parse_sizes("")
  }
  let t = if track > 0.0 { track } else { 300.0 }
  let mut total = 0.0
  for v in sizes {
    total = total + v
  }
  let change = delta / t * total
  let next = sizes.copy()
  let (a, b) = resizable_clamp_pair(next[0] + change, next[1] - change, min_v)
  next[0] = a
  next[1] = b
  next
}

///|
pub struct ResizableModel {
  mut sizes : String
  horizontal : Bool
  min : Double
  disabled : Bool
}

///|
pub fn ResizableModel::new(
  default_sizes~ : String = "1,1",
  horizontal~ : Bool = true,
  min~ : Double = 0.0,
  disabled~ : Bool = false,
) -> ResizableModel {
  {
    sizes: resizable_format_sizes(resizable_parse_sizes(default_sizes)),
    horizontal,
    min,
    disabled,
  }
}

///|
pub fn ResizableModel::drag(
  self : ResizableModel,
  delta : Double,
  track : Double,
) -> String? {
  if self.disabled {
    return None
  }
  let cur = resizable_parse_sizes(self.sizes)
  let next = resizable_format_sizes(resizable_drag(cur, delta, track, self.min))
  if next == self.sizes {
    None
  } else {
    self.sizes = next
    Some(next)
  }
}
