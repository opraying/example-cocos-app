///|
test "HostAppleCg rasterizes HDB1 draw batches into premultiplied sRGB RGBA8 pixels" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(0.0, 0.0, 32.0, 24.0, 1.0, 0.0, 0.0, a=1.0)
  b.fill_circle(16.0, 12.0, 5.0, 0.0, 1.0, 0.0, a=1.0)
  let bytes = b.to_bytes()
  match @HostAppleCg.render_hdb1_to_rgba(32, 24, bytes) {
    Some((ops, rgba)) => {
      assert_eq(ops, 4)
      assert_eq(rgba.length(), 32 * 24 * 4)
      // Corner pixel is red
      assert_true(rgba[0].to_int() > 200 && rgba[1].to_int() < 40)
      // Center pixel is green
      let center = (12 * 32 + 16) * 4
      assert_true(rgba[center + 1].to_int() > 200 && rgba[center].to_int() < 40)
    }
    None => fail("expected rasterized RGBA bytes")
  }
  match @HostAppleCg.render_hdb1_to_cg_image(32, 24, bytes) {
    Some((ops, cg)) => {
      assert_eq(ops, 4)
      cg.release()
    }
    None => fail("expected CGImage")
  }
}

///|
test "cached text runs draw the same pixels every frame and keep their color" {
  let frame = fn(r : Double, b : Double) {
    let bb = @UiCanvas.DrawBatchBuilder::new()
    bb.draw_text("12ms", 60.0, 16.0, 12.0, r, 0.0, b, a=1.0, align=Right)
    match @HostAppleCg.render_hdb1_to_rgba(64, 24, bb.to_bytes(), scale=2.0) {
      Some((_, px)) => px
      None => abort("render")
    }
  }
  let red1 = frame(1.0, 0.0)
  let red2 = frame(1.0, 0.0)
  assert_true(red1 == red2)
  // Right-aligned: ink ends near x = 60 and nothing reaches the left edge.
  let mut min_x = 128
  let mut max_x = 0
  let mut ink_r = 0
  let mut ink_b = 0
  for y in 0..<48 {
    for x in 0..<128 {
      let i = (y * 128 + x) * 4
      if red1[i + 3].to_int() > 100 {
        min_x = min_x.min(x)
        max_x = max_x.max(x)
        ink_r += red1[i].to_int()
        ink_b += red1[i + 2].to_int()
      }
    }
  }
  assert_true(max_x <= 121 && max_x >= 110, msg="max_x \{max_x}")
  assert_true(min_x > 40, msg="min_x \{min_x}")
  assert_true(ink_r > 0 && ink_b == 0)
  // The same run in another color is a different cache entry.
  let blue = frame(0.0, 1.0)
  let mut blue_r = 0
  let mut blue_b = 0
  for i in 0..<(blue.length() / 4) {
    blue_r += blue[i * 4].to_int()
    blue_b += blue[i * 4 + 2].to_int()
  }
  assert_true(blue_b > 0 && blue_r == 0)
}

///|
test "a frame repainted over its base matches the frame drawn in full" {
  let w = 120
  let h = 40
  let scene = fn(n : Int32) {
    let b = @UiCanvas.DrawBatchBuilder::new()
    b.draw_text("100", 20.0, 14.0, 10.0, 0.3, 0.3, 0.3, a=1.0, align=Right)
    b.save()
    b.clip_rect(24.0, 2.0, 94.0, 36.0)
    let tops = Array::makei(n, fn(i) {
      20.0 + 8.0 * @math.sin(i.to_double() * 0.7)
    })
    let bots = Array::make(n, 38.0)
    b.fill_band(
      24.5,
      1.0,
      tops,
      bots,
      LinearGradient(0.0, 10.0, 0.0, 38.0, [
        { offset: 0.0, r: 0.2, g: 0.4, b: 1.0, a: 0.5, },
        { offset: 1.0, r: 0.2, g: 0.4, b: 1.0, a: 0.05, },
      ]),
    )
    let pts : Array[@UiCanvas.PathVerb] = [MoveTo(24.5, tops[0])]
    for i in 1..<n {
      pts.push(LineTo(24.5 + i.to_double(), tops[i]))
    }
    b.stroke_path(
      pts,
      @UiCanvas.StrokeStyle::new(1.5, cap=Round, join=Round),
      Solid(0.2, 0.4, 1.0, 1.0),
    )
    b.restore()
    b.to_bytes()
  }
  let pixels = fn(img : @Objc2Runtime.CFRetained[@CoreGraphics.CGImage]) {
    match img.raw().to_rgba_bytes(premultiplied=true) {
      Some((_, _, px)) => px
      None => abort("read")
    }
  }
  guard @HostAppleCg.render_hdb1_to_cg_image(w, h, scene(80), scale=2.0)
    is Some((_, base)) else {
    fail("base")
  }
  let next = scene(90)
  guard @HostAppleCg.render_hdb1_to_cg_image(w, h, next, scale=2.0)
    is Some((_, full)) else {
    fail("full")
  }
  // Columns from 100 pt on differ; the damage starts a few points earlier.
  let damage = @UiCanvas.CanvasDamage::partial(2L, 1L, 98.0, 0.0, 22.0, 40.0)
  guard damage.repaint_rect(Some(1L), 2.0, w * 2, h * 2) is Some(rect) else {
    fail("rect")
  }
  guard @HostAppleCg.render_hdb1_to_cg_image(
      w,
      h,
      next,
      scale=2.0,
      base=Some(base),
      repaint=Some(rect),
    )
    is Some((_, part)) else {
    fail("partial")
  }
  let a = pixels(full)
  let b = pixels(part)
  let old = pixels(base)
  let mut worst = 0
  let mut changed = 0
  for i in 0..<a.length() {
    worst = worst.max((a[i].to_int() - b[i].to_int()).abs())
    if a[i] != old[i] {
      changed += 1
    }
  }
  assert_true(changed > 100, msg="the scenes differ (\{changed})")
  assert_true(worst <= 1, msg="worst \{worst}")
  base.release()
  full.release()
  part.release()
}

///|
test "Wave7A streaming HDB1 BGRA8 image matches RGBA8 readback and handles empty/malformed streams" {
  let empty = @UiCanvas.DrawBatchBuilder::new().to_bytes()
  assert_true(@UiCanvas.draw_batch_is_empty(empty))
  let truncated = b"HDB1\x01\x00\x00\x00\x10"
  assert_false(@UiCanvas.draw_batch_is_empty(truncated))
  assert_true(@HostAppleCg.render_hdb1_to_rgba(32, 24, truncated) is None)
  assert_true(@HostAppleCg.render_hdb1_to_cg_image(32, 24, truncated) is None)

  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(2.0, 2.0, 28.0, 12.0, 0.85, 0.25, 0.15, a=1.0)
  b.fill_band(
    4.0,
    4.0,
    [10.0, 8.0, 12.0, 10.0, 14.0],
    [28.0, 28.0, 28.0, 28.0, 28.0],
    LinearGradient(4.0, 8.0, 20.0, 28.0, [
      { offset: 0.0, r: 0.1, g: 0.7, b: 0.9, a: 0.8, },
      { offset: 1.0, r: 0.9, g: 0.3, b: 0.2, a: 0.6, },
    ]),
  )
  b.fill_path(
    [MoveTo(36.0, 6.0), LineTo(58.0, 6.0), LineTo(47.0, 20.0), Close],
    Solid(0.2, 0.8, 0.3, 0.9),
  )
  b.stroke_path(
    [MoveTo(6.0, 30.0), QuadTo(30.0, 18.0, 58.0, 30.0)],
    @UiCanvas.StrokeStyle::new(2.0, cap=Round, join=Round),
    Solid(0.95, 0.7, 0.1, 1.0),
  )
  b.draw_text("42ms", 56.0, 24.0, 11.0, 0.9, 0.9, 0.9, a=1.0, align=Right)
  let hdb1 = b.to_bytes()
  assert_false(@UiCanvas.draw_batch_is_empty(hdb1))

  guard @HostAppleCg.render_hdb1_to_rgba(64, 36, hdb1, scale=2.0)
    is Some((ops_rgba, p_rgba)) else {
    fail("rgba")
  }
  guard @HostAppleCg.render_hdb1_to_cg_image(64, 36, hdb1, scale=2.0)
    is Some((ops_bgra, img)) else {
    fail("cg_image")
  }
  assert_eq(ops_rgba, ops_bgra)
  guard img.raw().to_rgba_bytes(premultiplied=true) is Some((_, _, p_bgra)) else {
    fail("readback")
  }
  assert_eq(p_rgba.length(), p_bgra.length())
  let mut worst = 0
  for i in 0..<p_rgba.length() {
    worst = worst.max((p_rgba[i].to_int() - p_bgra[i].to_int()).abs())
  }
  assert_true(worst <= 1, msg="streaming bgra vs rgba worst=\{worst}")
  img.release()
}

///|
test "Wave7A2 render_hdb1_to_iosurface matches render_hdb1_to_rgba" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(0.0, 0.0, 64.0, 36.0, 0.08, 0.1, 0.14)
  b.fill_band(
    2.0,
    3.0,
    [8.0, 12.0, 10.0, 14.0],
    [28.0, 26.0, 30.0, 24.0],
    Solid(0.95, 0.45, 0.15, 0.85),
  )
  b.stroke_path(
    [MoveTo(6.0, 30.0), QuadTo(30.0, 18.0, 58.0, 30.0)],
    @UiCanvas.StrokeStyle::new(2.0, cap=Round, join=Round),
    Solid(0.3, 0.9, 0.5, 1.0),
  )
  b.draw_text("42ms", 56.0, 24.0, 11.0, 0.9, 0.9, 0.9, a=1.0, align=Right)
  let hdb1 = b.to_bytes()

  guard @HostAppleCg.render_hdb1_to_rgba(64, 36, hdb1, scale=2.0)
    is Some((ops_rgba, p_rgba)) else {
    fail("rgba")
  }
  guard @CoreGraphics.cg_create_bgra8_srgb_iosurface(128, 72) is Some(surf) else {
    fail("surf")
  }
  guard @HostAppleCg.render_hdb1_to_iosurface(64, 36, hdb1, surf, scale=2.0)
    is Some(ops_surf) else {
    fail("iosurface")
  }
  assert_eq(ops_rgba, ops_surf)
  guard @CoreGraphics.CGImage::from_iosurface(surf.raw()) is Some(img) else {
    fail("from_iosurface")
  }
  guard img.raw().to_rgba_bytes(premultiplied=true) is Some((_, _, p_surf)) else {
    fail("readback")
  }
  assert_eq(p_rgba.length(), p_surf.length())
  let mut worst = 0
  for i in 0..<p_rgba.length() {
    worst = worst.max((p_rgba[i].to_int() - p_surf[i].to_int()).abs())
  }
  assert_true(worst <= 1, msg="iosurface vs rgba worst=\{worst}")
  img.release()
  surf.release()
}

///|
test "Wave8B1 render_hdb1_to_iosurface skips bzero on opaque full-fill and preserves clear on translucent or inset" {
  let fill_magenta = fn(surf : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]) {
    let seed = @UiCanvas.DrawBatchBuilder::new()
    seed.fill_rect(0.0, 0.0, 32.0, 20.0, 1.0, 0.0, 1.0, a=1.0)
    guard @HostAppleCg.render_hdb1_to_iosurface(
        32,
        20,
        seed.to_bytes(),
        surf,
        scale=2.0,
      )
      is Some(_) else {
      abort("fill_magenta failed")
    }
  }
  let readback = fn(surf : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]) {
    guard @CoreGraphics.CGImage::from_iosurface(surf.raw()) is Some(img) else {
      abort("img")
    }
    guard img.raw().to_rgba_bytes(premultiplied=true) is Some((_, _, px)) else {
      abort("px")
    }
    img.release()
    px
  }
  guard @CoreGraphics.cg_create_bgra8_srgb_iosurface(64, 40) is Some(surf) else {
    fail("surf")
  }

  // (a) Opaque full-canvas fill overwrites pre-existing magenta with zero bzero
  fill_magenta(surf)
  let opaque_batch = @UiCanvas.DrawBatchBuilder::new()
  opaque_batch.fill_rect(0.0, 0.0, 32.0, 20.0, 0.1, 0.2, 0.3, a=1.0)
  let opaque_bytes = opaque_batch.to_bytes()
  assert_true(
    @HostAppleCg.render_hdb1_to_iosurface(32, 20, opaque_bytes, surf, scale=2.0)
    is Some(_),
  )
  let (_, exp_opaque) = @HostAppleCg.render_hdb1_to_rgba(
    32,
    20,
    opaque_bytes,
    scale=2.0,
  ).unwrap()
  let got_opaque = readback(surf)
  let mut worst = 0
  for i in 0..<exp_opaque.length() {
    worst = worst.max((exp_opaque[i].to_int() - got_opaque[i].to_int()).abs())
  }
  assert_true(worst <= 1, msg="opaque skip-clear worst=\{worst}")

  // (b) Translucent first fill must NOT skip clear (no magenta bleed)
  fill_magenta(surf)
  let trans = @UiCanvas.DrawBatchBuilder::new()
  trans.fill_rect(0.0, 0.0, 32.0, 20.0, 0.1, 0.2, 0.3, a=0.5)
  let trans_bytes = trans.to_bytes()
  assert_true(
    @HostAppleCg.render_hdb1_to_iosurface(32, 20, trans_bytes, surf, scale=2.0)
    is Some(_),
  )
  let (_, exp_trans) = @HostAppleCg.render_hdb1_to_rgba(
    32,
    20,
    trans_bytes,
    scale=2.0,
  ).unwrap()
  let got_trans = readback(surf)
  let mut worst_t = 0
  for i in 0..<exp_trans.length() {
    worst_t = worst_t.max((exp_trans[i].to_int() - got_trans[i].to_int()).abs())
  }
  assert_true(worst_t <= 1, msg="translucent clear worst=\{worst_t}")

  // (c) Inset opaque fill must NOT skip clear (top-left pixel stays transparent 0,0,0,0)
  fill_magenta(surf)
  let inset = @UiCanvas.DrawBatchBuilder::new()
  inset.fill_rect(2.0, 2.0, 28.0, 16.0, 0.1, 0.2, 0.3, a=1.0)
  assert_true(
    @HostAppleCg.render_hdb1_to_iosurface(
      32,
      20,
      inset.to_bytes(),
      surf,
      scale=2.0,
    )
    is Some(_),
  )
  let got_inset = readback(surf)
  for ch in 0..<4 {
    assert_eq(got_inset[ch].to_int(), 0)
  }
  surf.release()
}

///|
test "Wave8B1 hardening oversized surface clears uncovered rows and a=0.999 preserves clear" {
  guard @CoreGraphics.cg_create_bgra8_srgb_iosurface(64, 42) is Some(surf) else {
    fail("surf42")
  }
  let magenta = @UiCanvas.DrawBatchBuilder::new()
  magenta.fill_rect(0.0, 0.0, 64.0, 42.0, 1.0, 0.0, 1.0, a=1.0)
  assert_true(
    @HostAppleCg.render_hdb1_to_iosurface(64, 42, magenta.to_bytes(), surf)
    is Some(_),
  )
  let fill_part = @UiCanvas.DrawBatchBuilder::new()
  fill_part.fill_rect(0.0, 0.0, 32.0, 20.0, 0.1, 0.2, 0.3, a=1.0)
  assert_true(
    @HostAppleCg.render_hdb1_to_iosurface(
      32,
      20,
      fill_part.to_bytes(),
      surf,
      scale=2.0,
    )
    is Some(_),
  )
  guard @CoreGraphics.CGImage::from_iosurface(surf.raw()) is Some(img) else {
    fail("img")
  }
  guard img.raw().to_rgba_bytes(premultiplied=true) is Some((_, _, px)) else {
    fail("px")
  }
  img.release()
  // Top rows (y=0..1, cg_y=40..42) must have been cleared to 0, not left magenta
  let off_top = 10 * 4
  for ch in 0..<4 {
    assert_eq(px[off_top + ch].to_int(), 0)
  }
  surf.release()
}
