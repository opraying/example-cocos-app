///|
priv struct FakeSurface {
  opacity : Map[Int32, Double?]
  paints : Array[(Int32, (Double, Double, Double, Double)?)]
  frames : Array[(Double) -> Unit]
  ops : Ref[Bool]
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn model_frame_of(
  _,
  _id,
) {
  Some((0.0, 0.0, 40.0, 20.0))
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn set_presentation_opacity(
  self,
  id,
  v,
) {
  self.opacity[id] = v
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn set_presentation_transform(
  _,
  _,
  _,
) {
  ()
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn set_presentation_size(
  _,
  _,
  _,
) {
  ()
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn set_presentation_paint_parts(
  self,
  id,
  bg,
  _,
  _,
  _,
) {
  self.paints.push((id, bg))
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn reset_presentation_paint(
  _,
  _,
) {
  ()
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn set_presentation_interactive(
  _,
  _,
  _,
) {
  ()
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn request_frame(
  self,
  cb,
) {
  self.frames.push(cb)
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn reduce_motion(_) {
  false
}

///|
impl @HostDriverCore.PresentationHost for FakeSurface with fn set_motion_ops(
  self,
  ops,
) {
  self.ops.val = ops is Some(_)
}

///|
test "PresentationMotion::attach registers motion ops and drives a PresentationHost" {
  let surface : FakeSurface = {
    opacity: Map([]),
    paints: [],
    frames: [],
    ops: Ref(false),
  }
  let motion = PresentationMotion::attach(surface)
  assert_true(surface.ops.val)
  motion.start(3, [
    @MotionUi.Change::new(
      Opacity,
      from=Scalar(0.0),
      to=Scalar(1.0),
      curve=curve_of_transition(
        @UiHostCore.anim_timing(duration_ms=100.0, easing=Linear),
      ),
    ),
  ])
  // The first sample lands at once and a frame is requested.
  assert_eq(surface.opacity.get(3), Some(Some(0.0)))
  assert_true(surface.frames.length() > 0)
  ignore(motion.advance(0.05))
  match surface.opacity.get(3) {
    Some(Some(v)) => assert_true(v > 0.4 && v < 0.6)
    _ => fail("expected a sampled opacity")
  }
  // Settled: the model opacity is restored.
  assert_false(motion.advance(0.06))
  assert_eq(surface.opacity.get(3), Some(None))
}
