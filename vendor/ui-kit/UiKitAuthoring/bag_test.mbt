///|
test "PropBag: typed reads accept guest wire forms; equality is by value" {
  let b = @spec.PropBag::of([
    ("n", Str("2.5")),
    ("flag", Str("1")),
    ("items", Str("[\"a\",[\"b\",\"B\"],{\"value\":\"c\",\"title\":\"C\"}]")),
  ])
  assert_eq(b.num("n"), 2.5)
  assert_true(b.bool("flag"))
  assert_eq(@UiKitAuthoring.bag_pairs(b, "items"), [
    ("a", "a"),
    ("b", "B"),
    ("c", "C"),
  ])
  assert_true(b.set("x", Bool(true)) == b.set("x", Bool(true)))
  assert_true(b.set("x", Bool(true)) != b)
  assert_eq(b.json("missing"), None)
}

///|
test "bag_command: toggles, clamps, validates (shared guest/agent interpreter)" {
  let sw = @spec.PropBag::of([("checked", Bool(false))])
  let out = @UiKitAuthoring.bag_command("Switch", sw, "toggle", "").unwrap()
  assert_eq(out.result, "true")
  assert_eq(out.patch, [("checked", Bool(true))])
  assert_eq(out.events, [("change", [Bool(true)])])
  let sl = @spec.PropBag::of([("min", Num(0.0)), ("max", Num(10.0))])
  let s2 = @UiKitAuthoring.bag_command("Slider", sl, "setValue", "42").unwrap()
  assert_eq(s2.result, "10")
  assert_true(
    @UiKitAuthoring.bag_command("Slider", sl, "set_value", "x")
    is Err(BadCommandArgs(_)),
  )
  assert_true(
    @UiKitAuthoring.bag_command("Switch", sw, "set_checked", "maybe")
    is Err(BadCommandArgs(_)),
  )
  let tg = @spec.PropBag::of([("selected_ids", Str("[\"a\"]"))])
  let t2 = @UiKitAuthoring.bag_command("ToggleGroup", tg, "toggle", "a").unwrap()
  assert_eq(t2.result, "false")
  assert_eq(t2.patch[0], ("selected_ids", Str("[]")))
  let pr = @UiKitAuthoring.bag_command(
    "Button",
    @spec.PropBag::of([("disabled", Bool(true))]),
    "press",
    "",
  ).unwrap()
  assert_eq(pr.events, [])
  assert_true(
    @UiKitAuthoring.bag_command("Badge", sw, "explode", "")
    is Err(UnsupportedCommand(_)),
  )
}
