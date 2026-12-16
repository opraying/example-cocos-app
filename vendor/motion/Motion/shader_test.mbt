///|
fn orb() -> (@Motion.Scene, @Motion.ShaderNode, @Motion.NumberInput) {
  let s = @Motion.scene(width=100, height=100)
  let fx = @Motion.noise_glow(intensity=0.2)
  let orb = s.shader(
    size=(80, 80),
    at=(50, 50),
    program=fx.program,
    uniforms=fx.uniforms,
  )
  let level = s.number("level", smooth=@Motion.spring(duration=0.3, bounce=0.3))
  s.drive(level, orb.num("intensity"), 0.2, 1.0)
  s.play(orb.color("color").to(@Motion.hex(0xFF0000), dur=1.0, ease=Linear))
  s.play(orb.num("scale").to(5.0, dur=1.0, ease=Linear).repeat(reverse=true))
  (s.build(), orb, level)
}

///|
test "shader uniforms are ordinary animatable properties" {
  let (scene, orb, level) = orb()
  let p = @Motion.Player::new(scene)
  p.send(@Motion.at(0.5, level.set(1.0)))
  let at = (t : Double) => p.frame(t).node(orb.node.id)
  // Timeline: colour tween and an autoreversing loop.
  guard at(0.5).uniforms[0] is Color(c) else { fail("colour") }
  assert_true((c.r - (0.039 + (1.0 - 0.039) * 0.5)).abs() < 0.01)
  assert_true((at(1.5).uniforms[3].num() - 3.75).abs() < 1.0e-9)
  // Drive through a spring-smoothed input: overshoots past 1, then lands.
  let mut most = 0.0
  for k in 0..<60 {
    let x = at(0.5 + k.to_double() / 100.0).uniforms[1].num()
    if x > most {
      most = x
    }
  }
  assert_true(most > 1.0, msg="\{most}")
  assert_true((at(2.5).uniforms[1].num() - 1.0).abs() < 1.0e-3)
  assert_eq(at(0.0).uniforms[1].num(), 0.2)
  // The block the GPU reads carries time and size too.
  let block = at(0.75).uniform_block()
  assert_eq(block[0:4].to_owned(), [0.75, 0.0, 80.0, 80.0])
  // color: vec4f, then intensity, speed, scale: f32, rounded up to 16 bytes.
  assert_eq(block.length(), 4 + 4 + 4)
}

///|
test "shader uniforms are state machine targets with blends" {
  let s = @Motion.scene(width=100, height=100)
  let fx = @Motion.ripple()
  let r = s.shader(size=(50, 50), program=fx.program, uniforms=fx.uniforms)
  let on = s.bool("on")
  let l = s.layer("l")
  let off_ = l.state("off")
  let on_ = l.state("on", set=[
    r.num("progress").set(1.0),
    r.vec("center").set((0.0, 1.0)),
  ])
  l.transition(off_, on_, when=[on.is_true()], dur=1.0, ease=Linear)
  let p = @Motion.Player::new(s.build())
  p.send(@Motion.at(1.0, on.set(true)))
  let u = (t : Double, k : Int32) => p.frame(t).node(r.node.id).uniforms[k]
  assert_eq(u(0.5, 2), Num(0.0))
  assert_true((u(1.5, 2).num() - 0.5).abs() < 1.0e-9)
  assert_eq(u(1.5, 1), Vec(0.25, 0.75))
  assert_eq(u(2.5, 2), Num(1.0))
}

///|
test "panic: a uniform read with the wrong type aborts" {
  let s = @Motion.scene(width=10, height=10)
  let fx = @Motion.ripple()
  let r = s.shader(size=(5, 5), program=fx.program, uniforms=fx.uniforms)
  ignore(r.num("center"))
}

///|
test "panic: duplicate uniform names abort" {
  let s = @Motion.scene(width=10, height=10)
  ignore(
    s.shader(size=(5, 5), program=@Motion.ripple_shader, uniforms=[
      @Motion.float("width", 0),
      @Motion.float("width", 1),
    ]),
  )
}

///|
test "panic: a uniform the program does not declare aborts" {
  let s = @Motion.scene(width=10, height=10)
  ignore(
    s.shader(size=(5, 5), program=@Motion.ripple_shader, uniforms=[
      @Motion.float("radius", 0),
    ]),
  )
}

///|
test "panic: a uniform of the wrong type aborts" {
  let s = @Motion.scene(width=10, height=10)
  ignore(
    s.shader(size=(5, 5), program=@Motion.ripple_shader, uniforms=[
      @Motion.float("center", 0),
    ]),
  )
}

///|
test "uniforms follow the program's field order; missing ones start at zero" {
  let s = @Motion.scene(width=10, height=10)
  let r = s.shader(size=(5, 5), program=@Motion.ripple_shader, uniforms=[
    @Motion.float("width", 0.1),
    @Motion.float2("center", (0.25, 0.75)),
  ])
  assert_eq(r.uniforms.map(u => u.name), [
    "color", "center", "progress", "width",
  ])
  assert_eq(r.uniforms.map(u => u.init), [
    Color(@MotionCore.clear),
    Vec(0.25, 0.75),
    Num(0.0),
    Num(0.1),
  ])
}

///|
test "every built-in effect declares well-formed uniforms" {
  let effects = [
    @Motion.noise_glow(),
    @Motion.frost(),
    @Motion.ripple(),
    @Motion.gradient_mesh(),
    @Motion.film_grain(),
  ]
  for fx in effects {
    let p = fx.program
    assert_true(p.wgsl.contains("fn shade(uv: vec2f, u: Uniforms) -> vec4f"))
    assert_true(p.msl.contains("[[buffer(0)]]"), msg=p.name)
    assert_eq(fx.uniforms.map(u => u.name), p.fields.map(f => f.0))
    for u in fx.uniforms {
      assert_true(p.wgsl.contains("u.\{u.name}"), msg=u.name)
    }
    let s = @Motion.scene(width=10, height=10)
    ignore(s.shader(size=(5, 5), program=fx.program, uniforms=fx.uniforms))
    ignore(s.build())
  }
}
