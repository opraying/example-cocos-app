///|
/// Logical px per edge.
#derive(Eq, Debug)
pub(all) struct Insets {
  t : Double
  r : Double
  b : Double
  l : Double
}

///|
pub let zero : Insets = { t: 0.0, r: 0.0, b: 0.0, l: 0.0, }

///|
pub fn covers(next : Insets, prev : Insets) -> Bool {
  next.t >= prev.t && next.r >= prev.r && next.b >= prev.b && next.l >= prev.l
}

///|
/// An increase applies now; a shrink applies only when the next sample
/// repeats it, so a one-frame zero does not move the screen.
pub fn next_safe_insets(
  current : Insets,
  live : Insets,
  pending : Insets?,
) -> (Insets, Insets?) {
  if current == live {
    (current, None)
  } else if covers(live, current) {
    (live, None)
  } else if pending == Some(live) {
    (live, None)
  } else {
    (current, Some(live))
  }
}

///|
/// `None` keeps every edge; a list keeps the named ones.
pub fn inset_for_edges(edges : Array[String]?, safe : Insets) -> Insets {
  let keep = (name : String) => {
    match edges {
      None => true
      Some(list) => list.contains(name)
    }
  }
  {
    t: if keep("top") {
      safe.t
    } else {
      0.0
    },
    r: if keep("right") {
      safe.r
    } else {
      0.0
    },
    b: if keep("bottom") {
      safe.b
    } else {
      0.0
    },
    l: if keep("left") {
      safe.l
    } else {
      0.0
    },
  }
}

///|
pub fn keyboard_avoid_padding(height : Double) -> Double {
  if !height.is_nan() && !height.is_inf() && height > 0.0 {
    height
  } else {
    0.0
  }
}
