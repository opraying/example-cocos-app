/// - **Overlay**: higher-order — Overlay hint-delay state machine and tooltip adoption helpers (`overlay_tooltip_config`, `overlay_adoptable_tooltips`).

///|
/// Default tooltip gap and viewport margin in points.
pub const OVERLAY_TOOLTIP_GAP : Double = 4.0

///|
/// Headless hint-delay and tooltip bookkeeping for [`OverlayBook`].

///|
pub fn OverlayBook::tooltip_of(
  self : OverlayBook,
  element : Int32,
) -> OverlayTooltip? {
  for t in self.tooltips {
    let (id, made) = t
    if id == element {
      return Some(made)
    }
  }
  None
}

///|
/// `OverlayBook::set_tooltip` layout helper.
pub fn OverlayBook::set_tooltip(
  self : OverlayBook,
  element : Int32,
  made : OverlayTooltip?,
) -> Unit {
  self.tooltips.retain(fn(t) { t.0 != element })
  match made {
    Some(m) => self.tooltips.push((element, m))
    None => ()
  }
}

///|
/// Pointer resting on a hint: start wait unless already hinted/waiting.
pub fn OverlayBook::hint_wait(self : OverlayBook, key : Int32) -> Bool {
  if self.waiting.contains(key) {
    return false
  }
  self.waiting.push(key)
  true
}

///|
/// Delay over: drop wait, mark hinted. Caller stamps OverlayState.hinted.
pub fn OverlayBook::hint_due(self : OverlayBook, key : Int32) -> Bool {
  if !self.waiting.contains(key) {
    return false
  }
  self.waiting.retain(fn(k) { k != key })
  true
}

///|
/// Leave wait; return whether it was waiting.
pub fn OverlayBook::unhint_wait(self : OverlayBook, key : Int32) -> Bool {
  if !self.waiting.contains(key) {
    return false
  }
  self.waiting.retain(fn(k) { k != key })
  true
}

///|
/// Hint overlays whose content is itself a hint overlay (`adopt_hint_tooltips`).
pub fn overlay_adoptable_tooltips(
  tooltips : ArrayView[(Int32, OverlayTooltip)],
  content_is_hint_overlay : (Int32) -> Bool,
) -> Array[(Int32, OverlayTooltip)] {
  let out : Array[(Int32, OverlayTooltip)] = []
  for t in tooltips {
    let (_, made) = t
    match made.content {
      None => ()
      Some(c) =>
        if c != made.overlay && content_is_hint_overlay(c) {
          out.push(t)
        }
    }
  }
  out
}

///|
/// Default tooltip overlay config (Top, 4pt gap/margin, 500ms hint).
pub fn overlay_tooltip_config() -> OverlayConfig {
  {
    ..OverlayConfig::default(),
    placement: OverlayTop,
    offset: OVERLAY_TOOLTIP_GAP,
    margin: OVERLAY_TOOLTIP_GAP,
    hint_ms: Some(OVERLAY_HINT_DELAY_MS),
  }
}
