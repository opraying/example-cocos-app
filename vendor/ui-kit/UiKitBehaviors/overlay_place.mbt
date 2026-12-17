///|
/// Pure anchor positioning with opposite-side flip, cross-axis alignment,
/// viewport margin clamping, and `match_width` support.

///|
#derive(Eq, Debug)
pub(all) enum OverlaySide {
  Top
  Bottom
  Left
  Right
}

///|
pub fn OverlaySide::name(self : OverlaySide) -> String {
  match self {
    Top => "top"
    Bottom => "bottom"
    Left => "left"
    Right => "right"
  }
}

///|
pub fn OverlaySide::parse(s : String) -> OverlaySide {
  match s {
    "top" => Top
    "left" => Left
    "right" => Right
    _ => Bottom
  }
}

///|
pub fn OverlaySide::opposite(self : OverlaySide) -> OverlaySide {
  match self {
    Top => Bottom
    Bottom => Top
    Left => Right
    Right => Left
  }
}

///|
#derive(Eq, Debug)
pub(all) enum OverlayAlign {
  Start
  Center
  End
}

///|
pub fn OverlayAlign::name(self : OverlayAlign) -> String {
  match self {
    Start => "start"
    Center => "center"
    End => "end"
  }
}

///|
pub fn OverlayAlign::parse(s : String) -> OverlayAlign {
  match s {
    "start" => Start
    "end" => End
    _ => Center
  }
}

///|
#derive(Eq, Debug)
pub(all) struct OverlayRect {
  x : Double
  y : Double
  width : Double
  height : Double
}

///|
pub fn OverlayRect::new(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> OverlayRect {
  { x, y, width, height, }
}

///|
#derive(Eq, Debug)
pub(all) struct OverlayPlacement {
  x : Double
  y : Double
  side : OverlaySide
  width : Double
}

///|
/// Place a `w`×`h` popup against anchor `(ax, ay, aw, ah)` inside a `win_w`×`win_h`
/// viewport: flips to opposite side when only the opposite side fits (or has more
/// room), aligns on the cross axis, and clamps within `margin`.
pub fn overlay_place(
  ax : Double,
  ay : Double,
  aw : Double,
  ah : Double,
  w : Double,
  h : Double,
  win_w : Double,
  win_h : Double,
  placement~ : String = "bottom",
  align~ : String = "center",
  offset~ : Double = 4.0,
  margin~ : Double = 8.0,
) -> (Double, Double, String) {
  let res = place_overlay(
    anchor=OverlayRect::new(ax, ay, aw, ah),
    popup_w=w,
    popup_h=h,
    viewport_w=win_w,
    viewport_h=win_h,
    side=OverlaySide::parse(placement),
    align=OverlayAlign::parse(align),
    offset~,
    margin~,
  )
  (res.x, res.y, res.side.name())
}

///|
pub fn place_overlay(
  anchor~ : OverlayRect,
  popup_w~ : Double,
  popup_h~ : Double,
  viewport_w~ : Double,
  viewport_h~ : Double,
  side~ : OverlaySide = Bottom,
  align~ : OverlayAlign = Center,
  offset~ : Double = 4.0,
  margin~ : Double = 8.0,
  match_width~ : Bool = false,
) -> OverlayPlacement {
  let w = if match_width && anchor.width > 0.0 { anchor.width } else { popup_w }
  let h = popup_h
  let lo_x = margin
  let lo_y = margin
  let hi_x = viewport_w - margin
  let hi_y = viewport_h - margin
  let room = fn(s : OverlaySide) -> Double {
    match s {
      Top => anchor.y - offset - lo_y
      Left => anchor.x - offset - lo_x
      Right => hi_x - (anchor.x + anchor.width) - offset
      Bottom => hi_y - (anchor.y + anchor.height) - offset
    }
  }
  let needs = fn(s : OverlaySide) -> Double {
    match s {
      Left | Right => w
      Top | Bottom => h
    }
  }
  let other = side.opposite()
  let chosen = if room(side) < needs(side) &&
    (room(other) >= needs(other) || room(other) > room(side)) {
    other
  } else {
    side
  }
  let cross = fn(lo : Double, len_anchor : Double, len : Double) -> Double {
    match align {
      Start => lo
      End => lo + len_anchor - len
      Center => lo + (len_anchor - len) / 2.0
    }
  }
  let (x0, y0) = match chosen {
    Top => (cross(anchor.x, anchor.width, w), anchor.y - offset - h)
    Left => (anchor.x - offset - w, cross(anchor.y, anchor.height, h))
    Right =>
      (anchor.x + anchor.width + offset, cross(anchor.y, anchor.height, h))
    Bottom =>
      (cross(anchor.x, anchor.width, w), anchor.y + anchor.height + offset)
  }
  let clamp = fn(v : Double, lo : Double, hi : Double, len : Double) -> Double {
    let top = hi - len
    let v1 = if v > top { top } else { v }
    if v1 < lo {
      lo
    } else {
      v1
    }
  }
  {
    x: clamp(x0, lo_x, hi_x, w),
    y: clamp(y0, lo_y, hi_y, h),
    side: chosen,
    width: w,
  }
}
