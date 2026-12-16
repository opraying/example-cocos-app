///|
/// Pango text for the WebGPU `"HDB1"` renderer on GTK 4
/// (`@UiCanvas.CanvasTextRasterizer`). Each run is one atlas entry: the
/// whole string is laid out by Pango (HarfBuzz shaping, kerning, ligatures,
/// fallback fonts) and drawn with PangoCairo under the same font
/// description, device scale and Cairo image-surface font options as the
/// Cairo HDB1 replay, into an `A8` surface whose alpha is the coverage, at
/// the run's quarter-pixel phase (Cairo's own glyph phase grid).

///|
pub struct PangoCanvasText {
  priv family : String
  priv scratch : @Cairo.Context
  priv runs : @UiCanvas.CanvasRunTable
}

///|
/// `family` is the Pango font family (`"Sans"`, the Cairo canvas default);
/// `max_runs` interned strings are kept before the table is dropped at the
/// next frame start.
pub fn PangoCanvasText::new(
  family~ : String = "Sans",
  max_runs~ : Int32 = 4096,
) -> PangoCanvasText {
  let surf = @Cairo.Surface::create_image(@Cairo.Format::A8, 4, 4)
  {
    family,
    scratch: @Cairo.Context::from_surface(surf),
    runs: @UiCanvas.CanvasRunTable::new(max_runs~),
  }
}

///|
fn pango_text_layout(
  cr : @Cairo.Context,
  family : String,
  text : String,
  size_px : Double,
  weight : Int32,
) -> @Pango.Layout {
  let layout = @PangoCairo.create_layout(cr)
  let fd = @Pango.FontDescription::new()
  fd.set_family(family)
  fd.set_absolute_size((if size_px > 0.0 { size_px } else { 14.0 }) * 1024.0)
  if weight >= 600 {
    fd.set_weight(@Pango.Weight::Bold)
  }
  layout.set_font_description(Some(fd))
  layout.set_text(text, -1)
  layout
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for PangoCanvasText with fn shape_text(
  self,
  text,
  _font_size,
  _weight,
) {
  self.runs.shape(text)
}

///|
/// A run drawn into an `A8` surface (grayscale coverage) at device scale
/// `s`, its pen `subpixel_x` px right of column `pad` and its baseline on
/// row `top`: `(surface, width, height, pad, top)`. Shared by the WebGPU
/// glyph atlas and the Cairo HDB1 replay, so both draw identical coverage.
fn pango_run_surface(
  scratch : @Cairo.Context,
  family : String,
  text : String,
  font_size : Double,
  weight : Int32,
  s : Double,
  subpixel_x : Double,
) -> (@Cairo.Surface, Int32, Int32, Int32, Int32)? {
  let size = if font_size > 0.0 { font_size } else { 14.0 }
  // Device-size extents of the run (logical box; ink may overhang).
  let probe = pango_text_layout(scratch, family, text, size * s, weight)
  let (lw, lh) = probe.pixel_size()
  if lw <= 0 || lh <= 0 {
    return None
  }
  let pad = 2 + (size * s * 0.25).ceil().to_int()
  let w = lw + pad * 2 + 1
  let h = lh + pad * 2
  let base_row = (probe.baseline().to_double() / 1024.0).round().to_int()
  let surf = @Cairo.Surface::create_image(@Cairo.Format::A8, w, h)
  let cr = @Cairo.Context::from_surface(surf)
  // DIP-sized font under a `scale(s, s)` CTM, baseline at the pen y.
  cr.translate(pad.to_double() + subpixel_x, (pad + base_row).to_double())
  cr.scale(s, s)
  let layout = pango_text_layout(cr, family, text, size, weight)
  let baseline = layout.baseline().to_double() / 1024.0
  cr.set_source_rgba(1.0, 1.0, 1.0, 1.0)
  cr.move_to(0.0, -baseline)
  @PangoCairo.show_layout(cr, layout)
  surf.flush()
  Some((surf, w, h, pad, pad + base_row))
}

///|
/// Scratch context for measuring runs in the Cairo replay.
let pango_replay_scratch : Ref[@Cairo.Context?] = { val: None, }

///|
/// Run masks of the Cairo replay by text, size, weight, scale and phase
/// (labels repeat every frame); dropped whole once it holds
/// `PANGO_REPLAY_CACHE_MAX` runs.
let pango_replay_cache : Map[String, (@Cairo.Surface, Int32, Int32)?] = Map([])

///|
const PANGO_REPLAY_CACHE_MAX : Int32 = 2048

///|
/// Draw `text` with its alphabetic baseline at (`x`, `y`) user units in
/// the current colour source of `cr`, as grayscale coverage from
/// `pango_run_surface` (the GPU renderer's glyph masks; GTK 4 draws its own
/// text grayscale too). `false` when the transform is not an axis-aligned
/// uniform scale, for the caller to draw a Pango layout instead.
fn pango_replay_run(
  cr : @Cairo.Context,
  family : String,
  text : String,
  x : Double,
  y : Double,
  font_size : Double,
  weight : Int32,
) -> Bool {
  let m = cr.get_matrix()
  let (xx, yx, xy, yy, x0, y0) = (m.xx, m.yx, m.xy, m.yy, m.x0, m.y0)
  if yx.abs() > 1.0e-9 ||
    xy.abs() > 1.0e-9 ||
    xx <= 0.0 ||
    (xx - yy).abs() > 1.0e-9 {
    return false
  }
  let scratch = match pango_replay_scratch.val {
    Some(c) => c
    None => {
      let c = @Cairo.Context::from_surface(
        @Cairo.Surface::create_image(@Cairo.Format::A8, 4, 4),
      )
      pango_replay_scratch.val = Some(c)
      c
    }
  }
  // Quarter-pixel pen phases, as Cairo positions glyphs and as the GPU
  // renderer places its run masks.
  let (col, phase) = @UiCanvas.CanvasGlyphGrid::quarter_pixel().snap(
    xx * x + x0,
  )
  let dy = yy * y + y0
  let key = "\{family}|\{font_size}|\{weight}|\{xx}|\{phase}|\{text}"
  let cached = match pango_replay_cache.get(key) {
    Some(c) => c
    None => {
      if pango_replay_cache.length() >= PANGO_REPLAY_CACHE_MAX {
        pango_replay_cache.clear()
      }
      let c = pango_run_surface(
        scratch, family, text, font_size, weight, xx, phase,
      ).map(fn(r) { (r.0, r.3, r.4) })
      pango_replay_cache[key] = c
      c
    }
  }
  match cached {
    Some((surf, pad, top)) => {
      cr.save()
      cr.identity_matrix()
      cr.mask_surface(
        surf,
        x=col - pad.to_double(),
        y=dy.round() - top.to_double(),
      )
      cr.restore()
    }
    None => ()
  }
  true
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for PangoCanvasText with fn rasterize_glyph(
  self,
  id,
  font_size,
  weight,
  px_per_dip,
  subpixel_x,
) {
  guard self.runs.get(id) is Some(text) else { return None }
  let s = if px_per_dip > 0.0 { px_per_dip } else { 1.0 }
  guard pango_run_surface(
      self.scratch,
      self.family,
      text,
      font_size,
      weight,
      s,
      subpixel_x,
    )
    is Some((surf, w, h, pad, top)) else {
    return None
  }
  let data = surf.data_bytes()
  let stride = surf.stride()
  let coverage = Bytes::makei(w * h, fn(i) {
    let off = i / w * stride + i % w
    if off < data.length() {
      data[off]
    } else {
      b'\x00'
    }
  })
  Some({ width: w, height: h, left: -pad, top, coverage, })
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for PangoCanvasText with fn text_backend_name(
  _self,
) {
  "Pango"
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for PangoCanvasText with fn begin_text_frame(
  self,
) {
  self.runs.begin_frame()
}

///|
/// Interned runs (for tests and diagnostics).
pub fn PangoCanvasText::run_count(self : PangoCanvasText) -> Int32 {
  self.runs.length()
}
