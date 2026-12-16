///|
/// Canvas 2D text for the browser WebGPU renderer. Each run is one atlas
/// entry: `fillText` draws the whole string (the browser's own shaping,
/// kerning, ligatures and fallback fonts) under the same transform and font
/// as HostDom's Canvas 2D replay, into a scratch canvas whose alpha is the
/// coverage, at the run's quarter-pixel phase. Runs are interned to glyph
/// ids; the table is dropped (and the id generation bumped) at a frame start
/// once it holds `max_runs` strings.

///|
extern "js" fn dom_text_raster_js(
  text : String,
  size : Double,
  weight : Int32,
  px_per_dip : Double,
  subpixel_x : Double,
) -> @JsRuntime.Any =
  #|(text, size, weight, pxPerDip, subX) => {
  #|  const g = globalThis;
  #|  const s = pxPerDip > 0 ? pxPerDip : 1;
  #|  const font = `${weight || 400} ${size || 14}px -apple-system, BlinkMacSystemFont, sans-serif`;
  #|  if (!g.__uhGlyphCv) {
  #|    g.__uhGlyphCv = (typeof OffscreenCanvas === "function") ? new OffscreenCanvas(64, 64) : (typeof document !== "undefined" ? Object.assign(document.createElement("canvas"), { width: 64, height: 64 }) : null);
  #|    g.__uhGlyphCtx = g.__uhGlyphCv ? g.__uhGlyphCv.getContext("2d", { willReadFrequently: true }) : null;
  #|  }
  #|  let c = g.__uhGlyphCtx;
  #|  if (!c) return null;
  #|  c.setTransform(1, 0, 0, 1, 0, 0);
  #|  c.font = font;
  #|  const m = c.measureText(text);
  #|  const l = Math.ceil(Math.max(0, m.actualBoundingBoxLeft || 0) * s) + 2;
  #|  const r = Math.ceil(Math.max(0, m.actualBoundingBoxRight || 0) * s) + 3;
  #|  const a = Math.ceil(Math.max(0, m.actualBoundingBoxAscent || 0) * s) + 2;
  #|  const d = Math.ceil(Math.max(0, m.actualBoundingBoxDescent || 0) * s) + 2;
  #|  const w = l + r, h = a + d;
  #|  if (w <= 0 || h <= 0) return null;
  #|  const cv = g.__uhGlyphCv;
  #|  if (cv.width < w || cv.height < h) {
  #|    cv.width = Math.max(cv.width, w);
  #|    cv.height = Math.max(cv.height, h);
  #|    c = g.__uhGlyphCtx = cv.getContext("2d", { willReadFrequently: true });
  #|  }
  #|  c.setTransform(1, 0, 0, 1, 0, 0);
  #|  c.clearRect(0, 0, w, h);
  #|  // Same user-space font size and device scale as the Canvas 2D replay.
  #|  c.setTransform(s, 0, 0, s, l + subX, a);
  #|  c.font = font;
  #|  c.textBaseline = "alphabetic";
  #|  c.textAlign = "left";
  #|  c.fillStyle = "#fff";
  #|  c.fillText(text, 0, 0);
  #|  const data = c.getImageData(0, 0, w, h).data;
  #|  const cov = new Uint8Array(w * h);
  #|  let any = 0;
  #|  for (let i = 0; i < w * h; i++) { const v = data[i * 4 + 3]; cov[i] = v; any |= v; }
  #|  if (!any) return null;
  #|  return [w, h, -l, a, cov];
  #|}

///|
extern "js" fn dom_text_num_at_js(arr : @JsRuntime.Any, i : Int32) -> Double =
  #|(arr, i) => (+arr[i] || 0)

///|
extern "js" fn dom_text_bytes_at_js(arr : @JsRuntime.Any, i : Int32) -> Bytes =
  #|(arr, i) => arr[i]

///|
/// Canvas 2D run shaper + rasterizer (`"Canvas2D"`).
pub struct DomCanvasText {
  priv runs : @UiCanvas.CanvasRunTable
}

///|
/// `max_runs`: interned strings kept before the table is dropped at the
/// next frame start (dynamic text, e.g. timings, adds a run per value).
pub fn DomCanvasText::new(max_runs~ : Int32 = 4096) -> DomCanvasText {
  { runs: @UiCanvas.CanvasRunTable::new(max_runs~), }
}

///|
/// Interned runs (for tests and diagnostics).
pub fn DomCanvasText::run_count(self : DomCanvasText) -> Int32 {
  self.runs.length()
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for DomCanvasText with fn shape_text(
  self,
  text,
  _font_size,
  _weight,
) {
  self.runs.shape(text)
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for DomCanvasText with fn rasterize_glyph(
  self,
  id,
  font_size,
  weight,
  px_per_dip,
  subpixel_x,
) {
  guard self.runs.get(id) is Some(text) else { return None }
  let r = dom_text_raster_js(text, font_size, weight, px_per_dip, subpixel_x)
  if @JsRuntime.is_nullish(r) {
    return None
  }
  Some({
    width: dom_text_num_at_js(r, 0).to_int(),
    height: dom_text_num_at_js(r, 1).to_int(),
    left: dom_text_num_at_js(r, 2).to_int(),
    top: dom_text_num_at_js(r, 3).to_int(),
    coverage: dom_text_bytes_at_js(r, 4),
  })
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for DomCanvasText with fn text_backend_name(
  _self,
) {
  "Canvas2D"
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for DomCanvasText with fn begin_text_frame(
  self,
) {
  self.runs.begin_frame()
}
