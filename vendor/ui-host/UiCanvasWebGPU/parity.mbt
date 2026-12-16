///|
/// Reference scenes and a pixel-diff metric for comparing GPU canvas
/// renderers against a reference rasterizer (CoreGraphics on Apple).

///|
/// Pixel difference of two premultiplied RGBA8 images of equal size.
#derive(Eq, Debug)
pub(all) struct RgbaDiff {
  pixels : Int32
  /// Mean absolute channel difference (0..255) over all channels
  mean_abs : Double
  /// Largest channel difference
  max_abs : Int32
  /// Share of pixels whose largest channel difference exceeds 32
  over_32 : Double
  /// Share of pixels whose largest channel difference exceeds 8
  over_8 : Double
  /// PSNR in dB over all channels (`100.0` for identical images)
  psnr : Double
}

///|
pub fn rgba_diff(a : Bytes, b : Bytes) -> RgbaDiff {
  let n = a.length().min(b.length()) / 4
  if n == 0 {
    return {
      pixels: 0,
      mean_abs: 0.0,
      max_abs: 0,
      over_32: 0.0,
      over_8: 0.0,
      psnr: 100.0,
    }
  }
  let mut sum = 0L
  let mut sq = 0.0
  let mut mx = 0
  let mut c32 = 0
  let mut c8 = 0
  for i in 0..<n {
    let mut pm = 0
    for c in 0..<4 {
      let d = (a[i * 4 + c].to_int() - b[i * 4 + c].to_int()).abs()
      sum += d.to_int64()
      sq += (d * d).to_double()
      if d > pm {
        pm = d
      }
    }
    if pm > mx {
      mx = pm
    }
    if pm > 32 {
      c32 += 1
    }
    if pm > 8 {
      c8 += 1
    }
  }
  let mse = sq / (n * 4).to_double()
  let psnr = if mse <= 0.0 {
    100.0
  } else {
    10.0 * @math.log10(255.0 * 255.0 / mse)
  }
  {
    pixels: n,
    mean_abs: sum.to_double() / (n * 4).to_double(),
    max_abs: mx,
    over_32: c32.to_double() / n.to_double(),
    over_8: c8.to_double() / n.to_double(),
    psnr,
  }
}

///|
/// Representative batches `(name, width, height, hdb1)` covering every
/// `DrawBatchCmd`: shapes, strokes, lines at many angles, arcs, transforms,
/// nested / rotated / rounded clips, alpha, `ClearRect`, text and bitmaps.
pub fn canvas_parity_scenes() -> Array[(String, Int32, Int32, Bytes)] {
  let out = []
  // 1. Shapes and strokes.
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(0.0, 0.0, 320.0, 200.0, 0.08, 0.09, 0.12)
  b.fill_rect(10.0, 10.0, 60.0, 40.0, 0.9, 0.3, 0.2)
  b.fill_rect(80.25, 10.5, 60.5, 40.25, 0.2, 0.7, 0.3, a=0.8)
  b.stroke_rect(150.5, 10.5, 60.0, 40.0, 1.0, 0.9, 0.9, 0.2)
  b.stroke_rect(220.0, 10.0, 80.0, 40.0, 3.0, 0.3, 0.6, 1.0)
  b.fill_round_rect(10.0, 60.0, 90.0, 50.0, 10.0, 10.0, 0.95, 0.75, 0.2)
  b.stroke_round_rect(110.0, 60.0, 90.0, 50.0, 12.0, 12.0, 2.0, 0.6, 0.4, 1.0)
  b.fill_circle(240.0, 85.0, 24.0, 0.4, 0.9, 0.8)
  b.stroke_circle(290.0, 85.0, 18.0, 1.5, 1.0, 0.5, 0.3)
  b.stroke_circle(240.0, 85.0, 6.0, 0.75, 0.1, 0.1, 0.1)
  for i in 0..<12 {
    let ang = i.to_double() * 3.141592653589793 / 12.0
    let cx = 60.0
    let cy = 155.0
    b.draw_line(
      cx,
      cy,
      cx + 38.0 * @math.cos(ang),
      cy + 38.0 * @math.sin(ang) * -1.0,
      0.5 + i.to_double() * 0.25,
      0.9,
      0.9,
      0.95,
    )
  }
  b.draw_arc(160.0, 155.0, 30.0, 0.0, 2.2, 3.0, 1.0, 0.6, 0.2, stroke=true)
  b.draw_arc(160.0, 155.0, 20.0, 3.5, 5.5, 1.5, 0.3, 0.8, 1.0, stroke=true)
  b.draw_arc(
    250.0,
    155.0,
    30.0,
    0.5,
    4.0,
    2.0,
    0.8,
    0.8,
    0.3,
    stroke=true,
    counterclockwise=true,
  )
  out.push(("shapes", 320, 200, b.to_bytes()))
  // 2. Transforms, alpha, clips, clear.
  let t = @UiCanvas.DrawBatchBuilder::new()
  t.fill_rect(0.0, 0.0, 320.0, 200.0, 0.95, 0.96, 0.98)
  t.save()
  t.translate(80.0, 100.0)
  t.rotate(0.35)
  t.fill_rect(-50.0, -30.0, 100.0, 60.0, 0.2, 0.4, 0.9)
  t.stroke_round_rect(-50.0, -30.0, 100.0, 60.0, 8.0, 8.0, 2.0, 0.1, 0.1, 0.3)
  t.restore()
  t.save()
  t.set_alpha(0.5)
  t.fill_circle(200.0, 70.0, 40.0, 1.0, 0.2, 0.2)
  t.fill_circle(230.0, 100.0, 40.0, 0.2, 0.8, 0.2)
  t.restore()
  t.save()
  t.clip_round_rect(160.0, 120.0, 140.0, 70.0, 16.0, 16.0)
  for i in 0..<14 {
    let x = 150.0 + i.to_double() * 11.0
    t.fill_rect(x, 110.0, 6.0, 90.0, 0.1, 0.5 + i.to_double() * 0.03, 0.6)
  }
  t.save()
  t.clip_rect(170.5, 130.5, 60.0, 50.0)
  t.fill_rect(150.0, 110.0, 160.0, 90.0, 0.9, 0.8, 0.1, a=0.6)
  t.restore()
  t.restore()
  t.save()
  t.translate(60.0, 160.0)
  t.rotate(-0.5)
  t.scale(1.5, 1.5)
  t.clip_round_rect(-20.0, -15.0, 40.0, 30.0, 6.0, 6.0)
  t.fill_rect(-40.0, -40.0, 80.0, 80.0, 0.6, 0.2, 0.7)
  t.restore()
  t.clear_rect(10.0, 10.0, 30.0, 20.0)
  out.push(("transforms-clips", 320, 200, t.to_bytes()))
  // 3. Text.
  let x = @UiCanvas.DrawBatchBuilder::new()
  x.fill_rect(0.0, 0.0, 320.0, 140.0, 0.07, 0.11, 0.18)
  x.fill_round_rect(10.0, 10.0, 244.0, 24.0, 6.0, 6.0, 0.12, 0.16, 0.24)
  x.draw_text(
    "WebGPU (Metal) · F123",
    33.0,
    25.5,
    10.0,
    0.88,
    0.95,
    1.0,
    a=0.98,
    font_weight=600,
  )
  x.draw_text("Hierarchy 3D — 2244 nodes", 12.0, 60.0, 14.0, 1.0, 1.0, 1.0)
  x.draw_text("small 9px label", 12.0, 80.0, 9.0, 0.8, 0.85, 0.9)
  x.draw_text(
    "Bold 18 × Ag",
    12.0,
    110.0,
    18.0,
    1.0,
    0.8,
    0.4,
    font_weight=700,
  )
  x.draw_text("16.70ms", 200.0, 110.0, 12.0, 0.5, 1.0, 0.6, a=0.7)
  out.push(("text", 320, 140, x.to_bytes()))
  // 4. Bitmap.
  let iw = 16
  let ih = 16
  let pix = Bytes::makei(iw * ih * 4, fn(i) {
    let p = i / 4
    let c = i % 4
    let px = p % iw
    let py = p / iw
    let v = match c {
      0 => px * 16
      1 => py * 16
      2 => 255 - px * 8
      _ => 255
    }
    v.clamp(min=0, max=255).to_byte()
  })
  let m = @UiCanvas.DrawBatchBuilder::new()
  m.fill_rect(0.0, 0.0, 200.0, 120.0, 0.2, 0.2, 0.2)
  ignore(m.draw_bitmap_rgba(10.0, 10.0, 64.0, 64.0, iw, ih, pix))
  ignore(m.draw_bitmap_rgba(90.0, 20.0, 96.0, 48.0, iw, ih, pix))
  out.push(("bitmap", 200, 120, m.to_bytes()))
  out
}
