///|
/// Vector SVG and Lottie emit from core `Frame` / `Player` samples.
/// Approach follows motionir `@motionir/svg` / `@motionir/lottie` (path `d`,
/// CSS timeline, Bodymovin shape layers) but projects our Scene+Player
/// frames — not a SceneIR replacement.

///|
pub(all) enum VectorHandling {
  Native
  Baked
  Approximated
  Dropped
}

///|
pub(all) struct VectorNote {
  feature : String
  handling : VectorHandling
  layer : String
  detail : String
}

///|
/// Result of a vector emit: document text plus feature notes.
pub(all) struct VectorCursor {
  x : Double
  y : Double
  visible : Bool
  click : Bool
}

///|
/// Recording-style input caption overlay (optional). Matches MotionFilm's
/// bottom pill: round black 0.62 capsule, 11pt white text.
pub(all) struct VectorCaption {
  text : String
  visible : Bool
}

///|
pub(all) struct VectorEmit {
  target : String
  output : String
  notes : Array[VectorNote]
  ok : Bool
}

///|
/// Per-node PNG tiles for Image/Shader fallback in vector emit.
/// `frames[i]` is a `data:image/png;base64,...` URI for sample i, or "".
/// Placement uses the live node world AABB at that sample.
pub(all) struct VectorBitmap {
  key : String
  frames : Array[String]
  /// Parallel to `frames`: canvas AABB (x, y, w, h) of the crop.
  boxes : Array[(Double, Double, Double, Double)]
}

///|
fn xml_esc(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
}

///|
fn svg_num(x : Double) -> String {
  fmt_path_num(x, 3)
}

///|
fn color_rgb(c : Color) -> String {
  let r = (clamp(c.r, 0.0, 1.0) * 255.0 + 0.5).floor().to_int()
  let g = (clamp(c.g, 0.0, 1.0) * 255.0 + 0.5).floor().to_int()
  let b = (clamp(c.b, 0.0, 1.0) * 255.0 + 0.5).floor().to_int()
  "rgb(\{r}, \{g}, \{b})"
}

///|
fn color_alpha(c : Color) -> Double {
  clamp(c.a, 0.0, 1.0)
}

///|
fn tinted(c : Color, tint : Color) -> Color {
  { r: c.r * tint.r, g: c.g * tint.g, b: c.b * tint.b, a: c.a * tint.a, }
}

///|
fn matrix_attr(m : Matrix) -> String {
  "matrix(\{svg_num(m.a)} \{svg_num(m.b)} \{svg_num(m.c)} \{svg_num(m.d)} \{svg_num(m.e)} \{svg_num(m.f)})"
}

///|
fn already_noted(
  notes : Array[VectorNote],
  feature : String,
  layer : String,
) -> Bool {
  notes.iter().any(n => n.feature == feature && n.layer == layer)
}

///|
fn fill_color_of(paint : Paint, tint : Color) -> Color {
  match paint {
    Solid(c) => tinted(c, tint)
    Linear(stops~, ..) | Radial(stops~, ..) =>
      if stops.is_empty() {
        tinted(clear, tint)
      } else {
        tinted(stops[0].color, tint)
      }
  }
}

///|
fn tint_paint(paint : Paint, tint : Color) -> Paint {
  match paint {
    Solid(c) => Solid(tinted(c, tint))
    Linear(start~, end~, stops~) =>
      Linear(
        start~,
        end~,
        stops=stops.map(s => { at: s.at, color: tinted(s.color, tint), }),
      )
    Radial(center~, radius~, stops~) =>
      Radial(
        center~,
        radius~,
        stops=stops.map(s => { at: s.at, color: tinted(s.color, tint), }),
      )
  }
}

///|
fn paint_is_gradient(paint : Paint) -> Bool {
  match paint {
    Linear(..) | Radial(..) => true
    Solid(_) => false
  }
}

///|
fn svg_stop_elems(stops : Array[Stop]) -> String {
  let parts = []
  for s in stops {
    let c = s.color
    parts.push(
      "<stop offset=\"\{svg_num(s.at)}\" stop-color=\"\{color_rgb(c)}\" stop-opacity=\"\{svg_num(color_alpha(c))}\"/>",
    )
  }
  parts.join("")
}

///|
/// Emit an SVG gradient into `defs` and return fill attrs.
/// Unit-box paints use `objectBoundingBox` (same as CAGradientLayer).
priv struct SvgDefBag {
  contents : Array[String]
  ids : Array[String]
}

///|
fn SvgDefBag::new() -> SvgDefBag {
  { contents: [], ids: [], }
}

///|
fn SvgDefBag::intern(self : SvgDefBag, content : String) -> String {
  for i, c in self.contents {
    if c == content {
      return self.ids[i]
    }
  }
  let id = "grad\{self.ids.length()}"
  self.contents.push(content)
  self.ids.push(id)
  id
}

///|
fn SvgDefBag::emit(self : SvgDefBag) -> String {
  let parts = []
  for i, content in self.contents {
    let id = self.ids[i]
    // content is the element with a placeholder id token __ID__
    parts.push(content.replace_all(old="__ID__", new=id))
  }
  if parts.is_empty() {
    ""
  } else {
    "<defs>\{parts.join("")}</defs>"
  }
}

///|

///|
fn shadow_active(sh : Shadow) -> Bool {
  sh.opacity > 1.0e-4 && sh.radius > 1.0e-4 && color_alpha(sh.color) > 1.0e-4
}

///|
/// AppKit-style soft shadow/glow as SVG feDropShadow (radius → stdDeviation/2).
fn svg_shadow_filter_id(sh : Shadow, defs : SvgDefBag) -> String? {
  if !shadow_active(sh) {
    return None
  }
  // Core Animation shadowRadius ≈ Gaussian sigma. Measured on f200: SVG
  // stdDeviation = radius/2 was ~half the raster halo width. Use ~11/12 * radius.
  let std = sh.radius * (11.0 / 12.0)
  let (dx, dy) = sh.offset
  let content = "<filter id=\"__ID__\" x=\"-80%\" y=\"-80%\" width=\"260%\" height=\"260%\" color-interpolation-filters=\"sRGB\"><feDropShadow dx=\"\{svg_num(dx)}\" dy=\"\{svg_num(dy)}\" stdDeviation=\"\{svg_num(std)}\" flood-color=\"\{color_rgb(sh.color)}\" flood-opacity=\"\{svg_num(sh.opacity * color_alpha(sh.color))}\"/></filter>"
  Some(defs.intern(content))
}

///|
fn paint_fill_attrs(
  paint : Paint,
  tint : Color,
  notes : Array[VectorNote],
  layer : String,
  defs : SvgDefBag,
) -> (String, String) {
  let paint = tint_paint(paint, tint)
  match paint {
    Solid(c) =>
      (
        "fill=\"\{color_rgb(c)}\"",
        "fill-opacity=\"\{svg_num(color_alpha(c))}\"",
      )
    Linear(start~, end~, stops~) => {
      if !already_noted(notes, "gradient", layer) {
        notes.push({
          feature: "gradient",
          handling: Native,
          layer,
          detail: "SVG linearGradient objectBoundingBox",
        })
      }
      let content = "<linearGradient id=\"__ID__\" gradientUnits=\"objectBoundingBox\" x1=\"\{svg_num(start.0)}\" y1=\"\{svg_num(start.1)}\" x2=\"\{svg_num(end.0)}\" y2=\"\{svg_num(end.1)}\">\{svg_stop_elems(stops)}</linearGradient>"
      let grad_id = defs.intern(content)
      ("fill=\"url(#\{grad_id})\"", "fill-opacity=\"1\"")
    }
    Radial(center~, radius~, stops~) => {
      if !already_noted(notes, "gradient", layer) {
        notes.push({
          feature: "gradient",
          handling: Native,
          layer,
          detail: "SVG radialGradient objectBoundingBox",
        })
      }
      let r = if radius.0 > radius.1 { radius.0 } else { radius.1 }
      let content = "<radialGradient id=\"__ID__\" gradientUnits=\"objectBoundingBox\" cx=\"\{svg_num(center.0)}\" cy=\"\{svg_num(center.1)}\" r=\"\{svg_num(r)}\">\{svg_stop_elems(stops)}</radialGradient>"
      let grad_id = defs.intern(content)
      ("fill=\"url(#\{grad_id})\"", "fill-opacity=\"1\"")
    }
  }
}

///|
/// Lottie gradient stops: [off,r,g,b,...] then [off,a,...] (motionir encodeGradientStops).
fn encode_lottie_gradient_stops(stops : Array[Stop]) -> String {
  let color_parts = []
  let alpha_parts = []
  for s in stops {
    let c = s.color
    color_parts.push("\{jnum(s.at)},\{jnum(c.r)},\{jnum(c.g)},\{jnum(c.b)}")
    alpha_parts.push("\{jnum(s.at)},\{jnum(c.a)}")
  }
  if color_parts.is_empty() {
    return "[0,0,0,0,1,0]"
  }
  "[\{(color_parts + alpha_parts).join(",")}]"
}

///|
fn lottie_gradient_endpoints(
  paint : Paint,
  size : (Double, Double),
  world : Matrix,
) -> ((Double, Double), (Double, Double), Int32) {
  match paint {
    Linear(start~, end~, ..) => {
      // SVG emits these paints as objectBoundingBox gradients, which scale the
      // unit box by the bbox width/height before projecting. The gradient
      // direction in local space is therefore (dx/w, dy/h), not (dx, dy), and
      // the end point must be moved so t still reaches 1 at the unit end.
      let w = size.0
      let h = size.1
      let dx = end.0 - start.0
      let dy = end.1 - start.1
      let s = world.apply(start.0 * w, start.1 * h)
      let denom = if w.abs() > 1.0e-9 && h.abs() > 1.0e-9 {
        dx * dx / (w * w) + dy * dy / (h * h)
      } else {
        0.0
      }
      let e = if denom > 1.0e-12 {
        let d = dx * dx + dy * dy
        world.apply(
          start.0 * w + d * dx / (w * denom),
          start.1 * h + d * dy / (h * denom),
        )
      } else {
        world.apply(end.0 * w, end.1 * h)
      }
      (s, e, 1)
    }
    Radial(center~, radius~, ..) => {
      let c = world.apply(center.0 * size.0, center.1 * size.1)
      let r = if radius.0 > radius.1 { radius.0 } else { radius.1 }
      let edge = world.apply((center.0 + r) * size.0, center.1 * size.1)
      (c, edge, 2)
    }
    Solid(_) => ((0.0, 0.0), (1.0, 0.0), 1)
  }
}

///|
fn paint_stops(paint : Paint) -> Array[Stop] {
  match paint {
    Linear(stops~, ..) | Radial(stops~, ..) => stops
    Solid(c) => [{ at: 0.0, color: c, }, { at: 1.0, color: c, }]
  }
}

///|
fn lottie_fill_shape_from_paints(
  paints : Array[Paint],
  sizes : Array[(Double, Double)],
  worlds : Array[Matrix],
  notes : Array[VectorNote],
  layer : String,
) -> String {
  if paints.is_empty() {
    return "{\"ty\":\"fl\",\"c\":{\"a\":0,\"k\":[0,0,0,1]},\"o\":{\"a\":0,\"k\":100},\"r\":1,\"nm\":\"Fill\"}"
  }
  let mut grad_i = -1
  for i, paint in paints {
    if paint_is_gradient(paint) {
      grad_i = i
      break
    }
  }
  if grad_i >= 0 {
    let first = paints[grad_i]
    if !already_noted(notes, "gradient", layer) {
      notes.push({
        feature: "gradient",
        handling: Native,
        layer,
        detail: "Lottie gf gradient fill",
      })
    }
    let stops0 = paint_stops(first)
    let size0 = if grad_i < sizes.length() { sizes[grad_i] } else { (1.0, 1.0) }
    let world0 = if grad_i < worlds.length() {
      worlds[grad_i]
    } else {
      identity
    }
    let (s0, e0, _) = lottie_gradient_endpoints(first, size0, world0)
    let g_keys = []
    let s_keys = []
    let e_keys = []
    let mut prev_g = ""
    let mut prev_s = (0.0, 0.0)
    let mut prev_e = (0.0, 0.0)
    let mut first_key = true
    for fi, paint in paints {
      let stops = paint_stops(paint)
      let size = if fi < sizes.length() { sizes[fi] } else { (1.0, 1.0) }
      let world = if fi < worlds.length() { worlds[fi] } else { identity }
      let (s, e, _) = lottie_gradient_endpoints(paint, size, world)
      let g = encode_lottie_gradient_stops(stops)
      if first_key || g != prev_g {
        g_keys.push("{\"t\":\{fi},\"s\":\{g},\"h\":1}")
        prev_g = g
      }
      if first_key ||
        (s.0 - prev_s.0).abs() > 1.0e-6 ||
        (s.1 - prev_s.1).abs() > 1.0e-6 {
        s_keys.push("{\"t\":\{fi},\"s\":[\{jnum(s.0)},\{jnum(s.1)}],\"h\":1}")
        prev_s = s
      }
      if first_key ||
        (e.0 - prev_e.0).abs() > 1.0e-6 ||
        (e.1 - prev_e.1).abs() > 1.0e-6 {
        e_keys.push("{\"t\":\{fi},\"s\":[\{jnum(e.0)},\{jnum(e.1)}],\"h\":1}")
        prev_e = e
      }
      first_key = false
    }
    let g_prop = if g_keys.length() > 1 {
      "{\"a\":1,\"k\":[\{g_keys.join(",")}]}"
    } else {
      "{\"a\":0,\"k\":\{encode_lottie_gradient_stops(stops0)}}"
    }
    let s_prop = if s_keys.length() > 1 {
      "{\"a\":1,\"k\":[\{s_keys.join(",")}]}"
    } else {
      "{\"a\":0,\"k\":[\{jnum(s0.0)},\{jnum(s0.1)}]}"
    }
    let e_prop = if e_keys.length() > 1 {
      "{\"a\":1,\"k\":[\{e_keys.join(",")}]}"
    } else {
      "{\"a\":0,\"k\":[\{jnum(e0.0)},\{jnum(e0.1)}]}"
    }
    let ty = match first {
      Radial(..) => 2
      _ => 1
    }
    return "{\"ty\":\"gf\",\"t\":\{ty},\"s\":\{s_prop},\"e\":\{e_prop},\"g\":{\"p\":\{stops0.length()},\"k\":\{g_prop}},\"o\":{\"a\":0,\"k\":100},\"r\":1,\"nm\":\"Gradient Fill\"}"
  }
  let colors = paints.map(p => fill_color_of(p, white))
  let fill_ks = lottie_color_prop(colors)
  // lottie-web multiplies fill color by `o`; locking o to colors[0].a leaves
  // layers that start transparent (shot bg, dots) invisible for the whole
  // timeline even when later color alphas are opaque.
  let fill_o = lottie_scalar_prop(colors.map(c => c.a * 100.0))
  "{\"ty\":\"fl\",\"c\":\{fill_ks},\"o\":\{fill_o},\"r\":1,\"nm\":\"Fill\"}"
}

///|
fn stroke_attrs(n : NodeFrame) -> String {
  if n.stroke_width <= 0.0 || color_alpha(n.stroke) <= 0.0 {
    return "stroke=\"none\""
  }
  let c = tinted(n.stroke, n.tint)
  let cap = match n.cap {
    Butt => "butt"
    Round => "round"
    Square => "square"
  }
  let join = match n.join {
    Miter => "miter"
    Round => "round"
    Bevel => "bevel"
  }
  let mut dash = ""
  let (ts, te) = n.trim
  if ts > 0.0 || te < 1.0 {
    let len = n.path.length()
    let visible = clamp(te - ts, 0.0, 1.0) * len
    // A zero-length dash with a round cap is painted as a dot in SVG.
    // Core Animation draws nothing, so drop the stroke entirely.
    if visible <= 1.0e-6 {
      return "stroke=\"none\""
    }
    let gap = len
    // visible+gap reveals [ts, te] from the path start when offset = -ts*len.
    // Do not mix with the single-dash "len / len*(1-te)" convention — that
    // shifts the dash mid-path and shortens early trim (e.g. check at f200).
    let phase = -ts * len + n.dash_phase
    dash = " stroke-dasharray=\"\{svg_num(visible)} \{svg_num(gap)}\" stroke-dashoffset=\"\{svg_num(phase)}\""
  } else if !n.dashes.is_empty() {
    let parts = n.dashes.map(d => svg_num(d))
    dash = " stroke-dasharray=\"\{parts.join(" ")}\" stroke-dashoffset=\"\{svg_num(n.dash_phase)}\""
  }
  "stroke=\"\{color_rgb(c)}\" stroke-opacity=\"\{svg_num(color_alpha(c))}\" stroke-width=\"\{svg_num(n.stroke_width)}\" stroke-linecap=\"\{cap}\" stroke-linejoin=\"\{join}\"\{dash}"
}

///|

///|
/// Axis-aligned canvas box of a node's local size under `world`.
pub fn node_world_aabb(n : NodeFrame) -> (Double, Double, Double, Double) {
  let w = n.size.0
  let h = n.size.1
  let corners = [(0.0, 0.0), (w, 0.0), (0.0, h), (w, h)]
  let mut min_x = 0.0
  let mut min_y = 0.0
  let mut max_x = 0.0
  let mut max_y = 0.0
  for i, c in corners {
    let (x, y) = n.world.apply(c.0, c.1)
    if i == 0 {
      min_x = x
      min_y = y
      max_x = x
      max_y = y
    } else {
      if x < min_x {
        min_x = x
      }
      if y < min_y {
        min_y = y
      }
      if x > max_x {
        max_x = x
      }
      if y > max_y {
        max_y = y
      }
    }
  }
  (min_x, min_y, max_x - min_x, max_y - min_y)
}

///|
fn bitmap_index(bitmaps : Array[VectorBitmap]) -> Map[String, Int32] {
  let out : Map[String, Int32] = Map([])
  for i, b in bitmaps {
    out[b.key] = i
  }
  out
}

///|
fn emit_bitmap_image(
  n : NodeFrame,
  uri : String,
  out : StringBuilder,
  box~ : (Double, Double, Double, Double)? = None,
) -> Unit {
  if uri == "" {
    return
  }
  let (x, y, w, h) = match box {
    Some(b) => b
    None => node_world_aabb(n)
  }
  if w <= 0.0 || h <= 0.0 {
    return
  }
  out.write_string(
    "<image opacity=\"\{svg_num(n.world_opacity)}\" x=\"\{svg_num(x)}\" y=\"\{svg_num(y)}\" width=\"\{svg_num(w)}\" height=\"\{svg_num(h)}\" href=\"\{uri}\" preserveAspectRatio=\"none\"/>",
  )
}

///|
fn node_is_drawable(n : NodeFrame) -> Bool {
  if !n.visible || n.world_opacity <= 0.0 {
    return false
  }
  match n.kind {
    Group | Replicator(_) => false
    Image(_) | Shader(_) => false
    Text(_) | Rect | Ellipse | Path => true
  }
}

///|
fn node_is_text(n : NodeFrame) -> Bool {
  n.kind is Text(_)
}

///|

///|
fn note_undrawable(n : NodeFrame, notes : Array[VectorNote]) -> Unit {
  match n.kind {
    Image(_) =>
      if !already_noted(notes, "image", n.key) {
        notes.push({
          feature: "image",
          handling: Dropped,
          layer: n.key,
          detail: "image nodes are not vectorized",
        })
      }
    Shader(_) =>
      if !already_noted(notes, "shader", n.key) {
        notes.push({
          feature: "shader",
          handling: Dropped,
          layer: n.key,
          detail: "shader nodes need bitmap/GPU",
        })
      }
    _ => ()
  }
}

///|
fn text_anchor(align : Align) -> String {
  match align {
    Left => "start"
    Center => "middle"
    Right => "end"
  }
}

///|
/// Local glyph origin inside the text box — same as SVG `<text x y>`.
fn text_local_xy(n : NodeFrame) -> (Double, Double) {
  match n.kind {
    Text(style) => {
      let x = match style.align {
        Left => 0.0
        Center => n.size.0 / 2.0
        Right => n.size.0
      }
      (x, n.size.1 * 0.75)
    }
    _ => (0.0, 0.0)
  }
}

///|
/// Canvas position of the SVG text origin after `extra * world`.
fn text_canvas_pos(n : NodeFrame, extra : Matrix) -> (Double, Double) {
  let (lx, ly) = text_local_xy(n)
  Matrix::multiply(extra, n.world).apply(lx, ly)
}

///|
/// Same rule as film `canvas_background`.
fn composition_canvas_background(
  comp : Composition,
  view : CompositionFrame,
) -> Color {
  match view.outgoing {
    Some(i) => comp.shots[i].scene.background
    None =>
      match view.incoming {
        Some(i) => comp.shots[i].scene.background
        None => comp.background
      }
  }
}

///|
fn emit_node_text(
  n : NodeFrame,
  notes : Array[VectorNote],
  out : StringBuilder,
) -> Unit {
  guard n.kind is Text(style) else { return }
  let fill_c = fill_color_of(n.fill, n.tint)
  let anchor = text_anchor(style.align)
  let (x, y) = text_local_xy(n)
  if !already_noted(notes, "text", n.key) {
    notes.push({
      feature: "text",
      handling: Native,
      layer: n.key,
      detail: "SVG <text> from NodeFrame.content",
    })
  }
  out.write_string(
    "<text transform=\"\{matrix_attr(n.world)}\" opacity=\"\{svg_num(n.world_opacity)}\" x=\"\{svg_num(x)}\" y=\"\{svg_num(y)}\" text-anchor=\"\{anchor}\" dominant-baseline=\"auto\" font-family=\"\{xml_esc(style.font)}\" font-size=\"\{svg_num(style.size)}\" font-weight=\"\{svg_num(style.weight)}\" fill=\"\{color_rgb(fill_c)}\" fill-opacity=\"\{svg_num(color_alpha(fill_c))}\">\{xml_esc(n.content)}</text>",
  )
}

///|
fn emit_node_path(
  n : NodeFrame,
  notes : Array[VectorNote],
  out : StringBuilder,
  defs : SvgDefBag,
  bitmaps~ : Map[String, Int32] = {},
  bitmap_tiles~ : Array[VectorBitmap] = [],
  frame_i~ : Int32 = 0,
) -> Unit {
  match n.kind {
    Image(_) | Shader(_) => {
      match bitmaps.get(n.key) {
        Some(bi) => {
          let feature = if n.kind is Image(_) { "image" } else { "shader" }
          if !already_noted(notes, feature, n.key) {
            notes.push({
              feature,
              handling: Baked,
              layer: n.key,
              detail: "embedded PNG tile from film raster bake",
            })
          }
          let tile = bitmap_tiles[bi]
          if frame_i < tile.frames.length() {
            let box = if frame_i < tile.boxes.length() {
              Some(tile.boxes[frame_i])
            } else {
              None
            }
            emit_bitmap_image(n, tile.frames[frame_i], out, box~)
          }
        }
        None => note_undrawable(n, notes)
      }
      return
    }
    _ => ()
  }
  if !node_is_drawable(n) {
    note_undrawable(n, notes)
    return
  }
  if node_is_text(n) {
    emit_node_text(n, notes, out)
    return
  }
  if n.path.contours.is_empty() {
    return
  }
  let (fill, fill_op) = paint_fill_attrs(n.fill, n.tint, notes, n.key, defs)
  let stroke = stroke_attrs(n)
  let d = n.path.to_svg_d()
  let filt = match svg_shadow_filter_id(n.shadow, defs) {
    Some(id) => {
      if !already_noted(notes, "shadow", n.key) {
        notes.push({
          feature: "shadow",
          handling: Approximated,
          layer: n.key,
          detail: "SVG feDropShadow from NodeFrame.shadow",
        })
      }
      " filter=\"url(#\{id})\""
    }
    None => ""
  }
  out.write_string(
    "<path transform=\"\{matrix_attr(n.world)}\" opacity=\"\{svg_num(n.world_opacity)}\"\{filt} \{fill} \{fill_op} \{stroke} d=\"\{d}\"/>",
  )
}

///|

///|
fn emit_node_path_flipped(
  n : NodeFrame,
  notes : Array[VectorNote],
  out : StringBuilder,
  defs : SvgDefBag,
  shift : Matrix,
  op : CompDrawOp,
  width : Double,
  height : Double,
) -> Unit {
  if !node_is_drawable(n) {
    note_undrawable(n, notes)
    return
  }
  if node_is_text(n) {
    guard n.kind is Text(style) else { return }
    let fill_c = fill_color_of(n.fill, n.tint)
    let anchor = text_anchor(style.align)
    let (x, y) = text_canvas_pos(n, shift)
    let (wx, wy) = flip_warp_canvas_point(
      x,
      y,
      op.flip_deg,
      op.flip_rotate_x,
      op.flip_perspective,
      width,
      height,
    )
    let (gsx, gsy) = flip_glyph_scale(
      x,
      y,
      op.flip_deg,
      op.flip_rotate_x,
      op.flip_perspective,
      width,
      height,
    )
    if !already_noted(notes, "text", n.key) {
      notes.push({
        feature: "text",
        handling: Approximated,
        layer: n.key,
        detail: "flip scales text glyphs by the local perspective derivative around the text origin",
      })
    }
    let glyph_tf = "translate(\{svg_num(wx)} \{svg_num(wy)}) scale(\{svg_num(gsx)} \{svg_num(gsy)}) translate(\{svg_num(-x)} \{svg_num(-y)})"
    out.write_string(
      "<text transform=\"\{glyph_tf}\" opacity=\"\{svg_num(n.world_opacity * op.alpha)}\" x=\"\{svg_num(x)}\" y=\"\{svg_num(y)}\" text-anchor=\"\{anchor}\" dominant-baseline=\"auto\" font-family=\"\{xml_esc(style.font)}\" font-size=\"\{svg_num(style.size)}\" font-weight=\"\{svg_num(style.weight)}\" fill=\"\{color_rgb(fill_c)}\" fill-opacity=\"\{svg_num(color_alpha(fill_c))}\">\{xml_esc(n.content)}</text>",
    )
    return
  }
  if n.path.contours.is_empty() {
    return
  }
  let (fill, fill_op) = paint_fill_attrs(n.fill, n.tint, notes, n.key, defs)
  let stroke = stroke_attrs(n)
  let world = Matrix::multiply(shift, n.world)
  let dashed = !n.dashes.is_empty() || n.trim.0 > 0.0 || n.trim.1 < 1.0
  let stroke_on = n.stroke_width > 0.0 && color_alpha(n.stroke) > 0.0 && !dashed
  if stroke_on {
    let warped = path_after_shot_place_and_flip(
      n.path,
      world,
      op,
      width,
      height,
    )
    // Keep the node's own fill, but drop the screen-space stroke.
    let filt = match svg_shadow_filter_id(n.shadow, defs) {
      Some(id) => {
        if !already_noted(notes, "shadow", n.key) {
          notes.push({
            feature: "shadow",
            handling: Approximated,
            layer: n.key,
            detail: "SVG feDropShadow from NodeFrame.shadow",
          })
        }
        " filter=\"url(#\{id})\""
      }
      None => ""
    }
    out.write_string(
      "<path opacity=\"\{svg_num(n.world_opacity * op.alpha)}\"\{filt} \{fill} \{fill_op} stroke=\"none\" d=\"\{warped.to_svg_d()}\"/>",
    )
    let outline = n.path.stroke_outline(n.stroke_width)
    if !outline.contours.is_empty() {
      let warped_outline = path_after_shot_place_and_flip(
        outline, world, op, width, height,
      )
      let sc = tinted(n.stroke, n.tint)
      out.write_string(
        "<path opacity=\"\{svg_num(n.world_opacity * op.alpha)}\" fill=\"\{color_rgb(sc)}\" fill-opacity=\"\{svg_num(color_alpha(sc))}\" fill-rule=\"evenodd\" stroke=\"none\" d=\"\{warped_outline.to_svg_d()}\"/>",
      )
    }
  } else {
    let warped = path_after_shot_place_and_flip(
      n.path,
      world,
      op,
      width,
      height,
    )
    let filt = match svg_shadow_filter_id(n.shadow, defs) {
      Some(id) => {
        if !already_noted(notes, "shadow", n.key) {
          notes.push({
            feature: "shadow",
            handling: Approximated,
            layer: n.key,
            detail: "SVG feDropShadow from NodeFrame.shadow",
          })
        }
        " filter=\"url(#\{id})\""
      }
      None => ""
    }
    out.write_string(
      "<path opacity=\"\{svg_num(n.world_opacity * op.alpha)}\"\{filt} \{fill} \{fill_op} \{stroke} d=\"\{warped.to_svg_d()}\"/>",
    )
  }
}

///|
/// One SVG document for a single core frame. Real `<path d>` vectors, not
/// embedded bitmaps. Dropped/approximated features are listed in `notes`.
pub fn Frame::to_vector_svg(
  self : Frame,
  width : Double,
  height : Double,
  background~ : Color = clear,
  title~ : String = "",
) -> VectorEmit {
  let notes : Array[VectorNote] = []
  let body = StringBuilder()
  let defs = SvgDefBag::new()
  for n in self.nodes {
    emit_node_path(n, notes, body, defs)
  }
  let out = StringBuilder()
  out.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \{svg_num(width)} \{svg_num(height)}\" width=\"\{svg_num(width)}\" height=\"\{svg_num(height)}\">",
  )
  if title != "" {
    out.write_string("<title>\{xml_esc(title)}</title>")
  }
  if color_alpha(background) > 0.0 {
    out.write_string(
      "<rect width=\"100%\" height=\"100%\" fill=\"\{color_rgb(background)}\" fill-opacity=\"\{svg_num(color_alpha(background))}\"/>",
    )
  }
  out.write_string(defs.emit())
  out.write_string(body.to_string())
  out.write_string("</svg>\n")
  let ok = !notes.iter().any(n => n.handling is Dropped)
  { target: "svg", output: out.to_string(), notes, ok, }
}

///|
/// How long a caption stays after its input-change event (seconds).
let vector_caption_hold : Double = 1.0

///|
/// lottie-web draws a text layer's baseline at the layer position; shift it
/// down so the 11pt glyphs sit in the pill like film's CATextLayer (position
/// y 11 inside a 20pt pill). Measured on lab: +4.75pt.
let caption_lottie_baseline_shift : Double = 4.75

///|
fn short_caption_number(text : String) -> String {
  guard text.contains(".") && !text.contains("e") else { return text }
  let x = @string.parse_double(text) catch { _ => return text }
  let r = (x * 100.0).round() / 100.0
  r.to_string()
}

///|
/// Input-change notes from a script, same rules as MotionFilm `captions_of`.
pub fn caption_notes(
  scene : Scene,
  script : Array[Event],
) -> Array[(Double, String)] {
  let player = Player::new(scene)
  let notes = []
  for e in script {
    if e.kind is Act(_) {
      let before = player.frame(e.at).inputs
      player.send(e)
      let after = player.frame(e.at).inputs
      let changed = []
      for i, entry in after {
        if before.get(i).map(b => b.1) != Some(entry.1) {
          changed.push("\{entry.0} = \{short_caption_number(entry.1)}")
        }
      }
      if !changed.is_empty() {
        notes.push((e.at, changed.join(", ")))
      }
    } else {
      player.send(e)
    }
  }
  notes
}

///|
/// Per-frame caption samples. `hold` defaults to one second, matching film.
pub fn sample_vector_captions(
  notes : Array[(Double, String)],
  duration : Double,
  fps : Double,
  hold~ : Double = vector_caption_hold,
) -> Array[VectorCaption] {
  let fps = if fps < 1.0 { 1.0 } else { fps }
  let mut frames_n = (duration * fps).ceil().to_int()
  if frames_n < 1 {
    frames_n = 1
  }
  let out : Array[VectorCaption] = []
  for f in 0..<frames_n {
    let t = f.to_double() / fps
    let note = notes.iter().find_first(n => t >= n.0 && t < n.0 + hold)
    match note {
      Some((_, s)) => out.push({ text: s, visible: true, })
      None => out.push({ text: "", visible: false, })
    }
  }
  out
}

///|
/// Sample `player` over `[0, duration]` at `fps`, applying `events` in order,
/// and emit a looping CSS-animated SVG where each sample is a vector group.
/// Times are seconds.
pub fn emit_vector_svg(
  player : Player,
  events : Array[Event],
  duration : Double,
  fps : Double,
  width : Double,
  height : Double,
  background~ : Color = clear,
  title~ : String = "",
  captions~ : Array[VectorCaption] = [],
  cursor~ : Array[VectorCursor] = [],
  bitmaps~ : Array[VectorBitmap] = [],
) -> VectorEmit {
  let fps = if fps < 1.0 { 1.0 } else { fps }
  let mut frames_n = (duration * fps).ceil().to_int()
  if frames_n < 1 {
    frames_n = 1
  }
  let notes : Array[VectorNote] = []
  notes.push({
    feature: "timeline",
    handling: Baked,
    layer: "",
    detail: "sampled at \{svg_num(fps)} fps over \{svg_num(duration)}s",
  })
  let samples : Array[String] = []
  let defs = SvgDefBag::new()
  let bm_index = bitmap_index(bitmaps)
  let mut sent = 0
  for f in 0..<frames_n {
    let t = f.to_double() / fps
    while sent < events.length() && events[sent].at <= t {
      player.send(events[sent])
      sent += 1
    }
    let frame = player.frame(t)
    let body = StringBuilder()
    for n in frame.nodes {
      emit_node_path(
        n,
        notes,
        body,
        defs,
        bitmaps=bm_index,
        bitmap_tiles=bitmaps,
        frame_i=f,
      )
    }
    if f < captions.length() {
      body.write_string(svg_caption(captions[f], width, height))
    }
    if f < cursor.length() && cursor[f].visible {
      body.write_string(svg_cursor(cursor[f]))
    }
    samples.push(body.to_string())
  }
  let secs = frames_n.to_double() / fps
  let out = StringBuilder()
  out.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \{svg_num(width)} \{svg_num(height)}\" width=\"\{svg_num(width)}\" height=\"\{svg_num(height)}\" role=\"img\">",
  )
  if title != "" {
    out.write_string("<title>\{xml_esc(title)}</title>")
  }
  out.write_string("<style>")
  let n = samples.length().to_double()
  let eps = 0.001
  for i in 0..<samples.length() {
    let start = i.to_double() / n * 100.0
    let end = (i + 1).to_double() / n * 100.0
    let mut stops = ""
    if i == 0 {
      stops = "0%{opacity:1}"
      if samples.length() > 1 {
        stops = "\{stops}\{svg_num(end)}%{opacity:1}\{svg_num(end + eps)}%{opacity:0}100%{opacity:0}"
      } else {
        stops = "\{stops}100%{opacity:1}"
      }
    } else if i == samples.length() - 1 {
      // Last frame: no fade-out past 100%. A stop at 100.001% made Chrome
      // interpolate the final frame toward opacity 0 (lab f239 dim).
      stops = "0%{opacity:0}\{svg_num(start)}%{opacity:0}\{svg_num(start + eps)}%{opacity:1}100%{opacity:1}"
    } else {
      stops = "0%{opacity:0}\{svg_num(start)}%{opacity:0}\{svg_num(start + eps)}%{opacity:1}\{svg_num(end)}%{opacity:1}\{svg_num(end + eps)}%{opacity:0}100%{opacity:0}"
    }
    out.write_string("@keyframes vf\{i}{\{stops}}")
    out.write_string(
      ".vf\{i}{animation:vf\{i} \{svg_num(secs)}s linear infinite}",
    )
  }
  out.write_string("</style>")
  out.write_string(defs.emit())
  if color_alpha(background) > 0.0 {
    out.write_string(
      "<rect width=\"100%\" height=\"100%\" fill=\"\{color_rgb(background)}\" fill-opacity=\"\{svg_num(color_alpha(background))}\"/>",
    )
  }
  for i, body in samples {
    out.write_string("<g class=\"vf\{i}\">\{body}</g>")
  }
  out.write_string("</svg>\n")
  let ok = !notes.iter().any(n => n.handling is Dropped)
  { target: "svg", output: out.to_string(), notes, ok, }
}

///|
fn json_esc(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '"' => out.write_string("\\\"")
      '\\' => out.write_string("\\\\")
      '\n' => out.write_string("\\n")
      _ => out.write_char(c)
    }
  }
  out.to_string()
}

///|
fn jnum(x : Double) -> String {
  fmt_path_num(x, 4)
}

///|
/// lottie-web `checkPathProperties` reads `layer.t.p.a` without a null check,
/// so text layers must include `p` (empty object is fine). `m` / `a` are
/// required by TextAnimatorProperty. Empty font names break glyph metrics and
/// can zero layer opacity; map them to Helvetica and emit `fonts.list`.
fn lottie_font_name(font : String) -> String {
  if font.length() == 0 {
    "Helvetica"
  } else {
    font
  }
}

///|
fn lottie_text_t_json(doc_keys_json : String) -> String {
  // d.a=1: document content is keyframed (hold keys). p/m/a satisfy lottie-web.
  "{\"d\":{\"a\":1,\"k\":[\{doc_keys_json}]},\"p\":{},\"m\":{\"g\":1,\"a\":{\"a\":0,\"k\":[0,0]}},\"a\":[]}"
}

///|
fn lottie_fonts_json(fonts : Array[String]) -> String {
  if fonts.is_empty() {
    return ""
  }
  let seen : Map[String, Bool] = Map([])
  let items : Array[String] = []
  for f in fonts {
    let name = lottie_font_name(f)
    if seen.get(name) is Some(true) {
      continue
    }
    seen[name] = true
    items.push(
      "{\"fName\":\"\{json_esc(name)}\",\"fFamily\":\"\{json_esc(name)}\",\"fStyle\":\"Regular\",\"ascent\":71.7999267578125}",
    )
  }
  if items.is_empty() {
    ""
  } else {
    "\"fonts\":{\"list\":[\{items.join(",")}]},"
  }
}

///|
/// One contour → Lottie bezier JSON. Handles relative to vertices.
/// Adapted from motionir `segmentsToBeziers`.
fn contour_to_lottie_bezier(c : Contour) -> String {
  let v : Array[String] = []
  let i_h : Array[String] = []
  let o_h : Array[String] = []
  fn push_vertex(p : (Double, Double), inn : (Double, Double)) -> Unit {
    v.push("[\{jnum(p.0)},\{jnum(p.1)}]")
    i_h.push("[\{jnum(inn.0)},\{jnum(inn.1)}]")
    o_h.push("[0,0]")
  }
  push_vertex(c.start, (0.0, 0.0))
  let mut cur = c.start
  for s in c.segments {
    match s {
      Line(x, y) => {
        o_h[o_h.length() - 1] = "[0,0]"
        push_vertex((x, y), (0.0, 0.0))
        cur = (x, y)
      }
      Cubic(x1, y1, x2, y2, x, y) => {
        o_h[o_h.length() - 1] = "[\{jnum(x1 - cur.0)},\{jnum(y1 - cur.1)}]"
        push_vertex((x, y), (x2 - x, y2 - y))
        cur = (x, y)
      }
    }
  }
  if c.closed && v.length() > 1 {
    let last = c.end()
    if dist(last, c.start) <= 1.0e-4 {
      // Closing cubic's in-handle sits on the duplicate end vertex. Move it
      // onto the start vertex before dropping the duplicate — otherwise i[0]
      // stays [0,0] and the first←last arc collapses to a chord. Densifying
      // that broken oval (pad_lottie_bezier) then dents the disc UR quadrant
      // and flattens round_rect capsule ends.
      i_h[0] = i_h[i_h.length() - 1]
      ignore(v.pop())
      ignore(i_h.pop())
      ignore(o_h.pop())
    }
  }
  let closed = if c.closed { "true" } else { "false" }
  "{\"c\":\{closed},\"v\":[\{v.join(",")}],\"i\":[\{i_h.join(",")}],\"o\":[\{o_h.join(",")}]}"
}

///|
fn solid_lottie_color(c : Color) -> String {
  "[\{jnum(clamp(c.r, 0.0, 1.0))},\{jnum(clamp(c.g, 0.0, 1.0))},\{jnum(clamp(c.b, 0.0, 1.0))},\{jnum(clamp(c.a, 0.0, 1.0))}]"
}

///|
/// lottie-web blanks the whole frame if any shape has zero vertices, even
/// when that layer's opacity is 0. Keep a 1-point closed placeholder instead.
fn lottie_placeholder_bezier() -> String {
  "{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}"
}

///|
fn first_contour_bezier(path : Path) -> String {
  if path.contours.is_empty() {
    return lottie_placeholder_bezier()
  }
  contour_to_lottie_bezier(path.contours[0])
}

///|
fn lottie_bezier_vertex_count(bez : String) -> Int32 {
  match (bez.find("\"v\":["), bez.find("],\"i\":")) {
    (Some(vi), Some(ii)) => {
      if ii <= vi + 5 {
        return 0
      }
      let slice = bez[vi + 5:ii].to_owned()
      if slice.length() == 0 {
        return 0
      }
      let mut count = 1
      let mut rest = slice
      while true {
        match rest.find("],[") {
          None => break
          Some(j) => {
            count = count + 1
            rest = rest[j + 1:].to_owned()
          }
        }
      }
      count
    }
    _ => 1
  }
}

///|
/// Parse `[[x,y],...]` body (no outer brackets beyond points) into points.
fn parse_lottie_xy_list(body : String) -> Array[(Double, Double)] {
  let out : Array[(Double, Double)] = []
  if body.length() == 0 {
    return out
  }
  let mut rest = body
  while rest.length() > 0 {
    match rest.find("[") {
      None => break
      Some(a) => {
        let after = rest[a + 1:].to_owned()
        match after.find("]") {
          None => break
          Some(rel_b) => {
            let inner = after[0:rel_b]
            match inner.find(",") {
              None => break
              Some(c) => {
                let xs = inner[0:c].trim().to_owned()
                let ys = inner[c + 1:].trim().to_owned()
                let x = @string.parse_double(xs) catch { _ => continue }
                let y = @string.parse_double(ys) catch { _ => continue }
                out.push((x, y))
              }
            }
            rest = after[rel_b + 1:].to_owned()
          }
        }
      }
    }
  }
  out
}

///|
fn format_lottie_xy_list(pts : Array[(Double, Double)]) -> String {
  let parts = pts.map(p => "[\{jnum(p.0)},\{jnum(p.1)}]")
  parts.join(",")
}

///|
fn lerp2(
  a : (Double, Double),
  b : (Double, Double),
  t : Double,
) -> (Double, Double) {
  (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
}

///|
/// Split one Lottie segment (vertex i → i+1, or last → 0 when closed) at t=0.5.
/// Returns the new vertex and its in/out handles (Lottie relative), plus updated
/// out-handle of i and in-handle of i+1.
fn split_lottie_segment(
  v0 : (Double, Double),
  o0 : (Double, Double),
  i1 : (Double, Double),
  v1 : (Double, Double),
) -> (
  (Double, Double),
  (Double, Double),
  (Double, Double),
  (Double, Double),
  (Double, Double),
) {
  let p0 = v0
  let p1 = (v0.0 + o0.0, v0.1 + o0.1)
  let p2 = (v1.0 + i1.0, v1.1 + i1.1)
  let p3 = v1
  // Line (zero handles): midpoint, zero handles.
  if o0.0.abs() < 1.0e-12 &&
    o0.1.abs() < 1.0e-12 &&
    i1.0.abs() < 1.0e-12 &&
    i1.1.abs() < 1.0e-12 {
    let mid = lerp2(p0, p3, 0.5)
    return (mid, (0.0, 0.0), (0.0, 0.0), (0.0, 0.0), (0.0, 0.0))
  }
  // de Casteljau at t=0.5
  let q0 = lerp2(p0, p1, 0.5)
  let q1 = lerp2(p1, p2, 0.5)
  let q2 = lerp2(p2, p3, 0.5)
  let r0 = lerp2(q0, q1, 0.5)
  let r1 = lerp2(q1, q2, 0.5)
  let mid = lerp2(r0, r1, 0.5)
  // left cubic: p0, q0, r0, mid — out0=q0-p0, in_mid=r0-mid
  // right: mid, r1, q2, p3 — out_mid=r1-mid, in1=q2-p3
  let new_o0 = (q0.0 - p0.0, q0.1 - p0.1)
  let in_mid = (r0.0 - mid.0, r0.1 - mid.1)
  let out_mid = (r1.0 - mid.0, r1.1 - mid.1)
  let new_i1 = (q2.0 - p3.0, q2.1 - p3.1)
  (mid, in_mid, out_mid, new_o0, new_i1)
}

///|
fn encode_lottie_bezier_parts(
  closed : Bool,
  v : Array[(Double, Double)],
  inn : Array[(Double, Double)],
  out : Array[(Double, Double)],
) -> String {
  let c = if closed { "true" } else { "false" }
  "{\"c\":\{c},\"v\":[\{format_lottie_xy_list(v)}],\"i\":[\{format_lottie_xy_list(inn)}],\"o\":[\{format_lottie_xy_list(out)}]}"
}

///|
fn parse_lottie_bezier_parts(
  bez : String,
) -> (
  Bool,
  Array[(Double, Double)],
  Array[(Double, Double)],
  Array[(Double, Double)],
)? {
  match
    (
      bez.find("\"c\":"),
      bez.find("\"v\":["),
      bez.find("],\"i\":["),
      bez.find("],\"o\":["),
      bez.rev_find("]}"),
    ) {
    (Some(ci), Some(vi), Some(ii), Some(oi), Some(end)) => {
      let closed = bez[ci:ci + 10].contains("true")
      let v = parse_lottie_xy_list(bez[vi + 5:ii].to_owned())
      let inn = parse_lottie_xy_list(bez[ii + 7:oi].to_owned())
      let out = parse_lottie_xy_list(bez[oi + 7:end].to_owned())
      if v.length() == 0 ||
        v.length() != inn.length() ||
        v.length() != out.length() {
        return None
      }
      Some((closed, v, inn, out))
    }
    _ => None
  }
}

///|
/// lottie-web sizes the shape buffer from keyframes[0]. Later keyframes with
/// more vertices collapse. Pad every sample to the track max by subdividing
/// existing segments (de Casteljau / midpoints) — do NOT append coincident
/// copies of the last point; that cuts fills into chords (capsule flat end,
/// disc diagonal).
fn pad_lottie_bezier(bez : String, target : Int32) -> String {
  match parse_lottie_bezier_parts(bez) {
    None => bez
    Some((closed, v0, i0, o0)) => {
      let v = Array::from_iter(v0.iter())
      let inn = Array::from_iter(i0.iter())
      let out_h = Array::from_iter(o0.iter())
      if v.length() >= target || target <= 0 {
        return bez
      }
      let mut steps = 0
      while v.length() < target && steps < target * 4 {
        steps = steps + 1
        let n = v.length()
        let seg_count = if closed { n } else { n - 1 }
        if seg_count <= 0 {
          break
        }
        let mut best = 0
        let mut best_len = -1.0
        for s in 0..<seg_count {
          let j = (s + 1) % n
          let dx = v[j].0 - v[s].0
          let dy = v[j].1 - v[s].1
          let len = dx * dx + dy * dy
          let h = out_h[s].0 * out_h[s].0 +
            out_h[s].1 * out_h[s].1 +
            inn[j].0 * inn[j].0 +
            inn[j].1 * inn[j].1
          let score = len + h * 0.25
          if score > best_len {
            best_len = score
            best = s
          }
        }
        let i = best
        let j = (i + 1) % n
        let (mid, in_mid, out_mid, new_o0, new_i1) = split_lottie_segment(
          v[i],
          out_h[i],
          inn[j],
          v[j],
        )
        let v2 : Array[(Double, Double)] = []
        let i2 : Array[(Double, Double)] = []
        let o2 : Array[(Double, Double)] = []
        if j == 0 {
          // Split last→first: keep 0..n-1, then append mid.
          for k in 0..<n {
            v2.push(v[k])
            i2.push(if k == 0 { new_i1 } else { inn[k] })
            o2.push(if k == i { new_o0 } else { out_h[k] })
          }
          v2.push(mid)
          i2.push(in_mid)
          o2.push(out_mid)
        } else {
          for k in 0..<n {
            if k == j {
              v2.push(mid)
              i2.push(in_mid)
              o2.push(out_mid)
            }
            v2.push(v[k])
            i2.push(if k == j { new_i1 } else { inn[k] })
            o2.push(if k == i { new_o0 } else { out_h[k] })
          }
        }
        while v.pop() is Some(_) {

        }
        while inn.pop() is Some(_) {

        }
        while out_h.pop() is Some(_) {

        }
        for p in v2 {
          v.push(p)
        }
        for p in i2 {
          inn.push(p)
        }
        for p in o2 {
          out_h.push(p)
        }
      }
      encode_lottie_bezier_parts(closed, v, inn, out_h)
    }
  }
}

///|

///|
/// lottie-web locks ShapePath.c from keyframes[0]. A closed placeholder at t=0
/// makes a later open stroke (checkmark tick) count the closing chord in trim
/// length, so the drawn trim runs ahead of SVG/raster.
fn bezier_closed_flag(bez : String) -> Bool {
  match bez.find("\"c\":") {
    Some(ci) => {
      let tail = bez[ci:if ci + 12 < bez.length() {
          ci + 12
        } else {
          bez.length()
        }]
      tail.contains("true")
    }
    None => false
  }
}

///|
fn bezier_all_origin(bez : String) -> Bool {
  match parse_lottie_bezier_parts(bez) {
    None => false
    Some((_, v, _, _)) =>
      v.length() > 0 &&
      v.iter().all(pt => pt.0.abs() < 1.0e-6 && pt.1.abs() < 1.0e-6)
  }
}

///|
fn set_bezier_closed(bez : String, closed : Bool) -> String {
  match bez.find("\"c\":") {
    Some(ci) => {
      let is_true = bez[ci:if ci + 12 < bez.length() {
        ci + 12
      } else {
        bez.length()
      }].contains("true")
      let old_len = if is_true { 8 } else { 9 } // "c":true vs "c":false
      let want = if closed { "\"c\":true" } else { "\"c\":false" }
      bez[0:ci].to_owned() + want + bez[ci + old_len:bez.length()].to_owned()
    }
    None => bez
  }
}

///|
fn align_closed_flag_for_lottie_web(beziers : Array[String]) -> Array[String] {
  let mut saw_open = false
  let mut saw_closed = false
  for b in beziers {
    if bezier_all_origin(b) {
      continue
    }
    if bezier_closed_flag(b) {
      saw_closed = true
    } else {
      saw_open = true
    }
  }
  if saw_open && !saw_closed {
    beziers.map(b => set_bezier_closed(b, false))
  } else {
    beziers
  }
}

///|
fn lottie_shape_prop(beziers : Array[String]) -> String {
  if beziers.is_empty() {
    return "{\"a\":0,\"k\":{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}}"
  }
  let mut max_n = 1
  for b in beziers {
    let n = lottie_bezier_vertex_count(b)
    if n > max_n {
      max_n = n
    }
  }
  let padded = align_closed_flag_for_lottie_web(
    beziers.map(b => pad_lottie_bezier(b, max_n)),
  )
  let first = padded[0]
  if padded.iter().all(s => s == first) {
    return "{\"a\":0,\"k\":\{first}}"
  }
  let keys = []
  for fi, bez in padded {
    // Hold keyframes: each sample sticks until the next.
    keys.push("{\"t\":\{fi},\"s\":[\{bez}],\"h\":1}")
  }
  "{\"a\":1,\"k\":[\{keys.join(",")}]}"
}

///|

///|
fn lottie_scalar_prop(values : Array[Double]) -> String {
  if values.is_empty() {
    return "{\"a\":0,\"k\":0}"
  }
  let first = values[0]
  if values.iter().all(v => (v - first).abs() < 1.0e-6) {
    return "{\"a\":0,\"k\":\{jnum(first)}}"
  }
  let keys = []
  let mut prev = first
  for fi, v in values {
    if fi == 0 || (v - prev).abs() > 1.0e-6 {
      keys.push("{\"t\":\{fi},\"s\":[\{jnum(v)}],\"h\":1}")
      prev = v
    }
  }
  "{\"a\":1,\"k\":[\{keys.join(",")}]}"
}

///|
fn lottie_dash_entries(
  dashes : Array[Array[Double]],
  phases : Array[Double],
) -> String {
  let mut max_n = 0
  for d in dashes {
    if d.length() > max_n {
      max_n = d.length()
    }
  }
  if max_n == 0 {
    return ""
  }
  let parts = []
  for k in 0..<max_n {
    let vals = []
    for d in dashes {
      if k < d.length() {
        vals.push(d[k])
      } else {
        vals.push(0.0)
      }
    }
    let name = if k % 2 == 0 { "d" } else { "g" }
    let nm = if k % 2 == 0 { "dash" } else { "gap" }
    parts.push(
      "{\"n\":\"\{name}\",\"nm\":\"\{nm}\",\"v\":\{lottie_scalar_prop(vals)}}",
    )
  }
  let phase_vals = if phases.is_empty() { [0.0] } else { phases }
  parts.push(
    "{\"n\":\"o\",\"nm\":\"offset\",\"v\":\{lottie_scalar_prop(phase_vals)}}",
  )
  ",\"d\":[\{parts.join(",")}]"
}

///|
fn lottie_cap_code(caps : Array[Int32], widths : Array[Double]) -> Int32 {
  let mut chosen = 2
  let mut found = false
  for i, c in caps {
    let w = if i < widths.length() { widths[i] } else { 0.0 }
    if w > 0.0 {
      chosen = c
      found = true
      break
    }
  }
  if !found && !caps.is_empty() {
    chosen = caps[0]
  }
  chosen
}

///|
fn lottie_trim_prop(trims : Array[(Double, Double)]) -> String {
  if trims.is_empty() {
    return ""
  }
  let any = trims.iter().any(t => t.0 > 1.0e-6 || t.1 < 1.0 - 1.0e-6)
  if !any {
    return ""
  }
  let starts = trims.map(t => t.0 * 100.0)
  let ends = trims.map(t => t.1 * 100.0)
  ",{\"ty\":\"tm\",\"s\":\{lottie_scalar_prop(starts)},\"e\":\{lottie_scalar_prop(ends)},\"o\":{\"a\":0,\"k\":0},\"m\":1,\"nm\":\"Trim\"}"
}

///|
fn lottie_color_prop(colors : Array[Color]) -> String {
  if colors.is_empty() {
    return "{\"a\":0,\"k\":[0,0,0,0]}"
  }
  let first = colors[0]
  let same = colors
    .iter()
    .all(c => {
      (c.r - first.r).abs() < 1.0e-6 &&
      (c.g - first.g).abs() < 1.0e-6 &&
      (c.b - first.b).abs() < 1.0e-6 &&
      (c.a - first.a).abs() < 1.0e-6
    })
  if same {
    return "{\"a\":0,\"k\":\{solid_lottie_color(first)}}"
  }
  let keys = []
  let mut prev = colors[0]
  for fi, c in colors {
    let changed = (c.r - prev.r).abs() > 1.0e-6 ||
      (c.g - prev.g).abs() > 1.0e-6 ||
      (c.b - prev.b).abs() > 1.0e-6 ||
      (c.a - prev.a).abs() > 1.0e-6
    if fi == 0 || changed {
      keys.push("{\"t\":\{fi},\"s\":\{solid_lottie_color(c)},\"h\":1}")
      prev = c
    }
  }
  if keys.length() == 1 {
    return "{\"a\":0,\"k\":\{solid_lottie_color(colors[0])}}"
  }
  "{\"a\":1,\"k\":[\{keys.join(",")}]}"
}

///|
priv struct LottieTrack {
  key : String
  beziers : Array[String]
  opacity : Array[Double]
  fills : Array[Color]
  paints : Array[Paint]
  sizes : Array[(Double, Double)]
  worlds : Array[Matrix]
  stroke : Color
  /// Per-sample stroke colour (tinted).
  stroke_colors : Array[Color]
  /// Per-sample screen-space stroke width; 0 when this sample uses an outline fill.
  stroke_widths : Array[Double]
  /// Per-sample stroke outline as one keyhole contour; empty bezier when unused.
  outline_beziers : Array[String]
  /// Per-sample trim window (start, end), 0..1.
  trims : Array[(Double, Double)]
  /// Per-sample dash pattern in the baked path's coordinate space.
  dashes : Array[Array[Double]]
  /// Per-sample dash offset, same space as `dashes`.
  dash_phases : Array[Double]
  /// Per-sample Lottie line cap: 1 butt, 2 round, 3 square.
  stroke_caps : Array[Int32]
  kind : String
  texts : Array[String]
  positions : Array[(Double, Double)]
  /// Local flip glyph scale (sx, sy) per sample; (1, 1) when not flipped.
  text_scales : Array[(Double, Double)]
  /// Canvas-space clip for this sample; None = fully visible.
  clips : Array[ShotClip?]
  font : String
  font_size : Double
  /// Shot index for composition stacking; 0 for solo exports.
  shot : Int32
  /// True for the per-shot background rectangle (below that shot's nodes).
  underlay : Bool
  /// Scene shadow/glow captured from the first sample (params rarely animate).
  shadow : Shadow
  /// Per-sample shadow offset in canvas space (lab lifts the card: 4 → 12).
  shadow_offsets : Array[(Double, Double)]
}

///|
/// Baked Lottie (Bodymovin 5.7) from sampled player frames. World-space
/// paths and fill colours are keyframed whenever they change. Text becomes
/// a Lottie text layer when possible; otherwise noted.
pub fn emit_lottie(
  player : Player,
  events : Array[Event],
  duration : Double,
  fps : Double,
  width : Double,
  height : Double,
  name~ : String = "mbt-motion",
  captions~ : Array[VectorCaption] = [],
  cursor~ : Array[VectorCursor] = [],
  bitmaps~ : Array[VectorBitmap] = [],
) -> VectorEmit {
  let fps = if fps < 1.0 { 1.0 } else { fps }
  let mut frames_n = (duration * fps).ceil().to_int()
  if frames_n < 1 {
    frames_n = 1
  }
  let notes : Array[VectorNote] = []
  notes.push({
    feature: "timeline",
    handling: Baked,
    layer: "",
    detail: "keyframed at \{jnum(fps)} fps",
  })
  let tracks : Array[LottieTrack] = []
  let index : Map[String, Int32] = Map([])
  let bm_index = bitmap_index(bitmaps)
  let mut sent = 0
  for f in 0..<frames_n {
    let t = f.to_double() / fps
    while sent < events.length() && events[sent].at <= t {
      player.send(events[sent])
      sent += 1
    }
    let frame = player.frame(t)
    let seen : Map[String, Bool] = Map([])
    for n in frame.nodes {
      if !node_is_drawable(n) {
        match n.kind {
          Image(_) | Shader(_) =>
            if bm_index.contains(n.key) {
              let feature = if n.kind is Image(_) { "image" } else { "shader" }
              if !already_noted(notes, feature, n.key) {
                notes.push({
                  feature,
                  handling: Baked,
                  layer: n.key,
                  detail: "embedded PNG tile from film raster bake",
                })
              }
            } else {
              note_undrawable(n, notes)
            }
          _ => note_undrawable(n, notes)
        }
        continue
      }
      seen[n.key] = true
      let idx = match index.get(n.key) {
        Some(i) => i
        None => {
          let i = tracks.length()
          index[n.key] = i
          let (kind, font, fs) = match n.kind {
            Text(style) => ("text", style.font, style.size)
            _ => ("path", "", 0.0)
          }
          tracks.push({
            key: n.key,
            beziers: [],
            opacity: [],
            fills: [],
            paints: [],
            sizes: [],
            worlds: [],
            stroke: tinted(n.stroke, n.tint),
            stroke_colors: [],
            stroke_widths: [],
            outline_beziers: [],
            trims: [],
            dashes: [],
            dash_phases: [],
            stroke_caps: [],
            kind,
            texts: [],
            positions: [],
            text_scales: [],
            clips: [],
            font,
            font_size: fs,
            shot: 0,
            underlay: false,
            shadow: n.shadow,
            shadow_offsets: [],
          })
          i
        }
      }
      while tracks[idx].beziers.length() < f {
        tracks[idx].beziers.push(lottie_placeholder_bezier())
        tracks[idx].opacity.push(0.0)
        tracks[idx].fills.push(clear)
        tracks[idx].paints.push(Solid(clear))
        tracks[idx].sizes.push((0.0, 0.0))
        tracks[idx].worlds.push(identity)
        tracks[idx].texts.push("")
        tracks[idx].positions.push((0.0, 0.0))
        tracks[idx].text_scales.push((1.0, 1.0))
        tracks[idx].clips.push(None)
        tracks[idx].stroke_colors.push(clear)
        tracks[idx].stroke_widths.push(0.0)
        tracks[idx].outline_beziers.push(lottie_placeholder_bezier())
        tracks[idx].trims.push((0.0, 1.0))
        tracks[idx].dashes.push([])
        tracks[idx].dash_phases.push(0.0)
        tracks[idx].stroke_caps.push(1)
        tracks[idx].shadow_offsets.push((0.0, 0.0))
      }
      let fill_c = fill_color_of(n.fill, n.tint)
      let paint = tint_paint(n.fill, n.tint)
      if tracks[idx].kind == "text" {
        tracks[idx].beziers.push(lottie_placeholder_bezier())
        tracks[idx].texts.push(n.content)
        tracks[idx].positions.push(text_canvas_pos(n, identity))
        tracks[idx].text_scales.push((1.0, 1.0))
        tracks[idx].clips.push(None)
        tracks[idx].stroke_colors.push(clear)
        tracks[idx].stroke_widths.push(0.0)
        tracks[idx].outline_beziers.push(lottie_placeholder_bezier())
        tracks[idx].trims.push((0.0, 1.0))
        tracks[idx].dashes.push([])
        tracks[idx].dash_phases.push(0.0)
        tracks[idx].stroke_caps.push(1)
        tracks[idx].shadow_offsets.push((0.0, 0.0))
        tracks[idx].paints.push(paint)
        tracks[idx].sizes.push(n.size)
        tracks[idx].worlds.push(n.world)
      } else {
        let world_path = n.path.transform(n.world)
        tracks[idx].beziers.push(first_contour_bezier(world_path))
        tracks[idx].texts.push("")
        tracks[idx].positions.push((0.0, 0.0))
        tracks[idx].text_scales.push((1.0, 1.0))
        tracks[idx].clips.push(None)
        // Per-sample stroke colour / width / trim, same as the composition
        // emit, so state-driven stroke changes (lab ring blue→orange→green)
        // and trim (lab meter) follow the animation.
        let stroke_c = tinted(n.stroke, n.tint)
        let stroke_present = n.stroke_width > 0.0 && color_alpha(stroke_c) > 0.0
        let det = n.world.a * n.world.d - n.world.b * n.world.c
        let stroke_scale = det.abs().sqrt()
        tracks[idx].stroke_colors.push(stroke_c)
        tracks[idx].stroke_widths.push(
          if stroke_present {
            n.stroke_width * stroke_scale
          } else {
            0.0
          },
        )
        tracks[idx].outline_beziers.push(lottie_placeholder_bezier())
        tracks[idx].trims.push(n.trim)
        tracks[idx].paints.push(paint)
        tracks[idx].sizes.push(n.size)
        tracks[idx].worlds.push(n.world)
        let dash_det = n.world.a * n.world.d - n.world.b * n.world.c
        let dash_scale = dash_det.abs().sqrt()
        tracks[idx].dashes.push(n.dashes.map(d => d * dash_scale))
        tracks[idx].dash_phases.push(n.dash_phase * dash_scale)
        let cap_code = match n.cap {
          Butt => 1
          Round => 2
          Square => 3
        }
        tracks[idx].stroke_caps.push(cap_code)
      }
      tracks[idx].opacity.push(n.world_opacity * 100.0)
      tracks[idx].shadow_offsets.push(n.shadow.offset)
      tracks[idx].fills.push(fill_c)
    }
    for i, tr in tracks {
      if seen.get(tr.key) is None {
        while tr.beziers.length() <= f {
          tr.beziers.push(
            if tr.beziers.is_empty() {
              "{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}"
            } else {
              tr.beziers[tr.beziers.length() - 1]
            },
          )
          tr.opacity.push(0.0)
          tr.fills.push(
            if tr.fills.is_empty() {
              clear
            } else {
              tr.fills[tr.fills.length() - 1]
            },
          )
          tr.paints.push(
            if tr.paints.is_empty() {
              Solid(clear)
            } else {
              tr.paints[tr.paints.length() - 1]
            },
          )
          tr.sizes.push(
            if tr.sizes.is_empty() {
              (0.0, 0.0)
            } else {
              tr.sizes[tr.sizes.length() - 1]
            },
          )
          tr.worlds.push(
            if tr.worlds.is_empty() {
              identity
            } else {
              tr.worlds[tr.worlds.length() - 1]
            },
          )
          tr.texts.push(
            if tr.texts.is_empty() {
              ""
            } else {
              tr.texts[tr.texts.length() - 1]
            },
          )
          tr.positions.push(
            if tr.positions.is_empty() {
              (0.0, 0.0)
            } else {
              tr.positions[tr.positions.length() - 1]
            },
          )
          tr.text_scales.push(
            if tr.text_scales.is_empty() {
              (1.0, 1.0)
            } else {
              tr.text_scales[tr.text_scales.length() - 1]
            },
          )
          tr.clips.push(None)
          tr.stroke_colors.push(clear)
          tr.stroke_widths.push(0.0)
          tr.outline_beziers.push(
            "{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}",
          )
          tr.trims.push((0.0, 1.0))
          tr.dashes.push([])
          tr.dash_phases.push(0.0)
          tr.stroke_caps.push(1)
          tr.shadow_offsets.push(
            if tr.shadow_offsets.is_empty() {
              (0.0, 0.0)
            } else {
              tr.shadow_offsets[tr.shadow_offsets.length() - 1]
            },
          )
        }
      }
      ignore(i)
    }
  }
  let layers = []
  let ntracks = tracks.length()
  // Tracks are collected back-to-front (frame node order); Lottie layers[0] is
  // topmost, so emit front-to-back (track was covering meter).
  for k in 0..<ntracks {
    let i = ntracks - 1 - k
    let tr = tracks[i]
    let ind = k + 1
    let o_keys = []
    for fi, o in tr.opacity {
      o_keys.push("{\"t\":\{fi},\"s\":[\{jnum(o)}],\"h\":1}")
    }
    if tr.kind == "text" {
      if !already_noted(notes, "text", tr.key) {
        notes.push({
          feature: "text",
          handling: Baked,
          layer: tr.key,
          detail: "Lottie text layer; world position + content keys",
        })
      }
      let doc_keys = []
      let mut prev_doc = "\u0000"
      let mut prev_fr = -1.0
      let mut prev_fg = -1.0
      let mut prev_fb = -1.0
      for fi, doc in tr.texts {
        if doc == "" {
          continue
        }
        let fill_c = if fi < tr.fills.length() { tr.fills[fi] } else { black }
        let color_changed = (fill_c.r - prev_fr).abs() > 1.0e-4 ||
          (fill_c.g - prev_fg).abs() > 1.0e-4 ||
          (fill_c.b - prev_fb).abs() > 1.0e-4
        if doc == prev_doc && !color_changed {
          continue
        }
        prev_doc = doc
        prev_fr = fill_c.r
        prev_fg = fill_c.g
        prev_fb = fill_c.b
        let tdoc = "{\"s\":\{jnum(tr.font_size)},\"f\":\"\{json_esc(lottie_font_name(tr.font))}\",\"t\":\"\{json_esc(doc)}\",\"j\":2,\"tr\":0,\"lh\":\{jnum(tr.font_size * 1.2)},\"ls\":0,\"fc\":[\{jnum(fill_c.r)},\{jnum(fill_c.g)},\{jnum(fill_c.b)}]}"
        doc_keys.push("{\"s\":\{tdoc},\"t\":\{fi}}")
      }
      if doc_keys.is_empty() {
        let tdoc = "{\"s\":\{jnum(tr.font_size)},\"f\":\"\{json_esc(lottie_font_name(tr.font))}\",\"t\":\"\",\"j\":2,\"tr\":0,\"lh\":\{jnum(tr.font_size * 1.2)},\"ls\":0,\"fc\":[0,0,0]}"
        doc_keys.push("{\"s\":\{tdoc},\"t\":0}")
      }
      let p_keys = []
      for fi, pos in tr.positions {
        p_keys.push(
          "{\"t\":\{fi},\"s\":[\{jnum(pos.0)},\{jnum(pos.1)},0],\"h\":1}",
        )
      }
      let p_prop = if p_keys.is_empty() {
        "{\"a\":0,\"k\":[0,0,0]}"
      } else {
        let first = tr.positions[0]
        if tr.positions
          .iter()
          .all(p => {
            (p.0 - first.0).abs() < 1.0e-6 && (p.1 - first.1).abs() < 1.0e-6
          }) {
          "{\"a\":0,\"k\":[\{jnum(first.0)},\{jnum(first.1)},0]}"
        } else {
          "{\"a\":1,\"k\":[\{p_keys.join(",")}]}"
        }
      }
      layers.push(
        "{\"ddd\":0,\"ind\":\{ind},\"ty\":5,\"nm\":\"\{json_esc(tr.key)}\",\"sr\":1,\"ks\":{\"o\":{\"a\":1,\"k\":[\{o_keys.join(",")}]},\"r\":{\"a\":0,\"k\":0},\"p\":\{p_prop},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"t\":\{lottie_text_t_json(doc_keys.join(","))},\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0}",
      )
      continue
    }
    let shape_ks = lottie_shape_prop(tr.beziers)
    if shape_ks.has_prefix("{\"a\":1") {
      notes.push({
        feature: "path",
        handling: Baked,
        layer: tr.key,
        detail: "shape path keyframed per sample",
      })
    }
    let shape_item = "{\"ty\":\"sh\",\"ks\":\{shape_ks},\"nm\":\"Path\"}"
    let fill_shape = lottie_fill_shape_from_paints(
      tr.paints,
      tr.sizes,
      tr.worlds,
      notes,
      tr.key,
    )
    let has_stroke = tr.stroke_widths.iter().any(w => w > 0.0)
    let stroke_shape = if has_stroke {
      let color = if tr.stroke_colors.is_empty() {
        tr.stroke
      } else {
        tr.stroke_colors[0]
      }
      ",{\"ty\":\"st\",\"c\":\{lottie_color_prop(if tr.stroke_colors.is_empty() { [color] } else { tr.stroke_colors })},\"o\":{\"a\":0,\"k\":100},\"w\":\{lottie_scalar_prop(tr.stroke_widths)},\"lc\":\{lottie_cap_code(tr.stroke_caps, tr.stroke_widths)},\"lj\":2,\"nm\":\"Stroke\"\{lottie_dash_entries(tr.dashes, tr.dash_phases)}}"
    } else {
      ""
    }
    let trim_shape = lottie_trim_prop(tr.trims)
    let tr_shape = "{\"ty\":\"tr\",\"p\":{\"a\":0,\"k\":[0,0]},\"a\":{\"a\":0,\"k\":[0,0]},\"s\":{\"a\":0,\"k\":[100,100]},\"r\":{\"a\":0,\"k\":0},\"o\":{\"a\":0,\"k\":100},\"sk\":{\"a\":0,\"k\":0},\"sa\":{\"a\":0,\"k\":0},\"nm\":\"Transform\"}"
    layers.push(
      "{\"ddd\":0,\"ind\":\{ind},\"ty\":4,\"nm\":\"\{json_esc(tr.key)}\",\"sr\":1,\"ks\":{\"o\":{\"a\":1,\"k\":[\{o_keys.join(",")}]},\"r\":{\"a\":0,\"k\":0},\"p\":{\"a\":0,\"k\":[0,0,0]},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"shapes\":[\{shape_item}\{stroke_shape},\{fill_shape}\{trim_shape},\{tr_shape}],\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0}",
    )
    // Soft glow/shadow underlay, same as the composition emitter: same path +
    // shadow tint + Gaussian Blur, pushed after the main layer so it sits below
    // (layers[0] = top). Offset is keyframed per sample.
    if shadow_active(tr.shadow) && tr.kind != "text" {
      if !already_noted(notes, "shadow", tr.key) {
        notes.push({
          feature: "shadow",
          handling: Approximated,
          layer: tr.key,
          detail: "Lottie underlay + Gaussian Blur from NodeFrame.shadow",
        })
      }
      let sh = tr.shadow
      let glow_o = []
      for fi, o in tr.opacity {
        glow_o.push(
          "{\"t\":\{fi},\"s\":[\{jnum(o * sh.opacity * color_alpha(sh.color))}],\"h\":1}",
        )
      }
      let glow_fill = "{\"ty\":\"fl\",\"c\":{\"a\":0,\"k\":[\{jnum(sh.color.r)},\{jnum(sh.color.g)},\{jnum(sh.color.b)},1]},\"o\":{\"a\":0,\"k\":100},\"r\":1,\"nm\":\"GlowFill\"}"
      // The stroke is part of the node's rendered alpha, so the drop shadow
      // must include it (CA and SVG feDropShadow both shadow fill + stroke).
      let glow_stroke = if has_stroke {
        ",{\"ty\":\"st\",\"c\":{\"a\":0,\"k\":[\{jnum(sh.color.r)},\{jnum(sh.color.g)},\{jnum(sh.color.b)},1]},\"o\":{\"a\":0,\"k\":100},\"w\":\{lottie_scalar_prop(tr.stroke_widths)},\"lc\":\{lottie_cap_code(tr.stroke_caps, tr.stroke_widths)},\"lj\":2,\"nm\":\"GlowStroke\"\{lottie_dash_entries(tr.dashes, tr.dash_phases)}}"
      } else {
        ""
      }
      let glow_group = "{\"ty\":\"gr\",\"it\":[\{shape_item}\{glow_stroke},\{glow_fill},\{tr_shape}],\"nm\":\"Glow\"}"
      // lottie-web Gaussian Blur blurriness ≈ 3.5 * CA shadowRadius.
      let blur_k = jnum(sh.radius * 3.5)
      let offs = if tr.shadow_offsets.is_empty() {
        [sh.offset]
      } else {
        tr.shadow_offsets
      }
      let (gdx, gdy) = offs[0]
      let p_glow = if offs
        .iter()
        .all(o => (o.0 - gdx).abs() < 1.0e-6 && (o.1 - gdy).abs() < 1.0e-6) {
        "{\"a\":0,\"k\":[\{jnum(gdx)},\{jnum(gdy)},0]}"
      } else {
        let keys = []
        for fi, o in offs {
          keys.push("{\"t\":\{fi},\"s\":[\{jnum(o.0)},\{jnum(o.1)},0],\"h\":1}")
        }
        "{\"a\":1,\"k\":[\{keys.join(",")}]}"
      }
      let ef = ",\"ef\":[{\"ty\":29,\"nm\":\"Gaussian Blur\",\"np\":5,\"mn\":\"ADBE Gaussian Blur 2\",\"ix\":1,\"en\":1,\"ef\":[{\"ty\":0,\"nm\":\"Blurriness\",\"mn\":\"ADBE Gaussian Blur 2-0001\",\"ix\":1,\"v\":{\"a\":0,\"k\":\{blur_k}}},{\"ty\":7,\"nm\":\"Blur Dimensions\",\"mn\":\"ADBE Gaussian Blur 2-0002\",\"ix\":2,\"v\":{\"a\":0,\"k\":1}},{\"ty\":7,\"nm\":\"Repeat Edge Pixels\",\"mn\":\"ADBE Gaussian Blur 2-0003\",\"ix\":3,\"v\":{\"a\":0,\"k\":0}}]}]"
      layers.push(
        "{\"ddd\":0,\"ind\":\{ind + 1000},\"ty\":4,\"nm\":\"\{json_esc(tr.key)}.__glow\",\"sr\":1,\"ks\":{\"o\":{\"a\":1,\"k\":[\{glow_o.join(",")}]},\"r\":{\"a\":0,\"k\":0},\"p\":\{p_glow},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"shapes\":[\{glow_group}],\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0\{ef}}",
      )
    }
  }
  let out = StringBuilder()
  out.write_string("{")
  out.write_string("\"v\":\"5.7.4\",")
  out.write_string("\"fr\":\{jnum(fps)},")
  out.write_string("\"ip\":0,\"op\":\{frames_n},")
  out.write_string("\"w\":\{jnum(width)},\"h\":\{jnum(height)},")
  out.write_string("\"nm\":\"\{json_esc(name)}\",\"ddd\":0,")
  let asset_json = []
  let image_layers = []
  let mut asset_i = 0
  let mut layer_ind = 9000
  for bm in bitmaps {
    for fi in 0..<bm.frames.length() {
      let uri = bm.frames[fi]
      if uri == "" {
        continue
      }
      let (bx, by, bw, bh) = if fi < bm.boxes.length() {
        bm.boxes[fi]
      } else {
        (0.0, 0.0, 0.0, 0.0)
      }
      if bw <= 0.0 || bh <= 0.0 {
        continue
      }
      let aid = "bm\{asset_i}"
      asset_i += 1
      let pw = (bw + 0.5).floor().to_int()
      let ph = (bh + 0.5).floor().to_int()
      if pw < 1 || ph < 1 {
        continue
      }
      asset_json.push(
        "{\"id\":\"\{aid}\",\"w\":\{pw},\"h\":\{ph},\"u\":\"\",\"p\":\"\{json_esc(uri)}\",\"e\":1}",
      )
      layer_ind += 1
      image_layers.push(
        "{\"ddd\":0,\"ind\":\{layer_ind},\"ty\":2,\"nm\":\"\{json_esc(bm.key)}.f\{fi}\",\"refId\":\"\{aid}\",\"sr\":1,\"ks\":{\"o\":{\"a\":0,\"k\":100},\"r\":{\"a\":0,\"k\":0},\"p\":{\"a\":0,\"k\":[\{jnum(bx)},\{jnum(by)},0]},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"ip\":\{fi},\"op\":\{fi + 1},\"st\":0,\"bm\":0}",
      )
    }
  }
  out.write_string("\"assets\":[\{asset_json.join(",")}],")
  for layer in image_layers {
    layers.insert(0, layer)
  }
  match lottie_caption_layers(captions, frames_n, width, height) {
    Some(layer) => layers.insert(0, layer)
    None => ()
  }
  // Film stamps the cursor onto the finished frame, above captions.
  match lottie_cursor_layer(cursor, frames_n) {
    Some(layer) => layers.insert(0, layer)
    None => ()
  }
  let font_names : Array[String] = []
  for tr in tracks {
    if tr.kind == "text" {
      font_names.push(tr.font)
    }
  }
  if captions.iter().any(c => c.visible && c.text != "") {
    font_names.push("Helvetica")
  }
  out.write_string(lottie_fonts_json(font_names))
  out.write_string("\"layers\":[\{layers.join(",")}]")
  out.write_string("}\n")
  let ok = !notes.iter().any(n => n.handling is Dropped)
  { target: "lottie", output: out.to_string(), notes, ok, }
}

///|
/// Composition-time draw op for vector emit (mirrors film blend_ops).
pub(all) struct CompDrawOp {
  index : Int32
  alpha : Double
  dx : Double
  dy : Double
  scale : Double
  clip : ShotClip?
  /// Flip rotation in degrees; 0 means no flip warp.
  flip_deg : Double
  /// true = rotateX (top/bottom); false = rotateY (left/right).
  flip_rotate_x : Bool
  flip_perspective : Double
}

///|
pub fn Composition::vector_draw_ops(
  self : Composition,
  t : Double,
) -> Array[CompDrawOp] {
  let (width, height) = self.canvas()
  let view = self.frame_at(t)
  let ops : Array[CompDrawOp] = []
  let p = view.progress
  match (view.outgoing, view.incoming, view.transition) {
    (Some(out_i), Some(in_i), Fade) => {
      ops.push({
        index: out_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
      ops.push({
        index: in_i,
        alpha: p,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
    }
    (Some(out_i), Some(in_i), Slide(edge)) => {
      let (odx, ody, idx, idy) = vector_slide_shift(edge, p, width, height)
      ops.push({
        index: out_i,
        alpha: 1.0,
        dx: odx,
        dy: ody,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
      ops.push({
        index: in_i,
        alpha: 1.0,
        dx: idx,
        dy: idy,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
    }
    (Some(out_i), Some(in_i), Wipe(edge)) => {
      ops.push({
        index: out_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
      ops.push({
        index: in_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: Some(wipe_clip(edge, p, width, height)),
      })
    }
    (Some(out_i), Some(in_i), Iris) => {
      ops.push({
        index: out_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
      ops.push({
        index: in_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: Some(iris_clip(p, width, height)),
      })
    }
    (Some(out_i), Some(in_i), ClockWipe) => {
      ops.push({
        index: out_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
      ops.push({
        index: in_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: Some(clock_wipe_clip(p, width, height)),
      })
    }
    (Some(out_i), Some(in_i), PushCut) => {
      let pose = push_cut_pose(p, self.overlap_frames(in_i))
      ops.push({
        index: out_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: pose.outgoing_scale,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
      if pose.show_incoming {
        ops.push({
          index: in_i,
          alpha: 1.0,
          dx: 0.0,
          dy: 0.0,
          scale: pose.incoming_scale,
          flip_deg: 0.0,
          flip_rotate_x: false,
          flip_perspective: 1000.0,
          clip: None,
        })
      }
    }
    (Some(out_i), Some(in_i), Flip(edge)) => {
      let persp = flip_default_perspective()
      let out_deg = flip_rotation(edge, false, p)
      let in_deg = flip_rotation(edge, true, p)
      let rot_x = flip_rotate_x(edge)
      if !flip_faces_away(out_deg) {
        ops.push({
          index: out_i,
          alpha: 1.0,
          dx: 0.0,
          dy: 0.0,
          scale: 1.0,
          clip: None,
          flip_deg: out_deg,
          flip_rotate_x: rot_x,
          flip_perspective: persp,
        })
      }
      if !flip_faces_away(in_deg) {
        ops.push({
          index: in_i,
          alpha: 1.0,
          dx: 0.0,
          dy: 0.0,
          scale: 1.0,
          clip: None,
          flip_deg: in_deg,
          flip_rotate_x: rot_x,
          flip_perspective: persp,
        })
      }
    }
    (_, Some(in_i), _) =>
      ops.push({
        index: in_i,
        alpha: 1.0,
        dx: 0.0,
        dy: 0.0,
        scale: 1.0,
        flip_deg: 0.0,
        flip_rotate_x: false,
        flip_perspective: 1000.0,
        clip: None,
      })
    _ => ()
  }
  ops
}

///|
pub fn Composition::push_cut_flash_at(self : Composition, t : Double) -> Double {
  let view = self.frame_at(t)
  match (view.outgoing, view.incoming, view.transition) {
    (Some(_), Some(in_i), PushCut) =>
      push_cut_pose(view.progress, self.overlap_frames(in_i)).flash
    _ => 0.0
  }
}

///|
fn vector_slide_shift(
  edge : SlideEdge,
  p : Double,
  width : Double,
  height : Double,
) -> (Double, Double, Double, Double) {
  // Match film composition.mbt slide_shift.
  match edge {
    FromLeft => (width * p, 0.0, -width * (1.0 - p), 0.0)
    FromRight => (-width * p, 0.0, width * (1.0 - p), 0.0)
    FromTop => (0.0, height * p, 0.0, -height * (1.0 - p))
    FromBottom => (0.0, -height * p, 0.0, height * (1.0 - p))
  }
}

///|

///|

///|
/// Canvas-space perspective warp used by flip (SVG / Lottie). Points that land
/// behind the camera stay put so Path::warp still produces a path.
fn flip_warp_canvas_point(
  x : Double,
  y : Double,
  degrees : Double,
  rotate_x : Bool,
  perspective : Double,
  width : Double,
  height : Double,
) -> (Double, Double) {
  match
    flip_project_point(x, y, degrees, rotate_x, perspective, width, height) {
    Some(p) => p
    None => (x, y)
  }
}

///|
fn path_after_shot_place_and_flip(
  path : Path,
  place : Matrix,
  op : CompDrawOp,
  width : Double,
  height : Double,
) -> Path {
  let world = path.transform(place)
  if op.flip_deg == 0.0 {
    return world
  }
  world.warp(p => {
    flip_warp_canvas_point(
      p.0,
      p.1,
      op.flip_deg,
      op.flip_rotate_x,
      op.flip_perspective,
      width,
      height,
    )
  })
}

///|
/// Shot placement, then uniform scale around the canvas centre (push-cut).
fn svg_shot_transform(
  ox : Double,
  oy : Double,
  dx : Double,
  dy : Double,
  scale : Double,
  width : Double,
  height : Double,
) -> String {
  let place = "translate(\{svg_num(ox + dx)} \{svg_num(oy + dy)})"
  if scale == 1.0 {
    return place
  }
  let cx = width / 2.0
  let cy = height / 2.0
  "translate(\{svg_num(cx)} \{svg_num(cy)}) scale(\{svg_num(scale)}) translate(\{svg_num(-cx)} \{svg_num(-cy)}) \{place}"
}

///|
/// Film-style input caption pill at the bottom centre (y-down).
fn svg_caption(c : VectorCaption, width : Double, height : Double) -> String {
  if !c.visible || c.text == "" {
    return ""
  }
  let mut w = c.text.length().to_double() * 6.6 + 22.0
  if w > width - 8.0 {
    w = width - 8.0
  }
  let cx = width / 2.0
  let cy = height - 18.0
  let x = cx - w / 2.0
  let y = cy - 10.0
  "<g><rect x=\"\{svg_num(x)}\" y=\"\{svg_num(y)}\" width=\"\{svg_num(w)}\" height=\"20\" rx=\"9\" ry=\"9\" fill=\"rgb(0, 0, 0)\" fill-opacity=\"0.62\"/><text x=\"\{svg_num(cx)}\" y=\"\{svg_num(cy + 4.75)}\" text-anchor=\"middle\" font-family=\"Helvetica, sans-serif\" font-size=\"11\" fill=\"rgb(255, 255, 255)\">\{xml_esc(c.text)}</text></g>"
}

///|
/// macOS-style pointer, tip at (x, y), y-down. Matches FilmAppKit `draw_cursor_on_rep`.
fn svg_cursor(c : VectorCursor) -> String {
  let ring = if c.click {
    "<circle cx=\"\{svg_num(c.x)}\" cy=\"\{svg_num(c.y)}\" r=\"11\" fill=\"none\" stroke=\"rgb(255, 255, 255)\" stroke-opacity=\"0.55\" stroke-width=\"1.6\"/>"
  } else {
    ""
  }
  let d = "M0 0L0 16L4.2 12.2L7.4 18.8L9.8 17.6L6.6 11L11.8 11Z"
  "\{ring}<path transform=\"translate(\{svg_num(c.x)} \{svg_num(c.y)})\" d=\"\{d}\" fill=\"rgb(18, 18, 20)\" stroke=\"rgb(255, 255, 255)\" stroke-width=\"1.4\" stroke-linejoin=\"round\"/>"
}

///|
/// SVG clipPath children for a canvas-space ShotClip (y-down).
fn svg_clip_shape(clip : ShotClip) -> String {
  match clip {
    Rect(x, y, w, h) =>
      "<rect x=\"\{svg_num(x)}\" y=\"\{svg_num(y)}\" width=\"\{svg_num(w)}\" height=\"\{svg_num(h)}\"/>"
    Circle(cx, cy, r) =>
      if r <= 0.0 {
        "<rect x=\"0\" y=\"0\" width=\"0\" height=\"0\"/>"
      } else {
        "<circle cx=\"\{svg_num(cx)}\" cy=\"\{svg_num(cy)}\" r=\"\{svg_num(r)}\"/>"
      }
    Pie(cx, cy, r, progress) => svg_pie_path(cx, cy, r, progress)
  }
}

///|
/// Closed pie from 12 o'clock clockwise; empty when progress <= 0, full disc at 1.
fn svg_pie_path(
  cx : Double,
  cy : Double,
  r : Double,
  progress : Double,
) -> String {
  if r <= 0.0 || progress <= 0.0 {
    return "<rect x=\"0\" y=\"0\" width=\"0\" height=\"0\"/>"
  }
  if progress >= 1.0 {
    return "<circle cx=\"\{svg_num(cx)}\" cy=\"\{svg_num(cy)}\" r=\"\{svg_num(r)}\"/>"
  }
  let two_pi = 6.283185307179586
  let angle = progress * two_pi
  // y-down: 12 o'clock = (cx, cy-r); clockwise uses +sin on x, -cos on y.
  let x0 = cx
  let y0 = cy - r
  let x1 = cx + r * @math.sin(angle)
  let y1 = cy - r * @math.cos(angle)
  let large = if progress > 0.5 { 1 } else { 0 }
  // SVG sweep-flag 1 = clockwise in y-down.
  "<path d=\"M \{svg_num(x0)} \{svg_num(y0)} A \{svg_num(r)} \{svg_num(r)} 0 \{large} 1 \{svg_num(x1)} \{svg_num(y1)} L \{svg_num(cx)} \{svg_num(cy)} Z\"/>"
}

///|
/// Sample a composition into a CSS-animated vector SVG. Each frame draws
/// outgoing/incoming shots with fade/slide/wipe/iris/clock-wipe from `vector_draw_ops`.
/// Background rects sit behind the content groups (same timing classes) so
/// they stay visible when a frame is shown — matching film `canvas_background`.
pub fn emit_composition_vector_svg(
  comp : Composition,
  fps : Double,
  cursor~ : Array[VectorCursor] = [],
  captions~ : Array[VectorCaption] = [],
) -> VectorEmit {
  let fps = if fps < 1.0 { 1.0 } else { fps }
  let (width, height) = comp.canvas()
  let duration = comp.duration()
  let mut frames_n = (duration * fps).ceil().to_int()
  if frames_n < 1 {
    frames_n = 1
  }
  let notes : Array[VectorNote] = []
  notes.push({
    feature: "timeline",
    handling: Baked,
    layer: "",
    detail: "composition sampled at \{svg_num(fps)} fps",
  })
  let players = comp.shots.map(s => Player::new(s.scene))
  let sent = Array::make(comp.shots.length(), 0)
  let starts = comp.starts()
  let samples : Array[String] = []
  let backgrounds : Array[Color] = []
  let defs = SvgDefBag::new()
  for f in 0..<frames_n {
    let t = f.to_double() / fps
    for i, shot in comp.shots {
      if t + 1.0e-9 < starts[i] {
        continue
      }
      let local_t = comp.shot_time(i, t)
      let events = shot.events
      while sent[i] < events.length() && events[sent[i]].at <= local_t {
        players[i].send(events[sent[i]])
        sent[i] = sent[i] + 1
      }
    }
    let view = comp.frame_at(t)
    backgrounds.push(composition_canvas_background(comp, view))
    let body = StringBuilder()
    let ops = comp.vector_draw_ops(t)
    for op in ops {
      let local_t = comp.shot_time(op.index, t)
      let frame = players[op.index].frame(local_t)
      let (ox, oy) = comp.origin(op.index)
      let place = Matrix::translate(ox + op.dx, oy + op.dy)
      let shift = if op.scale == 1.0 {
        place
      } else {
        let cx = width / 2.0
        let cy = height / 2.0
        let around = Matrix::multiply(
          Matrix::translate(cx, cy),
          Matrix::multiply(
            Matrix::rotate_scale(0.0, op.scale, op.scale),
            Matrix::translate(-cx, -cy),
          ),
        )
        Matrix::multiply(around, place)
      }
      let shot_body = StringBuilder()
      let shot_bg = comp.shots[op.index].scene.background
      if op.flip_deg != 0.0 {
        if color_alpha(shot_bg) > 0.0 {
          let (sw, sh) = comp.shots[op.index].scene.size
          let bg_path = Path::new()
            .move_to(0.0, 0.0)
            .line_to(sw, 0.0)
            .line_to(sw, sh)
            .line_to(0.0, sh)
            .close()
          let warped = path_after_shot_place_and_flip(
            bg_path, shift, op, width, height,
          )
          shot_body.write_string(
            "<path opacity=\"\{svg_num(op.alpha)}\" fill=\"\{color_rgb(shot_bg)}\" fill-opacity=\"\{svg_num(color_alpha(shot_bg))}\" d=\"\{warped.to_svg_d()}\"/>",
          )
        }
        for n in frame.nodes {
          emit_node_path_flipped(
            n, notes, shot_body, defs, shift, op, width, height,
          )
        }
        match op.clip {
          Some(clip) => {
            let clip_id = "c\{f}_\{op.index}"
            body.write_string(
              "<defs><clipPath id=\"\{clip_id}\">\{svg_clip_shape(clip)}</clipPath></defs>",
            )
            body.write_string(
              "<g clip-path=\"url(#\{clip_id})\">\{shot_body.to_string()}</g>",
            )
          }
          None => body.write_string(shot_body.to_string())
        }
      } else {
        if color_alpha(shot_bg) > 0.0 {
          let (sw, sh) = comp.shots[op.index].scene.size
          shot_body.write_string(
            "<rect x=\"0\" y=\"0\" width=\"\{svg_num(sw)}\" height=\"\{svg_num(sh)}\" fill=\"\{color_rgb(shot_bg)}\" fill-opacity=\"\{svg_num(color_alpha(shot_bg))}\"/>",
          )
        }
        for n in frame.nodes {
          emit_node_path(n, notes, shot_body, defs)
        }
        match op.clip {
          Some(clip) => {
            let clip_id = "c\{f}_\{op.index}"
            body.write_string(
              "<defs><clipPath id=\"\{clip_id}\">\{svg_clip_shape(clip)}</clipPath></defs>",
            )
            body.write_string(
              "<g clip-path=\"url(#\{clip_id})\"><g opacity=\"\{svg_num(op.alpha)}\" transform=\"\{svg_shot_transform(ox, oy, op.dx, op.dy, op.scale, width, height)}\">\{shot_body.to_string()}</g></g>",
            )
          }
          None =>
            body.write_string(
              "<g opacity=\"\{svg_num(op.alpha)}\" transform=\"\{svg_shot_transform(ox, oy, op.dx, op.dy, op.scale, width, height)}\">\{shot_body.to_string()}</g>",
            )
        }
      }
    }
    let flash = comp.push_cut_flash_at(t)
    if flash > 0.0 {
      let fc = push_cut_flash_color()
      body.write_string(
        "<rect x=\"0\" y=\"0\" width=\"\{svg_num(width)}\" height=\"\{svg_num(height)}\" fill=\"\{color_rgb(fc)}\" fill-opacity=\"\{svg_num(flash)}\"/>",
      )
    }
    if f < cursor.length() && cursor[f].visible {
      body.write_string(svg_cursor(cursor[f]))
    }
    if f < captions.length() {
      body.write_string(svg_caption(captions[f], width, height))
    }
    samples.push(body.to_string())
  }
  let secs = frames_n.to_double() / fps
  let out = StringBuilder()
  out.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \{svg_num(width)} \{svg_num(height)}\" width=\"\{svg_num(width)}\" height=\"\{svg_num(height)}\" role=\"img\">",
  )
  out.write_string("<title>\{xml_esc(comp.id)}</title>")
  out.write_string("<style>")
  let n = samples.length().to_double()
  let eps = 0.001
  for i in 0..<samples.length() {
    let start = i.to_double() / n * 100.0
    let end = (i + 1).to_double() / n * 100.0
    let mut stops = ""
    if i == 0 {
      stops = "0%{opacity:1}"
      if samples.length() > 1 {
        stops = "\{stops}\{svg_num(end)}%{opacity:1}\{svg_num(end + eps)}%{opacity:0}100%{opacity:0}"
      } else {
        stops = "\{stops}100%{opacity:1}"
      }
    } else if i == samples.length() - 1 {
      // Last frame: no fade-out past 100%. A stop at 100.001% made Chrome
      // interpolate the final frame toward opacity 0 (lab f239 dim).
      stops = "0%{opacity:0}\{svg_num(start)}%{opacity:0}\{svg_num(start + eps)}%{opacity:1}100%{opacity:1}"
    } else {
      stops = "0%{opacity:0}\{svg_num(start)}%{opacity:0}\{svg_num(start + eps)}%{opacity:1}\{svg_num(end)}%{opacity:1}\{svg_num(end + eps)}%{opacity:0}100%{opacity:0}"
    }
    out.write_string("@keyframes cvf\{i}{\{stops}}")
    out.write_string(
      ".cvf\{i}{animation:cvf\{i} \{svg_num(secs)}s linear infinite}",
    )
  }
  // Merge consecutive identical background colours into one timed rect each.
  let bg_runs : Array[(Color, Int32, Int32)] = []
  if !backgrounds.is_empty() {
    let mut run_c = backgrounds[0]
    let mut run_a = 0
    for i in 1..<backgrounds.length() {
      if backgrounds[i] == run_c {
        continue
      }
      bg_runs.push((run_c, run_a, i))
      run_c = backgrounds[i]
      run_a = i
    }
    bg_runs.push((run_c, run_a, backgrounds.length()))
  }
  for ri, run in bg_runs {
    let (bg, a, b) = run
    if color_alpha(bg) <= 0.0 {
      continue
    }
    let start = a.to_double() / n * 100.0
    let end = b.to_double() / n * 100.0
    let mut stops = ""
    if a == 0 {
      stops = "0%{opacity:1}"
      if b < backgrounds.length() {
        stops = "\{stops}\{svg_num(end)}%{opacity:1}\{svg_num(end + eps)}%{opacity:0}100%{opacity:0}"
      } else {
        stops = "\{stops}100%{opacity:1}"
      }
    } else {
      stops = "0%{opacity:0}\{svg_num(start)}%{opacity:0}\{svg_num(start + eps)}%{opacity:1}\{svg_num(end)}%{opacity:1}"
      if b < backgrounds.length() {
        stops = "\{stops}\{svg_num(end + eps)}%{opacity:0}100%{opacity:0}"
      } else {
        stops = "\{stops}100%{opacity:1}"
      }
    }
    out.write_string("@keyframes cbg\{ri}{\{stops}}")
    out.write_string(
      ".cbg\{ri}{animation:cbg\{ri} \{svg_num(secs)}s linear infinite}",
    )
  }
  out.write_string("</style>")
  out.write_string(defs.emit())
  // Global underlay: canvas_background runs (outgoing during overlap).
  // Per-shot scene.background is drawn inside each shot group so wipe/slide/fade apply.
  for ri, run in bg_runs {
    let (bg, _, _) = run
    if color_alpha(bg) <= 0.0 {
      continue
    }
    out.write_string(
      "<rect class=\"cbg\{ri}\" width=\"100%\" height=\"100%\" fill=\"\{color_rgb(bg)}\" fill-opacity=\"\{svg_num(color_alpha(bg))}\"/>",
    )
  }
  for i, body in samples {
    out.write_string("<g class=\"cvf\{i}\">\{body}</g>")
  }
  out.write_string("</svg>\n")
  let ok = !notes.iter().any(n => n.handling is Dropped)
  { target: "svg", output: out.to_string(), notes, ok, }
}

///|
fn rect_mask_bezier(x : Double, y : Double, w : Double, h : Double) -> String {
  // Closed rectangle as Lottie bezier (layer space = canvas space here).
  "{\"c\":true,\"v\":[[\{jnum(x)},\{jnum(y)}],[\{jnum(x + w)},\{jnum(y)}],[\{jnum(x + w)},\{jnum(y + h)}],[\{jnum(x)},\{jnum(y + h)}]],\"i\":[[0,0],[0,0],[0,0],[0,0]],\"o\":[[0,0],[0,0],[0,0],[0,0]]}"
}

///|
/// Circle mask as four cubic segments (kappa ≈ 0.5522847498).
fn circle_mask_bezier(cx : Double, cy : Double, r : Double) -> String {
  if r <= 0.0 {
    return rect_mask_bezier(cx, cy, 0.0, 0.0)
  }
  let k = 0.5522847498 * r
  let v = "[[\{jnum(cx)},\{jnum(cy - r)}],[\{jnum(cx + r)},\{jnum(cy)}],[\{jnum(cx)},\{jnum(cy + r)}],[\{jnum(cx - r)},\{jnum(cy)}]]"
  let i = "[[\{jnum(-k)},0],[0,\{jnum(-k)}],[\{jnum(k)},0],[0,\{jnum(k)}]]"
  let o = "[[\{jnum(k)},0],[0,\{jnum(k)}],[\{jnum(-k)},0],[0,\{jnum(-k)}]]"
  "{\"c\":true,\"v\":\{v},\"i\":\{i},\"o\":\{o}}"
}

///|
/// Pie mask from 12 o'clock clockwise. Sampled polyline, closed through centre.
fn pie_mask_bezier(
  cx : Double,
  cy : Double,
  r : Double,
  progress : Double,
) -> String {
  if r <= 0.0 || progress <= 0.0 {
    return rect_mask_bezier(cx, cy, 0.0, 0.0)
  }
  if progress >= 1.0 {
    return circle_mask_bezier(cx, cy, r)
  }
  let two_pi = 6.283185307179586
  let raw_steps = 1 + (progress * 32.0).ceil().to_int()
  let steps = if raw_steps < 2 { 2 } else { raw_steps }
  let vs = []
  let ins = []
  let outs = []
  vs.push("[\{jnum(cx)},\{jnum(cy)}]")
  ins.push("[0,0]")
  outs.push("[0,0]")
  for i in 0..<=steps {
    let t = progress * i.to_double() / steps.to_double()
    let ang = t * two_pi
    let x = cx + r * @math.sin(ang)
    let y = cy - r * @math.cos(ang)
    vs.push("[\{jnum(x)},\{jnum(y)}]")
    ins.push("[0,0]")
    outs.push("[0,0]")
  }
  "{\"c\":true,\"v\":[\{vs.join(",")}],\"i\":[\{ins.join(",")}],\"o\":[\{outs.join(",")}]}"
}

///|
fn shot_clip_mask_bezier(clip : ShotClip, ox : Double, oy : Double) -> String {
  match clip {
    Rect(x, y, w, h) => rect_mask_bezier(x - ox, y - oy, w, h)
    Circle(cx, cy, r) => circle_mask_bezier(cx - ox, cy - oy, r)
    Pie(cx, cy, r, progress) => pie_mask_bezier(cx - ox, cy - oy, r, progress)
  }
}

///|
/// Clip is canvas-space; `ox`/`oy` shift into layer space (text layers
/// sit at their glyph origin, path layers use canvas origin).
fn lottie_mask_prop(
  clips : Array[ShotClip?],
  canvas_w : Double,
  canvas_h : Double,
  ox~ : Double = 0.0,
  oy~ : Double = 0.0,
) -> String? {
  let mut any_clip = false
  for c in clips {
    if c is Some(_) {
      any_clip = true
      break
    }
  }
  if !any_clip {
    return None
  }
  let keys = []
  for fi, c in clips {
    let bez = match c {
      Some(clip) => shot_clip_mask_bezier(clip, ox, oy)
      None => rect_mask_bezier(0.0 - ox, 0.0 - oy, canvas_w, canvas_h)
    }
    keys.push("{\"t\":\{fi},\"s\":[\{bez}],\"h\":1}")
  }
  Some(
    "[{\"inv\":false,\"mode\":\"a\",\"pt\":{\"a\":1,\"k\":[\{keys.join(",")}]},\"o\":{\"a\":0,\"k\":100},\"x\":{\"a\":0,\"k\":0},\"nm\":\"clip\"}]",
  )
}

///|
fn shot_bg_bezier(x : Double, y : Double, w : Double, h : Double) -> String {
  rect_mask_bezier(x, y, w, h)
}

///|
fn ensure_shot_bg_track(
  tracks : Array[LottieTrack],
  index : Map[String, Int32],
  shot : Int32,
  f : Int32,
) -> Int32 {
  let key = "\{shot}.__shot_bg"
  match index.get(key) {
    Some(i) => i
    None => {
      let i = tracks.length()
      index[key] = i
      tracks.push({
        key,
        beziers: [],
        opacity: [],
        fills: [],
        paints: [],
        sizes: [],
        worlds: [],
        stroke: clear,
        stroke_colors: [],
        stroke_widths: [],
        outline_beziers: [],
        trims: [],
        dashes: [],
        dash_phases: [],
        stroke_caps: [],
        kind: "path",
        texts: [],
        positions: [],
        text_scales: [],
        clips: [],
        font: "",
        font_size: 0.0,
        shot,
        underlay: true,
        shadow: { color: clear, opacity: 0.0, radius: 0.0, offset: (0.0, 0.0), },
        shadow_offsets: [],
      })
      while tracks[i].beziers.length() < f {
        tracks[i].beziers.push(
          "{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}",
        )
        tracks[i].opacity.push(0.0)
        tracks[i].fills.push(clear)
        tracks[i].paints.push(Solid(clear))
        tracks[i].sizes.push((0.0, 0.0))
        tracks[i].worlds.push(identity)
        tracks[i].texts.push("")
        tracks[i].positions.push((0.0, 0.0))
        tracks[i].text_scales.push((1.0, 1.0))
        tracks[i].clips.push(None)
        tracks[i].stroke_colors.push(clear)
        tracks[i].stroke_widths.push(0.0)
        tracks[i].outline_beziers.push(
          "{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}",
        )
        tracks[i].trims.push((0.0, 1.0))
        tracks[i].dashes.push([])
        tracks[i].dash_phases.push(0.0)
        tracks[i].stroke_caps.push(1)
      }
      i
    }
  }
}

///|
fn cursor_arrow_bezier() -> String {
  "{\"c\":true,\"v\":[[0,0],[0,16],[4.2,12.2],[7.4,18.8],[9.8,17.6],[6.6,11],[11.8,11]],\"i\":[[0,0],[0,0],[0,0],[0,0],[0,0],[0,0],[0,0]],\"o\":[[0,0],[0,0],[0,0],[0,0],[0,0],[0,0],[0,0]]}"
}

///|
fn lottie_cursor_layer(
  cursor : Array[VectorCursor],
  frames_n : Int32,
) -> String? {
  if cursor.is_empty() || !cursor.iter().any(c => c.visible) {
    return None
  }
  let p_keys = []
  let o_keys = []
  let ring_keys = []
  let mut prev_p = (1.0e9, 1.0e9)
  let mut prev_o = -1.0
  let mut prev_ring = -1.0
  for fi in 0..<frames_n {
    let c = if fi < cursor.length() {
      cursor[fi]
    } else {
      { x: 0.0, y: 0.0, visible: false, click: false, }
    }
    let o = if c.visible { 100.0 } else { 0.0 }
    let ring = if c.visible && c.click { 55.0 } else { 0.0 }
    if fi == 0 ||
      (c.x - prev_p.0).abs() > 1.0e-4 ||
      (c.y - prev_p.1).abs() > 1.0e-4 {
      p_keys.push("{\"t\":\{fi},\"s\":[\{jnum(c.x)},\{jnum(c.y)},0],\"h\":1}")
      prev_p = (c.x, c.y)
    }
    if fi == 0 || (o - prev_o).abs() > 1.0e-4 {
      o_keys.push("{\"t\":\{fi},\"s\":[\{jnum(o)}],\"h\":1}")
      prev_o = o
    }
    if fi == 0 || (ring - prev_ring).abs() > 1.0e-4 {
      ring_keys.push("{\"t\":\{fi},\"s\":[\{jnum(ring)}],\"h\":1}")
      prev_ring = ring
    }
  }
  let p_prop = if p_keys.length() > 1 {
    "{\"a\":1,\"k\":[\{p_keys.join(",")}]}"
  } else {
    let c = cursor[0]
    "{\"a\":0,\"k\":[\{jnum(c.x)},\{jnum(c.y)},0]}"
  }
  let o_prop = if o_keys.length() > 1 {
    "{\"a\":1,\"k\":[\{o_keys.join(",")}]}"
  } else {
    "{\"a\":0,\"k\":100}"
  }
  let ring_prop = if ring_keys.length() > 1 {
    "{\"a\":1,\"k\":[\{ring_keys.join(",")}]}"
  } else {
    "{\"a\":0,\"k\":0}"
  }
  let arrow = cursor_arrow_bezier()
  let ring = "{\"c\":true,\"v\":[[0,-11],[11,0],[0,11],[-11,0]],\"i\":[[-6.075,0],[0,-6.075],[6.075,0],[0,6.075]],\"o\":[[6.075,0],[0,6.075],[-6.075,0],[0,-6.075]]}"
  // Ungrouped Fill would paint the click ellipse as a huge black disc. Keep
  // the ring stroke-only in its own group; arrow gets fill+stroke.
  // lottie-web paints later shape items below earlier ones, so the stroke
  // must come before the fill; otherwise the fill covers the inner half of
  // the centered stroke and the white outline looks half as wide as SVG/raster.
  let tr0 = "{\"ty\":\"tr\",\"p\":{\"a\":0,\"k\":[0,0]},\"a\":{\"a\":0,\"k\":[0,0]},\"s\":{\"a\":0,\"k\":[100,100]},\"r\":{\"a\":0,\"k\":0},\"o\":{\"a\":0,\"k\":100},\"sk\":{\"a\":0,\"k\":0},\"sa\":{\"a\":0,\"k\":0},\"nm\":\"Transform\"}"
  let click_gr = "{\"ty\":\"gr\",\"it\":[{\"ty\":\"sh\",\"ks\":{\"a\":0,\"k\":\{ring}},\"nm\":\"Click\"},{\"ty\":\"st\",\"c\":{\"a\":0,\"k\":[1,1,1,1]},\"o\":\{ring_prop},\"w\":{\"a\":0,\"k\":1.6},\"lc\":2,\"lj\":2,\"nm\":\"ClickStroke\"},\{tr0}],\"nm\":\"ClickGroup\"}"
  let arrow_gr = "{\"ty\":\"gr\",\"it\":[{\"ty\":\"sh\",\"ks\":{\"a\":0,\"k\":\{arrow}},\"nm\":\"Arrow\"},{\"ty\":\"st\",\"c\":{\"a\":0,\"k\":[1,1,1,1]},\"o\":{\"a\":0,\"k\":100},\"w\":{\"a\":0,\"k\":1.4},\"lc\":2,\"lj\":2,\"nm\":\"Stroke\"},{\"ty\":\"fl\",\"c\":{\"a\":0,\"k\":[0.07,0.07,0.08,1]},\"o\":{\"a\":0,\"k\":100},\"r\":1,\"nm\":\"Fill\"},\{tr0}],\"nm\":\"ArrowGroup\"}"
  Some(
    "{\"ddd\":0,\"ind\":99,\"ty\":4,\"nm\":\"__cursor\",\"sr\":1,\"ks\":{\"o\":\{o_prop},\"r\":{\"a\":0,\"k\":0},\"p\":\{p_prop},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"shapes\":[\{click_gr},\{arrow_gr}],\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0}",
  )
}

///|
/// Bottom caption as a rounded pill shape + text layer. Size follows film's
/// `min(len*6.6+22, width-8)`; opacity holds while the note is active.
fn lottie_caption_layers(
  captions : Array[VectorCaption],
  frames_n : Int32,
  width : Double,
  height : Double,
) -> String? {
  if captions.is_empty() || !captions.iter().any(c => c.visible && c.text != "") {
    return None
  }
  let o_keys = []
  let s_keys = []
  let doc_keys = []
  let mut prev_o = -1.0
  let mut prev_w = -1.0
  let mut prev_text = "\u0000"
  let cy = height - 18.0
  let cx = width / 2.0
  for fi in 0..<frames_n {
    let c = if fi < captions.length() {
      captions[fi]
    } else {
      { text: "", visible: false, }
    }
    let show = c.visible && c.text != ""
    let o = if show { 100.0 } else { 0.0 }
    let mut w = if show {
      c.text.length().to_double() * 6.6 + 22.0
    } else {
      20.0
    }
    if w > width - 8.0 {
      w = width - 8.0
    }
    let text = if show { c.text } else { "" }
    if fi == 0 || (o - prev_o).abs() > 1.0e-4 {
      o_keys.push("{\"t\":\{fi},\"s\":[\{jnum(o)}],\"h\":1}")
      prev_o = o
    }
    if fi == 0 || (w - prev_w).abs() > 1.0e-3 {
      s_keys.push("{\"t\":\{fi},\"s\":[\{jnum(w)},20],\"h\":1}")
      prev_w = w
    }
    if fi == 0 || text != prev_text {
      doc_keys.push(
        "{\"s\":{\"t\":\"\{json_esc(text)}\",\"f\":\"Helvetica\",\"s\":11,\"j\":2,\"tr\":0,\"lh\":14,\"ls\":0,\"fc\":[1,1,1]},\"t\":\{fi}}",
      )
      prev_text = text
    }
  }
  let o_prop = if o_keys.length() > 1 {
    "{\"a\":1,\"k\":[\{o_keys.join(",")}]}"
  } else if prev_o >= 0.0 {
    "{\"a\":0,\"k\":\{jnum(prev_o)}}"
  } else {
    "{\"a\":0,\"k\":0}"
  }
  let s_prop = if s_keys.length() > 1 {
    "{\"a\":1,\"k\":[\{s_keys.join(",")}]}"
  } else {
    "{\"a\":0,\"k\":[\{jnum(prev_w)},20]}"
  }
  let tr0 = "{\"ty\":\"tr\",\"p\":{\"a\":0,\"k\":[0,0]},\"a\":{\"a\":0,\"k\":[0,0]},\"s\":{\"a\":0,\"k\":[100,100]},\"r\":{\"a\":0,\"k\":0},\"o\":{\"a\":0,\"k\":100},\"sk\":{\"a\":0,\"k\":0},\"sa\":{\"a\":0,\"k\":0},\"nm\":\"Transform\"}"
  let pill = "{\"ty\":\"gr\",\"it\":[{\"ty\":\"rc\",\"p\":{\"a\":0,\"k\":[0,0]},\"s\":\{s_prop},\"r\":{\"a\":0,\"k\":9},\"nm\":\"Pill\"},{\"ty\":\"fl\",\"c\":{\"a\":0,\"k\":[0,0,0,1]},\"o\":{\"a\":0,\"k\":62},\"r\":1,\"nm\":\"Fill\"},\{tr0}],\"nm\":\"PillGroup\"}"
  let pill_layer = "{\"ddd\":0,\"ind\":97,\"ty\":4,\"nm\":\"__caption_pill\",\"sr\":1,\"ks\":{\"o\":\{o_prop},\"r\":{\"a\":0,\"k\":0},\"p\":{\"a\":0,\"k\":[\{jnum(cx)},\{jnum(cy)},0]},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"shapes\":[\{pill}],\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0}"
  let text_t = lottie_text_t_json(doc_keys.join(","))
  let text_layer = "{\"ddd\":0,\"ind\":96,\"ty\":5,\"nm\":\"__caption_text\",\"sr\":1,\"ks\":{\"o\":\{o_prop},\"r\":{\"a\":0,\"k\":0},\"p\":{\"a\":0,\"k\":[\{jnum(cx)},\{jnum(cy + caption_lottie_baseline_shift)},0]},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"t\":\{text_t},\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0}"
  Some("\{text_layer},\{pill_layer}")
}

///|
/// Composition Lottie: path and text layers with transition alpha, origin and
/// slide offset. Wipe/iris/clock-wipe use a layer mask when `op.clip` is set.
pub fn emit_composition_lottie(
  comp : Composition,
  fps : Double,
  cursor~ : Array[VectorCursor] = [],
  captions~ : Array[VectorCaption] = [],
) -> VectorEmit {
  let fps = if fps < 1.0 { 1.0 } else { fps }
  if comp.shots.is_empty() {
    return {
      target: "lottie",
      output: "{\"v\":\"5.7.4\",\"fr\":1,\"ip\":0,\"op\":1,\"w\":1,\"h\":1,\"nm\":\"empty\",\"ddd\":0,\"assets\":[],\"layers\":[]}\n",
      notes: [],
      ok: true,
    }
  }
  let notes : Array[VectorNote] = []
  let (width, height) = comp.canvas()
  let players = comp.shots.map(s => Player::new(s.scene))
  let sent = Array::make(comp.shots.length(), 0)
  let starts = comp.starts()
  let duration = comp.duration()
  let mut frames_n = (duration * fps).ceil().to_int()
  if frames_n < 1 {
    frames_n = 1
  }
  let tracks : Array[LottieTrack] = []
  let index : Map[String, Int32] = Map([])
  let backgrounds : Array[Color] = []
  let flashes : Array[Double] = []
  let mut saw_clip = false
  for f in 0..<frames_n {
    let t = f.to_double() / fps
    for i, shot in comp.shots {
      if t + 1.0e-9 < starts[i] {
        continue
      }
      let local_t = comp.shot_time(i, t)
      let events = shot.events
      while sent[i] < events.length() && events[sent[i]].at <= local_t {
        players[i].send(events[sent[i]])
        sent[i] = sent[i] + 1
      }
    }
    let view = comp.frame_at(t)
    backgrounds.push(composition_canvas_background(comp, view))
    flashes.push(comp.push_cut_flash_at(t))
    let ops = comp.vector_draw_ops(t)
    let seen : Map[String, Bool] = Map([])
    for op in ops {
      if op.alpha <= 0.0 {
        continue
      }
      if op.clip is Some(_) {
        saw_clip = true
      }
      let local_t = comp.shot_time(op.index, t)
      let frame = players[op.index].frame(local_t)
      let (ox, oy) = comp.origin(op.index)
      let place = Matrix::translate(ox + op.dx, oy + op.dy)
      let shift = if op.scale == 1.0 {
        place
      } else {
        let cx = width / 2.0
        let cy = height / 2.0
        let around = Matrix::multiply(
          Matrix::translate(cx, cy),
          Matrix::multiply(
            Matrix::rotate_scale(0.0, op.scale, op.scale),
            Matrix::translate(-cx, -cy),
          ),
        )
        Matrix::multiply(around, place)
      }
      let bg_idx = ensure_shot_bg_track(tracks, index, op.index, f)
      seen["\{op.index}.__shot_bg"] = true
      let shot_bg = comp.shots[op.index].scene.background
      let (sw, sh) = comp.shots[op.index].scene.size
      if op.flip_deg != 0.0 {
        let bg_path = Path::new()
          .move_to(0.0, 0.0)
          .line_to(sw, 0.0)
          .line_to(sw, sh)
          .line_to(0.0, sh)
          .close()
        let warped = path_after_shot_place_and_flip(
          bg_path, shift, op, width, height,
        )
        tracks[bg_idx].beziers.push(first_contour_bezier(warped))
      } else {
        let (bgx, bgy) = shift.apply(0.0, 0.0)
        let (bgx2, bgy2) = shift.apply(sw, sh)
        tracks[bg_idx].beziers.push(
          shot_bg_bezier(bgx, bgy, bgx2 - bgx, bgy2 - bgy),
        )
      }
      tracks[bg_idx].opacity.push(op.alpha * color_alpha(shot_bg) * 100.0)
      tracks[bg_idx].fills.push(shot_bg)
      tracks[bg_idx].paints.push(Solid(shot_bg))
      tracks[bg_idx].sizes.push((sw, sh))
      tracks[bg_idx].worlds.push(identity)
      tracks[bg_idx].texts.push("")
      tracks[bg_idx].positions.push((0.0, 0.0))
      tracks[bg_idx].text_scales.push((1.0, 1.0))
      tracks[bg_idx].clips.push(op.clip)
      tracks[bg_idx].stroke_colors.push(clear)
      tracks[bg_idx].stroke_widths.push(0.0)
      tracks[bg_idx].outline_beziers.push(
        "{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}",
      )
      tracks[bg_idx].trims.push((0.0, 1.0))
      tracks[bg_idx].dashes.push([])
      tracks[bg_idx].dash_phases.push(0.0)
      tracks[bg_idx].stroke_caps.push(1)
      for n in frame.nodes {
        if !node_is_drawable(n) {
          note_undrawable(n, notes)
          continue
        }
        let key = "\{op.index}.\{n.key}"
        seen[key] = true
        let idx = match index.get(key) {
          Some(i) => i
          None => {
            let i = tracks.length()
            index[key] = i
            let (kind, font, fs) = match n.kind {
              Text(style) => ("text", style.font, style.size)
              _ => ("path", "", 0.0)
            }
            tracks.push({
              key,
              beziers: [],
              opacity: [],
              fills: [],
              paints: [],
              sizes: [],
              worlds: [],
              stroke: tinted(n.stroke, n.tint),
              stroke_colors: [],
              stroke_widths: [],
              outline_beziers: [],
              trims: [],
              dashes: [],
              dash_phases: [],
              stroke_caps: [],
              kind,
              texts: [],
              positions: [],
              text_scales: [],
              clips: [],
              font,
              font_size: fs,
              shot: op.index,
              underlay: false,
              shadow: n.shadow,
              shadow_offsets: [],
            })
            i
          }
        }
        while tracks[idx].beziers.length() < f {
          tracks[idx].beziers.push(lottie_placeholder_bezier())
          tracks[idx].opacity.push(0.0)
          tracks[idx].fills.push(clear)
          tracks[idx].paints.push(Solid(clear))
          tracks[idx].sizes.push((0.0, 0.0))
          tracks[idx].worlds.push(identity)
          tracks[idx].texts.push("")
          tracks[idx].positions.push((0.0, 0.0))
          tracks[idx].text_scales.push((1.0, 1.0))
          tracks[idx].clips.push(None)
          tracks[idx].stroke_colors.push(clear)
          tracks[idx].stroke_widths.push(0.0)
          tracks[idx].outline_beziers.push(lottie_placeholder_bezier())
          tracks[idx].trims.push((0.0, 1.0))
          tracks[idx].dashes.push([])
          tracks[idx].dash_phases.push(0.0)
          tracks[idx].stroke_caps.push(1)
        }
        let fill_c = fill_color_of(n.fill, n.tint)
        let paint = tint_paint(n.fill, n.tint)
        if tracks[idx].kind == "text" {
          tracks[idx].beziers.push(lottie_placeholder_bezier())
          tracks[idx].texts.push(n.content)
          let (tx, ty) = text_canvas_pos(n, shift)
          let pos = if op.flip_deg != 0.0 {
            flip_warp_canvas_point(
              tx,
              ty,
              op.flip_deg,
              op.flip_rotate_x,
              op.flip_perspective,
              width,
              height,
            )
          } else {
            (tx, ty)
          }
          tracks[idx].positions.push(pos)
          let gscale = if op.flip_deg != 0.0 {
            flip_glyph_scale(
              tx,
              ty,
              op.flip_deg,
              op.flip_rotate_x,
              op.flip_perspective,
              width,
              height,
            )
          } else {
            (1.0, 1.0)
          }
          tracks[idx].text_scales.push(gscale)
          tracks[idx].paints.push(paint)
          tracks[idx].sizes.push(n.size)
          tracks[idx].worlds.push(Matrix::multiply(shift, n.world))
        } else {
          let world = Matrix::multiply(shift, n.world)
          let world_path = if op.flip_deg != 0.0 {
            path_after_shot_place_and_flip(n.path, world, op, width, height)
          } else {
            n.path.transform(world)
          }
          tracks[idx].beziers.push(first_contour_bezier(world_path))
          tracks[idx].texts.push("")
          tracks[idx].positions.push((0.0, 0.0))
          tracks[idx].text_scales.push((1.0, 1.0))
          tracks[idx].paints.push(paint)
          tracks[idx].sizes.push(n.size)
          tracks[idx].worlds.push(world)
        }
        tracks[idx].opacity.push(n.world_opacity * op.alpha * 100.0)
        tracks[idx].fills.push(fill_c)
        tracks[idx].clips.push(op.clip)
        let stroke_c = tinted(n.stroke, n.tint)
        let dashed = !n.dashes.is_empty()
        let trimmed = n.trim.0 > 1.0e-6 || n.trim.1 < 1.0 - 1.0e-6
        let stroke_present = n.stroke_width > 0.0 && color_alpha(stroke_c) > 0.0
        let outline_mode = stroke_present &&
          !dashed &&
          !trimmed &&
          op.flip_deg != 0.0 &&
          tracks[idx].kind != "text"
        if outline_mode {
          let world = Matrix::multiply(shift, n.world)
          let outline = n.path.stroke_outline(n.stroke_width).keyhole()
          let warped_outline = path_after_shot_place_and_flip(
            outline, world, op, width, height,
          )
          tracks[idx].outline_beziers.push(first_contour_bezier(warped_outline))
          tracks[idx].stroke_widths.push(0.0)
        } else {
          tracks[idx].outline_beziers.push(
            "{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}",
          )
          // Path samples are baked in world space, but Lottie stroke width is
          // not transformed by that bake. SVG keeps the node transform on the
          // element, so its stroke scales with it (ring ripple scale ~1.39).
          let baked = tracks[idx].worlds[tracks[idx].worlds.length() - 1]
          let det = baked.a * baked.d - baked.b * baked.c
          let scale = det.abs().sqrt()
          tracks[idx].stroke_widths.push(
            if stroke_present {
              n.stroke_width * scale
            } else {
              0.0
            },
          )
        }
        tracks[idx].stroke_colors.push(stroke_c)
        tracks[idx].trims.push(n.trim)
        let dash_world = tracks[idx].worlds[tracks[idx].worlds.length() - 1]
        let dash_det = dash_world.a * dash_world.d - dash_world.b * dash_world.c
        let dash_scale = dash_det.abs().sqrt()
        tracks[idx].dashes.push(n.dashes.map(d => d * dash_scale))
        tracks[idx].dash_phases.push(n.dash_phase * dash_scale)
        let cap_code = match n.cap {
          Butt => 1
          Round => 2
          Square => 3
        }
        tracks[idx].stroke_caps.push(cap_code)
      }
    }
    for i, tr in tracks {
      if seen.get(tr.key) is None {
        while tr.beziers.length() <= f {
          tr.beziers.push(
            if tr.beziers.is_empty() {
              "{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}"
            } else {
              tr.beziers[tr.beziers.length() - 1]
            },
          )
          tr.opacity.push(0.0)
          tr.fills.push(
            if tr.fills.is_empty() {
              clear
            } else {
              tr.fills[tr.fills.length() - 1]
            },
          )
          tr.paints.push(
            if tr.paints.is_empty() {
              Solid(clear)
            } else {
              tr.paints[tr.paints.length() - 1]
            },
          )
          tr.sizes.push(
            if tr.sizes.is_empty() {
              (0.0, 0.0)
            } else {
              tr.sizes[tr.sizes.length() - 1]
            },
          )
          tr.worlds.push(
            if tr.worlds.is_empty() {
              identity
            } else {
              tr.worlds[tr.worlds.length() - 1]
            },
          )
          tr.texts.push(
            if tr.texts.is_empty() {
              ""
            } else {
              tr.texts[tr.texts.length() - 1]
            },
          )
          tr.positions.push(
            if tr.positions.is_empty() {
              (0.0, 0.0)
            } else {
              tr.positions[tr.positions.length() - 1]
            },
          )
          tr.text_scales.push(
            if tr.text_scales.is_empty() {
              (1.0, 1.0)
            } else {
              tr.text_scales[tr.text_scales.length() - 1]
            },
          )
          tr.clips.push(None)
          tr.stroke_colors.push(clear)
          tr.stroke_widths.push(0.0)
          tr.outline_beziers.push(
            "{\"c\":true,\"v\":[[0,0]],\"i\":[[0,0]],\"o\":[[0,0]]}",
          )
          tr.trims.push((0.0, 1.0))
          tr.dashes.push([])
          tr.dash_phases.push(0.0)
          tr.stroke_caps.push(1)
        }
      }
      ignore(i)
    }
  }
  notes.push({
    feature: "timeline",
    handling: Baked,
    layer: "",
    detail: "composition paths/text keyframed with transition alpha",
  })
  if saw_clip {
    notes.push({
      feature: "clip",
      handling: Baked,
      layer: "",
      detail: "Lottie mask follows wipe/iris/clock-wipe clip",
    })
  }
  let layers = []
  let ntracks = tracks.length()
  // Bottom-to-top: earlier shots, and each shot's background before its nodes.
  let order : Array[Int32] = []
  for i in 0..<ntracks {
    order.push(i)
  }
  for a in 1..<order.length() {
    let mut b = a
    while b > 0 {
      let ia = order[b - 1]
      let ib = order[b]
      let ta = tracks[ia]
      let tb = tracks[ib]
      let mut swap = false
      if ta.shot > tb.shot {
        swap = true
      } else if ta.shot == tb.shot {
        let ra = if ta.underlay { 0 } else { 1 }
        let rb = if tb.underlay { 0 } else { 1 }
        if ra > rb || (ra == rb && ia > ib) {
          swap = true
        }
      }
      if swap {
        order[b - 1] = ib
        order[b] = ia
        b = b - 1
      } else {
        break
      }
    }
  }
  // Lottie layers[0] is topmost, so emit top-to-bottom.
  for oi in 0..<order.length() {
    let i = order[order.length() - 1 - oi]
    let tr = tracks[i]
    let ind = oi + 1
    let o_keys = []
    for fi, o in tr.opacity {
      o_keys.push("{\"t\":\{fi},\"s\":[\{jnum(o)}],\"h\":1}")
    }
    let (mask_ox, mask_oy) = if tr.kind == "text" && !tr.positions.is_empty() {
      tr.positions[0]
    } else {
      (0.0, 0.0)
    }
    let mask = match
      lottie_mask_prop(tr.clips, width, height, ox=mask_ox, oy=mask_oy) {
      Some(m) => ",\"hasMask\":true,\"masksProperties\":\{m}"
      None => ""
    }
    if tr.kind == "text" {
      if !already_noted(notes, "text", tr.key) {
        notes.push({
          feature: "text",
          handling: Baked,
          layer: tr.key,
          detail: "composition Lottie text with position + content keys",
        })
      }
      let doc_keys = []
      let mut prev_doc = "\u0000"
      let mut prev_fr = -1.0
      let mut prev_fg = -1.0
      let mut prev_fb = -1.0
      for fi, doc in tr.texts {
        if doc == "" {
          continue
        }
        let fill_c = if fi < tr.fills.length() { tr.fills[fi] } else { black }
        let color_changed = (fill_c.r - prev_fr).abs() > 1.0e-4 ||
          (fill_c.g - prev_fg).abs() > 1.0e-4 ||
          (fill_c.b - prev_fb).abs() > 1.0e-4
        if doc == prev_doc && !color_changed {
          continue
        }
        prev_doc = doc
        prev_fr = fill_c.r
        prev_fg = fill_c.g
        prev_fb = fill_c.b
        let tdoc = "{\"s\":\{jnum(tr.font_size)},\"f\":\"\{json_esc(lottie_font_name(tr.font))}\",\"t\":\"\{json_esc(doc)}\",\"j\":2,\"tr\":0,\"lh\":\{jnum(tr.font_size * 1.2)},\"ls\":0,\"fc\":[\{jnum(fill_c.r)},\{jnum(fill_c.g)},\{jnum(fill_c.b)}]}"
        doc_keys.push("{\"s\":\{tdoc},\"t\":\{fi}}")
      }
      if doc_keys.is_empty() {
        let tdoc = "{\"s\":\{jnum(tr.font_size)},\"f\":\"\{json_esc(lottie_font_name(tr.font))}\",\"t\":\"\",\"j\":2,\"tr\":0,\"lh\":\{jnum(tr.font_size * 1.2)},\"ls\":0,\"fc\":[0,0,0]}"
        doc_keys.push("{\"s\":\{tdoc},\"t\":0}")
      }
      let p_keys = []
      for fi, pos in tr.positions {
        p_keys.push(
          "{\"t\":\{fi},\"s\":[\{jnum(pos.0)},\{jnum(pos.1)},0],\"h\":1}",
        )
      }
      let p_prop = if p_keys.is_empty() {
        "{\"a\":0,\"k\":[0,0,0]}"
      } else {
        let first = tr.positions[0]
        if tr.positions
          .iter()
          .all(p => {
            (p.0 - first.0).abs() < 1.0e-6 && (p.1 - first.1).abs() < 1.0e-6
          }) {
          "{\"a\":0,\"k\":[\{jnum(first.0)},\{jnum(first.1)},0]}"
        } else {
          "{\"a\":1,\"k\":[\{p_keys.join(",")}]}"
        }
      }
      let s_keys = []
      for fi, sc in tr.text_scales {
        s_keys.push(
          "{\"t\":\{fi},\"s\":[\{jnum(sc.0 * 100.0)},\{jnum(sc.1 * 100.0)},100],\"h\":1}",
        )
      }
      let s_prop = if s_keys.is_empty() {
        "{\"a\":0,\"k\":[100,100,100]}"
      } else {
        let first = tr.text_scales[0]
        if tr.text_scales
          .iter()
          .all(sc => {
            (sc.0 - first.0).abs() < 1.0e-6 && (sc.1 - first.1).abs() < 1.0e-6
          }) {
          "{\"a\":0,\"k\":[\{jnum(first.0 * 100.0)},\{jnum(first.1 * 100.0)},100]}"
        } else {
          "{\"a\":1,\"k\":[\{s_keys.join(",")}]}"
        }
      }
      layers.push(
        "{\"ddd\":0,\"ind\":\{ind},\"ty\":5,\"nm\":\"\{json_esc(tr.key)}\",\"sr\":1,\"ks\":{\"o\":{\"a\":1,\"k\":[\{o_keys.join(",")}]},\"r\":{\"a\":0,\"k\":0},\"p\":\{p_prop},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":\{s_prop}},\"ao\":0,\"t\":\{lottie_text_t_json(doc_keys.join(","))},\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0\{mask}}",
      )
      continue
    }
    let shape_ks = lottie_shape_prop(tr.beziers)
    let shape_item = "{\"ty\":\"sh\",\"ks\":\{shape_ks},\"nm\":\"Path\"}"
    let fill_shape = lottie_fill_shape_from_paints(
      tr.paints,
      tr.sizes,
      tr.worlds,
      notes,
      tr.key,
    )
    let tr_shape = "{\"ty\":\"tr\",\"p\":{\"a\":0,\"k\":[0,0]},\"a\":{\"a\":0,\"k\":[0,0]},\"s\":{\"a\":0,\"k\":[100,100]},\"r\":{\"a\":0,\"k\":0},\"o\":{\"a\":0,\"k\":100},\"sk\":{\"a\":0,\"k\":0},\"sa\":{\"a\":0,\"k\":0},\"nm\":\"Transform\"}"
    let has_stroke = tr.stroke_widths.iter().any(w => w > 0.0)
    let stroke_shape = if has_stroke {
      let color = if tr.stroke_colors.is_empty() {
        tr.stroke
      } else {
        tr.stroke_colors[0]
      }
      ",{\"ty\":\"st\",\"c\":\{lottie_color_prop(if tr.stroke_colors.is_empty() { [color] } else { tr.stroke_colors })},\"o\":{\"a\":0,\"k\":100},\"w\":\{lottie_scalar_prop(tr.stroke_widths)},\"lc\":\{lottie_cap_code(tr.stroke_caps, tr.stroke_widths)},\"lj\":2,\"nm\":\"Stroke\"\{lottie_dash_entries(tr.dashes, tr.dash_phases)}}"
    } else {
      ""
    }
    let trim_shape = lottie_trim_prop(tr.trims)
    let has_outline = tr.outline_beziers.iter().any(b => b.contains("\"v\":[["))
    let outline_group = if has_outline {
      let outline_ks = lottie_shape_prop(tr.outline_beziers)
      let outline_fill = lottie_color_prop(
        if tr.stroke_colors.is_empty() {
          [tr.stroke]
        } else {
          tr.stroke_colors
        },
      )
      ",{\"ty\":\"gr\",\"it\":[{\"ty\":\"sh\",\"ks\":\{outline_ks},\"nm\":\"StrokeOutline\"},{\"ty\":\"fl\",\"c\":\{outline_fill},\"o\":{\"a\":0,\"k\":100},\"r\":1,\"nm\":\"StrokeOutlineFill\"},\{tr_shape}],\"nm\":\"StrokeOutline\"}"
    } else {
      ""
    }
    let main_group = "{\"ty\":\"gr\",\"it\":[\{shape_item}\{stroke_shape},\{fill_shape}\{trim_shape},\{tr_shape}],\"nm\":\"Path\"}"
    layers.push(
      "{\"ddd\":0,\"ind\":\{ind},\"ty\":4,\"nm\":\"\{json_esc(tr.key)}\",\"sr\":1,\"ks\":{\"o\":{\"a\":1,\"k\":[\{o_keys.join(",")}]},\"r\":{\"a\":0,\"k\":0},\"p\":{\"a\":0,\"k\":[0,0,0]},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"shapes\":[\{main_group}\{outline_group}],\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0\{mask}}",
    )
    // Soft glow/shadow underlay (e.g. checkmark disc). Same path + shadow tint +
    // Gaussian Blur; pushed after the main layer so it sits below (layers[0]=top).
    if shadow_active(tr.shadow) && tr.kind != "text" {
      if !already_noted(notes, "shadow", tr.key) {
        notes.push({
          feature: "shadow",
          handling: Approximated,
          layer: tr.key,
          detail: "Lottie underlay + Gaussian Blur from NodeFrame.shadow",
        })
      }
      let sh = tr.shadow
      let glow_o = []
      for fi, o in tr.opacity {
        glow_o.push(
          "{\"t\":\{fi},\"s\":[\{jnum(o * sh.opacity * color_alpha(sh.color))}],\"h\":1}",
        )
      }
      let glow_fill = "{\"ty\":\"fl\",\"c\":{\"a\":0,\"k\":[\{jnum(sh.color.r)},\{jnum(sh.color.g)},\{jnum(sh.color.b)},1]},\"o\":{\"a\":0,\"k\":100},\"r\":1,\"nm\":\"GlowFill\"}"
      // The stroke is part of the node's rendered alpha, so the drop shadow
      // must include it (CA and SVG feDropShadow both shadow fill + stroke).
      let glow_stroke = if has_stroke {
        ",{\"ty\":\"st\",\"c\":{\"a\":0,\"k\":[\{jnum(sh.color.r)},\{jnum(sh.color.g)},\{jnum(sh.color.b)},1]},\"o\":{\"a\":0,\"k\":100},\"w\":\{lottie_scalar_prop(tr.stroke_widths)},\"lc\":\{lottie_cap_code(tr.stroke_caps, tr.stroke_widths)},\"lj\":2,\"nm\":\"GlowStroke\"\{lottie_dash_entries(tr.dashes, tr.dash_phases)}}"
      } else {
        ""
      }
      let glow_group = "{\"ty\":\"gr\",\"it\":[\{shape_item}\{glow_stroke},\{glow_fill},\{tr_shape}],\"nm\":\"Glow\"}"
      // lottie-web Gaussian Blur blurriness ≈ 4 * sigma. Raster sigma ≈ CA radius.
      // Measured f200: blur_k 24 → sigma ~6pt; blur_k 42 → sigma ~10.5pt ≈ raster.
      let blur_k = jnum(sh.radius * 3.5)
      let (gdx, gdy) = sh.offset
      let ef = ",\"ef\":[{\"ty\":29,\"nm\":\"Gaussian Blur\",\"np\":5,\"mn\":\"ADBE Gaussian Blur 2\",\"ix\":1,\"en\":1,\"ef\":[{\"ty\":0,\"nm\":\"Blurriness\",\"mn\":\"ADBE Gaussian Blur 2-0001\",\"ix\":1,\"v\":{\"a\":0,\"k\":\{blur_k}}},{\"ty\":7,\"nm\":\"Blur Dimensions\",\"mn\":\"ADBE Gaussian Blur 2-0002\",\"ix\":2,\"v\":{\"a\":0,\"k\":1}},{\"ty\":7,\"nm\":\"Repeat Edge Pixels\",\"mn\":\"ADBE Gaussian Blur 2-0003\",\"ix\":3,\"v\":{\"a\":0,\"k\":0}}]}]"
      layers.push(
        "{\"ddd\":0,\"ind\":\{ind + 1000},\"ty\":4,\"nm\":\"\{json_esc(tr.key)}.__glow\",\"sr\":1,\"ks\":{\"o\":{\"a\":1,\"k\":[\{glow_o.join(",")}]},\"r\":{\"a\":0,\"k\":0},\"p\":{\"a\":0,\"k\":[\{jnum(gdx)},\{jnum(gdy)},0]},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"shapes\":[\{glow_group}],\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0\{mask}\{ef}}",
      )
    }
  }
  // Full-canvas background under content; colour follows canvas_background.
  if backgrounds.iter().any(c => color_alpha(c) > 0.0) {
    let fill_ks = lottie_color_prop(backgrounds)
    let rect = rect_mask_bezier(0.0, 0.0, width, height)
    let shape_item = "{\"ty\":\"sh\",\"ks\":{\"a\":0,\"k\":\{rect}},\"nm\":\"Background\"}"
    let fill_shape = "{\"ty\":\"fl\",\"c\":\{fill_ks},\"o\":{\"a\":0,\"k\":100},\"r\":1,\"nm\":\"Fill\"}"
    let tr_shape = "{\"ty\":\"tr\",\"p\":{\"a\":0,\"k\":[0,0]},\"a\":{\"a\":0,\"k\":[0,0]},\"s\":{\"a\":0,\"k\":[100,100]},\"r\":{\"a\":0,\"k\":0},\"o\":{\"a\":0,\"k\":100},\"sk\":{\"a\":0,\"k\":0},\"sa\":{\"a\":0,\"k\":0},\"nm\":\"Transform\"}"
    let bg_ind = 0
    layers.push(
      "{\"ddd\":0,\"ind\":\{bg_ind},\"ty\":4,\"nm\":\"__background\",\"sr\":1,\"ks\":{\"o\":{\"a\":0,\"k\":100},\"r\":{\"a\":0,\"k\":0},\"p\":{\"a\":0,\"k\":[0,0,0]},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"shapes\":[\{shape_item},\{fill_shape},\{tr_shape}],\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0}",
    )
    notes.push({
      feature: "background",
      handling: Baked,
      layer: "__background",
      detail: "composition background colour keyframed per sample",
    })
  }
  let out = StringBuilder()
  out.write_string("{")
  out.write_string("\"v\":\"5.7.4\",")
  out.write_string("\"fr\":\{jnum(fps)},")
  out.write_string("\"ip\":0,\"op\":\{frames_n},")
  out.write_string("\"w\":\{jnum(width)},\"h\":\{jnum(height)},")
  out.write_string("\"nm\":\"\{json_esc(comp.id)}\",\"ddd\":0,")
  out.write_string("\"assets\":[],")
  if flashes.iter().any(f => f > 0.0) {
    let o_keys = []
    for fi, fl in flashes {
      o_keys.push("{\"t\":\{fi},\"s\":[\{jnum(fl * 100.0)}],\"h\":1}")
    }
    let fc = push_cut_flash_color()
    let rect = rect_mask_bezier(0.0, 0.0, width, height)
    let shape_item = "{\"ty\":\"sh\",\"ks\":{\"a\":0,\"k\":\{rect}},\"nm\":\"Flash\"}"
    let fill_shape = "{\"ty\":\"fl\",\"c\":{\"a\":0,\"k\":[\{jnum(fc.r)},\{jnum(fc.g)},\{jnum(fc.b)},1]},\"o\":{\"a\":0,\"k\":100},\"r\":1,\"nm\":\"Fill\"}"
    let tr_shape = "{\"ty\":\"tr\",\"p\":{\"a\":0,\"k\":[0,0]},\"a\":{\"a\":0,\"k\":[0,0]},\"s\":{\"a\":0,\"k\":[100,100]},\"r\":{\"a\":0,\"k\":0},\"o\":{\"a\":0,\"k\":100},\"sk\":{\"a\":0,\"k\":0},\"sa\":{\"a\":0,\"k\":0},\"nm\":\"Transform\"}"
    let opacity_keys = o_keys.join(",")
    layers.insert(
      0,
      "{\"ddd\":0,\"ind\":98,\"ty\":4,\"nm\":\"__flash\",\"sr\":1,\"ks\":{\"o\":{\"a\":1,\"k\":[\{opacity_keys}]},\"r\":{\"a\":0,\"k\":0},\"p\":{\"a\":0,\"k\":[0,0,0]},\"a\":{\"a\":0,\"k\":[0,0,0]},\"s\":{\"a\":0,\"k\":[100,100,100]}},\"ao\":0,\"shapes\":[\{shape_item},\{fill_shape},\{tr_shape}],\"ip\":0,\"op\":\{frames_n},\"st\":0,\"bm\":0}",
    )
  }
  match lottie_cursor_layer(cursor, frames_n) {
    Some(layer) => layers.insert(0, layer)
    None => ()
  }
  match lottie_caption_layers(captions, frames_n, width, height) {
    Some(layer) => layers.insert(0, layer)
    None => ()
  }
  let font_names : Array[String] = []
  for tr in tracks {
    if tr.kind == "text" {
      font_names.push(tr.font)
    }
  }
  if captions.iter().any(c => c.visible && c.text != "") {
    font_names.push("Helvetica")
  }
  out.write_string(lottie_fonts_json(font_names))
  out.write_string("\"layers\":[\{layers.join(",")}]")
  out.write_string("}\n")
  let ok = !notes.iter().any(n => n.handling is Dropped)
  { target: "lottie", output: out.to_string(), notes, ok, }
}
