///|
struct Mono {
  em : Double
}

///|
impl Measure for Mono with fn text(self, content, style) {
  {
    width: content.length().to_double() * self.em,
    ascent: style.size * 0.8,
    descent: style.size * 0.2,
  }
}

///|
fn style(align : Align) -> TextStyle {
  { font: "", size: 10.0, weight: 400.0, align, }
}

///|
test "estimate: 0.6 em per character, 1.3 em tall" {
  let m = Measure::text(Estimate::{ }, "abcde", style(Left))
  assert_eq(m.width, 30.0)
  assert_eq(m.height(), 13.0)
}

///|
test "alignment places the measured line in its box" {
  let box = (100.0, 30.0)
  let at = (align : Align) => {
    text_origin(Mono::{ em: 10.0, }, "hello", style(align), box)
  }
  // 5 characters of 10 points: 50 wide, 10 tall.
  assert_eq(at(Left), (0.0, 10.0))
  assert_eq(at(Center), (25.0, 10.0))
  assert_eq(at(Right), (50.0, 10.0))
  // A different measure moves the line: nothing is assumed about the font.
  assert_eq(
    text_origin(Mono::{ em: 4.0, }, "hello", style(Center), box),
    (40.0, 10.0),
  )
  // Wider than the box overflows on both sides when centred.
  assert_eq(
    text_origin(Mono::{ em: 30.0, }, "hello", style(Center), box).0,
    -25.0,
  )
}

///|
test "measure_text re-fits only auto-sized text nodes" {
  let auto = Node::new("auto", Text(style(Center)))
  auto.auto_size = true
  auto.base[Content] = Text("abcd")
  auto.base[Size] = Vec(1.0, 1.0)
  let fixed = Node::new("fixed", Text(style(Center)))
  fixed.base[Content] = Text("abcd")
  fixed.base[Size] = Vec(7.0, 7.0)
  let root = Node::new("root", Group)
  let scene : Scene = {
    size: (10.0, 10.0),
    background: clear,
    nodes: [root, auto, fixed],
    autoplay: { tracks: [], duration: 0.0, index: Map([]), },
    inputs: [],
    layers: [],
    drives: [],
    listeners: [],
    oneshots: [],
  }
  scene.measure_text(Mono::{ em: 10.0, })
  assert_eq(auto.base_value(Size), Vec(40.0, 10.0))
  assert_eq(fixed.base_value(Size), Vec(7.0, 7.0))
}
