///|
test "winui3 c stubs and event dispatch registry are host-safe" {
  c_scb_set_color(0UL, b'\xFF', b'\x00', b'\x67', b'\xC0')
  c_tb_set_fw(0UL, (600 : UInt16))
  let mut fired = 0
  let cb_id = register_event_cb(fn() { fired += 1 })
  assert_eq(c_subscribe_event(0UL, 14, cb_id), 0L)
  dispatch_winui3_event(cb_id)
  assert_eq(fired, 1)
  event_callbacks.remove(cb_id)
}

///|
test "WinUI3Surface::define_view and host_ops custom_views signature type-checks" {
  let register_and_extract : (WinUI3Surface) -> @HostDriverCore.HostOps[Int32] = fn(
    surface,
  ) {
    surface.define_view(
      "gpu-canvas",
      @UiHostCore.HostCustomViewSpec::make(create=fn() { 42 }, measure_leaf=fn(
        _id,
        _aw,
        _ah,
      ) {
        (120.0, 80.0)
      }),
    )
    surface.host_ops()
  }
  ignore(register_and_extract)
}

///|
test "winui3 image: ImageFit -> Image.Stretch and symbol vs bitmap sources" {
  assert_eq(winui3_image_stretch(Contain), 2)
  assert_eq(winui3_image_stretch(Cover), 3)
  assert_eq(winui3_image_stretch(Fill), 1)
  assert_eq(winui3_image_stretch(Center), 0)
  let png = Bytes::from_array([b'\x89', b'P', b'N', b'G'])
  assert_eq(winui3_image_glyph(RawBytes(png), true), None)
  assert_eq(winui3_image_glyph(FilePath("C:/shot.png"), true), None)
  let (glyph, fallback) = @HostSegoeIcons.sf_symbol_to_segoe_pair("gearshape")
  assert_eq(winui3_image_glyph(Symbol("gearshape"), true), Some(glyph))
  assert_eq(winui3_image_glyph(Symbol("gearshape"), false), Some(fallback))
  // Studio workspace / panel symbols are mapped (no tofu on the tab bar).
  for sym in ["speedometer", "recordingtape", "square.3.layers.3d", "network"] {
    let (g, _) = @HostSegoeIcons.sf_symbol_to_segoe_pair(sym)
    assert_true(g != sym)
    assert_eq(winui3_image_glyph(Symbol(sym), true), Some(g))
  }
  assert_eq(winui3_image_glyph(Symbol("no.such.symbol"), true), Some(""))
}

///|
test "winui3 motion presentation helpers are host-safe off Windows" {
  // TransformMatrix facade: null element -> failure HRESULT, never a crash.
  assert_true(c_set_transform_matrix(0UL, 1.0, 0.0, 0.0, 1.0, 5.0, 6.0) < 0)
  assert_eq(winui3_unit_byte(0.0), b'\x00')
  assert_eq(winui3_unit_byte(1.0), b'\xFF')
  assert_eq(winui3_unit_byte(0.5), b'\x80')
  assert_eq(winui3_unit_byte(-3.0), b'\x00')
  assert_eq(winui3_unit_byte(7.0), b'\xFF')
}

///|
test "winui3 image c stubs are host-safe off Windows (E_NOTIMPL)" {
  let png = Bytes::from_array([b'\x89', b'P', b'N', b'G'])
  let hr = c_image_set_bytes(0UL, 0UL, png, png.length())
  assert_true(hr < 0)
  assert_true(c_image_set_file(0UL, 0UL, "C:/x.png", 8) < 0)
  assert_true(c_image_clear(0UL) < 0)
  assert_true(c_image_set_stretch(0UL, 2) < 0)
}
