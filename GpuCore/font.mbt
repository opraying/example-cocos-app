///|
/// Backend-neutral font atlas rasterization: shared by the native
/// CoreText-backed `CocosGpu.system_font` and the browser
/// `GpuBrowser.system_font` (DOM Canvas rasterizer). Glyph coverage
/// comes from any `CanvasTextRasterizer`; packing + `FontFace`
/// construction (`make_font_face`) are platform-independent.

///|
/// System-font rasterization for `CocosGpu`, reusing
/// `opraying/ui-host/HostAppleCg`'s `CoreTextCanvasText` rasterizer
/// (the same CoreText stack the UI host's canvas renderer uses) instead
/// of upstream's hand-written ObjC `cc_system_font` C code.
///
/// The `family` argument is accepted for API compatibility with
/// upstream's `system_font` but currently ignored — the shared
/// rasterizer selects Helvetica Neue (+ fallback) by weight internally.
/// Cell metrics are mapped to cocos `Glyph` conventions:
/// `offset.x = left`, `offset.y = ascent - top` (ascent/descent derived
/// from the rasterized glyph boxes of the requested charset).

///|
priv struct AtlasCell {
  ch : Char
  x : Int32
  y : Int32
  w : Int32
  h : Int32
  left : Double
  top : Double
  advance : Double
  coverage : Bytes
}

///|
priv struct Atlas {
  pixels : Bytes
  page_w : Int32
  page_h : Int32
  line_height : Double
  base : Double
  cells : Array[AtlasCell]
}

///|
fn render_atlas(
  rasterizer : &@UiCanvas.CanvasTextRasterizer,
  chars : Array[Char],
  size : Double,
  weight : Int32,
  res : Double,
) -> Atlas {
  let pad = 3
  let max_w = 2048
  let cells : Array[AtlasCell] = []
  let mut ascent = 0.0
  let mut descent = 0.0
  let mut x = pad
  let mut y = pad
  let mut row_h = 0
  let mut page_w = 0
  for ch in chars {
    let s = ch.to_string()
    // Shaping "ch " yields the glyph plus the space's pen position on
    // per-glyph backends (CoreText, DirectWrite). Run backends (Canvas 2D,
    // Pango, Android) return the whole string as one glyph, so their
    // advance comes from `measure_text`; without either, half an em.
    let shaped = rasterizer.shape_text(s + " ", size, weight)
    let advance_dip = match rasterizer.measure_text(s, size, weight) {
      Some(adv) => adv
      None =>
        match shaped {
          [first, second, ..] => second.x - first.x
          _ => size * 0.5
        }
    }
    let advance = advance_dip * res
    let mask = match shaped {
      [first, ..] =>
        rasterizer.rasterize_glyph(first.id, size, weight, res, 0.0)
      [] => None
    }
    let (w, h, left, top, coverage) = match mask {
      Some(m) => {
        ascent = ascent.max(m.top.to_double())
        let bottom = (m.top - m.height).to_double()
        descent = descent.max(-bottom)
        (m.width, m.height, m.left.to_double(), m.top.to_double(), m.coverage)
      }
      None => (0, 0, 0.0, 0.0, Bytes::make(0, b'\x00'))
    }
    if x + w + pad > max_w {
      x = pad
      y += row_h + pad
      row_h = 0
    }
    cells.push({ ch, x, y, w, h, left, top, advance, coverage, })
    x += w + pad
    if h > row_h {
      row_h = h
    }
    if x > page_w {
      page_w = x
    }
  }
  let page_h = y + row_h + pad
  let pw = page_w.max(1)
  let ph = page_h.max(1)
  let buf : FixedArray[Byte] = FixedArray::make(pw * ph * 4, b'\x00')
  for cell in cells {
    for row in 0..<cell.h {
      for col in 0..<cell.w {
        let a = cell.coverage[row * cell.w + col]
        let i = ((cell.y + row) * pw + (cell.x + col)) * 4
        buf[i] = b'\xff'
        buf[i + 1] = b'\xff'
        buf[i + 2] = b'\xff'
        buf[i + 3] = a
      }
    }
  }
  let pixels = Bytes::makei(pw * ph * 4, i => buf[i])
  {
    pixels,
    page_w: pw,
    page_h: ph,
    line_height: ascent + descent.max(0.0),
    base: ascent,
    cells,
  }
}

///|
/// Printable-ASCII charset (32–126), mirroring upstream `@app.ascii`,
/// plus the common typographic separators UI copy uses (`·` `•` `–` `—`
/// `…` `×` `°`): a label glyph missing from the atlas renders as `?`.
pub let ascii_chars : String = {
  let b = StringBuilder()
  for c in 32..<127 {
    b.write_char(c.unsafe_to_char())
  }
  b.write_string("\u{B7}\u{2022}\u{2013}\u{2014}\u{2026}\u{D7}\u{B0}")
  b.to_string()
}

///|
/// Backend-neutral `system_font`: rasterize `chars` with any
/// `CanvasTextRasterizer` (CoreText on Apple platforms, DOM Canvas in
/// the browser) into an atlas created via `create_texture`.
pub fn make_font_face(
  rasterizer : &@UiCanvas.CanvasTextRasterizer,
  create_texture : (Int32, Int32, Bytes) -> @arena.Handle[@render.Texture],
  family~ : String = "system-ui, sans-serif",
  size~ : Double = 16.0,
  weight~ : String = "normal",
  resolution~ : Double = 3.0,
  chars~ : String = ascii_chars,
) -> @text.FontFace {
  ignore(family) // rasterizer selects the family (see file header)
  let bold = match weight {
    "bold" | "bolder" => true
    w => (@string.parse_int(w) catch { _ => 400 }) >= 600
  }
  let weight_i = if bold { 700 } else { 400 }
  let char_list : Array[Char] = chars.iter().collect()
  let mut res = if resolution.is_nan() || resolution < 1.0 {
    1.0
  } else {
    resolution
  }
  let mut atlas = render_atlas(rasterizer, char_list, size, weight_i, res)
  while atlas.page_h > 4096 && res > 1.0 {
    res = if res / 2.0 < 1.0 { 1.0 } else { res / 2.0 }
    atlas = render_atlas(rasterizer, char_list, size, weight_i, res)
  }
  if atlas.page_h > 4096 {
    println("system_font: atlas too large; text won't show")
    let tex = create_texture(1, 1, b"\xff\xff\xff\xff")
    let font = @text.Font::new(
      line_height=size,
      base=size * 0.8,
      page_size=@math.Size(1, 1),
    )
    return @text.FontFace::new(font, [tex], scale=1.0 / res)
  }
  let tex = create_texture(atlas.page_w, atlas.page_h, atlas.pixels)
  let font = @text.Font::new(
    line_height=atlas.line_height,
    base=atlas.base,
    page_size=@math.Size(atlas.page_w.to_double(), atlas.page_h.to_double()),
  )
  for cell in atlas.cells {
    font.add_glyph(cell.ch, {
      rect: @math.Rect(
        cell.x.to_double(),
        cell.y.to_double(),
        cell.w.to_double(),
        cell.h.to_double(),
      ),
      offset: @math.Vec2(cell.left, atlas.base - cell.top),
      advance: cell.advance,
      page: 0,
    })
  }
  @text.FontFace::new(font, [tex], scale=1.0 / res)
}
