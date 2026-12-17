///|
/// Flyout placement, work-area flip/slide/clamp, and content sizing.

///|
#derive(Eq, Debug)
pub(all) enum FlyoutSide {
  Bottom
  Top
  Right
  Left
}

///|
#derive(Eq, Debug)
pub(all) enum FlyoutAlign {
  Start
  Center
  End
}

///|
#derive(Eq, Debug)
pub(all) struct FlyoutGravity {
  x : Int32
  y : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct FlyoutSpec {
  parent_id : String?
  anchor_tray_id : String?
  anchor : DisplayRect
  side : FlyoutSide
  align : FlyoutAlign
  gap : Double
  width : Double
  height : Double
  fit_content : Bool
  min_width : Double
  min_height : Double
  max_width : Double
  max_height : Double
  focusable : Bool
  popover : Bool
  shadow : Bool
  corner_radius : Double
}

///|
pub fn FlyoutSpec::new(
  parent_id~ : String? = None,
  anchor_tray_id~ : String? = None,
  anchor~ : DisplayRect = { x: 0.0, y: 0.0, width: 0.0, height: 0.0, },
  side~ : FlyoutSide = Bottom,
  align~ : FlyoutAlign = Start,
  gap~ : Double = 0.0,
  width~ : Double = 200.0,
  height~ : Double = 200.0,
  fit_content~ : Bool = false,
  min_width~ : Double = 0.0,
  min_height~ : Double = 0.0,
  max_width~ : Double = 0.0,
  max_height~ : Double = 0.0,
  focusable~ : Bool = false,
  popover~ : Bool = false,
  shadow~ : Bool = true,
  corner_radius~ : Double = 0.0,
) -> FlyoutSpec {
  {
    parent_id,
    anchor_tray_id,
    anchor,
    side,
    align,
    gap,
    width: if width > 0.0 {
      width
    } else {
      200.0
    },
    height: if height > 0.0 {
      height
    } else {
      200.0
    },
    fit_content,
    min_width,
    min_height,
    max_width,
    max_height,
    focusable,
    popover,
    shadow,
    corner_radius,
  }
}

///|
pub fn FlyoutSpec::parse_placement(
  placement : String,
) -> (FlyoutSide, FlyoutAlign)? {
  match placement.trim().to_owned().to_lower() {
    "" | "bottom-start" => Some((Bottom, Start))
    "bottom" => Some((Bottom, Center))
    "bottom-end" => Some((Bottom, End))
    "top-start" => Some((Top, Start))
    "top" => Some((Top, Center))
    "top-end" => Some((Top, End))
    "right-start" => Some((Right, Start))
    "right" => Some((Right, Center))
    "right-end" => Some((Right, End))
    "left-start" => Some((Left, Start))
    "left" => Some((Left, Center))
    "left-end" => Some((Left, End))
    _ => None
  }
}

///|
pub fn FlyoutSpec::gravities(
  self : FlyoutSpec,
) -> (FlyoutGravity, FlyoutGravity, Double, Double) {
  let cross = match self.align {
    Start => -1
    Center => 0
    End => 1
  }
  match self.side {
    Top => ({ x: cross, y: -1, }, { x: cross, y: 1, }, 0.0, -self.gap)
    Right => ({ x: 1, y: cross, }, { x: -1, y: cross, }, self.gap, 0.0)
    Left => ({ x: -1, y: cross, }, { x: 1, y: cross, }, -self.gap, 0.0)
    Bottom => ({ x: cross, y: 1, }, { x: cross, y: -1, }, 0.0, self.gap)
  }
}

///|
fn flip_axis_position(
  bounds_pos : Double,
  bounds_size : Double,
  rect_pos : Double,
  rect_size : Double,
  size : Double,
  rect_sign : Int32,
  window_sign : Int32,
  offset : Double,
) -> (Double, Bool) {
  let rs = rect_sign.to_double()
  let ws = window_sign.to_double()
  let primary = rect_pos +
    (1.0 + rs) * rect_size / 2.0 +
    offset -
    (1.0 + ws) * size / 2.0
  let fits = fn(p : Double) {
    p >= bounds_pos && p + size <= bounds_pos + bounds_size
  }
  if fits(primary) {
    return (primary, false)
  }
  let secondary = rect_pos +
    (1.0 - rs) * rect_size / 2.0 -
    offset -
    (1.0 - ws) * size / 2.0
  if fits(secondary) {
    return (secondary, true)
  }
  (primary, false)
}

///|
fn slide_and_resize_axis(
  bounds_pos : Double,
  bounds_size : Double,
  pos : Double,
  size : Double,
) -> (Double, Double) {
  let mut p = pos
  let mut s = size
  if p + s > bounds_pos + bounds_size {
    p = bounds_pos + bounds_size - s
  }
  if p < bounds_pos {
    p = bounds_pos
  }
  if p + s > bounds_pos + bounds_size {
    s = bounds_pos + bounds_size - p
  }
  (p, if s > 1.0 { s } else { 1.0 })
}

///|
#derive(Eq, Debug)
pub(all) struct FlyoutPlacementResult {
  bounds : DisplayRect
  flipped_x : Bool
  flipped_y : Bool
}

///|
/// Clamp a requested content size to `min_width`/`max_width` and `min_height`/`max_height`
/// (0.0 means unbounded).
pub fn FlyoutSpec::clamp_size(
  self : FlyoutSpec,
  width : Double,
  height : Double,
) -> (Double, Double) {
  let mut w = if width > 0.0 { width } else { self.width }
  let mut h = if height > 0.0 { height } else { self.height }
  if self.min_width > 0.0 && w < self.min_width {
    w = self.min_width
  }
  if self.max_width > 0.0 && w > self.max_width {
    w = self.max_width
  }
  if self.min_height > 0.0 && h < self.min_height {
    h = self.min_height
  }
  if self.max_height > 0.0 && h > self.max_height {
    h = self.max_height
  }
  (w, h)
}

///|
/// Resolve the flyout bounds inside `work_area` using GDK/Wayland flip -> slide -> resize.
pub fn FlyoutSpec::place(
  self : FlyoutSpec,
  work_area : DisplayRect,
  content_width~ : Double = self.width,
  content_height~ : Double = self.height,
) -> FlyoutPlacementResult {
  let (req_w, req_h) = self.clamp_size(content_width, content_height)
  let (ra, wa, dx, dy) = self.gravities()
  let (x0, flipped_x) = flip_axis_position(
    work_area.x,
    work_area.width,
    self.anchor.x,
    self.anchor.width,
    req_w,
    ra.x,
    wa.x,
    dx,
  )
  let (y0, flipped_y) = flip_axis_position(
    work_area.y,
    work_area.height,
    self.anchor.y,
    self.anchor.height,
    req_h,
    ra.y,
    wa.y,
    dy,
  )
  let (x, w) = slide_and_resize_axis(work_area.x, work_area.width, x0, req_w)
  let (y, h) = slide_and_resize_axis(work_area.y, work_area.height, y0, req_h)
  { bounds: { x, y, width: w, height: h, }, flipped_x, flipped_y, }
}

///|
fn rect_overlap_area(a : DisplayRect, b : DisplayRect) -> Double {
  let right = if a.x + a.width < b.x + b.width {
    a.x + a.width
  } else {
    b.x + b.width
  }
  let left = if a.x > b.x { a.x } else { b.x }
  let bottom = if a.y + a.height < b.y + b.height {
    a.y + a.height
  } else {
    b.y + b.height
  }
  let top = if a.y > b.y { a.y } else { b.y }
  let w = right - left
  let h = bottom - top
  if w <= 0.0 || h <= 0.0 {
    0.0
  } else {
    w * h
  }
}

///|
/// Select the display work_area that overlaps `anchor` the most, or nearest to its center.
pub fn work_area_for_anchor(
  anchor : DisplayRect,
  displays : Array[DisplayInfo],
) -> DisplayRect {
  if displays.length() == 0 {
    return { x: 0.0, y: 0.0, width: 0.0, height: 0.0, }
  }
  let mut best = -1
  let mut best_area = 0.0
  for i = 0; i < displays.length(); i = i + 1 {
    let area = rect_overlap_area(displays[i].work_area, anchor)
    if area > best_area {
      best = i
      best_area = area
    }
  }
  if best < 0 {
    let cx = anchor.x + anchor.width / 2.0
    let cy = anchor.y + anchor.height / 2.0
    let mut best_dist = -1.0
    for i = 0; i < displays.length(); i = i + 1 {
      let b = displays[i].bounds
      let mut dx = 0.0
      if b.x - cx > 0.0 {
        dx = b.x - cx
      } else if cx - (b.x + b.width - 1.0) > 0.0 {
        dx = cx - (b.x + b.width - 1.0)
      }
      let mut dy = 0.0
      if b.y - cy > 0.0 {
        dy = b.y - cy
      } else if cy - (b.y + b.height - 1.0) > 0.0 {
        dy = cy - (b.y + b.height - 1.0)
      }
      let dist = dx * dx + dy * dy
      if best_dist < 0.0 || dist < best_dist {
        best = i
        best_dist = dist
      }
    }
  }
  if best < 0 {
    { x: 0.0, y: 0.0, width: 0.0, height: 0.0, }
  } else {
    displays[best].work_area
  }
}

///|
pub fn centered_in_work_area(
  width : Double,
  height : Double,
  work_area : DisplayRect,
) -> DisplayRect {
  let w = if width < work_area.width { width } else { work_area.width }
  let h = if height < work_area.height { height } else { work_area.height }
  let x = work_area.x + (work_area.width - w) / 2.0
  let y = work_area.y + (work_area.height - h) / 2.0
  { x, y, width: w, height: h, }
}

///|
pub fn primary_work_area(displays : Array[DisplayInfo]) -> DisplayRect {
  match find_primary_display(displays) {
    Some(d) => d.work_area
    None => { x: 0.0, y: 0.0, width: 0.0, height: 0.0, }
  }
}
