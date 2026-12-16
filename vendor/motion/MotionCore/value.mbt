///|
/// Straight (not premultiplied) sRGB colour, components in 0..1.
#derive(Eq, Debug)
pub(all) struct Color {
  r : Double
  g : Double
  b : Double
  a : Double
}

///|
pub fn Color::rgba(
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Color {
  { r, g, b, a, }
}

///|
/// `0xRRGGBB`, as in design tools.
pub fn Color::hex(rgb : Int32, alpha~ : Double = 1.0) -> Color {
  Color::from_colors_rgba(@Colors.Rgba::from_hex(rgb, alpha~))
}

///|
/// Parse any CSS Color 4 string via `opraying/colors/Colors`.
pub fn Color::parse(s : StringView) -> Color? {
  @Colors.Rgba::parse(s).map(Color::from_colors_rgba)
}

///|
/// Convert to `@Colors.Rgba`.
pub fn Color::to_colors_rgba(self : Color) -> @Colors.Rgba {
  @Colors.Rgba::new(self.r, self.g, self.b, a=self.a)
}

///|
/// Construct from `@Colors.Rgba`.
pub fn Color::from_colors_rgba(c : @Colors.Rgba) -> Color {
  { r: c.r, g: c.g, b: c.b, a: c.a, }
}

///|
/// Convert to packed `0xRRGGBBAA` `@Colors.Color`.
pub fn Color::to_packed(self : Color) -> @Colors.Color {
  self.to_colors_rgba().to_color()
}

///|
/// Construct from packed `0xRRGGBBAA` `@Colors.Color`.
pub fn Color::from_packed(c : @Colors.Color) -> Color {
  Color::from_colors_rgba(c.to_rgba())
}

///|
pub fn Color::alpha(self : Color, a : Double) -> Color {
  { ..self, a, }
}

///|
pub let clear : Color = { r: 0.0, g: 0.0, b: 0.0, a: 0.0, }

///|
pub let black : Color = { r: 0.0, g: 0.0, b: 0.0, a: 1.0, }

///|
pub let white : Color = { r: 1.0, g: 1.0, b: 1.0, a: 1.0, }

///|
#derive(Eq, Debug)
pub(all) struct Stop {
  at : Double
  color : Color
}

///|
/// Gradient points are in the node's unit box, as on `CAGradientLayer`.
/// A radial gradient's `radius` is the unit offset of its edge from the
/// centre on each axis.
#derive(Eq, Debug)
pub(all) enum Paint {
  Solid(Color)
  Linear(
    start~ : (Double, Double),
    end~ : (Double, Double),
    stops~ : Array[Stop],
  )
  Radial(
    center~ : (Double, Double),
    radius~ : (Double, Double),
    stops~ : Array[Stop],
  )
}

///|
/// A property value.
#derive(Eq, Debug)
pub(all) enum Value {
  Num(Double)
  Vec(Double, Double)
  Color(Color)
  Paint(Paint)
  Path(Path)
  Flag(Bool)
  Text(String)
  Dashes(Array[Double])
}

///|
pub fn Value::num(self : Value) -> Double {
  match self {
    Num(x) => x
    _ => abort("expected a number")
  }
}

///|
pub fn Value::vec(self : Value) -> (Double, Double) {
  match self {
    Vec(x, y) => (x, y)
    _ => abort("expected a vector")
  }
}

///|
pub fn Value::color(self : Value) -> Color {
  match self {
    Color(c) => c
    Paint(Solid(c)) => c
    _ => abort("expected a colour")
  }
}

///|
pub fn Value::paint(self : Value) -> Paint {
  match self {
    Paint(p) => p
    Color(c) => Solid(c)
    _ => abort("expected a paint")
  }
}

///|
pub fn Value::path(self : Value) -> Path {
  match self {
    Path(p) => p
    _ => abort("expected a path")
  }
}

///|
pub fn Value::flag(self : Value) -> Bool {
  match self {
    Flag(x) => x
    _ => abort("expected a flag")
  }
}

///|
pub fn Value::text(self : Value) -> String {
  match self {
    Text(x) => x
    _ => abort("expected text")
  }
}

///|
pub fn Value::dashes(self : Value) -> Array[Double] {
  match self {
    Dashes(x) => x
    _ => abort("expected dashes")
  }
}

///|
fn color_comps(c : Color, out : Array[Double]) -> Unit {
  out.push(c.r)
  out.push(c.g)
  out.push(c.b)
  out.push(c.a)
}

///|
fn stops_comps(stops : Array[Stop], out : Array[Double]) -> Unit {
  for s in stops {
    out.push(s.at)
    color_comps(s.color, out)
  }
}

///|
/// Components of a continuous value, or `None` for a discrete one.
pub fn Value::components(self : Value) -> Array[Double]? {
  let out = []
  match self {
    Num(x) => out.push(x)
    Vec(x, y) => {
      out.push(x)
      out.push(y)
    }
    Color(c) | Paint(Solid(c)) => color_comps(c, out)
    Paint(Linear(start~, end~, stops~)) => {
      out.push(start.0)
      out.push(start.1)
      out.push(end.0)
      out.push(end.1)
      stops_comps(stops, out)
    }
    Paint(Radial(center~, radius~, stops~)) => {
      out.push(center.0)
      out.push(center.1)
      out.push(radius.0)
      out.push(radius.1)
      stops_comps(stops, out)
    }
    Path(p) => p.points_into(out)
    Dashes(d) => out.append(d)
    Flag(_) | Text(_) => return None
  }
  Some(out)
}

///|
fn take_color(c : ArrayView[Double], i : Int32) -> Color {
  { r: c[i], g: c[i + 1], b: c[i + 2], a: c[i + 3], }
}

///|
fn take_stops(c : ArrayView[Double], from : Int32, n : Int32) -> Array[Stop] {
  Array::makei(n, k => {
    let i = from + k * 5
    { at: c[i], color: take_color(c, i + 1), }
  })
}

///|
/// A value with this one's structure and the given components.
pub fn Value::with_components(self : Value, c : ArrayView[Double]) -> Value {
  match self {
    Num(_) => Num(c[0])
    Vec(_, _) => Vec(c[0], c[1])
    Color(_) => Color(take_color(c, 0))
    Paint(Solid(_)) => Paint(Solid(take_color(c, 0)))
    Paint(Linear(stops~, ..)) =>
      Paint(
        Linear(
          start=(c[0], c[1]),
          end=(c[2], c[3]),
          stops=take_stops(c, 4, stops.length()),
        ),
      )
    Paint(Radial(stops~, ..)) =>
      Paint(
        Radial(
          center=(c[0], c[1]),
          radius=(c[2], c[3]),
          stops=take_stops(c, 4, stops.length()),
        ),
      )
    Path(p) => Path(p.with_points(c))
    Dashes(_) => Dashes(c.to_owned())
    Flag(_) | Text(_) => self
  }
}

///|
fn pad_stops(stops : Array[Stop], n : Int32) -> Array[Stop] {
  if stops.length() >= n {
    return stops
  }
  let out = stops.copy()
  let last = if stops.is_empty() {
    { at: 1.0, color: clear, }
  } else {
    stops[stops.length() - 1]
  }
  while out.length() < n {
    out.push(last)
  }
  out
}

///|
fn gradient_like(c : Color, template : Paint) -> Paint {
  match template {
    Solid(_) => Solid(c)
    Linear(start~, end~, stops~) =>
      Linear(start~, end~, stops=stops.map(s => { at: s.at, color: c, }))
    Radial(center~, radius~, stops~) =>
      Radial(center~, radius~, stops=stops.map(s => { at: s.at, color: c, }))
  }
}

///|
fn stop_count(p : Paint) -> Int32 {
  match p {
    Solid(_) => 0
    Linear(stops~, ..) | Radial(stops~, ..) => stops.length()
  }
}

///|
fn with_stops(p : Paint, n : Int32) -> Paint {
  match p {
    Solid(_) => p
    Linear(start~, end~, stops~) =>
      Linear(start~, end~, stops=pad_stops(stops, n))
    Radial(center~, radius~, stops~) =>
      Radial(center~, radius~, stops=pad_stops(stops, n))
  }
}

///|
/// Rewrites two values to one structure where that is possible: paints
/// share a kind and stop count, paths are not changed. Others pass through.
pub fn align(a : Value, b : Value) -> (Value, Value) {
  match (a, b) {
    (Paint(pa), Paint(pb)) => {
      let (pa, pb) = match (pa, pb) {
        (Solid(c), Linear(..) | Radial(..)) => (gradient_like(c, pb), pb)
        (Linear(..) | Radial(..), Solid(c)) => (pa, gradient_like(c, pa))
        _ => (pa, pb)
      }
      let n = if stop_count(pa) > stop_count(pb) {
        stop_count(pa)
      } else {
        stop_count(pb)
      }
      (Paint(with_stops(pa, n)), Paint(with_stops(pb, n)))
    }
    (Color(c), Paint(_)) => align(Paint(Solid(c)), b)
    (Paint(_), Color(c)) => align(a, Paint(Solid(c)))
    _ => (a, b)
  }
}

///|
/// Whether two (aligned) values interpolate componentwise.
pub fn same_shape(a : Value, b : Value) -> Bool {
  match (a, b) {
    (Num(_), Num(_)) | (Vec(_, _), Vec(_, _)) | (Color(_), Color(_)) => true
    (Paint(Solid(_)), Paint(Solid(_))) => true
    (Paint(Linear(stops=s0, ..)), Paint(Linear(stops=s1, ..))) =>
      s0.length() == s1.length()
    (Paint(Radial(stops=s0, ..)), Paint(Radial(stops=s1, ..))) =>
      s0.length() == s1.length()
    (Path(p), Path(q)) => p.same_structure(q)
    (Dashes(x), Dashes(y)) => x.length() == y.length()
    _ => false
  }
}

///|
#inline
fn lerp(a : Double, b : Double, u : Double) -> Double {
  a + (b - a) * u
}

///|
/// Interpolates two values. Values without a common shape switch to `b` as
/// soon as `u > 0`.
pub fn mix(a : Value, b : Value, u : Double) -> Value {
  match (a, b) {
    (Num(x), Num(y)) => return Num(lerp(x, y, u))
    (Vec(x0, y0), Vec(x1, y1)) => return Vec(lerp(x0, x1, u), lerp(y0, y1, u))
    (Color(c0), Color(c1)) =>
      return Color({
        r: lerp(c0.r, c1.r, u),
        g: lerp(c0.g, c1.g, u),
        b: lerp(c0.b, c1.b, u),
        a: lerp(c0.a, c1.a, u),
      })
    (Paint(Solid(c0)), Paint(Solid(c1))) =>
      return Paint(
        Solid({
          r: lerp(c0.r, c1.r, u),
          g: lerp(c0.g, c1.g, u),
          b: lerp(c0.b, c1.b, u),
          a: lerp(c0.a, c1.a, u),
        }),
      )
    _ => ()
  }
  let (a, b) = align(a, b)
  if !same_shape(a, b) {
    return if u > 0.0 { b } else { a }
  }
  match (a.components(), b.components()) {
    (Some(ca), Some(cb)) =>
      a.with_components(Array::makei(ca.length(), i => lerp(ca[i], cb[i], u)))
    _ => if u > 0.0 { b } else { a }
  }
}
