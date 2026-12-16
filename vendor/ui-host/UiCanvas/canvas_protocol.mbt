///|
/// Shared UIHost 2D Canvas extensibility protocol identifiers & JSON builders.

///|
pub const CANVAS_VIEW_NAME : String = "canvas"

///|
pub const CANVAS_OP_PREFIX : String = "canvas:"

///|
/// Canvas prop that names the frame a `"batch"` draws and, for a frame that
/// differs from an earlier one only inside a rect, that frame and the rect
/// (`CanvasDamage::encode`). A host that still shows the earlier frame at the
/// same size may keep its pixels and repaint just the rect (clipped); any
/// other host, or one showing another frame, replays the whole batch, which
/// always draws the full frame. Hosts that do not know the prop ignore it.
pub const CANVAS_DAMAGE_PROP : String = "damage"

///|
/// Decoded `CANVAS_DAMAGE_PROP`: `frame` identifies the batch's picture
/// (unique per process, so a recycled view never matches another view's
/// frame); with `base`, the picture equals frame `base` outside the rect
/// `(x, y, w, h)` in points.
#derive(Eq, Debug)
pub(all) struct CanvasDamage {
  frame : Int64
  base : Int64?
  x : Double
  y : Double
  w : Double
  h : Double
}

///|
/// A frame drawn in full (later frames may name it as their `base`).
pub fn CanvasDamage::full(frame : Int64) -> CanvasDamage {
  { frame, base: None, x: 0.0, y: 0.0, w: 0.0, h: 0.0, }
}

///|
/// Frame `frame`, equal to frame `base` outside `(x, y, w, h)` (points).
pub fn CanvasDamage::partial(
  frame : Int64,
  base : Int64,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> CanvasDamage {
  { frame, base: Some(base), x, y, w, h, }
}

///|
/// Prop value: a JSON array, `[frame]` or `[frame, base, x, y, w, h]`.
pub fn CanvasDamage::encode(self : CanvasDamage) -> String {
  match self.base {
    None => "[\{self.frame}]"
    Some(b) => "[\{self.frame},\{b},\{self.x},\{self.y},\{self.w},\{self.h}]"
  }
}

///|
/// Parse a `CANVAS_DAMAGE_PROP` value; `None` when malformed.
pub fn canvas_damage_decode(s : String) -> CanvasDamage? {
  let parsed = @json.parse(s) catch { _ => return None }
  guard parsed is Array(items) else { return None }
  let nums : Array[Double] = []
  for it in items {
    guard it is Number(v, ..) && !v.is_nan() && !v.is_inf() else { return None }
    nums.push(v)
  }
  match nums {
    [f] => Some(CanvasDamage::full(f.to_int64()))
    [f, b, x, y, w, h] if w > 0.0 && h > 0.0 =>
      Some(CanvasDamage::partial(f.to_int64(), b.to_int64(), x, y, w, h))
    _ => None
  }
}

///|
/// Device-pixel rect `(x, y, w, h)` a host showing frame `shown` may
/// repaint instead of the whole `(pixel_w, pixel_h)` bitmap at `scale`:
/// the damage rect grown to whole pixels and clamped to the bitmap. `None`
/// means repaint everything (no base, another frame shown, or nothing
/// left outside the rect).
pub fn CanvasDamage::repaint_rect(
  self : CanvasDamage,
  shown : Int64?,
  scale : Double,
  pixel_w : Int32,
  pixel_h : Int32,
) -> (Int32, Int32, Int32, Int32)? {
  guard self.base is Some(b) && shown is Some(s) && b == s else { return None }
  let s = if scale > 0.0 { scale } else { 1.0 }
  let x0 = (self.x * s).floor().to_int().max(0)
  let y0 = (self.y * s).floor().to_int().max(0)
  let x1 = ((self.x + self.w) * s).ceil().to_int().min(pixel_w)
  let y1 = ((self.y + self.h) * s).ceil().to_int().min(pixel_h)
  if x1 <= x0 || y1 <= y0 {
    return None
  }
  if x1 - x0 >= pixel_w && y1 - y0 >= pixel_h {
    return None
  }
  Some((x0, y0, x1 - x0, y1 - y0))
}

///|
/// Compute the effective point size `(width, height)` for a canvas view.
/// Layout bounds take precedence once resolved; explicit `width`/`height`
/// props act as a fallback before or without layout.
pub fn canvas_effective_size(
  layout_w : Double,
  layout_h : Double,
  prop_w : Double,
  prop_h : Double,
) -> (Double, Double) {
  let w = if layout_w > 0.0 { layout_w } else { prop_w }
  let h = if layout_h > 0.0 { layout_h } else { prop_h }
  (if w > 0.0 { w } else { 0.0 }, if h > 0.0 { h } else { 0.0 })
}

///|
/// `(width, height)` in points from a canvas `"stats"` JSON
/// (`canvas_stats_json`): the size the host draws the view at. Every host
/// reports it, including hosts whose views have no UiHost layout frame
/// (the browser lays out DOM canvases), so callers that build a batch for
/// the view's size ask `stats` when `last_frame` is missing. `None` when
/// the JSON has no positive `width` / `height`.
pub fn canvas_stats_size(json : String) -> (Double, Double)? {
  let parsed = @json.parse(json) catch { _ => return None }
  guard parsed is Object(obj) else { return None }
  match (obj.get("width"), obj.get("height")) {
    (Some(Number(w, ..)), Some(Number(h, ..))) if w > 0.0 && h > 0.0 =>
      Some((w, h))
    _ => None
  }
}

///|
/// Format JSON stats returned by the canvas `"stats"` node command.
pub fn canvas_stats_json(
  backend : String,
  width : Double,
  height : Double,
  scale : Double,
  ops : Int32,
  renders : Int32,
) -> String {
  "{\"backend\":\"\{backend}\",\"width\":\{width},\"height\":\{height},\"scale\":\{scale},\"ops\":\{ops},\"renders\":\{renders}}"
}

///|
/// Format JSON metadata returned by the session-level `"canvas:info"` op.
pub fn canvas_info_json(backend : String, nodes : Int32) -> String {
  "{\"backend\":\"\{backend}\",\"view\":\"\{CANVAS_VIEW_NAME}\",\"nodes\":\{nodes}}"
}
