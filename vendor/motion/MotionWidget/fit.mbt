///|
/// How a scene fills the box a view gives it, as CSS `object-fit` /
/// SwiftUI's aspect modes. `Natural` is "none": the scene keeps its own size.
#derive(Eq, Debug)
pub(all) enum Fit {
  Contain
  Cover
  Fill
  Natural
}

///|
pub fn Fit::parse(s : String) -> Fit? {
  match s {
    "contain" => Some(Contain)
    "cover" => Some(Cover)
    "fill" => Some(Fill)
    "none" => Some(Natural)
    _ => None
  }
}

///|
pub fn Fit::name(self : Fit) -> String {
  match self {
    Contain => "contain"
    Cover => "cover"
    Fill => "fill"
    Natural => "none"
  }
}

///|
/// Where the scene sits in leftover (or overflowing) space.
#derive(Eq, Debug)
pub(all) enum Alignment {
  TopLeft
  Top
  TopRight
  Left
  Center
  Right
  BottomLeft
  Bottom
  BottomRight
}

///|
/// Fractions of the free space (0 = leading/top, 1 = trailing/bottom).
pub fn Alignment::unit(self : Alignment) -> (Double, Double) {
  match self {
    TopLeft => (0.0, 0.0)
    Top => (0.5, 0.0)
    TopRight => (1.0, 0.0)
    Left => (0.0, 0.5)
    Center => (0.5, 0.5)
    Right => (1.0, 0.5)
    BottomLeft => (0.0, 1.0)
    Bottom => (0.5, 1.0)
    BottomRight => (1.0, 1.0)
  }
}

///|
pub fn Alignment::parse(s : String) -> Alignment? {
  match s {
    "top-left" => Some(TopLeft)
    "top" => Some(Top)
    "top-right" => Some(TopRight)
    "left" => Some(Left)
    "center" => Some(Center)
    "right" => Some(Right)
    "bottom-left" => Some(BottomLeft)
    "bottom" => Some(Bottom)
    "bottom-right" => Some(BottomRight)
    _ => None
  }
}

///|
pub fn Alignment::name(self : Alignment) -> String {
  match self {
    TopLeft => "top-left"
    Top => "top"
    TopRight => "top-right"
    Left => "left"
    Center => "center"
    Right => "right"
    BottomLeft => "bottom-left"
    Bottom => "bottom"
    BottomRight => "bottom-right"
  }
}

///|
/// Scene space to view space: `view = (x, y) + (scale_x * sx, scale_y * sy)`.
/// `clip` is set when the scene overflows the box (cover, none).
#derive(Eq, Debug)
pub(all) struct Placement {
  x : Double
  y : Double
  scale_x : Double
  scale_y : Double
  clip : Bool
}

///|
/// Placement of a `content`-sized scene in a `bounds`-sized box. An empty
/// scene or box places nothing (scale 0).
pub fn placement(
  fit : Fit,
  alignment : Alignment,
  content~ : (Double, Double),
  bounds~ : (Double, Double),
) -> Placement {
  let (cw, ch) = content
  let (bw, bh) = bounds
  if cw <= 0.0 || ch <= 0.0 || bw <= 0.0 || bh <= 0.0 {
    return { x: 0.0, y: 0.0, scale_x: 0.0, scale_y: 0.0, clip: false, }
  }
  let (sx, sy) = match fit {
    Contain => {
      let s = (bw / cw).min(bh / ch)
      (s, s)
    }
    Cover => {
      let s = (bw / cw).max(bh / ch)
      (s, s)
    }
    Fill => (bw / cw, bh / ch)
    Natural => (1.0, 1.0)
  }
  let (ax, ay) = alignment.unit()
  let w = cw * sx
  let h = ch * sy
  let eps = 1.0e-9
  {
    x: (bw - w) * ax,
    y: (bh - h) * ay,
    scale_x: sx,
    scale_y: sy,
    clip: w > bw + eps || h > bh + eps,
  }
}

///|
pub fn Placement::to_view(
  self : Placement,
  sx : Double,
  sy : Double,
) -> (Double, Double) {
  (self.x + self.scale_x * sx, self.y + self.scale_y * sy)
}

///|
/// Inverse of `to_view`; `None` when the scene is scaled to nothing.
pub fn Placement::to_scene(
  self : Placement,
  vx : Double,
  vy : Double,
) -> (Double, Double)? {
  if self.scale_x == 0.0 || self.scale_y == 0.0 {
    None
  } else {
    Some(((vx - self.x) / self.scale_x, (vy - self.y) / self.scale_y))
  }
}
