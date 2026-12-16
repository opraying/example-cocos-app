///|
/// Closed-form aspect-preserving thumbnail -> stage flight (`HeroThumb` /
/// `HeroFlightBox`) computing outer clip `cut`, rounded box `box`,
/// interpolated 4-corner radii `corners`, and cover/letterbox content rect
/// `picture` (`native+js`, zero FFI).

///|
/// Per-corner radii `(tl, tr, br, bl)` for hero flight box interpolation.
#derive(Eq, Debug)
pub(all) struct CornerRadii4 {
  tl : Double
  tr : Double
  br : Double
  bl : Double
}

///|
pub impl Show for CornerRadii4 with fn output(self, logger) {
  logger.write_string(
    "CornerRadii4(tl=\{self.tl}, tr=\{self.tr}, br=\{self.br}, bl=\{self.bl})",
  )
}

///|
/// Construct zero corner radii `(0, 0, 0, 0)`.
pub fn CornerRadii4::zero() -> CornerRadii4 {
  { tl: 0.0, tr: 0.0, br: 0.0, bl: 0.0, }
}

///|
/// Construct uniform corner radii `(r, r, r, r)` clamped to `>= 0.0`.
pub fn CornerRadii4::uniform(r : Double) -> CornerRadii4 {
  let c = r.max(0.0)
  { tl: c, tr: c, br: c, bl: c, }
}

///|
/// Construct per-corner radii `(tl, tr, br, bl)` clamped to `>= 0.0`.
pub fn CornerRadii4::make(
  tl~ : Double = 0.0,
  tr~ : Double = 0.0,
  br~ : Double = 0.0,
  bl~ : Double = 0.0,
) -> CornerRadii4 {
  { tl: tl.max(0.0), tr: tr.max(0.0), br: br.max(0.0), bl: bl.max(0.0), }
}

///|
/// Convert an optional Tailwind `CornerRadiiSpec` into `CornerRadii4`.
pub fn CornerRadii4::from_spec(
  spec : @TailwindTokens.CornerRadiiSpec?,
) -> CornerRadii4 {
  match spec {
    Some(s) if s.curve != Square =>
      CornerRadii4::make(tl=s.tl, tr=s.tr, br=s.br, bl=s.bl)
    _ => CornerRadii4::zero()
  }
}

///|
/// Convert `CornerRadii4` into a `@TailwindTokens.CornerRadiiSpec`.
pub fn CornerRadii4::to_spec(
  self : CornerRadii4,
  curve~ : @TailwindTokens.CornerCurve = Circular,
) -> @TailwindTokens.CornerRadiiSpec {
  { tl: self.tl, tr: self.tr, br: self.br, bl: self.bl, curve, }
}

///|
/// Source thumbnail descriptor for closed-form hero flight.
#derive(Eq, Debug)
pub(all) struct HeroThumb {
  rect : @Taffy.Rect
  media_w : Double
  media_h : Double
  corners : CornerRadii4
  fit : @UiHostCore.ImageFit
  clip : @Taffy.Rect?
}

///|
pub impl Show for HeroThumb with fn output(self, logger) {
  logger.write_string(
    "HeroThumb(rect=(\{self.rect.x}, \{self.rect.y}, \{self.rect.w}, \{self.rect.h}), media=(\{self.media_w}x\{self.media_h}), fit=\{self.fit})",
  )
}

///|
/// Construct a `HeroThumb` descriptor.
pub fn HeroThumb::make(
  rect~ : @Taffy.Rect,
  media_w~ : Double,
  media_h~ : Double,
  corners~ : CornerRadii4 = CornerRadii4::zero(),
  fit~ : @UiHostCore.ImageFit = Cover,
  clip? : @Taffy.Rect,
) -> HeroThumb {
  { rect, media_w, media_h, corners, fit, clip, }
}

///|
/// Closed-form hero flight sample at progress `t`:
/// - `cut`: outer clip bounds
/// - `box`: rounded container rect
/// - `corners`: interpolated 4-corner radii
/// - `picture`: aspect-preserving cover/letterbox media rect in shared coords
/// - `picture_local`: `picture` offset relative to `box`'s top-left origin
#derive(Eq, Debug)
pub(all) struct HeroFlightBox {
  cut : @Taffy.Rect
  box : @Taffy.Rect
  corners : CornerRadii4
  picture : @Taffy.Rect
  picture_local : @Taffy.Rect
  progress : Double
}

///|
pub impl Show for HeroFlightBox with fn output(self, logger) {
  logger.write_string(
    "HeroFlightBox(t=\{self.progress}, cut=(\{self.cut.x}, \{self.cut.y}, \{self.cut.w}, \{self.cut.h}), box=(\{self.box.x}, \{self.box.y}, \{self.box.w}, \{self.box.h}), picture=(\{self.picture.x}, \{self.picture.y}, \{self.picture.w}, \{self.picture.h}))",
  )
}

///|
fn lerp_scalar(a : Double, b : Double, t : Double) -> Double {
  a + (b - a) * t
}

///|
fn lerp_rect(a : @Taffy.Rect, b : @Taffy.Rect, t : Double) -> @Taffy.Rect {
  @Taffy.Rect::new(
    x=lerp_scalar(a.x, b.x, t),
    y=lerp_scalar(a.y, b.y, t),
    w=lerp_scalar(a.w, b.w, t).max(0.0),
    h=lerp_scalar(a.h, b.h, t).max(0.0),
  )
}

///|
fn lerp_corners(a : CornerRadii4, b : CornerRadii4, t : Double) -> CornerRadii4 {
  {
    tl: lerp_scalar(a.tl, b.tl, t).max(0.0),
    tr: lerp_scalar(a.tr, b.tr, t).max(0.0),
    br: lerp_scalar(a.br, b.br, t).max(0.0),
    bl: lerp_scalar(a.bl, b.bl, t).max(0.0),
  }
}

///|
/// Compute the fitted media rect for natural size `(media_w, media_h)` inside
/// `bounds` under `fit` (`Cover`, `Contain`, `Fill`, `Center`).
pub fn fit_media_rect(
  bounds : @Taffy.Rect,
  media_w : Double,
  media_h : Double,
  fit : @UiHostCore.ImageFit,
) -> @Taffy.Rect {
  let bw = bounds.w.max(0.0)
  let bh = bounds.h.max(0.0)
  if media_w <= 0.0 || media_h <= 0.0 || bw <= 0.0 || bh <= 0.0 {
    return @Taffy.Rect::new(x=bounds.x, y=bounds.y, w=bw, h=bh)
  }
  match fit {
    Fill => @Taffy.Rect::new(x=bounds.x, y=bounds.y, w=bw, h=bh)
    Center => {
      let x = bounds.x + (bw - media_w) * 0.5
      let y = bounds.y + (bh - media_h) * 0.5
      @Taffy.Rect::new(x~, y~, w=media_w, h=media_h)
    }
    Cover => {
      let s = (bw / media_w).max(bh / media_h)
      let pw = media_w * s
      let ph = media_h * s
      let x = bounds.x + (bw - pw) * 0.5
      let y = bounds.y + (bh - ph) * 0.5
      @Taffy.Rect::new(x~, y~, w=pw, h=ph)
    }
    Contain => {
      let s = (bw / media_w).min(bh / media_h)
      let pw = media_w * s
      let ph = media_h * s
      let x = bounds.x + (bw - pw) * 0.5
      let y = bounds.y + (bh - ph) * 0.5
      @Taffy.Rect::new(x~, y~, w=pw, h=ph)
    }
  }
}

///|
/// Pure closed-form aspect-preserving flight from `self` (`HeroThumb`) to
/// `stage_rect` at normalized progress `t` (`0.0` = thumb, `1.0` = stage).
pub fn HeroThumb::fly_to(
  self : HeroThumb,
  stage_rect : @Taffy.Rect,
  t : Double,
  stage_corners~ : CornerRadii4 = CornerRadii4::zero(),
  stage_fit~ : @UiHostCore.ImageFit = Contain,
  stage_clip? : @Taffy.Rect,
) -> HeroFlightBox {
  let box_rect = lerp_rect(self.rect, stage_rect, t)
  let from_cut = self.clip.unwrap_or(self.rect)
  let to_cut = stage_clip.unwrap_or(stage_rect)
  let cut = lerp_rect(from_cut, to_cut, t)
  let corners = lerp_corners(self.corners, stage_corners, t)
  let pic0 = fit_media_rect(self.rect, self.media_w, self.media_h, self.fit)
  let pic1 = fit_media_rect(stage_rect, self.media_w, self.media_h, stage_fit)
  let picture = lerp_rect(pic0, pic1, t)
  let picture_local = @Taffy.Rect::new(
    x=picture.x - box_rect.x,
    y=picture.y - box_rect.y,
    w=picture.w,
    h=picture.h,
  )
  { cut, box: box_rect, corners, picture, picture_local, progress: t, }
}

///|
/// Convenience top-level wrapper for `thumb.fly_to(...)`.
pub fn hero_flight(
  thumb : HeroThumb,
  stage_rect : @Taffy.Rect,
  t : Double,
  stage_corners~ : CornerRadii4 = CornerRadii4::zero(),
  stage_fit~ : @UiHostCore.ImageFit = Contain,
  stage_clip? : @Taffy.Rect,
) -> HeroFlightBox {
  thumb.fly_to(stage_rect, t, stage_corners~, stage_fit~, stage_clip?)
}
