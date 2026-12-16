///|
fn make_offscreen_frozen_host() -> (@AppKit.NSWindow, @QuartzCore.CALayer) {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::prohibited(),
    ),
  )
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, 400.0, 300.0),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  let cv = window.content_view().unwrap()
  cv.set_wants_layer(true)
  window.set_alpha_value(0.0)
  window.order_back()
  let root = cv.layer().unwrap()
  let clock = @QuartzCore.CALayer::new()
  clock.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, 400.0, 300.0))
  clock.set_geometry_flipped(true)
  root.add_sublayer(clock)
  (window, clock)
}

///|
fn freeze_clock(
  clock : @QuartzCore.CALayer,
  origin : Double,
  t : Double,
) -> Unit {
  let timing = clock.as_camediatiming()
  timing.set_speed(0.0)
  timing.set_begin_time(0.0)
  timing.set_time_offset(origin + t)
  @QuartzCore.CATransaction::flush()
}

///|
test "CABackend parity: underdamped, critical, overdamped, and play_in springs match Curve::progress within < 0.01" {
  let (window, clock) = make_offscreen_frozen_host()
  defer window.close()
  let test_origin = 1000.0
  let layers : Map[Int32, @QuartzCore.CALayer] = Map([])
  let backend = @MotionCa.CABackend::new(
    fn(id, _ch) { layers.get(id) },
    clock_origin=test_origin,
  )
  let curves : Array[(String, @MotionCurve.Curve)] = [
    ("bouncy (underdamped native CASpring)", @MotionCurve.Curve::bouncy()),
    ("smooth (critical native CASpring)", @MotionCurve.Curve::smooth()),
    (
      "overdamped (zeta=2.0 Hermite keyframes)",
      @MotionCurve.Curve::spring(
        @MotionCore.Spring::new(stiffness=100.0, damping=40.0, mass=1.0),
      ),
    ),
    (
      "soft (play_in=0.3s Hermite keyframes)",
      @MotionCurve.Curve::soft(seconds=0.3),
    ),
    (
      "pop (play_in=0.3s Hermite keyframes)",
      @MotionCurve.Curve::pop(seconds=0.3),
    ),
  ]
  for i, entry in curves {
    let (label, curve) = entry
    let id = (i + 1).to_int()
    let layer = @QuartzCore.CALayer::new()
    layer.set_anchor_point(@CoreFoundation.CGPoint::new(0.0, 0.0))
    layer.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, 100.0, 40.0))
    // Instant final model value = (200, 100); animate residual from (0, 0) -> (200, 100)
    layer.set_position(@CoreFoundation.CGPoint::new(200.0, 100.0))
    clock.add_sublayer(layer)
    layers[id] = layer
    freeze_clock(clock, test_origin, 0.0)
    backend.apply(id, [
      @MotionUi.Change::new(
        Position,
        from=Point(0.0, 0.0),
        to=Point(200.0, 100.0),
        curve~,
        mode=Residual,
      ),
    ])
    let total = curve.total()
    for step in [0.05, 0.15, 0.3, 0.5, 0.75, 0.95] {
      let t = total * step
      freeze_clock(clock, test_origin, t)
      let (px, py, _, _) = backend.presentation_rect(id).unwrap()
      let p = curve.progress(t)
      let want_x = 200.0 * p
      let want_y = 100.0 * p
      // Normalize error against 200pt travel so unit progress error < 0.01 (2.0pt)
      let err_norm = ((px - want_x).abs() / 200.0).max(
        (py - want_y).abs() / 100.0,
      )
      assert_true(
        err_norm < 0.01,
        msg="\{label} at t=\{t}: got (\{px}, \{py}) vs (\{want_x}, \{want_y}), norm err=\{err_norm}",
      )
    }
  }
}

///|
test "CABackend folding & centered affine: >2 additive impulses fold cleanly and scale pivots around center" {
  let (window, clock) = make_offscreen_frozen_host()
  defer window.close()
  let test_origin = 1000.0
  let layer = @QuartzCore.CALayer::new()
  layer.set_anchor_point(@CoreFoundation.CGPoint::new(0.0, 0.0))
  layer.set_bounds(@CoreFoundation.CGRect::new(0.0, 0.0, 80.0, 40.0))
  layer.set_position(@CoreFoundation.CGPoint::new(100.0, 20.0))
  clock.add_sublayer(layer)
  let backend = @MotionCa.CABackend::new(
    fn(_id, _ch) { Some(layer) },
    clock_origin=test_origin,
  )
  let lin = @MotionCurve.Curve::timing(1.0, ease=Linear)
  freeze_clock(clock, test_origin, 0.0)

  // Impulse 1: (0, 20) -> (100, 20)
  backend.apply(1, [
    @MotionUi.Change::new(
      Position,
      from=Point(0.0, 20.0),
      to=Point(100.0, 20.0),
      curve=lin,
      mode=Residual,
    ),
  ])
  assert_eq(backend.active_additive_count(1, Position), 1)

  // Impulse 2: (100, 20) -> (200, 20)
  @QuartzCore.CATransaction::without_actions(fn() {
    layer.set_position(@CoreFoundation.CGPoint::new(200.0, 20.0))
  })
  backend.apply(1, [
    @MotionUi.Change::new(
      Position,
      from=Point(100.0, 20.0),
      to=Point(200.0, 20.0),
      curve=lin,
      mode=Residual,
    ),
  ])
  assert_eq(backend.active_additive_count(1, Position), 2)
  freeze_clock(clock, test_origin, 0.5)
  let (mid_x, _, _, _) = backend.presentation_rect(1).unwrap()
  assert_true((mid_x - 100.0).abs() < 0.5, msg="mid_x=\{mid_x}")

  // Impulse 3 while 2 additive keys exist -> folds to 0 additive keys (1 FromPresentation)
  @QuartzCore.CATransaction::without_actions(fn() {
    layer.set_position(@CoreFoundation.CGPoint::new(300.0, 20.0))
  })
  freeze_clock(clock, test_origin, 0.0)
  backend.apply(1, [
    @MotionUi.Change::new(
      Position,
      from=Point(200.0, 20.0),
      to=Point(300.0, 20.0),
      curve=lin,
      mode=Residual,
    ),
  ])
  assert_eq(backend.active_additive_count(1, Position), 0)

  // Centered affine scale (0.5 -> 1.0) preserves anchorPoint = (0, 0)
  let m_from = @MotionUi.centered_affine(80.0, 40.0, sx=0.5, sy=0.5)
  let m_to = @MotionUi.centered_affine(80.0, 40.0)
  backend.apply(1, [
    @MotionUi.Change::new(
      AffineTransform,
      from=Affine(m_from),
      to=Affine(m_to),
      curve=lin,
    ),
  ])
  freeze_clock(clock, test_origin, 0.5)
  let ap = layer.anchor_point()
  assert_eq((ap.x, ap.y), (0.0, 0.0))
  let pt = layer.presentation_layer().unwrap().transform()
  // At t=0.5, sx=0.75, tx = 40 * (1 - 0.75) = 10, ty = 20 * (1 - 0.75) = 5
  assert_true((pt.m11 - 0.75).abs() < 0.01)
  assert_true((pt.m41 - 10.0).abs() < 0.01)
  assert_true((pt.m42 - 5.0).abs() < 0.01)
}

///|
test "CABackend centered_anchor=true converts UIKit (0.5, 0.5) presentation position to top-left rect" {
  let (window, clock) = make_offscreen_frozen_host()
  defer window.close()
  let test_origin = 1000.0
  let layer = @QuartzCore.CALayer::new()
  layer.set_anchor_point(@CoreFoundation.CGPoint::new(0.5, 0.5))
  layer.set_bounds(@CoreFoundation.CGRect::new(0.0, 0.0, 100.0, 40.0))
  // Final top-left = (200, 100) => center position = (250, 120)
  layer.set_position(@CoreFoundation.CGPoint::new(250.0, 120.0))
  clock.add_sublayer(layer)
  let backend = @MotionCa.CABackend::new(
    fn(_id, _ch) { Some(layer) },
    clock_origin=test_origin,
    centered_anchor=true,
  )
  let lin = @MotionCurve.Curve::timing(1.0, ease=Linear)
  freeze_clock(clock, test_origin, 0.0)
  // Residual from top-left (0, 20) [center (50, 40)] to top-left (200, 100) [center (250, 120)]
  backend.apply(1, [
    @MotionUi.Change::new(
      Position,
      from=Point(50.0, 40.0),
      to=Point(250.0, 120.0),
      curve=lin,
      mode=Residual,
    ),
  ])
  freeze_clock(clock, test_origin, 0.5)
  let (px, py, pw, ph) = backend.presentation_rect(1).unwrap()
  assert_true((px - 100.0).abs() < 0.5, msg="px=\{px}")
  assert_true((py - 60.0).abs() < 0.5, msg="py=\{py}")
  assert_true((pw - 100.0).abs() < 0.5, msg="pw=\{pw}")
  assert_true((ph - 40.0).abs() < 0.5, msg="ph=\{ph}")
}

///|
test "CABackend retire: scheduler arms the deadline, finish_retires finalizes once, cancel drops it" {
  let (window, clock) = make_offscreen_frozen_host()
  defer window.close()
  let layer = @QuartzCore.CALayer::new()
  layer.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, 40.0, 20.0))
  clock.add_sublayer(layer)
  let backend = @MotionCa.CABackend::new(fn(id, _ch) {
    if id == 1 || id == 2 {
      Some(layer)
    } else {
      None
    }
  })
  let delays : Array[Double] = []
  let timers : Array[() -> Unit] = []
  backend.set_scheduler(
    Some(fn(delay, cb) {
      delays.push(delay)
      timers.push(cb)
    }),
  )
  let fade = [
    @MotionUi.Change::new(
      Opacity,
      from=Scalar(1.0),
      to=Scalar(0.0),
      curve=@MotionCurve.Curve::soft(seconds=0.2),
    ),
  ]
  let finalized = Ref(0)
  assert_true(backend.retire(1, fade[:], fn() { finalized.val += 1 }))
  assert_eq(backend.pending_retire_count(), 1)
  // The deadline timer is armed past the exit (total + slack).
  assert_eq(delays.length(), 1)
  assert_true(delays[0] > 0.2 && delays[0] < 1.0)
  // A timer that fires before the deadline leaves the retire pending.
  timers[0]()
  assert_eq(backend.pending_retire_count(), 1)
  backend.finish_retires()
  assert_eq(finalized.val, 1)
  assert_eq(backend.pending_retire_count(), 0)
  backend.finish_retires()
  assert_eq(finalized.val, 1)
  // Cancel drops a pending retire without finalizing (the caller tears down).
  let cancelled = Ref(0)
  assert_true(backend.retire(2, fade[:], fn() { cancelled.val += 1 }))
  backend.cancel(2)
  backend.finish_retires()
  assert_eq(cancelled.val, 0)
  assert_eq(backend.pending_retire_count(), 0)
}

///|
test "Wave5C [P1-3]: CABackend::cancel skips inactive nodes with 0 resolve_layer calls" {
  let (window, clock) = make_offscreen_frozen_host()
  defer window.close()
  let layer = @QuartzCore.CALayer::new()
  layer.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, 40.0, 20.0))
  clock.add_sublayer(layer)
  let resolves = Ref(0)
  let backend = @MotionCa.CABackend::new(
    fn(id, _ch) {
      resolves.val += 1
      if id == 1 {
        Some(layer)
      } else {
        None
      }
    },
    clock_origin=1000.0,
  )
  // Untouched node 99 must exit O(1) without touching resolve_layer.
  backend.cancel(99)
  assert_eq(resolves.val, 0)

  // Direct apply registers node 1 so cancel clears it, and a second cancel is O(1).
  backend.apply(1, [
    @MotionUi.Change::new(
      Opacity,
      from=Scalar(0.0),
      to=Scalar(1.0),
      curve=@MotionCurve.Curve::timing(0.2, ease=Linear),
    ),
  ])
  let after_apply = resolves.val
  assert_true(after_apply > 0)
  backend.cancel(1)
  assert_true(resolves.val > after_apply)
  let after_cancel = resolves.val
  backend.cancel(1)
  assert_eq(resolves.val, after_cancel)
}
