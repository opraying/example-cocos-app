///|
/// Mid-timeline scrub of progress-ring must present the driven percentage,
/// not the initial "0%" model of a discrete Words window.
test "progress-ring CA percent matches core at mid-scrub t=2.43" {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::prohibited(),
    ),
  )
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, 320.0, 320.0),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  defer window.close()
  let cv = window.content_view().unwrap()
  cv.set_wants_layer(true)
  window.set_alpha_value(0.0)
  window.order_back()
  let root = cv.layer().unwrap()

  let example = @MotionExamples.find("progress-ring").unwrap()
  let stage = @MotionCa.Stage::new(example.scene, offscreen=true)
  root.add_sublayer(stage.container)

  let t = 2.43
  ignore(stage.replay_live(example.script, t))
  let player = @MotionCore.Player::new(example.scene)
  for e in example.script {
    if e.at <= t {
      player.send(e)
    }
  }
  let frame = player.frame(t)
  let want = frame.find("ring.percent").unwrap().content
  assert_true(want != "0%", msg="core percent at 2.43 is \{want}")

  @QuartzCore.CATransaction::begin()
  @QuartzCore.CATransaction::set_disable_actions(true)
  stage.show(frame)
  stage.sync_words(frame)
  @QuartzCore.CATransaction::commit()
  @QuartzCore.CATransaction::flush()
  stage.seek(t)
  @QuartzCore.CATransaction::flush()

  let errors = @MotionCa.Errors::new()
  stage.measure(frame, errors, native_only=false)
  assert_eq(
    errors.flags,
    0,
    msg="presentation mismatches at t=2.43 (want \{want})",
  )
}
