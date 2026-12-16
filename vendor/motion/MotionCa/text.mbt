///|
fn font_weight(css : Double) -> Double {
  let table = [
    (100.0, -0.8),
    (200.0, -0.6),
    (300.0, -0.4),
    (400.0, 0.0),
    (500.0, 0.23),
    (600.0, 0.3),
    (700.0, 0.4),
    (800.0, 0.56),
    (900.0, 0.62),
  ]
  let mut best = table[3]
  for entry in table {
    if (entry.0 - css).abs() < (best.0 - css).abs() {
      best = entry
    }
  }
  best.1
}

///|
/// The font a text style draws with: the named family, else the system font
/// at the style's weight.
pub fn make_font(style : @MotionCore.TextStyle) -> @AppKit.NSFont {
  match
    (if style.font.is_empty() {
      None
    } else {
      @AppKit.NSFont::font_with_name_size(style.font, style.size)
    }) {
    Some(f) => f
    None =>
      @AppKit.NSFont::system_font_of_size_weight(
        style.size,
        font_weight(style.weight),
      )
  }
}

///|
/// Text measured by CoreText with the same font the stage draws with.
/// Results are cached per style and content.
pub struct CoreTextMeasure {
  priv cache : Map[String, @MotionCore.TextMetrics]
}

///|
pub fn CoreTextMeasure::new() -> CoreTextMeasure {
  { cache: Map([]), }
}

///|
pub fn CoreTextMeasure::measure(
  self : CoreTextMeasure,
  content : String,
  style : @MotionCore.TextStyle,
) -> @MotionCore.TextMetrics {
  let key = "\{style.font}|\{style.size}|\{style.weight}|\{content}"
  if self.cache.get(key) is Some(m) {
    return m
  }
  let font = @Objc2Runtime.bridge_to_cf(make_font(style))
  let m = font.with_raw(cf => {
    @CoreText.ct_measure_line(@CoreText.CTFont::from_cftype(cf), content)
  })
  let metrics : @MotionCore.TextMetrics = {
    width: m.width,
    ascent: m.ascent,
    descent: m.descent + m.leading,
  }
  self.cache[key] = metrics
  metrics
}

///|
pub impl @MotionCore.Measure for CoreTextMeasure with fn text(
  self,
  content,
  style,
) {
  self.measure(content, style)
}

///|
/// A line of text rendered once (white glyphs: alpha is coverage), shown
/// through a mask's `contents`. `pixels` backs the image's bitmap.
priv struct Glyphs {
  content : String
  image : @Foundation.NSObject
  pixels : Bytes
}

///|
/// Renders `content` as a `CATextLayer` with the same font draws it on
/// the stage, placed in `box` at `origin` (from `@MotionCore.text_origin`),
/// into a bitmap of `box` at `scale` pixels per point.
fn render_glyphs(
  content : String,
  style : @MotionCore.TextStyle,
  box : (Double, Double),
  origin : (Double, Double),
  scale : Double,
) -> Glyphs {
  let px = (x : Double) => {
    let n = (x * scale).ceil().to_int()
    if n < 1 {
      1
    } else {
      n
    }
  }
  let (w, h) = (px(box.0), px(box.1))
  let pixels = Bytes::make(w * h * 4, b'\x00')
  let text = @QuartzCore.CATextLayer::new()
  set_font(text, style)
  text.set_wrapped(false)
  set_alignment(text, Left)
  cg_color(1.0, 1.0, 1.0, 1.0).with_raw(c => text.set_foreground_color(Some(c)))
  text.as_calayer().set_contents_scale(scale)
  text
  .as_calayer()
  .set_bounds(@CoreFoundation.CGRect::new(0.0, 0.0, box.0, box.1))
  text.set_string(Some(ns(content).as_nsobject()))
  let space = @CoreGraphics.cg_color_space_create_device_rgb()
  let info : @Objc2Runtime.Bitflags[@CoreGraphics.CGBitmapInfo] = @Objc2Runtime.Bitflags::from_bits(
    @CoreGraphics.kCGImageAlphaPremultipliedLast.to_int64(),
  )
  let made = match space {
    Some(cs) =>
      cs.with_raw(cs => {
        @CoreGraphics.cg_bitmap_context_create(
          pixels,
          w.to_uint64(),
          h.to_uint64(),
          8UL,
          (w * 4).to_uint64(),
          Some(cs),
          info,
        )
      })
    None => None
  }
  guard made is Some(context) else { abort("glyph bitmap context") }
  let image = context.with_raw(ctx => {
    // Bitmap space is y-up; the layer's top-left goes `origin` into the
    // box from its top-left.
    @CoreGraphics.cg_context_scale_ctm(Some(ctx), scale, scale)
    @CoreGraphics.cg_context_translate_ctm(Some(ctx), origin.0, -origin.1)
    text.as_calayer().render_in_context(ctx)
    match @CoreGraphics.cg_bitmap_context_create_image(Some(ctx)) {
      Some(image) => image.with_raw(img => cf_object(img.as_cftype()))
      None => abort("glyph image")
    }
  })
  { content, image, pixels, }
}

///|
/// The image a glyph layer shows for `content` (rendered once per string
/// and box).
fn Stage::glyph_image(
  self : Stage,
  key : String,
  content : String,
) -> @Foundation.NSObject {
  let box = self.boxes.get(key).unwrap_or((0.0, 0.0))
  let id = "\{key}|\{box.0}|\{box.1}|\{content}"
  match self.glyphs.get(id) {
    Some(g) => g.image
    None => {
      guard self.styles.get(key) is Some(style) else { abort("glyph style") }
      let origin = @MotionCore.text_origin(self.measure, content, style, box)
      let g = render_glyphs(content, style, box, origin, self.scale)
      self.glyphs[id] = g
      g.image
    }
  }
}

///|
/// The string a glyph image was rendered from.
fn Stage::glyph_string(self : Stage, image : @Foundation.NSObject?) -> String? {
  guard image is Some(obj) else { return Some("") }
  for _, g in self.glyphs {
    // `pixels` stays alive with the image that draws from it.
    if g.pixels.length() > 0 && g.image.as_object() == obj.as_object() {
      return Some(g.content)
    }
  }
  None
}
