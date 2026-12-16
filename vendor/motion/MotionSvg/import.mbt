///|
priv enum Geometry {
  Box(Double, Double, Double, Double, Double, Double)
  Oval(Double, Double, Double, Double)
  Outline(@MotionCore.Path)
}

///|
priv struct Leaf {
  geometry : Geometry
  style : Style
  // Matrix baked into an outline geometry and gradient points, when the
  // element sits under a skew that nodes cannot express.
  bake : @MotionCore.Matrix?
  line : Bool
}

///|
priv enum Body {
  Group(Array[Item])
  Shape(Leaf)
}

///|
priv struct Item {
  id : String?
  xf : @MotionCore.Matrix
  opacity : Double
  visible : Bool
  box : (Double, Double, Double, Double)?
  body : Body
}

///|
priv struct Ctx {
  warnings : Array[String]
  once : Map[String, Bool]
  gradients : Map[String, Element]
  seen : Map[String, Bool]
  mut viewport : (Double, Double)
}

///|
fn Ctx::warn(self : Ctx, msg : String) -> Unit {
  self.warnings.push(msg)
}

///|
fn Ctx::warn_once(self : Ctx, key : String, msg : String) -> Unit {
  if !self.once.contains(key) {
    self.once[key] = true
    self.warnings.push(msg)
  }
}

///|
let unsupported_elements : Array[String] = [
  "text", "tspan", "image", "use", "symbol", "clipPath", "mask", "filter", "pattern",
  "marker", "style", "foreignObject", "switch", "animate", "animateTransform", "set",
  "script",
]

///|
let silent_elements : Array[String] = [
  "defs", "title", "desc", "metadata", "linearGradient", "radialGradient", "stop",
]

///|
fn Element::attr(self : Element, name : String) -> String? {
  self.attrs.get(name)
}

///|
fn Element::href(self : Element) -> String? {
  match self.attrs.get("href") {
    Some(h) => Some(h)
    None => self.attrs.get("xlink:href")
  }
}

///|
fn Element::number(
  self : Element,
  name : String,
  whole~ : Double = 1.0,
) -> Double? {
  match self.attrs.get(name) {
    Some(v) => parse_length(v, whole~)
    None => None
  }
}

///|
fn rect_path(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rx : Double,
  ry : Double,
) -> @MotionCore.Path {
  let p = @MotionCore.Path::new()
  if rx <= 0.0 || ry <= 0.0 {
    return p
      .move_to(x, y)
      .line_to(x + w, y)
      .line_to(x + w, y + h)
      .line_to(x, y + h)
      .close()
  }
  ignore(p.move_to(x + rx, y).line_to(x + w - rx, y))
  arc_to(p, x + w - rx, y, rx, ry, 0.0, false, true, x + w, y + ry)
  ignore(p.line_to(x + w, y + h - ry))
  arc_to(p, x + w, y + h - ry, rx, ry, 0.0, false, true, x + w - rx, y + h)
  ignore(p.line_to(x + rx, y + h))
  arc_to(p, x + rx, y + h, rx, ry, 0.0, false, true, x, y + h - ry)
  ignore(p.line_to(x, y + ry))
  arc_to(p, x, y + ry, rx, ry, 0.0, false, true, x + rx, y)
  p.close()
}

///|
fn oval_path(
  cx : Double,
  cy : Double,
  rx : Double,
  ry : Double,
) -> @MotionCore.Path {
  let p = @MotionCore.Path::new().move_to(cx + rx, cy)
  arc_to(p, cx + rx, cy, rx, ry, 0.0, false, true, cx, cy + ry)
  arc_to(p, cx, cy + ry, rx, ry, 0.0, false, true, cx - rx, cy)
  arc_to(p, cx - rx, cy, rx, ry, 0.0, false, true, cx, cy - ry)
  arc_to(p, cx, cy - ry, rx, ry, 0.0, false, true, cx + rx, cy)
  p.close()
}

///|
fn Geometry::outline(self : Geometry) -> @MotionCore.Path {
  match self {
    Box(x, y, w, h, rx, ry) => rect_path(x, y, w, h, rx, ry)
    Oval(cx, cy, rx, ry) => oval_path(cx, cy, rx, ry)
    Outline(p) => p
  }
}

///|
fn Geometry::bounds(self : Geometry) -> (Double, Double, Double, Double)? {
  match self {
    Box(x, y, w, h, _, _) => Some((x, y, x + w, y + h))
    Oval(cx, cy, rx, ry) => Some((cx - rx, cy - ry, cx + rx, cy + ry))
    Outline(p) => path_bounds(p)
  }
}

///|
fn union_box(
  a : (Double, Double, Double, Double)?,
  b : (Double, Double, Double, Double),
) -> (Double, Double, Double, Double)? {
  match a {
    None => Some(b)
    Some((x0, y0, x1, y1)) =>
      Some(
        (
          if b.0 < x0 {
            b.0
          } else {
            x0
          },
          if b.1 < y0 {
            b.1
          } else {
            y0
          },
          if b.2 > x1 {
            b.2
          } else {
            x1
          },
          if b.3 > y1 {
            b.3
          } else {
            y1
          },
        ),
      )
  }
}

///|
/// The bounds of `box` seen through `m`.
fn map_box(
  m : @MotionCore.Matrix,
  box : (Double, Double, Double, Double),
) -> (Double, Double, Double, Double) {
  let (x0, y0, x1, y1) = box
  let mut out : (Double, Double, Double, Double)? = None
  for p in [m.apply(x0, y0), m.apply(x1, y0), m.apply(x1, y1), m.apply(x0, y1)] {
    out = union_box(out, (p.0, p.1, p.0, p.1))
  }
  out.unwrap()
}

///|
fn Ctx::claim(self : Ctx, el : Element) -> String? {
  guard el.attr("id") is Some(id) && !id.is_empty() else { return None }
  if self.seen.contains(id) {
    self.warn("duplicate id '\{id}': only the first is addressable")
    return None
  }
  self.seen[id] = true
  Some(id)
}

///|
fn Ctx::collect_gradients(self : Ctx, el : Element) -> Unit {
  if (el.name == "linearGradient" || el.name == "radialGradient") &&
    el.attr("id") is Some(id) {
    self.gradients[id] = el
  }
  for c in el.children {
    self.collect_gradients(c)
  }
}

///|
fn Ctx::geometry(self : Ctx, el : Element) -> (Geometry, Bool)? {
  let (vw, vh) = self.viewport
  let n = (name : String, whole : Double) => {
    el.number(name, whole~).unwrap_or(0.0)
  }
  match el.name {
    "rect" => {
      let (x, y, w, h) = (
        n("x", vw),
        n("y", vh),
        n("width", vw),
        n("height", vh),
      )
      if w <= 0.0 || h <= 0.0 {
        return None
      }
      let rx = el.number("rx", whole=vw)
      let ry = el.number("ry", whole=vh)
      let (rx, ry) = match (rx, ry) {
        (Some(a), Some(b)) => (a, b)
        (Some(a), None) => (a, a)
        (None, Some(b)) => (b, b)
        (None, None) => (0.0, 0.0)
      }
      let rx = if rx > w / 2.0 { w / 2.0 } else { rx }
      let ry = if ry > h / 2.0 { h / 2.0 } else { ry }
      Some((Box(x, y, w, h, rx, ry), false))
    }
    "circle" => {
      let r = n("r", (vw + vh) / 2.0)
      if r <= 0.0 {
        return None
      }
      Some((Oval(n("cx", vw), n("cy", vh), r, r), false))
    }
    "ellipse" => {
      let (rx, ry) = (n("rx", vw), n("ry", vh))
      if rx <= 0.0 || ry <= 0.0 {
        return None
      }
      Some((Oval(n("cx", vw), n("cy", vh), rx, ry), false))
    }
    "line" =>
      Some(
        (
          Outline(
            @MotionCore.Path::new()
            .move_to(n("x1", vw), n("y1", vh))
            .line_to(n("x2", vw), n("y2", vh)),
          ),
          true,
        ),
      )
    "polyline" | "polygon" => {
      let a = numbers(el.attr("points").unwrap_or(""))
      if a.length() % 2 == 1 {
        self.warn(
          "<\{el.name}> has an odd number of coordinates; the last is ignored",
        )
      }
      let points = []
      for i in 0..<(a.length() / 2) {
        points.push((a[2 * i], a[2 * i + 1]))
      }
      if points.length() < 2 {
        return None
      }
      Some(
        (
          Outline(
            @MotionCore.Path::polygon(points, closed=el.name == "polygon"),
          ),
          false,
        ),
      )
    }
    "path" => {
      let who = match el.attr("id") {
        Some(id) => " #" + id
        None => ""
      }
      let p = parse_path(el.attr("d").unwrap_or(""), m => {
        self.warn("<path\{who}> \{m}")
      })
      if p.contours.iter().all(c => c.segments.is_empty()) {
        return None
      }
      Some((Outline(p), false))
    }
    _ => None
  }
}

///|
fn Ctx::children(
  self : Ctx,
  el : Element,
  style : Style,
  baked : @MotionCore.Matrix?,
) -> Array[Item] {
  let out = []
  for c in el.children {
    if self.item(c, style, baked) is Some(item) {
      out.push(item)
    }
  }
  out
}

///|
fn Ctx::item(
  self : Ctx,
  el : Element,
  parent : Style,
  baked : @MotionCore.Matrix?,
) -> Item? {
  let name = el.name
  if name.contains(":") || silent_elements.contains(name) {
    return None
  }
  if unsupported_elements.contains(name) {
    self.warn_once(
      "element:\{name}",
      "unsupported element <\{name}> is ignored",
    )
    return None
  }
  let props = properties(el.attrs)
  if props.get("display") is Some("none") {
    return None
  }
  for key in ["clip-path", "mask", "filter"] {
    if props.get(key) is Some(v) && v != "none" {
      self.warn_once("prop:\{key}", "unsupported \{key} is ignored")
    }
  }
  let label = match el.attr("id") {
    Some(id) => "<\{name} #\{id}>"
    None => "<\{name}>"
  }
  let warn = (m : String) => self.warn("\{label} \{m}")
  let own = match el.attr("transform") {
    Some(s) => parse_transform(s, warn)
    None => @MotionCore.identity
  }
  let total = match baked {
    Some(m) => Some(m.multiply(own))
    None => if decompose(own) is Some(_) { None } else { Some(own) }
  }
  let xf = if total is None { own } else { @MotionCore.identity }
  let style = parent.apply(props, warn)
  let opacity = match props.get("opacity") {
    Some(v) => clamp01(parse_length(v, whole=1.0).unwrap_or(1.0))
    None => 1.0
  }
  match name {
    "g" | "a" | "svg" => {
      if name == "svg" {
        self.warn_once(
          "nested-svg", "nested <svg> is treated as a group (its viewBox is ignored)",
        )
      }
      let kids = self.children(el, style, total)
      let id = self.claim(el)
      if kids.is_empty() && id is None {
        return None
      }
      let mut box = None
      for k in kids {
        if k.box is Some(b) {
          box = union_box(box, map_box(k.xf, b))
        }
      }
      Some({ id, xf, opacity, visible: style.visible, box, body: Group(kids), })
    }
    _ => {
      guard self.geometry(el) is Some((geometry, line)) else {
        if ["rect", "circle", "ellipse", "line", "polyline", "polygon", "path"].contains(
            name,
          ) &&
          el.attr("d") is Some(_) {
          warn("has no drawable geometry")
        }
        return None
      }
      let mut style = style
      let geometry = match total {
        Some(m) => {
          let k = (m.a * m.d - m.b * m.c).abs().sqrt()
          style = {
            ..style,
            stroke_width: style.stroke_width * k,
            dashes: style.dashes.map(d => d * k),
            dash_offset: style.dash_offset * k,
          }
          Outline(transform_path(geometry.outline(), m))
        }
        None => geometry
      }
      guard geometry.bounds() is Some(box) else { return None }
      let id = self.claim(el)
      Some({
        id,
        xf,
        opacity,
        visible: style.visible,
        box: Some(box),
        body: Shape({ geometry, style, bake: total, line, }),
      })
    }
  }
}

///|
fn Ctx::gradient_attr(self : Ctx, el : Element, name : String) -> String? {
  let mut cur = el
  for _ in 0..<8 {
    if cur.attr(name) is Some(v) {
      return Some(v)
    }
    guard cur.href() is Some(href) else { return None }
    guard href.has_prefix("#") &&
      self.gradients.get(href[1:].to_owned()) is Some(next) else {
      return None
    }
    cur = next
  }
  None
}

///|
fn Ctx::gradient_stops(
  self : Ctx,
  el : Element,
  opacity : Double,
) -> Array[@MotionCore.Stop] {
  let mut cur = el
  for _ in 0..<8 {
    let stops = cur.children.filter(c => c.name == "stop")
    if !stops.is_empty() {
      let mut last = 0.0
      return stops.map(s => {
        let props = properties(s.attrs)
        let at = clamp01(s.number("offset", whole=1.0).unwrap_or(0.0))
        let at = if at < last { last } else { at }
        last = at
        let color = match props.get("stop-color") {
          Some(v) => parse_color(v).unwrap_or(@MotionCore.black)
          None => @MotionCore.black
        }
        let o = match props.get("stop-opacity") {
          Some(v) => clamp01(parse_length(v, whole=1.0).unwrap_or(1.0))
          None => 1.0
        }
        { at, color: color.alpha(color.a * o * opacity), }
      })
    }
    guard cur.href() is Some(href) else { return [] }
    guard href.has_prefix("#") &&
      self.gradients.get(href[1:].to_owned()) is Some(next) else {
      return []
    }
    cur = next
  }
  []
}

///|
/// A gradient paint in the unit box of `box`. A `gradientTransform` is
/// applied to the gradient's points, so a non-uniform or skewing one is
/// approximated.
fn Ctx::gradient(
  self : Ctx,
  id : String,
  opacity : Double,
  box : (Double, Double, Double, Double),
  bake : @MotionCore.Matrix?,
) -> @MotionCore.Paint? {
  guard self.gradients.get(id) is Some(el) else {
    self.warn("unknown gradient #\{id}; painted as none")
    return None
  }
  let stops = self.gradient_stops(el, opacity)
  if stops.is_empty() {
    self.warn("gradient #\{id} has no stops; painted as none")
    return None
  }
  let stops = if stops.length() == 1 {
    [{ ..stops[0], at: 0.0, }, { ..stops[0], at: 1.0, }]
  } else {
    stops
  }
  if self.gradient_attr(el, "spreadMethod") is Some(m) && m != "pad" {
    self.warn_once("spread", "gradient spreadMethod \{m} is drawn as pad")
  }
  let user = self.gradient_attr(el, "gradientUnits") == Some("userSpaceOnUse")
  let (vw, vh) = self.viewport
  let gt = match self.gradient_attr(el, "gradientTransform") {
    Some(s) => parse_transform(s, m => self.warn("gradient #\{id} \{m}"))
    None => @MotionCore.identity
  }
  let m = if user {
    match bake {
      Some(b) => b.multiply(gt)
      None => gt
    }
  } else {
    gt
  }
  let (x0, y0, x1, y1) = box
  let (w, h) = (x1 - x0, y1 - y0)
  let (w, h) = (if w > 0.0 { w } else { 1.0 }, if h > 0.0 { h } else { 1.0 })
  let unit = (p : (Double, Double)) => {
    if user {
      ((p.0 - x0) / w, (p.1 - y0) / h)
    } else {
      p
    }
  }
  let coord = (name : String, dflt : Double, whole : Double) => {
    match self.gradient_attr(el, name) {
      Some(v) => parse_length(v, whole~).unwrap_or(dflt)
      None => dflt
    }
  }
  let (rw, rh) = if user { (vw, vh) } else { (1.0, 1.0) }
  if el.name == "radialGradient" {
    let c = m.apply(coord("cx", 0.5 * rw, rw), coord("cy", 0.5 * rh, rh))
    let r = coord("r", 0.5 * (rw + rh) / 2.0, (rw + rh) / 2.0)
    let (rx, ry) = (
      r * (m.a * m.a + m.b * m.b).sqrt(),
      r * (m.c * m.c + m.d * m.d).sqrt(),
    )
    if (m.a * m.c + m.b * m.d).abs() > 1.0e-9 * (rx * ry + 1.0) {
      self.warn_once(
        "grad-skew", "a skewing gradientTransform on a radial gradient is approximated",
      )
    }
    if self.gradient_attr(el, "fx") is Some(_) ||
      self.gradient_attr(el, "fy") is Some(_) {
      self.warn_once("focal", "radial gradient focal points are ignored")
    }
    let radius = if user { (rx / w, ry / h) } else { (rx, ry) }
    Some(Radial(center=unit(c), radius~, stops~))
  } else {
    let p1 = m.apply(coord("x1", 0.0, rw), coord("y1", 0.0, rh))
    let p2 = m.apply(coord("x2", rw, rw), coord("y2", 0.0, rh))
    Some(Linear(start=unit(p1), end=unit(p2), stops~))
  }
}

///|
fn Ctx::paint(
  self : Ctx,
  spec : PaintSpec,
  opacity : Double,
  box : (Double, Double, Double, Double),
  bake : @MotionCore.Matrix?,
) -> @MotionCore.Paint {
  match spec {
    NoPaint => Solid(@MotionCore.clear)
    Flat(c) => Solid(c.alpha(c.a * opacity))
    Url(id) =>
      match self.gradient(id, opacity, box, bake) {
        Some(p) => p
        None => Solid(@MotionCore.clear)
      }
  }
}

///|
fn Ctx::stroke_color(
  self : Ctx,
  spec : PaintSpec,
  opacity : Double,
) -> @MotionCore.Color? {
  match spec {
    NoPaint => None
    Flat(c) => Some(c.alpha(c.a * opacity))
    Url(id) => {
      self.warn_once(
        "stroke-gradient", "gradient strokes are drawn in the gradient's first stop colour",
      )
      let stops = match self.gradients.get(id) {
        Some(el) => self.gradient_stops(el, opacity)
        None => []
      }
      match stops.get(0) {
        Some(s) => Some(s.color)
        None => None
      }
    }
  }
}

///|
/// What an import returns: the root group, a handle for every element that
/// has an `id`, and a warning for everything that could not be imported
/// faithfully.
pub struct Svg {
  /// The group holding the whole drawing.
  root : @Motion.Node
  /// Size of the drawing in points after fitting.
  size : (Double, Double)
  warnings : Array[String]
  priv nodes : Map[String, @Motion.Node]
  priv homes : Map[String, (Double, Double)]
  priv order : Array[String]
}

///|
/// The node imported from the element with this `id`.
pub fn Svg::find(self : Svg, id : String) -> @Motion.Node? {
  self.nodes.get(id)
}

///|
/// Like `find`, but aborts when there is no such element.
pub fn Svg::node(self : Svg, id : String) -> @Motion.Node {
  match self.nodes.get(id) {
    Some(n) => n
    None =>
      abort("svg: no element with id '\{id}'; have \{self.order.join(", ")}")
  }
}

///|
/// Where the node of `id` sits in its parent as imported (its `position`),
/// for animating relative to it.
pub fn Svg::home(self : Svg, id : String) -> (Double, Double) {
  match self.homes.get(id) {
    Some(p) => p
    None =>
      abort("svg: no element with id '\{id}'; have \{self.order.join(", ")}")
  }
}

///|
/// Ids in document order.
pub fn Svg::ids(self : Svg) -> Array[String] {
  self.order.copy()
}

///|
fn emit(
  ctx : Ctx,
  b : @Motion.Builder,
  item : Item,
  name : String?,
  parent : @Motion.Node?,
  origin : (Double, Double),
  prefix : String,
  clip : Bool,
  nodes : Map[String, @Motion.Node],
  homes : Map[String, (Double, Double)],
  order : Array[String],
) -> @Motion.Node {
  let (x0, y0, x1, y1) = match item.box {
    Some(box) => box
    None => (0.0, 0.0, 0.0, 0.0)
  }
  let (w, h) = (x1 - x0, y1 - y0)
  let (rotation, sx, sy) = decompose(item.xf).unwrap_or((0.0, 1.0, 1.0))
  let (px, py) = item.xf.apply(x0 + w / 2.0, y0 + h / 2.0)
  let at = (px - origin.0, py - origin.1)
  let opacity : Double? = if item.opacity < 1.0 {
    Some(item.opacity)
  } else {
    None
  }
  let visible : Bool? = if item.visible { None } else { Some(false) }
  let note = (n : @Motion.Node) => {
    if item.id is Some(id) {
      nodes[id] = n
      homes[id] = at
      order.push(id)
    }
  }
  let node = match item.body {
    Group(kids) => {
      let g = b.group(
        name?,
        parent?,
        at~,
        size=(w, h),
        opacity?,
        visible?,
        clip~,
      )
      note(g)
      for k in kids {
        let kid_name = match k.id {
          Some(id) => Some(prefix + id)
          None => None
        }
        ignore(
          emit(
            ctx,
            b,
            k,
            kid_name,
            Some(g),
            (x0, y0),
            prefix,
            false,
            nodes,
            homes,
            order,
          ),
        )
      }
      g
    }
    Shape({ geometry, style, bake, line, }) => {
      let paint : @MotionCore.Paint = if line {
        Solid(@MotionCore.clear)
      } else {
        ctx.paint(style.fill, style.fill_opacity, (x0, y0, x1, y1), bake)
      }
      let stroke = ctx.stroke_color(style.stroke, style.stroke_opacity)
      let stroke_width : Double? = if stroke is Some(_) {
        Some(style.stroke_width)
      } else {
        None
      }
      let dashes : Array[Double]? = if stroke is Some(_) &&
        !style.dashes.is_empty() {
        Some(style.dashes)
      } else {
        None
      }
      let dash_phase : Double? = if dashes is Some(_) {
        Some(style.dash_offset)
      } else {
        None
      }
      match geometry {
        Box(_, _, _, _, rx, ry) if rx == ry && style.join is Miter =>
          b.rect(
            size=(w, h),
            radius=rx,
            name?,
            parent?,
            at~,
            opacity?,
            visible?,
            fill=paint,
            stroke?,
            stroke_width?,
            dashes?,
            dash_phase?,
          )
        Oval(_, _, _, _) =>
          b.ellipse(
            size=(w, h),
            name?,
            parent?,
            at~,
            opacity?,
            visible?,
            fill=paint,
            stroke?,
            stroke_width?,
            dashes?,
            dash_phase?,
          )
        _ =>
          b.path(
            transform_path(
              geometry.outline(),
              @MotionCore.Matrix::translate(-x0, -y0),
            ),
            name?,
            parent?,
            at~,
            size=(w, h),
            opacity?,
            visible?,
            fill=paint,
            stroke?,
            stroke_width?,
            cap=style.cap,
            join=style.join,
            dashes?,
            dash_phase?,
          )
      }
    }
  }
  if !(item.body is Group(_)) {
    note(node)
  }
  if rotation != 0.0 {
    b.init(node.rotation, rotation)
  }
  if sx != 1.0 {
    b.init(node.scale_x, sx)
  }
  if sy != 1.0 {
    b.init(node.scale_y, sy)
  }
  node
}

///|
/// Imports `source` into `b`: one node per element (groups become groups,
/// shapes become rect, ellipse or path nodes), nested under a root group
/// named `name`. The drawing's viewBox is fitted into `size` (default: the
/// svg's width and height, else the viewBox) and its top-left placed at
/// `at` in `parent`. Nodes with an `id` are named `prefix` + id and can be
/// reached through the result. With `clip` the root group clips to the
/// viewBox.
///
/// Every node pivots on the centre of its own bounds, so a leaf rotates
/// and scales about itself. Unsupported features are listed in
/// `Svg::warnings`; they never abort.
pub fn import_svg(
  b : @Motion.Builder,
  source : String,
  name? : String,
  parent? : @Motion.Node,
  at~ : (Double, Double) = (0.0, 0.0),
  size? : (Double, Double),
  prefix~ : String = "",
  clip~ : Bool = false,
) -> Svg {
  let ctx : Ctx = {
    warnings: [],
    once: Map([]),
    gradients: Map([]),
    seen: Map([]),
    viewport: (100.0, 100.0),
  }
  let doc = parse_xml(source) catch {
    Bad(msg) => {
      ctx.warn("invalid SVG: \{msg}")
      let root = b.group(name?, parent?, at~)
      return {
        root,
        size: (0.0, 0.0),
        warnings: ctx.warnings,
        nodes: Map([]),
        homes: Map([]),
        order: [],
      }
    }
  }
  if doc.name != "svg" {
    ctx.warn("root element is <\{doc.name}>, expected <svg>")
  }
  ctx.collect_gradients(doc)
  let width = doc.number("width")
  let height = doc.number("height")
  let view = match doc.attr("viewBox") {
    Some(v) => {
      let a = numbers(v)
      if a.length() == 4 && a[2] > 0.0 && a[3] > 0.0 {
        Some((a[0], a[1], a[2], a[3]))
      } else {
        ctx.warn("bad viewBox '\{v}'")
        None
      }
    }
    None => None
  }
  let (vw, vh) = match (view, width, height) {
    (Some((_, _, w, h)), _, _) => (w, h)
    (None, Some(w), Some(h)) => (w, h)
    _ => (100.0, 100.0)
  }
  ctx.viewport = (vw, vh)
  let base = Style::initial().apply(properties(doc.attrs), m => {
    ctx.warn("<svg> \{m}")
  })
  let kids = ctx.children(doc, base, None)
  let mut content = None
  for k in kids {
    if k.box is Some(box) {
      content = union_box(content, map_box(k.xf, box))
    }
  }
  let (vx, vy, vw, vh) = match (view, width, height) {
    (Some(v), _, _) => v
    (None, Some(w), Some(h)) => (0.0, 0.0, w, h)
    _ =>
      match content {
        Some((x0, y0, x1, y1)) => (x0, y0, x1 - x0, y1 - y0)
        None => (0.0, 0.0, 0.0, 0.0)
      }
  }
  let (tw, th) = match (size, width, height) {
    (Some(s), _, _) => s
    (None, Some(w), Some(h)) => (w, h)
    _ => (vw, vh)
  }
  let k = if vw > 0.0 && vh > 0.0 {
    let (a, c) = (tw / vw, th / vh)
    if a < c {
      a
    } else {
      c
    }
  } else {
    1.0
  }
  let (ox, oy) = ((tw - vw * k) / 2.0, (th - vh * k) / 2.0)
  let xf = @MotionCore.Matrix::translate(at.0 + ox, at.1 + oy)
    .multiply(@MotionCore.Matrix::rotate_scale(0.0, k, k))
    .multiply(@MotionCore.Matrix::translate(-vx, -vy))
  let opacity = match properties(doc.attrs).get("opacity") {
    Some(v) => clamp01(parse_length(v, whole=1.0).unwrap_or(1.0))
    None => 1.0
  }
  let root_item : Item = {
    id: None,
    xf,
    opacity,
    visible: true,
    box: Some((vx, vy, vx + vw, vy + vh)),
    body: Group(kids),
  }
  let nodes = Map([])
  let homes = Map([])
  let order = []
  let root = emit(
    ctx,
    b,
    root_item,
    name,
    parent,
    (0.0, 0.0),
    prefix,
    clip,
    nodes,
    homes,
    order,
  )
  { root, size: (vw * k, vh * k), warnings: ctx.warnings, nodes, homes, order, }
}
