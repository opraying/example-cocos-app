///|
fn near(a : Double, b : Double, eps~ : Double = 1.0e-6) -> Bool {
  (a - b).abs() <= eps
}

///|
fn assert_near(a : Double, b : Double, eps~ : Double = 1.0e-6) -> Unit raise {
  if !near(a, b, eps~) {
    fail("\{a} is not within \{eps} of \{b}")
  }
}

///|
fn load(source : String) -> (@Motion.Scene, Svg) {
  let s = @Motion.scene(width=400, height=400)
  let svg = import_svg(s, source, name="doc")
  (s.build(), svg)
}

///|
fn frame_of(scene : @Motion.Scene, t~ : Double = 0.0) -> @Motion.Frame {
  @Motion.frame(scene, [], t)
}

///|
/// Where the node's local origin lands in the scene.
fn origin_of(f : @Motion.Frame, n : @Motion.Node) -> (Double, Double) {
  f.node(n.id).world.apply(0.0, 0.0)
}

///|
test "xml: prolog, comments, entities, self-closing and prefixed tags" {
  let doc = parse_xml(
    "<?xml version=\"1.0\"?><!DOCTYPE svg [<!ENTITY x \"y\">]><!-- c --><svg:svg a='1 &amp; 2'><g/><![CDATA[ x ]]><b k=\"v\"></b></svg:svg>",
  )
  assert_eq(doc.name, "svg")
  assert_eq(doc.attrs["a"], "1 & 2")
  assert_eq(doc.children.map(c => c.name), ["g", "b"])
  assert_eq(doc.children[1].attrs["k"], "v")
}

///|
test "xml: malformed documents are errors, not crashes" {
  for bad in ["", "<svg", "<svg><g></svg", "<svg a=1/>", "plain text"] {
    let ok = parse_xml(bad) catch { _ => return }
    ignore(ok)
    fail("accepted '\{bad}'")
  }
}

///|
test "scanner: numbers as path data writes them" {
  assert_eq(numbers("1.5.5-2 3e2,4E-1 +7"), [1.5, 0.5, -2.0, 300.0, 0.4, 7.0])
  assert_eq(numbers("10px"), [10.0])
  assert_eq(parse_length("2in"), Some(192.0))
  assert_eq(parse_length("50%", whole=200.0), Some(100.0))
  assert_eq(parse_length("3em"), None)
}

///|
fn dump(p : @Motion.Path) -> String {
  let out = []
  for c in p.contours {
    out.push("M\{c.start.0},\{c.start.1}")
    for s in c.segments {
      match s {
        Line(x, y) => out.push("L\{x},\{y}")
        Cubic(_, _, _, _, x, y) => out.push("C\{x},\{y}")
      }
    }
    if c.closed {
      out.push("Z")
    }
  }
  out.join(" ")
}

///|
test "path: every command, absolute and relative" {
  let p = parse_path("M10 10 L20 10 H30 V20 l-5 5 h-5 v5 Z", _ => ())
  assert_eq(dump(p), "M10,10 L20,10 L30,10 L30,20 L25,25 L20,25 L20,30 Z")
  let c = parse_path("M0 0 C 10 0 10 10 20 10 c 5 0 5 5 10 5", _ => ())
  assert_eq(dump(c), "M0,0 C20,10 C30,15")
  let q = parse_path("M0 0 Q 10 0 10 10", _ => ())
  guard q.contours[0].segments[0] is Cubic(x1, y1, x2, y2, x, y) else {
    fail("quad becomes a cubic")
  }
  assert_near(x1, 20.0 / 3.0)
  assert_near(y1, 0.0)
  assert_near(x2, 10.0)
  assert_near(y2, 10.0 / 3.0)
  assert_eq((x, y), (10.0, 10.0))
}

///|
test "path: implicit repeats, glued numbers, smooth reflection" {
  let p = parse_path("M0,0 10,0 10-10 l1.5.5", _ => ())
  assert_eq(dump(p), "M0,0 L10,0 L10,-10 L11.5,-9.5")
  // S reflects the previous cubic's second control point.
  let s = parse_path("M0 0 C 0 10 10 10 10 0 S 20 -10 20 0", _ => ())
  guard s.contours[0].segments[1] is Cubic(x1, y1, _, _, _, _) else {
    fail("cubic")
  }
  assert_eq((x1, y1), (10.0, -10.0))
  // Without a previous cubic S starts at the current point.
  let s2 = parse_path("M0 0 S 5 5 10 0", _ => ())
  guard s2.contours[0].segments[0] is Cubic(a, b, _, _, _, _) else {
    fail("cubic")
  }
  assert_eq((a, b), (0.0, 0.0))
  // T reflects the quadratic control point (as a cubic: check the end).
  let t = parse_path("M0 0 Q 5 10 10 0 T 20 0", _ => ())
  guard t.contours[0].segments[1] is Cubic(_, y1, _, y2, x, y) else {
    fail("cubic")
  }
  assert_near(y1, -20.0 / 3.0)
  assert_near(y2, -20.0 / 3.0)
  assert_eq((x, y), (20.0, 0.0))
}

///|
test "path: close then draw starts a new subpath at the start point" {
  let p = parse_path("M0 0 L10 0 L10 10 Z L0 -5 m5 5 l1 1", _ => ())
  assert_eq(p.contours.length(), 3)
  assert_eq(p.contours[0].closed, true)
  assert_eq(p.contours[1].start, (0.0, 0.0))
  assert_eq(dump(p).contains("L0,-5"), true)
  assert_eq(p.contours[2].start, (5.0, -5.0 + 5.0))
}

///|
test "path: malformed data keeps what came before and warns" {
  let warnings = []
  let p = parse_path("M0 0 L10 10 L20", m => warnings.push(m))
  assert_eq(dump(p), "M0,0 L10,10")
  assert_eq(warnings.length(), 1)
  let w2 = []
  let q = parse_path("L10 10", m => w2.push(m))
  assert_eq(q.contours.length(), 0)
  assert_eq(w2.length(), 1)
  let w3 = []
  ignore(parse_path("M0 0 X 1 2", m => w3.push(m)))
  assert_eq(w3.length(), 1)
}

///|
/// Samples every cubic of `p` (16 points each) after its start point.
fn samples(p : @Motion.Path) -> Array[(Double, Double)] {
  let out = []
  for c in p.contours {
    let mut cur = c.start
    for s in c.segments {
      match s {
        Line(x, y) => {
          out.push((x, y))
          cur = (x, y)
        }
        Cubic(x1, y1, x2, y2, x, y) => {
          for i in 1..<=16 {
            let t = i.to_double() / 16.0
            out.push(
              (cubic_at(cur.0, x1, x2, x, t), cubic_at(cur.1, y1, y2, y, t)),
            )
          }
          cur = (x, y)
        }
      }
    }
  }
  out
}

///|
test "arc: a semicircle stays on its circle within 1e-3 of the radius" {
  let p = @Motion.Path::new().move_to(0.0, 0.0)
  arc_to(p, 0.0, 0.0, 1.0, 1.0, 0.0, false, true, 2.0, 0.0)
  assert_eq(p.contours[0].segments.length(), 2)
  for pt in samples(p) {
    let r = ((pt.0 - 1.0) * (pt.0 - 1.0) + pt.1 * pt.1).sqrt()
    assert_near(r, 1.0, eps=1.0e-3)
  }
  // Sweep flag 1 is clockwise on screen (y down): it passes through y < 0
  // going from (0, 0) to (2, 0)... the top of the circle.
  guard p.contours[0].segments[0] is Cubic(_, _, _, _, mx, my) else {
    fail("cubic")
  }
  assert_near(mx, 1.0)
  assert_near(my, -1.0)
  let q = @Motion.Path::new().move_to(0.0, 0.0)
  arc_to(q, 0.0, 0.0, 1.0, 1.0, 0.0, false, false, 2.0, 0.0)
  guard q.contours[0].segments[0] is Cubic(_, _, _, _, _, qy) else {
    fail("cubic")
  }
  assert_near(qy, 1.0)
}

///|
test "arc: quarter turn hits the reference point at t = 1/2" {
  let p = @Motion.Path::new().move_to(10.0, 0.0)
  arc_to(p, 10.0, 0.0, 10.0, 10.0, 0.0, false, true, 0.0, 10.0)
  assert_eq(p.contours[0].segments.length(), 1)
  guard p.contours[0].segments[0] is Cubic(x1, y1, x2, y2, x, y) else {
    fail("cubic")
  }
  let half = 10.0 * 0.5.sqrt()
  assert_near(cubic_at(10.0, x1, x2, x, 0.5), half, eps=3.0e-3)
  assert_near(cubic_at(0.0, y1, y2, y, 0.5), half, eps=3.0e-3)
  // Control points follow the 4/3 tan(pi/8) rule.
  assert_near(y1, 10.0 * 0.5522847498, eps=1.0e-6)
  assert_near(x2, 10.0 * 0.5522847498, eps=1.0e-6)
}

///|
test "arc: large-arc flag picks the other centre" {
  // From (0, 0) to (10, 0) with r = 6: centres at (5, +-4.8 / 4).
  let small = @Motion.Path::new().move_to(0.0, 0.0)
  arc_to(small, 0.0, 0.0, 6.0, 6.0, 0.0, false, true, 10.0, 0.0)
  let big = @Motion.Path::new().move_to(0.0, 0.0)
  arc_to(big, 0.0, 0.0, 6.0, 6.0, 0.0, true, true, 10.0, 0.0)
  let d = (36.0 - 25.0).sqrt()
  for pt in samples(small) {
    let r = ((pt.0 - 5.0) * (pt.0 - 5.0) + (pt.1 - d) * (pt.1 - d)).sqrt()
    assert_near(r, 6.0, eps=2.0e-3)
  }
  for pt in samples(big) {
    let r = ((pt.0 - 5.0) * (pt.0 - 5.0) + (pt.1 + d) * (pt.1 + d)).sqrt()
    assert_near(r, 6.0, eps=2.0e-3)
  }
  // The large arc is longer: it reaches further from the chord.
  let reach = (pts : Array[(Double, Double)]) => {
    let mut m = 0.0
    for p in pts {
      if p.1.abs() > m {
        m = p.1.abs()
      }
    }
    m
  }
  assert_true(reach(samples(big)) > reach(samples(small)))
}

///|
test "arc: too-small radii scale up to a half circle" {
  let p = @Motion.Path::new().move_to(0.0, 0.0)
  arc_to(p, 0.0, 0.0, 1.0, 1.0, 0.0, false, true, 10.0, 0.0)
  for pt in samples(p) {
    let r = ((pt.0 - 5.0) * (pt.0 - 5.0) + pt.1 * pt.1).sqrt()
    assert_near(r, 5.0, eps=5.0e-3)
  }
}

///|
test "arc: rotated ellipse stays on its ellipse for every flag pair" {
  let (c0x, c0y, rx, ry, rot) = (50.0, 50.0, 30.0, 12.0, 25.0)
  let phi = rot * @math.PI / 180.0
  let (c, s) = (@math.cos(phi), @math.sin(phi))
  let on = (deg : Double) => {
    let a = deg * @math.PI / 180.0
    let (u, v) = (rx * @math.cos(a), ry * @math.sin(a))
    (c0x + c * u - s * v, c0y + s * u + c * v)
  }
  let off = (pt : (Double, Double)) => {
    let (dx, dy) = (pt.0 - c0x, pt.1 - c0y)
    let (u, v) = ((c * dx + s * dy) / rx, (-s * dx + c * dy) / ry)
    (u * u + v * v).sqrt() - 1.0
  }
  let near_point = (pts : Array[(Double, Double)], want : (Double, Double)) => {
    pts
    .iter()
    .any(p => near(p.0, want.0, eps=0.3) && near(p.1, want.1, eps=0.3))
  }
  let (a, b) = (on(30.0), on(150.0))
  // Increasing angle, short way round: passes the 90 degree point.
  let p1 = @Motion.Path::new().move_to(a.0, a.1)
  arc_to(p1, a.0, a.1, rx, ry, rot, false, true, b.0, b.1)
  // The other way round (large arc, decreasing angle): passes 270 degrees.
  let p2 = @Motion.Path::new().move_to(a.0, a.1)
  arc_to(p2, a.0, a.1, rx, ry, rot, true, false, b.0, b.1)
  for pt in samples(p1) {
    assert_near(off(pt), 0.0, eps=2.0e-3)
  }
  for pt in samples(p2) {
    assert_near(off(pt), 0.0, eps=2.0e-3)
  }
  assert_true(near_point(samples(p1), on(90.0)))
  assert_true(near_point(samples(p2), on(270.0)))
  assert_false(near_point(samples(p1), on(270.0)))
  assert_eq(p1.contours[0].segments.length(), 2)
  assert_eq(p2.contours[0].segments.length(), 3)
}

///|
test "transform: each function and left-to-right composition" {
  let m = parse_transform("translate(10 20) scale(2)", _ => ())
  assert_eq(m.apply(1.0, 1.0), (12.0, 22.0))
  let r = parse_transform("rotate(90)", _ => ())
  let (rx, ry) = r.apply(1.0, 0.0)
  assert_near(rx, 0.0)
  assert_near(ry, 1.0)
  let about = parse_transform("rotate(90 10 10)", _ => ())
  let (ax, ay) = about.apply(20.0, 10.0)
  assert_near(ax, 10.0)
  assert_near(ay, 20.0)
  let sk = parse_transform("skewX(45)", _ => ())
  assert_eq(sk.a, 1.0)
  assert_near(sk.c, 1.0)
  let skew_y = parse_transform("skewY(45) matrix(1 0 0 1 5 0)", _ => ())
  let (sx, sy) = skew_y.apply(0.0, 0.0)
  assert_near(sx, 5.0)
  assert_near(sy, 5.0)
  let w = []
  ignore(parse_transform("wobble(3)", m => w.push(m)))
  assert_eq(w.length(), 1)
}

///|
test "transform: decomposition round-trips and rejects skew" {
  let m = @MotionCore.Matrix::translate(0.0, 0.0).multiply(
    @MotionCore.Matrix::rotate_scale(30.0, 2.0, -3.0),
  )
  guard decompose(m) is Some((deg, sx, sy)) else { fail("no skew here") }
  assert_near(deg, 30.0)
  assert_near(sx, 2.0)
  assert_near(sy, -3.0)
  assert_true(decompose(parse_transform("skewX(20)", _ => ())) is None)
  assert_true(decompose(parse_transform("scale(0)", _ => ())) is None)
}

///|
test "colors: hex, rgb, names and bad input" {
  assert_eq(parse_color("#f00"), Some(@Motion.hex(0xFF0000)))
  assert_eq(
    parse_color("#00ff0080").map(c => c.a > 0.49 && c.a < 0.51),
    Some(true),
  )
  assert_eq(parse_color("rgb(255, 0, 0)"), Some(@Motion.hex(0xFF0000)))
  assert_eq(parse_color("rgb(100%,0%,0%)"), Some(@Motion.hex(0xFF0000)))
  assert_eq(parse_color("rgba(0,0,0,0.5)").map(c => c.a), Some(0.5))
  assert_eq(parse_color("Teal"), Some(@Motion.hex(0x008080)))
  assert_eq(parse_color("#12"), None)
  assert_eq(parse_color("nonsense"), None)
}

///|
test "import: shapes become nodes and ids become handles" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 200 200'>" +
    "<rect id='box' x='10' y='20' width='30' height='40' rx='5' fill='#ff0000'/>" +
    "<circle id='dot' cx='100' cy='100' r='10' fill='blue' stroke='black' stroke-width='3'/>" +
    "<ellipse id='egg' cx='50' cy='150' rx='20' ry='10'/>" +
    "<line id='ln' x1='0' y1='0' x2='30' y2='40' stroke='green'/>" +
    "<polyline id='pl' points='0,0 10,0 10,10' fill='none' stroke='red'/>" +
    "<polygon id='pg' points='0,0 10,0 10,10'/>" +
    "<path id='pa' d='M0 0 L50 0 L50 50 Z'/>" +
    "</svg>",
  )
  assert_eq(svg.ids(), ["box", "dot", "egg", "ln", "pl", "pg", "pa"])
  assert_eq(svg.warnings, [])
  let f = frame_of(scene)
  let box = f.node(svg.node("box").id)
  assert_true(box.kind is Rect)
  assert_eq(box.size, (30.0, 40.0))
  assert_eq(box.radius, 5.0)
  assert_eq(box.fill, @Motion.Paint::Solid(@Motion.hex(0xFF0000)))
  // Centred on the rect's centre; the local origin is its top-left corner.
  assert_eq(box.position, (25.0, 40.0))
  assert_eq(origin_of(f, svg.node("box")), (10.0, 20.0))
  let dot = f.node(svg.node("dot").id)
  assert_true(dot.kind is Ellipse)
  assert_eq(dot.size, (20.0, 20.0))
  assert_eq(dot.stroke_width, 3.0)
  assert_eq(dot.stroke, @Motion.Color::rgba(0.0, 0.0, 0.0))
  assert_eq(f.node(svg.node("egg").id).size, (40.0, 20.0))
  let ln = f.node(svg.node("ln").id)
  assert_true(ln.kind is Path)
  assert_eq(ln.size, (30.0, 40.0))
  assert_eq(ln.fill, @Motion.Paint::Solid(@MotionCore.clear))
  assert_eq(f.node(svg.node("pg").id).path.contours[0].closed, true)
  assert_eq(f.node(svg.node("pl").id).path.contours[0].closed, false)
  assert_true(svg.find("missing") is None)
  assert_eq(scene.nodes[svg.node("box").id].name, "box")
}

///|
test "import: a path node is moved to its bounds so it pivots on its centre" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 200 200'><path id='p' d='M100 50 C 150 50 150 150 100 150 S 50 50 100 50 Z'/></svg>",
  )
  let f = frame_of(scene)
  let n = f.node(svg.node("p").id)
  let (x0, y0, x1, y1) = path_bounds(
    parse_path("M100 50 C 150 50 150 150 100 150 S 50 50 100 50 Z", _ => ()),
  ).unwrap()
  assert_near(n.size.0, x1 - x0)
  assert_near(n.size.1, y1 - y0)
  assert_near(origin_of(f, svg.node("p")).0, x0)
  assert_near(origin_of(f, svg.node("p")).1, y0)
  // The local path starts at its own top-left.
  guard path_bounds(n.path) is Some((a, b, _, _)) else { fail("empty") }
  assert_near(a, 0.0)
  assert_near(b, 0.0)
  // Exact extremum of the cubic: x = 100 + 75 * ... below the control hull.
  assert_true(x1 < 150.0 && x1 > 100.0)
}

///|
test "bounds: cubic extrema are found, not just control points" {
  let c = parse_path("M0 0 C 0 100 100 100 100 0", _ => ())
  guard path_bounds(c) is Some((x0, y0, x1, y1)) else { fail("bounds") }
  assert_eq((x0, y0, x1), (0.0, 0.0, 100.0))
  assert_near(y1, 75.0)
}

///|
test "transforms: nested groups compose like SVG" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 200 200'>" +
    "<g id='outer' transform='translate(100 50) rotate(30)'>" +
    "<g id='inner' transform='scale(2)'>" +
    "<rect id='r' x='10' y='20' width='30' height='40'/>" +
    "</g></g></svg>",
  )
  let f = frame_of(scene)
  // SVG: T(100,50) R(30) S(2) (10,20) = R(30) (20,40) + (100,50).
  let (c, s) = (@math.cos(@math.PI / 6.0), @math.sin(@math.PI / 6.0))
  let want = (20.0 * c - 40.0 * s + 100.0, 20.0 * s + 40.0 * c + 50.0)
  let got = origin_of(f, svg.node("r"))
  assert_near(got.0, want.0)
  assert_near(got.1, want.1)
  // The far corner of the rect, through the whole chain.
  let corner = f.node(svg.node("r").id).world.apply(30.0, 40.0)
  let wc = (80.0 * c - 120.0 * s + 100.0, 80.0 * s + 120.0 * c + 50.0)
  assert_near(corner.0, wc.0)
  assert_near(corner.1, wc.1)
  // Rotation and scale live on the nodes that carry them.
  let outer = f.node(svg.node("outer").id)
  assert_near(outer.rotation, 30.0)
  assert_eq(outer.scale, (1.0, 1.0))
  assert_eq(f.node(svg.node("inner").id).scale, (2.0, 2.0))
}

///|
test "transforms: matrix with a reflection and non-uniform scale" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 100 100'><g transform='matrix(2 0 0 -3 10 90)'><rect id='r' x='1' y='2' width='4' height='5'/></g></svg>",
  )
  let f = frame_of(scene)
  let (x, y) = f.node(svg.node("r").id).world.apply(0.0, 0.0)
  assert_near(x, 12.0)
  assert_near(y, 84.0)
  let (x, y) = f.node(svg.node("r").id).world.apply(4.0, 5.0)
  assert_near(x, 20.0)
  assert_near(y, 69.0)
}

///|
test "transforms: a skew is baked into the geometry" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 100 100'><g id='g' transform='skewX(45) translate(10 0)'><rect id='r' x='0' y='0' width='10' height='20' fill='red'/><circle id='c' cx='5' cy='5' r='2'/></g></svg>",
  )
  let f = frame_of(scene)
  // skewX(45): x' = x + y. The rect's corners (10,0) (20,0) (20,20) (10,20)
  // land at (10,0) (20,0) (40,20) (30,20).
  let r = f.node(svg.node("r").id)
  assert_true(r.kind is Path)
  let (rx, ry) = r.world.apply(0.0, 0.0)
  assert_near(rx, 10.0)
  assert_near(ry, 0.0)
  let pts = r.path.contours[0]
  let (wx, wy) = r.world.apply(pts.segments[1].end().0, pts.segments[1].end().1)
  assert_near(wx, 40.0)
  assert_near(wy, 20.0)
  assert_eq(f.node(svg.node("g").id).rotation, 0.0)
  // The circle becomes a skewed outline whose bounds match.
  let c = f.node(svg.node("c").id)
  assert_true(c.kind is Path)
  assert_near(c.size.0, 4.0 * 2.0.sqrt(), eps=1.0e-2)
}

///|
test "viewBox: fitted into width and height, centred, uniformly" {
  let s = @Motion.scene(width=400, height=400)
  let svg = import_svg(
    s,
    "<svg width='200' height='100' viewBox='0 0 100 100'><rect id='r' x='0' y='0' width='100' height='100'/></svg>",
    name="doc",
    at=(10.0, 20.0),
  )
  let f = frame_of(s.build())
  assert_eq(svg.size, (100.0, 100.0))
  // Meet: scale 1, centred horizontally in 200 wide.
  assert_eq(origin_of(f, svg.node("r")), (60.0, 20.0))
  assert_eq(f.node(svg.root.id).scale, (1.0, 1.0))
  let s2 = @Motion.scene(width=400, height=400)
  let svg2 = import_svg(
    s2,
    "<svg viewBox='10 10 50 50'><rect id='r' x='10' y='10' width='50' height='50'/></svg>",
    size=(200.0, 200.0),
  )
  let f2 = frame_of(s2.build())
  assert_eq(f2.node(svg2.root.id).scale, (4.0, 4.0))
  let (x, y) = origin_of(f2, svg2.node("r"))
  assert_near(x, 0.0)
  assert_near(y, 0.0)
  let far = f2.node(svg2.node("r").id).world.apply(50.0, 50.0)
  assert_near(far.0, 200.0)
}

///|
test "style: attributes, style attribute and inheritance" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 100 100'>" +
    "<g id='grp' fill='#00ff00' stroke='#000' stroke-width='4' stroke-linecap='round' stroke-linejoin='bevel' stroke-dasharray='5 3 2' stroke-dashoffset='1' opacity='0.5'>" +
    "<path id='a' d='M0 0 L10 10'/>" +
    "<path id='b' d='M0 0 L10 10' style='fill:#ff0000; stroke-width: 6; opacity:.25' fill-opacity='0.5'/>" +
    "<path id='c' d='M0 0 L10 10' stroke='none'/>" +
    "</g></svg>",
  )
  let f = frame_of(scene)
  let a = f.node(svg.node("a").id)
  assert_eq(a.fill, @Motion.Paint::Solid(@Motion.hex(0x00FF00)))
  assert_eq(a.stroke_width, 4.0)
  assert_eq(a.cap, Round)
  assert_eq(a.join, Bevel)
  assert_eq(a.dashes, [5.0, 3.0, 2.0, 5.0, 3.0, 2.0])
  assert_eq(a.dash_phase, 1.0)
  assert_eq(a.opacity, 1.0)
  assert_eq(f.node(svg.node("grp").id).opacity, 0.5)
  let b = f.node(svg.node("b").id)
  guard b.fill is Solid(c) else { fail("solid") }
  assert_eq((c.r, c.a), (1.0, 0.5))
  assert_eq(b.stroke_width, 6.0)
  assert_eq(b.opacity, 0.25)
  let c = f.node(svg.node("c").id)
  assert_eq(c.stroke_width, 0.0)
}

///|
test "style: rect corner radii" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 100 100'>" +
    "<rect id='one' width='40' height='20' rx='4'/>" +
    "<rect id='big' width='20' height='20' rx='100'/>" +
    "<rect id='ell' width='40' height='20' rx='6' ry='3'/>" +
    "<rect id='join' width='40' height='20' stroke='red' stroke-linejoin='round'/>" +
    "</svg>",
  )
  let f = frame_of(scene)
  let one = f.node(svg.node("one").id)
  assert_true(one.kind is Rect)
  assert_eq(one.radius, 4.0)
  assert_eq(f.node(svg.node("big").id).radius, 10.0)
  assert_true(f.node(svg.node("ell").id).kind is Path)
  assert_true(f.node(svg.node("join").id).kind is Path)
  assert_eq(f.node(svg.node("join").id).join, Round)
}

///|
test "gradients: objectBoundingBox linear with href stops and opacity" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 100 100'><defs>" +
    "<linearGradient id='base'><stop offset='0' stop-color='#ff0000'/><stop offset='100%' style='stop-color:#0000ff;stop-opacity:0.5'/></linearGradient>" +
    "<linearGradient id='g' xlink:href='#base' x1='0' y1='0' x2='0' y2='1'/>" +
    "</defs><rect id='r' x='0' y='0' width='50' height='20' fill='url(#g)' fill-opacity='0.5'/></svg>",
  )
  assert_eq(svg.warnings, [])
  let n = frame_of(scene).node(svg.node("r").id)
  guard n.fill is Linear(start~, end~, stops~) else { fail("linear") }
  assert_eq((start, end), ((0.0, 0.0), (0.0, 1.0)))
  assert_eq(stops.length(), 2)
  assert_eq(stops[0].color, @Motion.hex(0xFF0000, alpha=0.5))
  assert_eq(stops[1].at, 1.0)
  assert_near(stops[1].color.a, 0.25)
}

///|
test "gradients: userSpaceOnUse maps into the shape's unit box" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 200 200'><defs>" +
    "<linearGradient id='g' gradientUnits='userSpaceOnUse' x1='100' y1='50' x2='200' y2='150'><stop offset='0' stop-color='white'/><stop offset='1' stop-color='black'/></linearGradient>" +
    "<radialGradient id='rg' gradientUnits='userSpaceOnUse' cx='150' cy='100' r='50'><stop offset='0' stop-color='white'/><stop offset='1' stop-color='black'/></radialGradient>" +
    "</defs>" +
    "<rect id='a' x='100' y='50' width='100' height='100' fill='url(#g)'/>" +
    "<circle id='b' cx='150' cy='100' r='50' fill='url(#rg)'/></svg>",
  )
  let f = frame_of(scene)
  guard f.node(svg.node("a").id).fill is Linear(start~, end~, ..) else {
    fail("linear")
  }
  assert_eq((start, end), ((0.0, 0.0), (1.0, 1.0)))
  guard f.node(svg.node("b").id).fill is Radial(center~, radius~, ..) else {
    fail("radial")
  }
  assert_eq(center, (0.5, 0.5))
  assert_eq(radius, (0.5, 0.5))
}

///|
test "gradients: defaults, percentages, gradientTransform" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 100 100'><defs>" +
    "<linearGradient id='d'><stop offset='0' stop-color='red'/><stop offset='1' stop-color='blue'/></linearGradient>" +
    "<radialGradient id='r' cx='25%' cy='75%' r='20%' gradientTransform='translate(0.1 0)'><stop offset='0' stop-color='red'/><stop offset='1' stop-color='blue'/></radialGradient>" +
    "</defs>" +
    "<rect id='a' width='10' height='10' fill='url(#d)'/>" +
    "<rect id='b' width='10' height='10' fill='url(#r)'/></svg>",
  )
  let f = frame_of(scene)
  guard f.node(svg.node("a").id).fill is Linear(start~, end~, ..) else {
    fail("linear")
  }
  assert_eq((start, end), ((0.0, 0.0), (1.0, 0.0)))
  guard f.node(svg.node("b").id).fill is Radial(center~, radius~, ..) else {
    fail("radial")
  }
  assert_near(center.0, 0.35)
  assert_near(center.1, 0.75)
  assert_near(radius.0, 0.2)
}

///|
test "gradients: unknown references warn and paint nothing" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 100 100'><rect id='r' width='10' height='10' fill='url(#nope)'/></svg>",
  )
  assert_eq(svg.warnings.length(), 1)
  assert_true(svg.warnings[0].contains("#nope"))
  assert_eq(
    frame_of(scene).node(svg.node("r").id).fill,
    @Motion.Paint::Solid(@MotionCore.clear),
  )
}

///|
test "warnings: unsupported features are reported once and never crash" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 100 100'>" +
    "<text x='1' y='1'>hi</text><text>again</text><use href='#x'/>" +
    "<clipPath id='cp'><rect width='1' height='1'/></clipPath>" +
    "<rect id='r' width='10' height='10' clip-path='url(#cp)' filter='url(#f)' style='fill-rule:evenodd'/>" +
    "<rect id='r' width='5' height='5'/>" +
    "<path id='bad' d='M0 0 Q'/>" +
    "<foo:bar/><defs><title>x</title></defs>" +
    "</svg>",
  )
  let all = svg.warnings.join("\n")
  assert_true(all.contains("<text>"))
  assert_true(all.contains("<use>"))
  assert_true(all.contains("<clipPath>"))
  assert_true(all.contains("clip-path"))
  assert_true(all.contains("filter"))
  assert_true(all.contains("evenodd"))
  assert_true(all.contains("duplicate id 'r'"))
  assert_true(all.contains("#bad"))
  // <text> twice, one warning.
  assert_eq(svg.warnings.filter(w => w.contains("<text>")).length(), 1)
  // The scene still builds and plays.
  ignore(frame_of(scene, t=1.0))
}

///|
test "warnings: garbage input yields an empty group and a warning" {
  let s = @Motion.scene(width=100, height=100)
  let svg = import_svg(s, "<svg><g>", name="empty")
  assert_eq(svg.warnings.length(), 1)
  assert_true(svg.warnings[0].contains("invalid SVG"))
  assert_eq(svg.ids(), [])
  ignore(s.build())
  let s2 = @Motion.scene(width=100, height=100)
  let svg2 = import_svg(s2, "<html/>")
  assert_eq(svg2.warnings.length(), 1)
}

///|
test "hidden: display none is skipped, visibility hidden is not drawn" {
  let (scene, svg) = load(
    "<svg viewBox='0 0 100 100'><rect id='gone' width='5' height='5' display='none'/><rect id='ghost' width='5' height='5' visibility='hidden'/></svg>",
  )
  assert_eq(svg.ids(), ["ghost"])
  assert_eq(frame_of(scene).node(svg.node("ghost").id).visible, false)
}

///|
test "handles animate parts of the imported drawing" {
  let s = @Motion.scene(width=200, height=200)
  let svg = import_svg(
    s,
    "<svg viewBox='0 0 200 200'><g id='plant'><path id='leaf-1' d='M0 0 C 10 -20 30 -20 40 0 C 30 20 10 20 0 0 Z'/></g></svg>",
    prefix="p.",
  )
  let leaf = svg.node("leaf-1")
  s.play(leaf.rotation.to(90.0, dur=1.0, ease=Linear))
  s.play(svg.node("plant").position.to((50.0, 60.0), dur=1.0, ease=Linear))
  let scene = s.build()
  assert_eq(scene.nodes[leaf.id].name, "p.leaf-1")
  let f = frame_of(scene, t=0.5)
  assert_near(f.node(leaf.id).rotation, 45.0)
  assert_near(frame_of(scene, t=1.0).node(leaf.id).rotation, 90.0)
  assert_eq(
    frame_of(scene, t=1.0).node(svg.node("plant").id).position,
    (50.0, 60.0),
  )
  let start = frame_of(scene)
  assert_eq(start.node(leaf.id).position, svg.home("leaf-1"))
  assert_eq(start.node(svg.node("plant").id).position, svg.home("plant"))
}
