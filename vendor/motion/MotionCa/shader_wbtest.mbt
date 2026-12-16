///|
test "built-in effects compile to Metal pipelines" {
  guard gpu() is Some(g) else { return }
  let effects = [
    @Motion.noise_glow(),
    @Motion.frost(),
    @Motion.ripple(),
    @Motion.gradient_mesh(),
    @Motion.film_grain(),
  ]
  let format = @Metal.MTLPixelFormat::rgba8_unorm()
  for fx in effects {
    match pipeline(g, fx.program, format, "test") {
      Ok(_) => ()
      Err(e) => fail("\{e}\n\{fx.program.msl}")
    }
  }
  assert_true(pipeline(g, uniform_probe_shader, format, "test") is Ok(_))
  let broken = @MotionCore.ShaderProgram::generated(
    name="broken",
    fields=[],
    wgsl="",
    msl="float4 shade(",
    vertex="motion_vertex",
    fragment="motion_fragment",
  )
  assert_true(pipeline(g, broken, format, "test") is Err(_))
}

///|
test "the GPU reads every uniform where uniform_block puts it" {
  guard gpu() is Some(g) else { return }
  let s = @Motion.scene(width=100, height=100)
  let want = [
    0.05,
    18.0 / 64.0,
    0.5,
    0.11,
    0.17,
    0.23,
    0.29,
    0.31,
    0.37,
    0.41,
    0.43,
    0.47,
    0.53,
    0.59,
    0.61,
    0.67,
    0.71,
    0.73,
  ]
  let probe = s.shader(
    size=(18, 1),
    at=(50, 50),
    program=uniform_probe_shader,
    uniforms=[
      @Motion.float("a", want[3]),
      @Motion.float2("b", (want[4], want[5])),
      @Motion.rgba(
        "c",
        @MotionCore.Color::rgba(want[6], want[7], want[8], a=want[9]),
      ),
      @Motion.float("d", want[10]),
      @Motion.float2("e", (want[11], want[12])),
      @Motion.float("f", want[13]),
      @Motion.rgba(
        "g",
        @MotionCore.Color::rgba(want[14], want[15], want[16], a=want[17]),
      ),
    ],
  )
  let n = @MotionCore.Player::new(s.build()).frame(0.05).node(probe.node.id)
  guard n.kind is Shader(shader) else { fail("not a shader") }
  // time, size, a, pad, b, c, d, pad, e, f, pad x3, g: 24 slots.
  assert_eq(n.uniform_block().length(), 24)
  let view = ShaderView::new(shader, @QuartzCore.CALayer::new(), 1.0, true)
  guard view.render(g, 18, 1, pack(n.uniform_block())) is Some(pixels) else {
    fail("no pixels")
  }
  assert_eq(view.error, None)
  for k, x in want {
    let red = pixels[k * 4].to_int().to_double() / 255.0
    assert_true((red - x).abs() <= 1.0 / 255.0, msg="slot \{k}: \{red} != \{x}")
    assert_eq(pixels[k * 4 + 3], b'\xFF')
  }
}

///|
test "a live shader node presents to its CAMetalLayer" {
  guard gpu() is Some(_) else { return }
  let s = @Motion.scene(width=100, height=100)
  let fx = @Motion.ripple()
  let r = s.shader(
    size=(40, 30),
    at=(50, 50),
    program=fx.program,
    uniforms=fx.uniforms,
  )
  let scene = s.build()
  let n = @MotionCore.Player::new(scene).frame(0.5).node(r.node.id)
  guard n.kind is Shader(shader) else { fail("not a shader") }
  let view = ShaderView::new(shader, @QuartzCore.CALayer::new(), 2.0, false)
  view.draw(n)
  view.draw(n)
  assert_eq(view.error, None)
  let want = n.uniform_block()
  assert_eq(view.sent.length(), want.length())
  for i, x in want {
    assert_true((view.sent[i] - x).abs() <= x.abs() * 1.0e-7)
  }
  guard view.metal is Some(m) else { fail("no metal layer") }
  let size = m.drawable_size()
  assert_eq((size.width, size.height), (80.0, 60.0))
  assert_true(m.device() is Some(_))
}

///|
test "uniform bytes round-trip at single precision" {
  let block = [0.1, 2.5, 240.0, 150.0, 1.0e-3]
  let back = unpack(pack(block))
  for i, x in block {
    assert_true((back[i] - x).abs() <= x.abs() * 1.0e-7)
  }
}
