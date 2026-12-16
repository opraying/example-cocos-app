///|
/// Integrates the oscillator numerically (RK4, small steps).
fn integrate(
  s : @MotionCore.Spring,
  x0 : Double,
  v0 : Double,
  t : Double,
) -> (Double, Double) {
  let n = 20000
  let dt = t / n.to_double()
  let acc = (x : Double, v : Double) => {
    (-s.stiffness * x - s.damping * v) / s.mass
  }
  let mut x = x0
  let mut v = v0
  for _ in 0..<n {
    let (k1x, k1v) = (v, acc(x, v))
    let (k2x, k2v) = (
      v + dt / 2.0 * k1v,
      acc(x + dt / 2.0 * k1x, v + dt / 2.0 * k1v),
    )
    let (k3x, k3v) = (
      v + dt / 2.0 * k2v,
      acc(x + dt / 2.0 * k2x, v + dt / 2.0 * k2v),
    )
    let (k4x, k4v) = (v + dt * k3v, acc(x + dt * k3x, v + dt * k3v))
    x = x + dt / 6.0 * (k1x + 2.0 * k2x + 2.0 * k3x + k4x)
    v = v + dt / 6.0 * (k1v + 2.0 * k2v + 2.0 * k3v + k4v)
  }
  (x, v)
}

///|
test "springs are exact in closed form" {
  let springs = [
    @MotionCore.Spring::new(stiffness=300, damping=10),
    @MotionCore.Spring::new(stiffness=100, damping=20),
    @MotionCore.Spring::new(stiffness=100, damping=60, mass=2),
    @MotionCore.Spring::with_bounce(duration=0.4, bounce=0.3),
  ]
  for s in springs {
    for start in [(-1.0, 0.0), (0.5, 3.0), (-2.0, -7.0)] {
      for t in [0.05, 0.3, 1.1] {
        let (x, v) = s.motion(start.0, start.1, t)
        let (nx, nv) = integrate(s, start.0, start.1, t)
        assert_true((x - nx).abs() < 1.0e-9, msg="x \{x} vs \{nx}")
        assert_true((v - nv).abs() < 1.0e-7, msg="v \{v} vs \{nv}")
      }
    }
  }
}

///|
test "bounce maps to damping" {
  let calm = @MotionCore.Spring::with_bounce(duration=0.5, bounce=0.0)
  let bouncy = @MotionCore.Spring::with_bounce(duration=0.5, bounce=0.5)
  let mut calm_max = 0.0
  let mut bouncy_max = 0.0
  for k in 0..<400 {
    let t = k.to_double() / 200.0
    calm_max = @cmp.maximum(calm_max, calm.progress(t))
    bouncy_max = @cmp.maximum(bouncy_max, bouncy.progress(t))
  }
  assert_true(calm_max <= 1.0 + 1.0e-12)
  assert_true(bouncy_max > 1.1)
  let settle = bouncy.settling()
  assert_true((bouncy.progress(settle) - 1.0).abs() < 1.0e-3)
  assert_true((bouncy.progress(settle * 0.5) - 1.0).abs() > 1.0e-3)
}

///|
test "eases" {
  for
    e in [
      @MotionCore.Ease::Linear,
      In,
      Out,
      InOutCubic,
      OutBack,
      Bezier(0.2, 0.0, 0, 1),
    ] {
    assert_eq(e.at(0.0), 0.0)
    assert_eq(e.at(1.0), 1.0)
  }
  assert_true(@MotionCore.Ease::OutBack.at(0.6) > 1.0)
  assert_eq(@MotionCore.Ease::Hold.at(0.99), 0.0)
  let spring = @MotionCore.Ease::Spring(
    @MotionCore.Spring::with_bounce(duration=0.3),
  )
  assert_eq(spring.at(1.0, duration=0.1), 1.0)
  assert_true(spring.at(0.5, duration=0.4) > 0.5)
}

///|
test "repeat levels read like Core Animation groups" {
  let r : @MotionCore.Repeat = {
    begin: 1.0,
    period: 2.0,
    count: 2.0,
    reverse: false,
  }
  assert_eq(r.read(0.5), 0.0)
  assert_eq(r.read(1.5), 0.5)
  assert_eq(r.read(3.5), 0.5)
  assert_eq(r.read(9.0), 2.0)
  let back : @MotionCore.Repeat = {
    begin: 0.0,
    period: 2.0,
    count: 1.5,
    reverse: true,
  }
  assert_eq(back.read(1.0), 1.0)
  assert_eq(back.read(3.0), 1.0)
  assert_eq(back.read(3.5), 0.5)
  assert_eq(back.read(4.5), 0.5)
  assert_eq(back.read(7.0), 0.0)
}

///|
fn tween(
  prop : @MotionCore.Prop,
  to : Double,
  d : Double,
  from? : Double,
) -> @MotionCore.Clip {
  Tween(
    node=1,
    prop~,
    from=from.map(x => @MotionCore.Value::Num(x)),
    to=Num(to),
    duration=d,
    ease=Linear,
  )
}

///|
test "compile chains implicit from values and holds gaps" {
  let clip = @MotionCore.seq([
    tween(Opacity, 0.5, 1.0),
    @MotionCore.wait(1.0),
    tween(Opacity, 1.0, 1.0),
    tween(Opacity, 0.0, 1.0, from=0.2),
  ])
  let tl = @MotionCore.compile(clip)
  let v = (t : Double) => tl.sample(1, Opacity, t, Num(0.9)).unwrap().num()
  assert_eq(v(0.0), 0.9)
  assert_true((v(0.5) - 0.7).abs() < 1.0e-12)
  assert_eq(v(1.5), 0.5)
  assert_eq(v(2.5), 0.75)
  assert_eq(v(3.0), 0.2)
  assert_true((v(3.5) - 0.1).abs() < 1.0e-12)
  assert_eq(v(9.0), 0.0)
  assert_eq(tl.sample(1, Rotation, 1.0, Num(0.0)), None)
}

///|
test "a later domain takes over a property" {
  let clip = @MotionCore.seq([
    tween(ScaleX, 2.0, 1.0, from=0.0),
    tween(ScaleX, 3.0, 1.0).repeat(reverse=true),
  ])
  let tl = @MotionCore.compile(clip)
  assert_eq(tl.tracks.length(), 2)
  let v = (t : Double) => tl.sample(1, ScaleX, t, Num(1.0)).unwrap().num()
  assert_eq(v(0.5), 1.0)
  assert_eq(v(1.5), 2.5)
  assert_eq(v(2.5), 2.5)
  assert_eq(v(3.0), 2.0)
}

///|
test "overlapping tweens are rejected" {
  let clip = @MotionCore.par([
    tween(Opacity, 1.0, 1.0),
    tween(Opacity, 0.0, 1.0).delay(0.5),
  ])
  let bad = Some(@MotionCore.compile(clip)) catch { _ => None }
  assert_true(bad is None)
}

///|
test "paths become compatible without changing shape" {
  let tri = @MotionCore.Path::polygon([(0, 0), (10, 0), (5, 8)])
  let blob = @MotionCore.Path::oval(20, 10)
  let extra = @MotionCore.Path::polygon([(30, 30), (40, 30)], closed=false)
  ignore(extra.move_to(50, 50).line_to(60, 60))
  let (a, b) = @MotionCore.Path::compatible(tri, extra)
  assert_true(a.same_structure(b))
  let (c, d) = @MotionCore.Path::compatible(blob, tri)
  assert_true(c.same_structure(d))
  // Subdivision is exact: the flattened outlines agree.
  for pair in [(tri, d), (blob, c)] {
    let original = pair.0.flatten(steps=64)[0]
    let rewritten = pair.1
    for pt in original {
      assert_true(rewritten.distance(pt.0, pt.1) < 0.02)
    }
  }
  let mid = @MotionCore.mix(Path(c), Path(d), 0.5).path()
  assert_true(mid.same_structure(c))
}

///|
test "paints mix across kinds" {
  let g = @MotionCore.Paint::Linear(start=(0, 0), end=(1, 0), stops=[
    { at: 0, color: @MotionCore.white, },
    { at: 1, color: @MotionCore.black, },
  ])
  let m = @MotionCore.mix(Paint(Solid(@MotionCore.black)), Paint(g), 0.5).paint()
  guard m is Linear(stops~, ..) else { fail("not a gradient") }
  assert_eq(stops[0].color.r, 0.5)
  assert_eq(stops[1].color.r, 0.0)
}

///|
test "matrix inverse" {
  let m = @MotionCore.Matrix::translate(10, 5).multiply(
    @MotionCore.Matrix::rotate_scale(30, 2, 0.5),
  )
  let inv = m.invert().unwrap()
  let (x, y) = inv.apply(m.apply(3, 4).0, m.apply(3, 4).1)
  assert_true((x - 3.0).abs() < 1.0e-12 && (y - 4.0).abs() < 1.0e-12)
}

///|
test "freeze pins the child at a local second" {
  let clip = @MotionCore.Freeze(0.5, tween(Opacity, 1.0, 2.0, from=0.0))
  let tl = @MotionCore.compile(clip)
  let v = (t : Double) => tl.sample(1, Opacity, t, Num(0.0)).unwrap().num()
  assert_true((v(0.0) - 0.25).abs() < 1.0e-9)
  assert_true((v(1.5) - 0.25).abs() < 1.0e-9)
  assert_eq(clip.duration(), 2.0)
}

///|
test "series offsets overlap and leave gaps" {
  let parts : Array[@MotionCore.SeriesPart] = [
    {
      clip: tween(Opacity, 1.0, 2.0, from=0.0),
      offset: 0.0,
      playback_rate: 1.0,
    },
    {
      clip: Tween(
        node=2,
        prop=Opacity,
        from=Some(Num(0.0)),
        to=Num(1.0),
        duration=1.0,
        ease=Linear,
      ),
      offset: -0.5,
      playback_rate: 1.0,
    },
  ]
  let starts = @MotionCore.series_starts(parts)
  assert_eq(starts[0], 0.0)
  assert_eq(starts[1], 1.5)
  let clip = @MotionCore.Series(parts)
  assert_eq(clip.duration(), 2.5)
  let tl = @MotionCore.compile(clip)
  // node 2 starts at 1.5, halfway through its 1s tween at 2.0
  let v = tl.sample(2, Opacity, 2.0, Num(0.0)).unwrap().num()
  assert_true((v - 0.5).abs() < 1.0e-9)
}

///|
test "arc length of a 3-4-5 line" {
  let path = @MotionCore.Path::new().move_to(0.0, 0.0).line_to(3.0, 4.0)
  assert_true((path.length() - 5.0).abs() < 1.0e-9)
  let p = path.point_at_length(2.5).unwrap()
  assert_true((p.0 - 1.5).abs() < 1.0e-6)
  assert_true((p.1 - 2.0).abs() < 1.0e-6)
  let tan = path.tangent_at_length(1.0).unwrap()
  assert_true((tan.0 - 0.6).abs() < 1.0e-6)
  assert_true((tan.1 - 0.8).abs() < 1.0e-6)
  let cut = path.cut(2.5)
  assert_true((cut.length() - 2.5).abs() < 1.0e-6)
  let (dash, offset) = path.evolve(0.5)
  assert_true((dash - 5.0).abs() < 1.0e-9)
  assert_true((offset - 2.5).abs() < 1.0e-9)
}

///|
test "cubic quarter circle length is about pi/2" {
  let k = 0.5522847498
  let path = @MotionCore.Path::new()
    .move_to(1.0, 0.0)
    .cubic_to(1.0, k, k, 1.0, 0.0, 1.0)
  let len = path.length()
  let expect = 1.57079632679
  assert_true((len - expect).abs() < 0.002)
}

///|
fn blank_scene(width : Double, height : Double) -> @MotionCore.Scene {
  {
    size: (width, height),
    background: @MotionCore.clear,
    nodes: [],
    autoplay: @MotionCore.empty_timeline,
    inputs: [],
    layers: [],
    drives: [],
    listeners: [],
    oneshots: [],
  }
}

///|
test "composition places shots with series offsets and hard-cuts overlap" {
  let a : @MotionCore.Shot = {
    name: "a",
    scene: blank_scene(200.0, 150.0),
    events: [],
    duration: 2.0,
    offset: 0.0,
    transition: @MotionCore.Cut,
    playback_rate: 1.0,
    freeze: None,
  }
  let b : @MotionCore.Shot = {
    name: "b",
    scene: blank_scene(320.0, 240.0),
    events: [],
    duration: 2.0,
    offset: -0.5,
    transition: @MotionCore.Cut,
    playback_rate: 1.0,
    freeze: None,
  }
  let comp = @MotionCore.Composition::new("pair", [a, b])
  let starts = comp.starts()
  assert_eq(starts[0], 0.0)
  assert_eq(starts[1], 1.5)
  assert_eq(comp.duration(), 3.5)
  assert_eq(comp.canvas(), (320.0, 240.0))
  assert_eq(comp.origin(0), (60.0, 45.0))
  assert_eq(comp.shot_at(1.0), Some(0))
  // overlap [1.5, 2.0): later shot wins
  assert_eq(comp.shot_at(1.6), Some(1))
  assert_true((comp.shot_time(1, 1.6) - 0.1).abs() < 1.0e-9)
  assert_eq(comp.shot_at(3.5), None)
}

///|
test "fade overlap progress runs from 0 to 1" {
  let a : @MotionCore.Shot = {
    name: "a",
    scene: blank_scene(200.0, 150.0),
    events: [],
    duration: 2.0,
    offset: 0.0,
    transition: @MotionCore.Cut,
    playback_rate: 1.0,
    freeze: None,
  }
  let b : @MotionCore.Shot = {
    name: "b",
    scene: blank_scene(200.0, 150.0),
    events: [],
    duration: 2.0,
    offset: -0.5,
    transition: @MotionCore.Fade,
    playback_rate: 1.0,
    freeze: None,
  }
  let comp = @MotionCore.Composition::new("pair", [a, b])
  // b starts at 1.5, a ends at 2.0
  let early = comp.frame_at(1.0)
  assert_eq(early.incoming, Some(0))
  assert_eq(early.outgoing, None)
  let mid = comp.frame_at(1.75)
  assert_eq(mid.outgoing, Some(0))
  assert_eq(mid.incoming, Some(1))
  assert_true((mid.progress - 0.5).abs() < 1.0e-9)
  let late = comp.frame_at(2.2)
  assert_eq(late.incoming, Some(1))
  assert_eq(late.outgoing, None)
}

///|
test "iris and clock-wipe parse, label, and mid-overlap progress" {
  assert_eq(@MotionCore.parse_transition("iris"), Some(@MotionCore.Iris))
  assert_eq(
    @MotionCore.parse_transition("clock-wipe"),
    Some(@MotionCore.ClockWipe),
  )
  assert_eq(@MotionCore.Iris.label(), "iris")
  assert_eq(@MotionCore.ClockWipe.label(), "clock-wipe")
  let a : @MotionCore.Shot = {
    name: "a",
    scene: blank_scene(200.0, 200.0),
    events: [],
    duration: 2.0,
    offset: 0.0,
    transition: @MotionCore.Cut,
    playback_rate: 1.0,
    freeze: None,
  }
  let b : @MotionCore.Shot = {
    name: "b",
    scene: blank_scene(200.0, 200.0),
    events: [],
    duration: 2.0,
    offset: -0.35,
    transition: @MotionCore.Iris,
    playback_rate: 1.0,
    freeze: None,
  }
  let comp = @MotionCore.Composition::new("iris-pair", [a, b])
  // b starts at 1.65, a ends at 2.0; mid of overlap = 1.825, progress 0.5
  let mid = comp.frame_at(1.825)
  assert_eq(mid.transition, @MotionCore.Iris)
  assert_eq(mid.outgoing, Some(0))
  assert_eq(mid.incoming, Some(1))
  assert_true((mid.progress - 0.5).abs() < 1.0e-9)
  match @MotionCore.iris_clip(0.5, 200.0, 200.0) {
    @MotionCore.Circle(cx, cy, r) => {
      assert_true((cx - 100.0).abs() < 1.0e-9)
      assert_true((cy - 100.0).abs() < 1.0e-9)
      let cover = @MotionCore.canvas_cover_radius(200.0, 200.0)
      assert_true((r - cover * 0.5).abs() < 1.0e-9)
    }
    _ => assert_true(false)
  }
  match @MotionCore.clock_wipe_clip(0.25, 200.0, 200.0) {
    @MotionCore.Pie(cx, cy, r, p) => {
      assert_true((cx - 100.0).abs() < 1.0e-9)
      assert_true((cy - 100.0).abs() < 1.0e-9)
      assert_true((p - 0.25).abs() < 1.0e-9)
      assert_true(
        (r - @MotionCore.canvas_cover_radius(200.0, 200.0)).abs() < 1.0e-9,
      )
    }
    _ => assert_true(false)
  }
}

///|
test "path interpolate and warp" {
  let a = @MotionCore.Path::polygon([(0.0, 0.0), (10.0, 0.0), (10.0, 10.0)])
  let b = @MotionCore.Path::polygon([(0.0, 0.0), (20.0, 0.0), (10.0, 20.0)])
  let (ca, cb) = @MotionCore.Path::compatible(a, b)
  let mid = @MotionCore.Path::interpolate(a, b, 0.5)
  assert_true(mid.same_structure(ca))
  assert_true(ca.same_structure(cb))
  let at0 = @MotionCore.Path::interpolate(a, b, 0.0)
  assert_eq(at0, a)
  let at1 = @MotionCore.Path::interpolate(a, b, 1.0)
  assert_eq(at1, b)
  let line = @MotionCore.Path::new().move_to(0.0, 0.0).line_to(100.0, 0.0)
  let warped = line.warp(p => (p.0, p.1 + 10.0), threshold=25.0)
  assert_true(warped.length() > 90.0)
  let pt = warped.point_at_length(50.0).unwrap()
  assert_true((pt.1 - 10.0).abs() < 1.0e-6)
  let d = a.to_svg_d()
  assert_true(d.has_prefix("M"))
  assert_true(d.contains("L") || d.contains("Z"))
}

///|
test "frame vector svg has path data" {
  let frame : @MotionCore.Frame = {
    time: 0.0,
    nodes: [],
    states: [],
    inputs: [],
  }
  let emit = frame.to_vector_svg(100.0, 80.0, title="empty")
  assert_true(emit.output.has_prefix("<svg"))
  assert_true(emit.output.contains("</svg>"))
  assert_true(emit.output.contains("<title>empty</title>"))
  assert_true(emit.ok)
  let oval = @MotionCore.Path::oval(40.0, 20.0)
  let rect = @MotionCore.Path::round_rect(40.0, 20.0, 4.0)
  let morph = @MotionCore.Path::interpolate(oval, rect, 0.25)
  let d = morph.to_svg_d()
  assert_true(d.contains("C"))
  // Warped oval still serializes.
  let waved = oval.warp(p => (p.0, p.1 + 0.1 * p.0), threshold=2.0)
  assert_true(waved.to_svg_d().contains("C"))
}

///|
test "oval to round_rect morph stays untwisted" {
  let oval = @MotionCore.Path::oval(120.0, 80.0)
  let rect = @MotionCore.Path::round_rect(120.0, 80.0, 16.0)
  let at0 = @MotionCore.Path::interpolate(oval, rect, 0.0)
  let at1 = @MotionCore.Path::interpolate(oval, rect, 1.0)
  assert_eq(at0, oval)
  assert_eq(at1, rect)
  let mid = @MotionCore.Path::interpolate(oval, rect, 0.5)
  let (x1, y1, x2, y2) = mid.bounds()
  let w = x2 - x1
  let h = y2 - y1
  // Still fills most of the 120×80 box — a twisted diamond collapses.
  assert_true(w > 95.0)
  assert_true(h > 55.0)
  assert_true((w / h - 1.5).abs() < 0.55)
  // No outline sample near the centre: a twist pulls edges through (60,40).
  let centre = (60.0, 40.0)
  for poly in mid.flatten(steps=8) {
    for pt in poly {
      let dx = pt.0 - centre.0
      let dy = pt.1 - centre.1
      let d = (dx * dx + dy * dy).sqrt()
      assert_true(d > 22.0)
    }
  }
  // Endpoints of a closed morph stay exact; mid stays structurally compatible.
  let (ca, cb) = @MotionCore.Path::compatible(oval, rect)
  assert_true(mid.same_structure(ca))
  assert_true(ca.same_structure(cb))
}

///|
test "push-cut hides the incoming shot before the cut and flashes around it" {
  assert_eq(@MotionCore.parse_transition("push-cut"), Some(@MotionCore.PushCut))
  assert_eq(@MotionCore.PushCut.label(), "push-cut")
  let before = @MotionCore.push_cut_pose(0.2, 21.0)
  assert_true(!before.show_incoming)
  assert_true(before.outgoing_scale > 1.0)
  assert_true(before.outgoing_scale < 1.04)
  let cut = 5.0 / 11.0
  let at_cut = @MotionCore.push_cut_pose(cut, 21.0)
  assert_true(at_cut.show_incoming)
  assert_true((at_cut.flash - 0.2).abs() < 1.0e-6)
  assert_true((at_cut.incoming_scale - 1.04).abs() < 1.0e-6)
  let end = @MotionCore.push_cut_pose(1.0, 21.0)
  assert_true(end.show_incoming)
  assert_true((end.incoming_scale - 1.07).abs() < 1.0e-6)
  assert_true(end.flash.abs() < 1.0e-6)
}

///|
test "flip parse, label, faces_away, and perspective project" {
  assert_eq(
    @MotionCore.parse_transition("flip"),
    Some(@MotionCore.Flip(@MotionCore.FromLeft)),
  )
  assert_eq(
    @MotionCore.parse_transition("flip-right"),
    Some(@MotionCore.Flip(@MotionCore.FromRight)),
  )
  assert_eq(
    @MotionCore.parse_transition("flip-top"),
    Some(@MotionCore.Flip(@MotionCore.FromTop)),
  )
  assert_eq(
    @MotionCore.parse_transition("flip-bottom"),
    Some(@MotionCore.Flip(@MotionCore.FromBottom)),
  )
  assert_eq(@MotionCore.Flip(@MotionCore.FromLeft).label(), "flip-left")
  assert_eq(@MotionCore.Flip(@MotionCore.FromTop).label(), "flip-top")
  // Default FromLeft: exiting 0→180, entering -180→0
  assert_true(
    (@MotionCore.flip_rotation(@MotionCore.FromLeft, false, 0.0) - 0.0).abs() <
    1.0e-9,
  )
  assert_true(
    (@MotionCore.flip_rotation(@MotionCore.FromLeft, false, 1.0) - 180.0).abs() <
    1.0e-9,
  )
  assert_true(
    (@MotionCore.flip_rotation(@MotionCore.FromLeft, true, 0.0) + 180.0).abs() <
    1.0e-9,
  )
  assert_true(
    (@MotionCore.flip_rotation(@MotionCore.FromLeft, true, 1.0) - 0.0).abs() <
    1.0e-9,
  )
  assert_true(!@MotionCore.flip_faces_away(0.0))
  assert_true(!@MotionCore.flip_faces_away(45.0))
  assert_true(@MotionCore.flip_faces_away(90.0))
  assert_true(@MotionCore.flip_faces_away(120.0))
  assert_true(@MotionCore.flip_faces_away(-120.0))
  let p = 1000.0
  let w = 200.0
  let h = 200.0
  // θ=0 identity
  match @MotionCore.flip_project_point(40.0, 70.0, 0.0, false, p, w, h) {
    Some((x, y)) => {
      assert_true((x - 40.0).abs() < 1.0e-6)
      assert_true((y - 70.0).abs() < 1.0e-6)
    }
    None => assert_true(false)
  }
  // At 60° rotateY, a point left of centre moves differently from uniform cos scale.
  let deg = 60.0
  let left = 40.0
  let cx = 100.0
  match @MotionCore.flip_project_point(left, 100.0, deg, false, p, w, h) {
    Some((x, y)) => {
      let c = @math.cos(deg * @math.PI / 180.0)
      let uniform = cx + (left - cx) * c
      assert_true((x - uniform).abs() > 0.5)
      assert_true((y - 100.0).abs() < 1.0e-6)
      match @MotionCore.flip_unproject_point(x, y, deg, false, p, w, h) {
        Some((sx, sy)) => {
          assert_true((sx - left).abs() < 1.0e-4)
          assert_true((sy - 100.0).abs() < 1.0e-4)
        }
        None => assert_true(false)
      }
    }
    None => assert_true(false)
  }
}

///|
test "flip glyph scale matches local perspective derivative" {
  let p = 1000.0
  let w = 200.0
  let h = 200.0
  let (sx0, sy0) = @MotionCore.flip_glyph_scale(
    100.0, 100.0, 0.0, false, p, w, h,
  )
  assert_true((sx0 - 1.0).abs() < 1.0e-9)
  assert_true((sy0 - 1.0).abs() < 1.0e-9)
  // Near edge-on, centre scale is cos(θ).
  let deg = 85.71428571428581
  let (sx, sy) = @MotionCore.flip_glyph_scale(100.0, 141.5, deg, false, p, w, h)
  let c = @math.cos(deg * @math.PI / 180.0)
  assert_true((sx - c).abs() < 1.0e-6)
  assert_true((sy - 1.0).abs() < 1.0e-9)
}

///|
test "series playback_rate shortens wall span and speeds content" {
  let parts : Array[@MotionCore.SeriesPart] = [
    {
      clip: tween(Opacity, 1.0, 2.0, from=0.0),
      offset: 0.0,
      playback_rate: 2.0,
    },
  ]
  let starts = @MotionCore.series_starts(parts)
  assert_eq(starts[0], 0.0)
  let clip = @MotionCore.Series(parts)
  // content 2s at rate 2 => wall 1s
  assert_true((clip.duration() - 1.0).abs() < 1.0e-9)
  let tl = @MotionCore.compile(clip)
  let v = (t : Double) => tl.sample(1, Opacity, t, Num(0.0)).unwrap().num()
  // halfway through wall (0.5s) is full content (1.0 of 2.0) => opacity 0.5
  assert_true((v(0.5) - 0.5).abs() < 1.0e-9)
  assert_true((v(1.0) - 1.0).abs() < 1.0e-9)
}

///|
test "shot playback_rate scales wall span and shot_time" {
  let a : @MotionCore.Shot = {
    name: "a",
    scene: blank_scene(200.0, 150.0),
    events: [],
    duration: 2.0,
    offset: 0.0,
    transition: @MotionCore.Cut,
    playback_rate: 2.0,
    freeze: None,
  }
  let b : @MotionCore.Shot = {
    name: "b",
    scene: blank_scene(200.0, 150.0),
    events: [],
    duration: 2.0,
    offset: 0.0,
    transition: @MotionCore.Cut,
    playback_rate: 0.5,
    freeze: None,
  }
  let comp = @MotionCore.Composition::new("rates", [a, b])
  let starts = comp.starts()
  assert_eq(starts[0], 0.0)
  // a wall = 2/2 = 1; b starts at 1
  assert_true((starts[1] - 1.0).abs() < 1.0e-9)
  // total wall = 1 + 2/0.5 = 5
  assert_true((comp.duration() - 5.0).abs() < 1.0e-9)
  // at composition 0.5 into a: content time 1.0
  assert_true((comp.shot_time(0, 0.5) - 1.0).abs() < 1.0e-9)
  // at composition 1.5 into b (wall local 0.5): content 0.25
  assert_true((comp.shot_time(1, 1.5) - 0.25).abs() < 1.0e-9)
}

///|
test "shot freeze pins content time for the whole wall span" {
  let frozen : @MotionCore.Shot = {
    name: "frozen",
    scene: blank_scene(200.0, 150.0),
    events: [],
    duration: 3.2,
    offset: 0.0,
    transition: @MotionCore.Cut,
    playback_rate: 1.0,
    freeze: Some(0.7),
  }
  let live : @MotionCore.Shot = {
    name: "live",
    scene: blank_scene(200.0, 150.0),
    events: [],
    duration: 3.2,
    offset: 0.0,
    transition: @MotionCore.Cut,
    playback_rate: 1.0,
    freeze: None,
  }
  let comp = @MotionCore.Composition::new("freeze", [frozen, live])
  assert_true((comp.duration() - 6.4).abs() < 1.0e-9)
  // frozen shot: any wall time reports content 0.7
  assert_true((comp.shot_time(0, 0.0) - 0.7).abs() < 1.0e-9)
  assert_true((comp.shot_time(0, 1.5) - 0.7).abs() < 1.0e-9)
  assert_true((comp.shot_time(0, 3.1) - 0.7).abs() < 1.0e-9)
  // live shot starts at 3.2; wall local 0.5 => content 0.5
  assert_true((comp.shot_time(1, 3.7) - 0.5).abs() < 1.0e-9)
}
