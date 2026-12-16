/// - **Overlay**: builder-values — Headless overlay state registry (`OverlayState`, `OverlayBook`, `OverlayTooltip`, `overlay_depth`).

///|
/// Headless overlay state registry (`OverlayState`, `OverlayBook`, `OverlayTooltip`).

///|
/// Watch bits (`overlay::watch`).
pub const OVERLAY_WATCH_PRESS : Int32 = 1

///|
pub const OVERLAY_WATCH_HINT : Int32 = 2

///|
/// Escape binding id while an overlay listens to cancel.
pub const OVERLAY_ESCAPE_BINDING : UInt32 = 4294967295

///|
/// Per-overlay state the core keeps (layout wrapper / host stubbed as ids).
#derive(Debug)
pub(all) struct OverlayState {
  config : OverlayConfig
  wrapper : Int32
  host : Int32?
  /// Last placed origin + side name for onPosition dedupe.
  mut placed_x : Double?
  mut placed_y : Double?
  mut placed_side : OverlaySide?
  mut hinted : Bool
  mut cover_x : Double?
  mut cover_y : Double?
  mut cover_w : Double?
  mut cover_h : Double?
  mut cover_kept_w : Double?
  mut cover_kept_h : Double?
  mut cover_place_x : Double?
  mut cover_place_y : Double?
}

///|
/// `OverlayState::new` layout helper.
pub fn OverlayState::new(
  wrapper~ : Int32,
  config~ : OverlayConfig,
) -> OverlayState {
  {
    config,
    wrapper,
    host: None,
    placed_x: None,
    placed_y: None,
    placed_side: None,
    hinted: false,
    cover_x: None,
    cover_y: None,
    cover_w: None,
    cover_h: None,
    cover_kept_w: None,
    cover_kept_h: None,
    cover_place_x: None,
    cover_place_y: None,
  }
}

///|
/// Core-made tooltip nodes (`CoreTooltip`).
#derive(Eq, Debug)
pub(all) struct OverlayTooltip {
  overlay : Int32
  content : Int32?
}

///|
/// Registry of overlay keys + native watch lists.
pub(all) struct OverlayBook {
  mut keys : Array[Int32]
  mut watched : Array[(Int32, Int32)]
  mut cancel : Bool
  mut hinting : Array[(Int32, Int32)]
  /// Hint overlays waiting for delay (`HintTimer` slot).
  mut waiting : Array[Int32]
  /// Element id → tooltip overlay the core made.
  mut tooltips : Array[(Int32, OverlayTooltip)]
}

///|
/// `OverlayBook::new` layout helper.
pub fn OverlayBook::new() -> OverlayBook {
  {
    keys: [],
    watched: [],
    cancel: false,
    hinting: [],
    waiting: [],
    tooltips: [],
  }
}

///|
/// `OverlayBook::made` layout helper.
pub fn OverlayBook::made(self : OverlayBook, key : Int32) -> Unit {
  if !self.keys.contains(key) {
    self.keys.push(key)
  }
}

///|
/// `OverlayBook::released` layout helper.
pub fn OverlayBook::released(self : OverlayBook, key : Int32) -> Unit {
  self.keys.retain(fn(k) { k != key })
}

///|
/// Depth for z-order: count of overlay ancestors (`overlay_depth`).
pub fn overlay_depth(ancestor_overlays : Int32) -> Int32 {
  ancestor_overlays
}
