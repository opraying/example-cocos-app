///|
priv struct FakeHost {
  frames : Map[Int32, (Double, Double, Double, Double)]
  opacity : Map[Int32, Double?]
  opacity_log : Array[(Int32, Double?)]
  transform_log : Array[
    (Int32, (Double, Double, Double, Double, Double, Double)?),
  ]
  size_log : Array[(Int32, (Double, Double)?)]
  paint_log : Array[(Int32, (Double, Double, Double, Double)?)]
  reset_paint_log : Array[Int32]
  interactive : Map[Int32, Bool]
  pending : Array[(Double) -> Unit]
  reduce : Ref[Bool]
}

///|
fn FakeHost::new() -> FakeHost {
  {
    frames: Map([]),
    opacity: Map([]),
    opacity_log: [],
    transform_log: [],
    size_log: [],
    paint_log: [],
    reset_paint_log: [],
    interactive: Map([]),
    pending: [],
    reduce: { val: false, },
  }
}

///|
fn FakeHost::target(self : FakeHost) -> @HostMotionSampler.PresentationTarget {
  {
    model_frame: fn(id) { self.frames.get(id) },
    set_opacity: fn(id, v) {
      self.opacity[id] = v
      self.opacity_log.push((id, v))
    },
    set_transform: fn(id, m) { self.transform_log.push((id, m)) },
    set_size: fn(id, s) { self.size_log.push((id, s)) },
    set_paint: fn(id, bg, _r, _bw, _bc) { self.paint_log.push((id, bg)) },
    reset_paint: fn(id) { self.reset_paint_log.push(id) },
    set_interactive: fn(id, on) { self.interactive[id] = on },
    request_frame: fn(cb) { self.pending.push(cb) },
    reduce_motion: fn() { self.reduce.val },
  }
}

///|
/// Run the queued frame callbacks at `now_ms`; returns how many ran.
fn FakeHost::pump(self : FakeHost, now_ms : Double) -> Int32 {
  let batch = self.pending.copy()
  self.pending.clear()
  for cb in batch {
    cb(now_ms)
  }
  batch.length()
}

///|
fn last_offset_x(fake : FakeHost, id : Int32) -> Double? {
  for i = fake.transform_log.length() - 1; i >= 0; i = i - 1 {
    let (nid, m) = fake.transform_log[i]
    if nid == id {
      return match m {
        Some((_, _, _, _, e, _)) => Some(e)
        None => Some(0.0)
      }
    }
  }
  None
}

///|
test "frame motion: TransformMatrix offset runs from the old rect to the model and settles" {
  let fake = FakeHost::new()
  let motion = @HostMotionSampler.PresentationMotion::new(fake.target())
  let ops = motion.motion_ops()
  // The session already wrote the model frame (x = 200) before animating.
  fake.frames[5] = (200.0, 0.0, 100.0, 40.0)
  (ops.animate_frame)(
    5,
    @Taffy.Rect::new(x=0.0, y=0.0, w=100.0, h=40.0),
    @Taffy.Rect::new(x=200.0, y=0.0, w=100.0, h=40.0),
    @UiHostCore.anim_timing(duration_ms=100.0, easing=Linear),
  )
  // First frame shows the old position right away (offset -200), no flash.
  assert_eq(last_offset_x(fake, 5), Some(-200.0))
  assert_eq(fake.pending.length(), 1)
  assert_true(motion.has_active())
  assert_eq(motion.stats().frame_anims, 1)
  // t = 0 tick (dt = 1/60 s), then 50 ms later: half way.
  ignore(fake.pump(1000.0))
  ignore(fake.pump(1000.0 + 50.0 - 1000.0 / 60.0))
  let mid = last_offset_x(fake, 5).unwrap()
  assert_true(mid > -110.0 && mid < -90.0)
  match (ops.presentation_frame)(5) {
    Some(r) => assert_true(r.x > 90.0 && r.x < 110.0)
    None => fail("expected a presentation frame")
  }
  // Drive to the end: the transform is cleared and the clock stops asking.
  let mut t = 1050.0
  while fake.pending.length() > 0 && t < 3000.0 {
    ignore(fake.pump(t))
    t = t + 16.0
  }
  assert_eq(fake.pending.length(), 0)
  assert_eq(fake.transform_log[fake.transform_log.length() - 1], (5, None))
  assert_false(motion.has_active())
  let st = motion.stats()
  assert_true(st.frames >= 5)
  assert_true(st.samples >= 5)
  assert_eq(st.active, 0)
  assert_true(st.peak_active >= 1)
}

///|
test "spring frame motion keeps sampling until the spring settles" {
  let fake = FakeHost::new()
  let motion = @HostMotionSampler.PresentationMotion::new(fake.target())
  let ops = motion.motion_ops()
  fake.frames[9] = (120.0, 0.0, 60.0, 2.0)
  (ops.animate_frame)(
    9,
    @Taffy.Rect::new(x=0.0, y=0.0, w=60.0, h=2.0),
    @Taffy.Rect::new(x=120.0, y=0.0, w=60.0, h=2.0),
    @UiHostCore.anim_spring(stiffness=320.0, damping=30.0),
  )
  let xs : Array[Double] = []
  let mut t = 0.0
  while fake.pending.length() > 0 && t < 5000.0 {
    ignore(fake.pump(t))
    match last_offset_x(fake, 9) {
      Some(e) => xs.push(e)
      None => ()
    }
    t = t + 16.0
  }
  // Monotone-ish approach from -120 to 0 through intermediate values.
  assert_true(xs.length() > 10)
  assert_true(xs.iter().any(fn(e) { e < -30.0 && e > -90.0 }))
  assert_eq(xs[xs.length() - 1], 0.0)
  assert_false(motion.has_active())
}

///|
test "presence: fade enter restores model opacity; retire finalizes after the exit" {
  let fake = FakeHost::new()
  let motion = @HostMotionSampler.PresentationMotion::new(fake.target())
  let ops = motion.motion_ops()
  fake.frames[3] = (0.0, 0.0, 80.0, 30.0)
  let tr = @UiHostCore.anim_timing(duration_ms=200.0, easing=Linear)
  (ops.animate_presence_enter)(3, Fade, tr)
  assert_eq(fake.opacity.get(3), Some(Some(0.0)))
  ignore(fake.pump(0.0))
  ignore(fake.pump(100.0 - 1000.0 / 60.0))
  match fake.opacity.get(3) {
    Some(Some(v)) => assert_true(v > 0.4 && v < 0.6)
    _ => fail("expected a sampled opacity")
  }
  let mut t = 120.0
  while fake.pending.length() > 0 && t < 2000.0 {
    ignore(fake.pump(t))
    t = t + 16.0
  }
  // Settled: model opacity restored (None), not a hard-coded 1.0.
  assert_eq(fake.opacity.get(3), Some(None))
  // Exit.
  let finalized : Ref[Int32] = { val: 0, }
  let accepted = (ops.retire_node)(3, Fade, tr, fn() { finalized.val += 1 })
  assert_true(accepted)
  assert_eq(fake.interactive.get(3), Some(false))
  assert_eq(fake.opacity.get(3), Some(Some(1.0)))
  ignore(fake.pump(5000.0))
  assert_eq(finalized.val, 0)
  let mut t2 = 5016.0
  while fake.pending.length() > 0 && t2 < 7000.0 {
    ignore(fake.pump(t2))
    t2 = t2 + 16.0
  }
  assert_eq(finalized.val, 1)
  let st = motion.stats()
  assert_eq((st.enter_anims, st.retire_anims), (1, 1))
}

///|
test "slide enter offsets by (dx, dy) relative to the model, not absolute" {
  let fake = FakeHost::new()
  let motion = @HostMotionSampler.PresentationMotion::new(fake.target())
  let ops = motion.motion_ops()
  fake.frames[4] = (300.0, 500.0, 120.0, 30.0)
  (ops.animate_presence_enter)(
    4,
    Slide(dx=0.0, dy=12.0),
    @UiHostCore.anim_timing(duration_ms=100.0, easing=Linear),
  )
  match fake.transform_log[fake.transform_log.length() - 1] {
    (4, Some((_, _, _, _, e, f))) => {
      assert_eq(e, 0.0)
      assert_eq(f, 12.0)
    }
    _ => fail("expected an initial slide offset")
  }
  match (ops.presentation_frame)(4) {
    Some(r) => assert_eq((r.x, r.y), (300.0, 512.0))
    None => fail("expected a presentation frame")
  }
}

///|
test "reduce motion snaps: no writes, retire declines" {
  let fake = FakeHost::new()
  fake.reduce.val = true
  let motion = @HostMotionSampler.PresentationMotion::new(fake.target())
  let ops = motion.motion_ops()
  fake.frames[1] = (50.0, 0.0, 10.0, 10.0)
  let tr = @UiHostCore.anim_timing(duration_ms=200.0, easing=Linear)
  (ops.animate_frame)(
    1,
    @Taffy.Rect::new(x=0.0, y=0.0, w=10.0, h=10.0),
    @Taffy.Rect::new(x=50.0, y=0.0, w=10.0, h=10.0),
    tr,
  )
  (ops.animate_presence_enter)(1, Fade, tr)
  assert_false((ops.retire_node)(1, Fade, tr, fn() { () }))
  assert_eq(fake.transform_log.length(), 0)
  assert_eq(fake.opacity_log.length(), 0)
  assert_eq(fake.pending.length(), 0)
  assert_eq(motion.stats().frame_anims, 0)
}

///|
test "UiHostSession layout motion drives PresentationMotion size writes" {
  let fake = FakeHost::new()
  let motion = @HostMotionSampler.PresentationMotion::new(fake.target())
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=300.0,
    viewport_h=200.0,
  )
  mock.set_motion_ops(Some(motion.motion_ops()))
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  session.begin_batch()
  let box = session.create_node(VStack)
  session.set_prop(box, Width(80.0))
  session.set_prop(box, Height(40.0))
  session.set_prop(
    box,
    CustomProp(
      "__motion_transition",
      Str(@UiHostCore.anim_timing(duration_ms=100.0, easing=Linear).encode()),
    ),
  )
  session.set_prop(box, CustomProp("__motion_layout", Bool(true)))
  session.insert_before(session.root_node().id, box)
  session.end_batch()
  let nid = session.host_node_of(box).unwrap()
  match mock.frame_of(nid) {
    Some(r) => fake.frames[nid] = (r.x, r.y, r.w, r.h)
    None => fail("missing mock frame")
  }
  session.begin_batch()
  session.set_prop(box, Height(120.0))
  session.end_batch()
  assert_eq(motion.stats().frame_anims, 1)
  // Initial presentation keeps the old height (40) while the model is 120.
  assert_eq(
    fake.size_log[fake.size_log.length() - 1],
    (nid, Some((80.0, 40.0))),
  )
  ignore(fake.pump(0.0))
  ignore(fake.pump(50.0 - 1000.0 / 60.0))
  match fake.size_log[fake.size_log.length() - 1] {
    (_, Some((_, h))) => assert_true(h > 70.0 && h < 90.0)
    _ => fail("expected an in-flight size")
  }
  let mut t = 60.0
  while fake.pending.length() > 0 && t < 2000.0 {
    ignore(fake.pump(t))
    t = t + 16.0
  }
  assert_eq(fake.size_log[fake.size_log.length() - 1], (nid, None))
  session.dispose()
}
