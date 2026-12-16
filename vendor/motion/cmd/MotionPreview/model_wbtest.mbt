///|
fn sample_scene() -> @MotionCore.Scene {
  let s = @Motion.scene(width=100, height=100)
  ignore(s.bool("on", init=true))
  ignore(s.number("amount", min=-2.0, max=4.0, init=1.0))
  ignore(s.trigger("pop"))
  ignore(s.choice("mode", ["a", "b", "c"], init="b"))
  s.build()
}

///|
test "controls follow the input kinds" {
  let list = controls(sample_scene())
  let text = list.map(c => {
    match c {
      Check(name~, init~, ..) => "check \{name} \{init}"
      Slider(name~, min~, max~, init~, ..) =>
        "slider \{name} \{min}..\{max} \{init}"
      Button(name~, ..) => "button \{name}"
      Segments(name~, cases~, init~, ..) =>
        "segments \{name} \{cases.join(",")} \{init}"
    }
  })
  assert_eq(text, [
    "check on true", "slider amount -2..4 1", "button pop", "segments mode a,b,c 1",
  ])
}

///|
test "widget changes become actions" {
  let list = controls(sample_scene())
  assert_true(list[0].action(0.0) == SetBool(0, false))
  assert_true(list[1].action(9.0) == SetNumber(1, 4))
  assert_true(list[2].action(1.0) == Fire(2))
  assert_true(list[3].action(2.0) == SetChoice(3, 2))
}

///|
test "values parse by input kind" {
  let scene = sample_scene()
  assert_true(parse_action(scene, "on", "off") == Some(SetBool(0, false)))
  assert_true(parse_action(scene, "amount", "2.5") == Some(SetNumber(1, 2.5)))
  assert_true(parse_action(scene, "mode", "c") == Some(SetChoice(3, 2)))
  assert_true(parse_action(scene, "mode", "1") == Some(SetChoice(3, 1)))
  assert_true(parse_action(scene, "mode", "z") == None)
  assert_true(parse_action(scene, "amount", "x") == None)
  assert_true(parse_action(scene, "nope", "1") == None)
}

///|
test "state file round trip" {
  let saved : Saved = {
    example: "toggle",
    time: 1.25,
    speed: 0.5,
    playing: false,
    inputs: [("on", "true"), ("amount", "2.5")],
    window: Some((120.0, 80.0)),
  }
  let back = Saved::decode(saved.encode())
  assert_eq(back.example, "toggle")
  assert_eq(back.time, 1.25)
  assert_eq(back.speed, 0.5)
  assert_eq(back.playing, false)
  assert_eq(back.inputs, [("on", "true"), ("amount", "2.5")])
  assert_eq(back.window, Some((120.0, 80.0)))
  assert_eq(Saved::decode("").example, "")
}

///|
test "clock advances, scales by speed and reports the end" {
  let clock = Clock::new(2.0)
  assert_false(clock.advance(0.5))
  clock.speed = 0.5
  assert_false(clock.advance(1.0))
  assert_eq(clock.t, 1.0)
  clock.speed = 1.0
  assert_true(clock.advance(1.5))
  assert_eq(clock.t, 2.0)
  clock.playing = false
  clock.t = 0.5
  assert_false(clock.advance(5.0))
  assert_eq(clock.t, 0.5)
  clock.seek(9.0)
  assert_eq(clock.t, 2.0)
  assert_eq(speed_index(0.5), 1)
}

///|
test "restart keeps input values and restores them after a rebuild" {
  // Empty-script example so interactive history is not mixed with demo clicks.
  let example = find_item("inputs").unwrap()
  let session = Session::new(example)
  session.clock.seek(0.2)
  session.act(SetBool(2, true)) // glow
  session.clock.seek(1.0)
  assert_eq(
    session
    .values()
    .search_by(kv => kv.0 == "glow")
    .map(i => session.values()[i].1),
    Some("true"),
  )
  session.restart()
  assert_eq(session.clock.t, 0.0)
  assert_eq(
    session
    .values()
    .search_by(kv => kv.0 == "glow")
    .map(i => session.values()[i].1),
    Some("true"),
  )
  let again = Session::new(example)
  again.restore([("glow", "true")])
  assert_eq(
    again.values().search_by(kv => kv.0 == "glow").map(i => again.values()[i].1),
    Some("true"),
  )
}

///|
test "editing the past drops later events" {
  let session = Session::new(find_item("inputs").unwrap())
  session.clock.seek(1.0)
  session.act(SetBool(2, true)) // glow on at t=1
  session.clock.seek(0.5)
  session.act(SetNumber(0, 1.2)) // size at t=0.5 drops later glow
  assert_eq(session.events.length(), 1)
  session.clock.seek(1.0)
  let vals = session.values()
  assert_eq(
    vals.search_by(kv => kv.0 == "glow").map(i => vals[i].1),
    Some("false"),
  )
  assert_true(vals.search_by(kv => kv.0 == "size") is Some(_))
}
