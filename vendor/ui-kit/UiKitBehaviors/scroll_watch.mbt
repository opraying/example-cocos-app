///|
/// Headless scroll viewport metrics (`ScrollState`) and scroll container
/// configuration (`ScrollConfig`).

///|
#derive(Eq, Debug)
pub(all) struct ScrollState {
  offset_x : Double
  offset_y : Double
  content_width : Double
  content_height : Double
  viewport_width : Double
  viewport_height : Double
}

///|
pub fn ScrollState::new(
  offset_x~ : Double = 0.0,
  offset_y~ : Double = 0.0,
  content_width~ : Double = 0.0,
  content_height~ : Double = 0.0,
  viewport_width~ : Double = 0.0,
  viewport_height~ : Double = 0.0,
) -> ScrollState {
  {
    offset_x,
    offset_y,
    content_width,
    content_height,
    viewport_width,
    viewport_height,
  }
}

///|
pub fn ScrollState::offset_along(
  self : ScrollState,
  horizontal : Bool,
) -> Double {
  if horizontal {
    self.offset_x
  } else {
    self.offset_y
  }
}

///|
pub fn ScrollState::content_along(
  self : ScrollState,
  horizontal : Bool,
) -> Double {
  if horizontal {
    self.content_width
  } else {
    self.content_height
  }
}

///|
pub fn ScrollState::viewport_along(
  self : ScrollState,
  horizontal : Bool,
) -> Double {
  if horizontal {
    self.viewport_width
  } else {
    self.viewport_height
  }
}

///|
pub fn ScrollState::range_along(
  self : ScrollState,
  horizontal : Bool,
) -> Double {
  let d = self.content_along(horizontal) - self.viewport_along(horizontal)
  if d > 0.0 {
    d
  } else {
    0.0
  }
}

///|
pub fn ScrollState::progress_along(
  self : ScrollState,
  horizontal : Bool,
) -> Double {
  let r = self.range_along(horizontal)
  if r <= 0.0 {
    0.0
  } else {
    (self.offset_along(horizontal) / r).clamp(min=0.0, max=1.0)
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ScrollConfig {
  horizontal : Bool
  indicator : Bool
  bounces : Bool
  enabled : Bool
  paging : Bool
  snap_interval : Double
}

///|
pub fn ScrollConfig::default() -> ScrollConfig {
  {
    horizontal: false,
    indicator: true,
    bounces: true,
    enabled: true,
    paging: false,
    snap_interval: 0.0,
  }
}
