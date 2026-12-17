///|
fn stream_log() -> (@UiHostCore.InputStream, Array[String]) {
  let log : Array[String] = []
  let s = @UiHostCore.InputStream::new(fn(ev) {
    match ev.as_input() {
      Some(Pointer(p)) =>
        log.push(
          "\{p.phase.to_token()} \{p.x},\{p.y} pressed=\{p.pressed} clicks=\{p.clicks}",
        )
      Some(Wheel(w)) => log.push("wheel \{w.dx},\{w.dy}")
      Some(Magnify(m)) => log.push("magnify \{m.delta}")
      Some(Key(k)) => log.push("key \{k.key} down=\{k.down}")
      Some(Focus(f)) => log.push("focus \{f}")
      None => log.push("?")
    }
  })
  (s, log)
}

///|
test "hover enters once, leaves when the pointer moves out of the bounds" {
  let (s, log) = stream_log()
  s.set_bounds(100.0, 50.0)
  s.pointer(Move, 10.0, 10.0)
  s.pointer(Enter, 10.0, 10.0)
  s.pointer(Move, 20.0, 10.0)
  s.pointer(Move, 120.0, 10.0)
  s.pointer(Move, 130.0, 10.0)
  s.pointer(Leave, 130.0, 10.0)
  assert_eq(log, [
    "enter 10,10 pressed=false clicks=0", "move 10,10 pressed=false clicks=0", "move 20,10 pressed=false clicks=0",
    "leave 120,10 pressed=false clicks=0",
  ])
}

///|
test "a drag reports outside the node and leaves after the release" {
  let (s, log) = stream_log()
  s.set_bounds(100.0, 50.0)
  s.pointer(Down, 10.0, 10.0, time_ms=0.0)
  s.pointer(Move, 150.0, 10.0)
  s.pointer(Leave, 150.0, 10.0)
  s.pointer(Up, 160.0, 10.0, time_ms=50.0)
  assert_eq(log, [
    "enter 10,10 pressed=false clicks=0", "down 10,10 pressed=true clicks=1", "move 150,10 pressed=true clicks=0",
    "up 160,10 pressed=false clicks=1", "leave 160,10 pressed=false clicks=0",
  ])
  assert_false(s.inside())
}

///|
test "a drag that comes back stays inside" {
  let (s, log) = stream_log()
  s.pointer(Enter, 5.0, 5.0)
  s.pointer(Down, 5.0, 5.0)
  s.pointer(Leave, 5.0, -1.0)
  s.pointer(Enter, 5.0, 5.0)
  s.pointer(Up, 5.0, 5.0)
  assert_eq(log.length(), 3)
  assert_true(s.inside())
}

///|
test "click counts come from the platform or from time and distance" {
  let (s, log) = stream_log()
  s.pointer(Down, 10.0, 10.0, time_ms=0.0)
  s.pointer(Up, 10.0, 10.0, time_ms=40.0)
  s.pointer(Down, 12.0, 11.0, time_ms=200.0)
  s.pointer(Up, 12.0, 11.0, time_ms=240.0)
  s.pointer(Down, 12.0, 11.0, time_ms=1000.0)
  s.pointer(Down, 40.0, 11.0, time_ms=1100.0, clicks=3)
  let downs = log.filter(l => l.has_prefix("down"))
  assert_eq(downs, [
    "down 10,10 pressed=true clicks=1", "down 12,11 pressed=true clicks=2", "down 12,11 pressed=true clicks=1",
    "down 40,11 pressed=true clicks=3",
  ])
}

///|
test "wheel capture, keys and focus" {
  let (s, log) = stream_log()
  assert_false(s.wheel(0.0, 0.0, 0.0, -30.0))
  assert_true(s.wheel(0.0, 0.0, 20.0, 1.0))
  s.set_wheel_capture(All)
  assert_true(s.wheel(0.0, 0.0, 0.0, -30.0))
  s.magnify(1.0, 1.0, 0.25)
  assert_false(s.key("Tab"))
  assert_false(s.key(""))
  assert_true(s.key("ArrowLeft"))
  s.focus(true)
  s.focus(true)
  s.pointer(Down, 1.0, 1.0)
  s.focus(false)
  assert_false(s.pressed())
  assert_eq(log, [
    "wheel 20,1", "wheel 0,-30", "magnify 0.25", "key ArrowLeft down=true", "focus true",
    "enter 1,1 pressed=false clicks=0", "down 1,1 pressed=true clicks=1", "focus false",
  ])
  let none = @UiHostCore.InputModifiers::none()
  assert_true(@UiHostCore.input_key_moves_view("ArrowDown", none))
  assert_false(
    @UiHostCore.input_key_moves_view("ArrowDown", { ..none, meta: true, }),
  )
  assert_false(@UiHostCore.input_key_moves_view("a", none))
}
