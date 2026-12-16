///|
fn style(
  font : String,
  size : Double,
  weight~ : Double = 400.0,
) -> @MotionCore.TextStyle {
  { font, size, weight, align: Center, }
}

///|
test "coretext: widths are sane and scale with the font size" {
  let m = CoreTextMeasure::new()
  let w = (content : String, s : @MotionCore.TextStyle) => {
    m.measure(content, s).width
  }
  let hello = style("Helvetica", 20.0)
  // Helvetica "Hello" at 20 pt is about 44 pt wide.
  assert_true(w("Hello", hello) > 40.0 && w("Hello", hello) < 48.0)
  assert_true(w("Hello world", hello) > w("Hello", hello))
  assert_eq(w("", hello), 0.0)
  let double = w("Hello", style("Helvetica", 40.0))
  assert_true((double / w("Hello", hello) - 2.0).abs() < 0.02)
  // Proportional vs fixed pitch.
  assert_true(w("iiii", hello) < w("WWWW", hello))
  let mono = style("Menlo", 20.0)
  assert_true((w("iiii", mono) - w("WWWW", mono)).abs() < 1.0e-6)
  assert_true((w("iiii", mono) - 4.0 * w("i", mono)).abs() < 1.0e-6)
  // The system font (empty name) measures too, and bolder is not narrower.
  let regular = w("Onboarding", style("", 17.0))
  let bold = w("Onboarding", style("", 17.0, weight=700.0))
  assert_true(regular > 60.0 && regular < 120.0)
  assert_true(bold >= regular)
  // A line is about one em plus: ascent and descent are positive.
  let line = m.measure("Hg", hello)
  assert_true(line.ascent > 10.0 && line.descent > 2.0)
  assert_true(line.height() >= 20.0 && line.height() < 30.0)
}

///|
test "coretext: alignment uses the measured width" {
  let m = CoreTextMeasure::new()
  let s = style("Helvetica", 20.0)
  let w = m.measure("Hello", s).width
  let box = (200.0, 40.0)
  let at = (align : @MotionCore.Align) => {
    @MotionCore.text_origin(m, "Hello", { ..s, align, }, box)
  }
  assert_eq(at(Left).0, 0.0)
  assert_true((at(Center).0 - (200.0 - w) / 2.0).abs() < 1.0e-9)
  assert_true((at(Right).0 - (200.0 - w)).abs() < 1.0e-9)
  let h = m.measure("Hello", s).height()
  assert_true((at(Center).1 - (40.0 - h) / 2.0).abs() < 1.0e-9)
  // The estimate is off for real fonts: that is what measuring fixes.
  let guess = @MotionCore.Measure::text(@MotionCore.Estimate::{ }, "Hello", s).width
  assert_true((guess - w).abs() > 1.0)
}

///|
test "coretext: auto-sized text is fitted to the measured line" {
  let sc = @MotionCore.Node::new("t", Text(style("Helvetica", 20.0)))
  sc.auto_size = true
  sc.base[Content] = Text("Hello")
  let scene : @MotionCore.Scene = {
    size: (10.0, 10.0),
    background: @MotionCore.clear,
    nodes: [@MotionCore.Node::new("root", Group), sc],
    autoplay: { tracks: [], duration: 0.0, index: Map([]), },
    inputs: [],
    layers: [],
    drives: [],
    listeners: [],
    oneshots: [],
  }
  let m = CoreTextMeasure::new()
  scene.measure_text(m)
  let line = m.measure("Hello", style("Helvetica", 20.0))
  assert_eq(sc.base_value(Size), Vec(line.width, line.height()))
}
