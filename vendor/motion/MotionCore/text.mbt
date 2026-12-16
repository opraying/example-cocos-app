///|
/// Size of one line of text: `width` and the line's `ascent` and `descent`
/// above and below the baseline, all in points.
#derive(Eq, Debug)
pub(all) struct TextMetrics {
  width : Double
  ascent : Double
  descent : Double
}

///|
pub fn TextMetrics::height(self : TextMetrics) -> Double {
  self.ascent + self.descent
}

///|
/// Measures a line of text. Pure scenes depend only on this; the macOS
/// backend supplies one backed by CoreText.
pub(open) trait Measure {
  fn text(Self, content : String, style : TextStyle) -> TextMetrics
}

///|
/// The fallback measure: every character is 0.6 em wide and the line is 1.3
/// em tall. Deterministic, so tests and the JS target see the same boxes.
pub(all) struct Estimate {}

///|
pub impl Measure for Estimate with fn text(_, content, style) {
  {
    width: content.length().to_double() * style.size * 0.6,
    ascent: style.size * 0.97,
    descent: style.size * 0.33,
  }
}

///|
/// Where the left/top of a line of text sits inside a `box` of width x
/// height: horizontally by the style's alignment, vertically centred.
pub fn text_origin(
  measure : &Measure,
  content : String,
  style : TextStyle,
  box : (Double, Double),
) -> (Double, Double) {
  let m = measure.text(content, style)
  let x = match style.align {
    Left => 0.0
    Center => (box.0 - m.width) / 2.0
    Right => box.0 - m.width
  }
  (x, (box.1 - m.height()) / 2.0)
}

///|
/// Re-fits every auto-sized text node (a text created without a box) to
/// its content as measured by `measure`.
pub fn Scene::measure_text(self : Scene, measure : &Measure) -> Unit {
  for node in self.nodes {
    guard node is { kind: Text(style), auto_size: true, .. } else { continue }
    let m = measure.text(node.base_value(Content).text(), style)
    node.base[Size] = Vec(m.width, m.height())
  }
}
