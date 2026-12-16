///|
struct Wide {}

///|
impl @Motion.Measure for Wide with fn text(_, content, style) {
  {
    width: content.length().to_double() * style.size,
    ascent: style.size,
    descent: 0.0,
  }
}

///|
test "text without a box is sized by the builder's measure" {
  let s = @Motion.scene(width=100, height=100, measure=Wide::{ })
  let t = s.text("abc", size=10, name="t")
  let u = s.text("abc", size=10, box=(5, 5), name="u")
  let scene = s.build()
  assert_eq(scene.nodes[t.id].base_value(Size), Vec(30.0, 10.0))
  assert_eq(scene.nodes[u.id].base_value(Size), Vec(5.0, 5.0))
  assert_true(scene.nodes[t.id].auto_size)
  assert_false(scene.nodes[u.id].auto_size)
  // The default is the estimate: 0.6 em per character, 1.3 em tall.
  let d = @Motion.scene(width=100, height=100)
  let e = d.text("abc", size=10, name="e")
  let est = d.build()
  assert_eq(est.nodes[e.id].base_value(Size), Vec(18.0, 13.0))
  // A scene measured later follows the new measure.
  scene.measure_text(Wide::{ })
  est.measure_text(Wide::{ })
  assert_eq(est.nodes[e.id].base_value(Size), Vec(30.0, 10.0))
}
