///|
test "cross-watch is_available matches watchos and form_factor_wire=watch" {
  assert_true(@watch.is_available("watchos"))
  assert_true(@watch.is_available("android", form_factor_wire="watch"))
  assert_false(@watch.is_available("android", form_factor_wire="phone"))
  assert_false(@watch.is_available("android"))
  assert_false(@watch.is_available("ios"))
  assert_true(@watch.is_watch_form_factor("watchos", "phone"))
  assert_true(@watch.is_watch_form_factor("android", "watch"))
  assert_false(@watch.is_watch_form_factor("android", "phone"))
}

///|
test "cross-watch compact components construct valid ViewNode trees" {
  let badge = @watch.complication_badge("BPM", "72", id="bpm")
  let picker = @watch.rotary_crown_picker("Goal", "10k", id="goal")
  let alias_picker = @watch.digital_crown_picker("Goal", "10k", id="goal")
  let card = @watch.glance_card("Steps", "4,200", detail="+12%", id="steps")
  let stack : @Ui.ViewNode[Unit, @Ui.NoEnv] = @watch.watch_face_stack(
    "Today",
    children=[badge, picker, alias_picker, card],
    id="face",
  )
  ignore(stack)
}
