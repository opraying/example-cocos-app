///|
/// Tap/drag semantics the gpu node's pan wiring depends on
/// (`build_engine_page` sets `PanEnabled(true)` + `PanThreshold(0.0)`;
/// `on_event` maps Pan phases via `pan_kind` into `post_pointer`).
///
/// Verified upstream (UiHostCore `PanRecognizer`): with the default
/// threshold (10.0) `on_down` only tracks, and a tap's `on_up`
/// returns None because the gesture was never claimed — taps would
/// be swallowed. Threshold 0 claims on down (Start), so a tap is
/// Start+End and a drag is Start/Move.../End, matching the Director
/// PointerDown/Up(+Move) sequence fireworks (tap-to-launch) and
/// three (drag-to-orbit) consume.

test "pan: threshold 0 tap yields Start+End, drag yields Move, cancel claims" {
  let rec = @UiHostCore.PanRecognizer::new(
    config=@UiHostCore.PanConfig::make(threshold=0.0),
  )
  match rec.on_down(100.0, 200.0, 0.0) {
    Some((phase, g)) => {
      assert_eq(phase, @UiHostCore.PanPhase::Start)
      assert_eq(g.move_x, 100.0)
      assert_eq(g.move_y, 200.0)
      assert_eq(g.x0, 100.0)
      assert_eq(g.y0, 200.0)
    }
    None => fail("threshold-0 on_down must emit Start immediately")
  }
  match rec.on_move(150.0, 220.0, 16.0) {
    Some((phase, g)) => {
      assert_eq(phase, @UiHostCore.PanPhase::Move)
      assert_eq(g.move_x, 150.0)
      assert_eq(g.move_y, 220.0)
      assert_eq(g.dx, 50.0)
      assert_eq(g.dy, 20.0)
    }
    None => fail("claimed on_move must emit Move")
  }
  match rec.on_up(150.0, 220.0, 32.0) {
    Some((phase, _)) => assert_eq(phase, @UiHostCore.PanPhase::End)
    None => fail("claimed on_up must emit End")
  }
  // Re-press and cancel while claimed.
  ignore(rec.on_down(10.0, 10.0, 100.0))
  match rec.cancel() {
    Some((phase, _)) => assert_eq(phase, @UiHostCore.PanPhase::Cancel)
    None => fail("claimed cancel must emit Cancel")
  }
}

///|
test "pan: default threshold swallows a tap (why gpu node sets 0.0)" {
  let rec = @UiHostCore.PanRecognizer::new()
  assert_true(rec.on_down(100.0, 200.0, 0.0) is None)
  assert_true(rec.on_up(100.0, 200.0, 16.0) is None)
  // ...but claims once movement crosses the threshold.
  ignore(rec.on_down(100.0, 200.0, 100.0))
  match rec.on_move(100.0, 215.0, 116.0) {
    Some((phase, _)) => assert_eq(phase, @UiHostCore.PanPhase::Start)
    None => fail("crossing default threshold must emit Start")
  }
}

///|
test "pan_kind: phases map to post_pointer kinds" {
  assert_eq(pan_kind(@UiHostCore.PanPhase::Start), 0)
  assert_eq(pan_kind(@UiHostCore.PanPhase::Move), 1)
  assert_eq(pan_kind(@UiHostCore.PanPhase::End), 2)
  assert_eq(pan_kind(@UiHostCore.PanPhase::Cancel), 3)
}
