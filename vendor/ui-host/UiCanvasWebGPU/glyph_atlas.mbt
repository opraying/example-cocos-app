///|
/// Subpixel phases per device pixel in atlas keys (divisible by 2 ... 6
/// and 8, the grids `CanvasGlyphGrid` backends use).
pub const GLYPH_PHASES : Int32 = 240

///|
/// CPU side of the R8 glyph atlas: a shelf packer over a byte shadow of the
/// texture plus the dirty rectangle the renderer uploads once per frame.

///|
#derive(Eq, Hash)
priv struct GlyphKey {
  id : UInt32
  size_q : Int32 // font size in device px * 64
  weight : Int32
  phase : Int32 // subpixel x in 1 / GLYPH_PHASES px
}

///|
/// Where one rasterized glyph lives in the atlas.
#derive(Eq, Debug)
pub(all) struct GlyphSlot {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
  left : Int32
  top : Int32
}

///|
pub struct GlyphAtlas {
  /// Edge in texels (grows with `grow`)
  mut size : Int32
  priv mut pixels : FixedArray[Byte]
  priv slots : Map[GlyphKey, GlyphSlot?]
  priv mut shelf_x : Int32
  priv mut shelf_y : Int32
  priv mut shelf_h : Int32
  priv mut dirty_x0 : Int32
  priv mut dirty_y0 : Int32
  priv mut dirty_x1 : Int32
  priv mut dirty_y1 : Int32
  /// Bumped on every `reset`
  mut generation : Int32
  /// `begin_text_frame` generation the glyph ids belong to
  priv mut text_gen : Int32
  /// Set when an insert did not fit since the last `reset`
  mut overflowed : Bool
  /// Glyphs rasterized since creation (host calls)
  mut rasterized : Int32
}

///|
pub fn GlyphAtlas::new(size~ : Int32 = 2048) -> GlyphAtlas {
  let s = size.clamp(min=64, max=8192)
  {
    size: s,
    pixels: FixedArray::make(s * s, b'\x00'),
    slots: Map([]),
    shelf_x: 1,
    shelf_y: 1,
    shelf_h: 0,
    dirty_x0: s,
    dirty_y0: s,
    dirty_x1: 0,
    dirty_y1: 0,
    generation: 0,
    text_gen: 0,
    overflowed: false,
    rasterized: 0,
  }
}

///|
/// Double the edge (at most `max_size`), keeping every glyph where it is;
/// `false` when already at `max_size`. The whole atlas is dirty after a
/// grow (the texture is recreated), and `overflowed` is cleared.
pub fn GlyphAtlas::grow(self : GlyphAtlas, max_size~ : Int32 = 8192) -> Bool {
  let next = (self.size * 2).min(max_size.clamp(min=64, max=8192))
  if next <= self.size {
    return false
  }
  let old = self.pixels
  let os = self.size
  let px : FixedArray[Byte] = FixedArray::make(next * next, b'\x00')
  for row in 0..<os {
    old.blit_to(px, len=os, src_offset=row * os, dst_offset=row * next)
  }
  self.pixels = px
  self.size = next
  self.dirty_x0 = 0
  self.dirty_y0 = 0
  self.dirty_x1 = next
  self.dirty_y1 = next
  self.overflowed = false
  true
}

///|
/// Forget every glyph (the next frame re-rasterizes what it draws).
pub fn GlyphAtlas::reset(self : GlyphAtlas) -> Unit {
  self.slots.clear()
  self.pixels.fill(b'\x00')
  self.shelf_x = 1
  self.shelf_y = 1
  self.shelf_h = 0
  self.dirty_x0 = 0
  self.dirty_y0 = 0
  self.dirty_x1 = self.size
  self.dirty_y1 = self.size
  self.generation += 1
  self.overflowed = false
}

///|
pub fn GlyphAtlas::glyph_count(self : GlyphAtlas) -> Int32 {
  self.slots.length()
}

///|
fn GlyphAtlas::alloc(
  self : GlyphAtlas,
  w : Int32,
  h : Int32,
) -> (Int32, Int32)? {
  let pad = 1
  if w + 2 * pad > self.size || h + 2 * pad > self.size {
    return None
  }
  if self.shelf_x + w + pad > self.size {
    self.shelf_y = self.shelf_y + self.shelf_h + pad
    self.shelf_x = 1
    self.shelf_h = 0
  }
  if self.shelf_y + h + pad > self.size {
    return None
  }
  let x = self.shelf_x
  let y = self.shelf_y
  self.shelf_x = x + w + pad
  if h > self.shelf_h {
    self.shelf_h = h
  }
  Some((x, y))
}

///|
/// The slot of glyph `id` at `font_size` DIPs x `px_per_dip` and subpixel
/// offset `phase` / `GLYPH_PHASES` px, rasterizing it through `text` on
/// first use. `None` for empty glyphs (spaces) or when
/// the atlas is full (`overflowed` is then set).
pub fn[T : @UiCanvas.CanvasTextRasterizer] GlyphAtlas::lookup(
  self : GlyphAtlas,
  text : T,
  id : UInt32,
  font_size : Double,
  weight : Int32,
  px_per_dip : Double,
  phase : Int32,
) -> GlyphSlot? {
  let key : GlyphKey = {
    id,
    size_q: (font_size * px_per_dip * 64.0).round().to_int(),
    weight,
    phase,
  }
  match self.slots.get(key) {
    Some(slot) => return slot
    None => ()
  }
  let mask = text.rasterize_glyph(
    id,
    font_size,
    weight,
    px_per_dip,
    phase.to_double() / GLYPH_PHASES.to_double(),
  )
  self.rasterized += 1
  guard mask is Some(m) &&
    m.width > 0 &&
    m.height > 0 &&
    m.coverage.length() >= m.width * m.height else {
    self.slots[key] = None
    return None
  }
  guard self.alloc(m.width, m.height) is Some((x, y)) else {
    self.overflowed = true
    return None
  }
  for row in 0..<m.height {
    let dst = (y + row) * self.size + x
    let src = row * m.width
    for col in 0..<m.width {
      self.pixels[dst + col] = m.coverage[src + col]
    }
  }
  if x < self.dirty_x0 {
    self.dirty_x0 = x
  }
  if y < self.dirty_y0 {
    self.dirty_y0 = y
  }
  if x + m.width > self.dirty_x1 {
    self.dirty_x1 = x + m.width
  }
  if y + m.height > self.dirty_y1 {
    self.dirty_y1 = y + m.height
  }
  let slot : GlyphSlot = {
    x,
    y,
    width: m.width,
    height: m.height,
    left: m.left,
    top: m.top,
  }
  self.slots[key] = Some(slot)
  Some(slot)
}

///|
/// The rows changed since the last call as `(y0, height, bytes)` covering
/// full atlas-width rows (so the upload is one contiguous `write_texture`),
/// then marks the atlas clean. `None` when nothing changed.
pub fn GlyphAtlas::take_dirty_rows(self : GlyphAtlas) -> (Int32, Int32, Bytes)? {
  if self.dirty_x1 <= self.dirty_x0 || self.dirty_y1 <= self.dirty_y0 {
    return None
  }
  let y0 = self.dirty_y0
  let h = self.dirty_y1 - self.dirty_y0
  let start = y0 * self.size
  let pixels = self.pixels
  let bytes = Bytes::makei(h * self.size, fn(i) { pixels[start + i] })
  self.dirty_x0 = self.size
  self.dirty_y0 = self.size
  self.dirty_x1 = 0
  self.dirty_y1 = 0
  Some((y0, h, bytes))
}

///|
/// Coverage byte at atlas texel `(x, y)` (tests).
pub fn GlyphAtlas::texel(self : GlyphAtlas, x : Int32, y : Int32) -> Int32 {
  self.pixels[y * self.size + x].to_int()
}
