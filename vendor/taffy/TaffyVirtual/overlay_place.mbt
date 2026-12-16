/// - **Overlay**: c-procedural — Pure viewport-clamped flip/shift/cover overlay placement geometry (`overlay_place`, `overlay_place_fitted`, `overlay_cover_origin`).

///|
/// Viewport-clamped flip/shift/cover overlay placement math (`overlay_place`,
/// `overlay_place_fitted`, `overlay_cover_origin`, `overlay_inset`).

///|
/// What an overlay is placed against (`anchor`).
#derive(Eq, Debug)
pub(all) enum OverlayAnchor {
  OverlayAnchorNone
  OverlayAnchorNode(Int32)
  OverlayAnchorPoint(Double, Double)
  OverlayAnchorBounds(@Taffy.Rect)
  OverlayAnchorContent(Int32)
  OverlayAnchorBeside(Int32, Int32)
}

///|
/// Side of the anchor (`placement`).
#derive(Eq, Debug)
pub(all) enum OverlaySide {
  OverlayTop
  OverlayBottom
  OverlayLeft
  OverlayRight
}

///|
/// `OverlaySide::opposite` layout helper.
pub fn OverlaySide::opposite(self : OverlaySide) -> OverlaySide {
  match self {
    OverlayTop => OverlayBottom
    OverlayBottom => OverlayTop
    OverlayLeft => OverlayRight
    OverlayRight => OverlayLeft
  }
}

///|
/// `OverlaySide::is_horizontal` layout helper.
pub fn OverlaySide::is_horizontal(self : OverlaySide) -> Bool {
  match self {
    OverlayLeft | OverlayRight => true
    OverlayTop | OverlayBottom => false
  }
}

///|
/// `OverlaySide::name` layout helper.
pub fn OverlaySide::name(self : OverlaySide) -> String {
  match self {
    OverlayTop => "top"
    OverlayBottom => "bottom"
    OverlayLeft => "left"
    OverlayRight => "right"
  }
}

///|
/// Cross-axis align (`align`).
#derive(Eq, Debug)
pub(all) enum OverlayAlign {
  OverlayAlignStart
  OverlayAlignCenter
  OverlayAlignEnd
}

///|
/// How an overlay is placed (hint/open/cover ids are bookkeeping elsewhere).
#derive(Eq, Debug)
pub(all) struct OverlayConfig {
  anchor : OverlayAnchor
  placement : OverlaySide
  align : OverlayAlign
  offset : Double
  margin : Double
  /// Hint delay ms; `None` = not a hint.
  hint_ms : Int32?
  /// Forced show/hide for hints.
  open : Bool?
  /// Cover node id inside the overlay.
  cover : Int32?
}

///|
/// `OverlayConfig::default` layout helper.
pub fn OverlayConfig::default() -> OverlayConfig {
  {
    anchor: OverlayAnchorNone,
    placement: OverlayBottom,
    align: OverlayAlignCenter,
    offset: 0.0,
    margin: 0.0,
    hint_ms: None,
    open: None,
    cover: None,
  }
}

///|
/// Default hint delay (500 ms).
pub const OVERLAY_HINT_DELAY_MS : Int32 = 500

///|
/// Result of [`overlay_place`].
#valtype
#derive(Eq, Debug)
pub(all) struct OverlayPlaced {
  origin_x : Double
  origin_y : Double
  placement : OverlaySide
  available_w : Double
  available_h : Double
}

///|
/// `bounds` less insets `[top, right, bottom, left]` (never negative size).
pub fn overlay_inset(
  bounds : @Taffy.Rect,
  top~ : Double,
  right~ : Double,
  bottom~ : Double,
  left~ : Double,
) -> @Taffy.Rect {
  @Taffy.Rect::new(
    x=bounds.x + left,
    y=bounds.y + top,
    w=(bounds.w - left - right).max(0.0),
    h=(bounds.h - top - bottom).max(0.0),
  )
}

///|
/// Places `extent_w`×`extent_h` on a side of `anchor` inside `area`.
pub fn overlay_place(
  anchor : @Taffy.Rect,
  extent_w~ : Double,
  extent_h~ : Double,
  area : @Taffy.Rect,
  config : OverlayConfig,
  rtl~ : Bool,
) -> OverlayPlaced {
  let w = extent_w
  let h = extent_h
  let left = anchor.x
  let top = anchor.y
  let right = anchor.right()
  let bottom = anchor.bottom()
  let area_left = area.x
  let area_top = area.y
  let area_right = area.right()
  let area_bottom = area.bottom()
  let gap = config.offset
  fn room(side : OverlaySide) -> Double {
    match side {
      OverlayTop => top - gap - area_top
      OverlayBottom => area_bottom - bottom - gap
      OverlayLeft => left - gap - area_left
      OverlayRight => area_right - right - gap
    }
  }
  fn needs(side : OverlaySide) -> Double {
    if side.is_horizontal() {
      w
    } else {
      h
    }
  }
  let asked = config.placement
  let other = asked.opposite()
  fn fits(side : OverlaySide) -> Bool {
    room(side) >= needs(side)
  }
  let side = if !fits(asked) && (fits(other) || room(other) > room(asked)) {
    other
  } else {
    asked
  }
  let (start, end) = if side.is_horizontal() || !rtl {
    (OverlayAlignStart, OverlayAlignEnd)
  } else {
    (OverlayAlignEnd, OverlayAlignStart)
  }
  fn cross(lo : Double, hi : Double, len : Double) -> Double {
    match config.align {
      a =>
        if a == start {
          lo
        } else if a == end {
          hi - len
        } else {
          (lo + hi - len) / 2.0
        }
    }
  }
  let (x0, y0) = match side {
    OverlayTop => (cross(left, right, w), top - gap - h)
    OverlayBottom => (cross(left, right, w), bottom + gap)
    OverlayLeft => (left - gap - w, cross(top, bottom, h))
    OverlayRight => (right + gap, cross(top, bottom, h))
  }
  fn keep(v : Double, lo : Double, hi : Double, len : Double) -> Double {
    v.min(hi - len).max(lo)
  }
  let ox = keep(x0, area_left, area_right, w)
  let oy = keep(y0, area_top, area_bottom, h)
  let room_side = room(side).max(0.0)
  let (aw, ah) = if side.is_horizontal() {
    (room_side, (area_bottom - area_top).max(0.0))
  } else {
    ((area_right - area_left).max(0.0), room_side)
  }
  {
    origin_x: ox,
    origin_y: oy,
    placement: side,
    available_w: aw,
    available_h: ah,
  }
}

///|
/// Places an overlay whose size follows the room it is told (`available_w`/
/// `available_h` on the chosen side, e.g. a scrollable select list or web
/// popover): chooses its side at its natural size (`natural_w`×`natural_h`)
/// so a popup taller than the room below flips above if it fits there whole,
/// then places it clamped to the available room along that side.
pub fn overlay_place_fitted(
  anchor : @Taffy.Rect,
  natural_w~ : Double,
  natural_h~ : Double,
  area : @Taffy.Rect,
  config : OverlayConfig,
  rtl~ : Bool,
) -> OverlayPlaced {
  let chosen = overlay_place(
    anchor,
    extent_w=natural_w,
    extent_h=natural_h,
    area,
    config,
    rtl~,
  )
  let (shown_w, shown_h) = if chosen.placement.is_horizontal() {
    (natural_w.min(chosen.available_w), natural_h)
  } else {
    (natural_w, natural_h.min(chosen.available_h))
  }
  let fitted_cfg = { ..config, placement: chosen.placement, }
  overlay_place(
    anchor,
    extent_w=shown_w,
    extent_h=shown_h,
    area,
    fitted_cfg,
    rtl~,
  )
}

///|
/// Cover-mode origin: overlay start on anchor start; cover middle on anchor
/// middle; clamped into `area`.
pub fn overlay_cover_origin(
  anchor : @Taffy.Rect,
  overlay_w~ : Double,
  overlay_h~ : Double,
  cover_x~ : Double,
  cover_y~ : Double,
  cover_h~ : Double,
  area : @Taffy.Rect,
) -> (Double, Double) {
  fn keep(v : Double, lo : Double, hi : Double, len : Double) -> Double {
    v.min(hi - len).max(lo)
  }
  ignore(cover_x)
  let x = keep(anchor.x, area.x, area.right(), overlay_w)
  let y = keep(
    anchor.y + (anchor.h - cover_h) / 2.0 - cover_y,
    area.y,
    area.bottom(),
    overlay_h,
  )
  (x, y)
}

///|
/// Beside-anchor bounds (horizontal placement uses edges' x/w + node's y/h).
pub fn overlay_beside_bounds(
  node : @Taffy.Rect,
  edges : @Taffy.Rect,
  horizontal~ : Bool,
) -> @Taffy.Rect {
  if horizontal {
    @Taffy.Rect::new(x=edges.x, y=node.y, w=edges.w, h=node.h)
  } else {
    @Taffy.Rect::new(x=node.x, y=edges.y, w=node.w, h=edges.h)
  }
}

///|
/// Format `OverlaySide` using its debug representation.
pub impl Show for OverlaySide with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// Format `OverlayPlaced` using its debug representation.
pub impl Show for OverlayPlaced with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}
