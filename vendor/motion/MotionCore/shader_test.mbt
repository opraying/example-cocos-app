///|
test "uniform slots round-trip and do not collide with fixed props" {
  for p in @MotionCore.props {
    assert_eq(@MotionCore.Prop::of_index(p.index()), p)
  }
  for k in 0..<@MotionCore.max_uniforms {
    let p = @MotionCore.Prop::Uniform(k)
    assert_eq(@MotionCore.Prop::of_index(p.index()), p)
    assert_true(p.index() < 64)
  }
  assert_true(@MotionCore.slot(1, Position) != @MotionCore.slot(0, Uniform(31)))
}

///|
test "uniform block: header then uniforms at WGSL alignment" {
  let root = @MotionCore.Node::new("root", Group)
  let node = @MotionCore.Node::new(
    "fx",
    Shader({
      program: @MotionCore.ShaderProgram::generated(
        name="test",
        fields=[("a", F32), ("b", Vec2f), ("c", Vec4f)],
        wgsl="",
        msl="",
        vertex="v",
        fragment="f",
      ),
      uniforms: [
        { name: "a", init: Num(0.5), },
        { name: "b", init: Vec(1.0, 2.0), },
        {
          name: "c",
          init: Color(@MotionCore.Color::rgba(0.1, 0.2, 0.3, a=0.4)),
        },
      ],
    }),
  )
  node.base[Size] = Vec(40.0, 30.0)
  node.base[Uniform(0)] = Num(0.5)
  node.base[Uniform(1)] = Vec(1.0, 2.0)
  node.base[Uniform(2)] = Color(@MotionCore.Color::rgba(0.1, 0.2, 0.3, a=0.4))
  root.children.push(1)
  node.parent = Some(0)
  let timeline = @MotionCore.compile(
    Tween(
      node=1,
      prop=Uniform(0),
      from=None,
      to=Num(1.5),
      duration=1.0,
      ease=Linear,
    ),
  )
  let scene : @MotionCore.Scene = {
    size: (100.0, 100.0),
    background: @MotionCore.clear,
    nodes: [root, node],
    autoplay: timeline,
    inputs: [],
    layers: [],
    drives: [],
    listeners: [],
    oneshots: [],
  }
  let f = @MotionCore.Player::new(scene).frame(0.25).node(1)
  // a: f32 at 4; b: vec2f aligned to 6; c: vec4f aligned to 8.
  assert_eq(f.uniform_block(), [
    0.25, 0.0, 40.0, 30.0, 0.75, 0.0, 1.0, 2.0, 0.1, 0.2, 0.3, 0.4,
  ])
  assert_eq(f.contains(39.0, 29.0), true)
  assert_eq(f.contains(41.0, 10.0), false)
  assert_eq(
    @MotionCore.Player::new(scene).frame(0.25).node(0).uniform_block(),
    [],
  )
}
