///|
test "input events round-trip through the wire" {
  let mods : @UiHostCore.InputModifiers = {
    shift: true,
    control: false,
    alt: true,
    meta: true,
  }
  let evs : Array[@UiHostCore.InputEvent] = [
    Pointer({
      phase: Down,
      x: 12.5,
      y: -3.0,
      button: 0,
      pressed: true,
      clicks: 2,
      mods,
      time_ms: 1234.5,
    }),
    Wheel({
      x: 1.0,
      y: 2.0,
      dx: -4.5,
      dy: 0.25,
      precise: true,
      momentum: false,
      phase: Move,
      mods: @UiHostCore.InputModifiers::none(),
      time_ms: 9.0,
    }),
    Magnify({ x: 3.0, y: 4.0, delta: 0.05, phase: Start, time_ms: 1.0, }),
    Key({ key: ",", down: true, repeat: true, mods, }),
    Key({ key: "ArrowLeft", down: false, repeat: false, mods, }),
    Focus(true),
  ]
  for ev in evs {
    let host = @UiHostCore.HostEvent::input(ev)
    assert_eq(host.as_input(), Some(ev))
  }
  assert_eq(@UiHostCore.InputEvent::decode("p,down,1"), None)
  assert_eq(@UiHostCore.InputModifiers::from_bits(mods.to_bits()), mods)
}

///|
test "wheel capture keeps vertical page scrolling" {
  let none = @UiHostCore.InputModifiers::none()
  let shift = { ..none, shift: true, }
  let h = @UiHostCore.WheelCapture::Horizontal
  assert_false(h.captures(0.0, 10.0, none))
  assert_true(h.captures(8.0, 1.0, none))
  assert_true(h.captures(0.0, 10.0, shift))
  assert_false(@UiHostCore.WheelCapture::Modified.captures(8.0, 0.0, none))
  assert_true(@UiHostCore.WheelCapture::All.captures(0.0, 1.0, none))
  assert_false(@UiHostCore.WheelCapture::Off.captures(9.0, 0.0, shift))
  assert_eq(@UiHostCore.WheelCapture::from_token("horizontal"), Some(h))
}
