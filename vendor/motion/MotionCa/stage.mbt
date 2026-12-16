///|
/// Container time of scene time 0. Non-zero so Core Animation never reads an
/// animation's `beginTime` of 0 as "now".
pub let origin : Double = 1000.0

///|
/// A shape whose fill is a gradient: the gradient layer masked by the
/// outline, and the stroke on its own layer above it.
priv struct Fillet {
  gradient : @QuartzCore.CAGradientLayer
  mask : @QuartzCore.CAShapeLayer
  stroke : @QuartzCore.CAShapeLayer
}

///|
priv enum Handle {
  Plain(@QuartzCore.CALayer)
  Shape(@QuartzCore.CAShapeLayer, Fillet?)
  Words(@QuartzCore.CATextLayer)
  Gpu(@QuartzCore.CALayer, ShaderView)
  Copies(@QuartzCore.CAReplicatorLayer)
  /// A label whose string Core Animation animates: `host` shows its fill
  /// colour through `mask`, whose contents are the line rendered to an
  /// image per string, so string changes are image swaps the render server
  /// does without the main thread (`CATextLayer` redraws there).
  Glyph(@QuartzCore.CALayer, @QuartzCore.CALayer)
}

///|
fn Handle::layer(self : Handle) -> @QuartzCore.CALayer {
  match self {
    Plain(l) => l
    Shape(s, _) => s.as_calayer()
    Words(t) => t.as_calayer()
    Gpu(l, _) => l
    Copies(r) => r.as_calayer()
    Glyph(host, _) => host
  }
}

///|
/// Every layer of the handle (fillet sublayers included).
fn Handle::layers(self : Handle) -> Array[@QuartzCore.CALayer] {
  match self {
    Shape(s, Some(f)) =>
      [
        s.as_calayer(),
        f.gradient.as_calayer(),
        f.mask.as_calayer(),
        f.stroke.as_calayer(),
      ]
    Glyph(host, mask) => [host, mask]
    _ => [self.layer()]
  }
}

///|
/// The scene as a layer tree, one layer per frame node. `container` has
/// flipped geometry (y down) and owns the scene clock. Without `native`
/// replicated copies are separate layers (sampler mode); with it, native
/// replicators are `CAReplicatorLayer`s holding copy 0.
pub struct Stage {
  scene : @MotionCore.Scene
  container : @QuartzCore.CALayer
  priv native : @MotionLower.Native?
  priv handles : Map[String, Handle]
  priv measure : &@MotionCore.Measure
  priv animated : Map[String, Array[@MotionLower.Channel]]
  priv inside : @set.Set[Int32]
  priv running : Map[String, Array[String]]
  priv pose : Map[String, (Double, Double, Double)]
  priv scale : Double
  priv glyphs : Map[String, Glyphs]
  priv boxes : Map[String, (Double, Double)]
  priv styles : Map[String, @MotionCore.TextStyle]
  priv delays : Map[Int32, (Double, Double)]
  priv history : Map[
    String,
    Array[(Double, Array[(@QuartzCore.CALayer, String)])],
  ]
  priv serial : Ref[Int32]
}

///|
fn set_font(
  text : @QuartzCore.CATextLayer,
  style : @MotionCore.TextStyle,
) -> Unit {
  let font = make_font(style)
  @Objc2Runtime.msg_send_void_id(
    text.as_object(),
    @Objc2Runtime.sel_register(b"setFont:"),
    font.as_object(),
  )
  text.set_font_size(style.size)
}

///|
fn set_alignment(
  text : @QuartzCore.CATextLayer,
  align : @MotionCore.Align,
) -> Unit {
  let mode = match align {
    Left => @QuartzCore.k_ca_alignment_left()
    Center => @QuartzCore.k_ca_alignment_center()
    Right => @QuartzCore.k_ca_alignment_right()
  }
  if mode is Some(m) {
    text.set_alignment_mode(m)
  }
}

///|
fn image_layer(name : String) -> @QuartzCore.CALayer {
  let layer = @QuartzCore.CALayer::new()
  let path = if name.has_suffix(".png") { name } else { "assets/\{name}.png" }
  match
    @AppKit.NSImage::new_with_contents_of_url(
      @Foundation.NSURL::file_url_with_path(path),
    ) {
    Some(image) => layer.set_contents(Some(image.as_nsobject()))
    None => ()
  }
  layer
}

///|
fn shape_layer(
  cap : @MotionCore.Cap,
  join : @MotionCore.Join,
) -> @QuartzCore.CAShapeLayer {
  let shape = @QuartzCore.CAShapeLayer::new()
  let cap = match cap {
    Butt => @QuartzCore.k_ca_line_cap_butt()
    Round => @QuartzCore.k_ca_line_cap_round()
    Square => @QuartzCore.k_ca_line_cap_square()
  }
  let join = match join {
    Miter => @QuartzCore.k_ca_line_join_miter()
    Round => @QuartzCore.k_ca_line_join_round()
    Bevel => @QuartzCore.k_ca_line_join_bevel()
  }
  if cap is Some(c) {
    shape.set_line_cap(c)
  }
  if join is Some(j) {
    shape.set_line_join(j)
  }
  shape
}

///|
fn corner(layer : @QuartzCore.CALayer) -> Unit {
  layer.set_anchor_point(@CoreFoundation.CGPoint::new(0.0, 0.0))
  layer.set_position(@CoreFoundation.CGPoint::new(0.0, 0.0))
}

///|
/// A Core Animation transform from an affine matrix.
fn transform_of(m : @MotionCore.Matrix) -> @QuartzCore.CATransform3D {
  {
    ..@QuartzCore.CATransform3D::identity(),
    m11: m.a,
    m12: m.b,
    m21: m.c,
    m22: m.d,
    m41: m.e,
    m42: m.f,
  }
}

///|
/// The instance transform of a replicator: one step, about its anchor
/// (Core Animation pivots `instanceTransform` there, as the core does).
fn replicator_step(r : @MotionCore.Replicator) -> @MotionCore.Matrix {
  @MotionCore.Matrix::translate(r.offset.0, r.offset.1).multiply(
    @MotionCore.Matrix::rotate_scale(r.rotation, r.scale.0, r.scale.1),
  )
}

///|
fn make_handle(
  n : @MotionCore.NodeFrame,
  scale : Double,
  offscreen : Bool,
  gradient : Bool,
  native_copies : Bool,
  glyph : Bool,
) -> Handle {
  let handle = match n.kind {
    Rect | Ellipse | Path => {
      let shape = shape_layer(n.cap, n.join)
      if gradient {
        let g = @QuartzCore.CAGradientLayer::new()
        let m = @QuartzCore.CAShapeLayer::new()
        let k = shape_layer(n.cap, n.join)
        g.as_calayer().set_mask(Some(m.as_calayer()))
        corner(g.as_calayer())
        corner(k.as_calayer())
        k.set_fill_color(None)
        shape.set_fill_color(None)
        shape.as_calayer().add_sublayer(g.as_calayer())
        shape.as_calayer().add_sublayer(k.as_calayer())
        for l in [g.as_calayer(), m.as_calayer(), k.as_calayer()] {
          l.set_contents_scale(scale)
        }
        Shape(shape, Some({ gradient: g, mask: m, stroke: k, }))
      } else {
        Shape(shape, None)
      }
    }
    Text(_) if glyph => {
      let host = @QuartzCore.CALayer::new()
      let mask = @QuartzCore.CALayer::new()
      corner(mask)
      mask.set_contents_scale(scale)
      host.set_mask(Some(mask))
      Glyph(host, mask)
    }
    Text(style) => {
      let text = @QuartzCore.CATextLayer::new()
      set_font(text, style)
      text.set_wrapped(false)
      set_alignment(text, style.align)
      Words(text)
    }
    Image(name) => Plain(image_layer(name))
    Replicator(r) if native_copies => {
      let rep = @QuartzCore.CAReplicatorLayer::new()
      rep.set_instance_count(r.count.to_int64())
      rep.set_instance_transform(transform_of(replicator_step(r)))
      rep.set_instance_delay(r.delay)
      let c = r.color
      cg_color(c.r, c.g, c.b, c.a).with_raw(x => rep.set_instance_color(Some(x)))
      let (dr, dg, db, da) = r.color_step
      rep.set_instance_red_offset(dr)
      rep.set_instance_green_offset(dg)
      rep.set_instance_blue_offset(db)
      rep.set_instance_alpha_offset(da)
      Copies(rep)
    }
    Group | Replicator(_) => Plain(@QuartzCore.CALayer::new())
    Shader(shader) => {
      let host = @QuartzCore.CALayer::new()
      Gpu(host, ShaderView::new(shader, host, scale, offscreen))
    }
  }
  let layer = handle.layer()
  layer.set_allows_group_opacity(false)
  layer.set_contents_scale(scale)
  layer.set_masks_to_bounds(n.clip)
  handle
}

///|
/// Builds the layer tree and shows the scene's first frame. With `native`,
/// call `start` to hand the lowered channels to Core Animation. Text is
/// placed in its box using `measure` (CoreText by default). Shader nodes
/// present through `CAMetalLayer` sublayers, or with `offscreen` render into
/// their layer's contents (for `renderInContext` snapshots).
pub fn Stage::new(
  scene : @MotionCore.Scene,
  scale~ : Double = 2.0,
  offscreen~ : Bool = false,
  measure? : &@MotionCore.Measure,
  native? : @MotionLower.Native,
) -> Stage {
  let measure : &@MotionCore.Measure = match measure {
    Some(m) => m
    None => CoreTextMeasure::new()
  }
  let container = @QuartzCore.CALayer::new()
  container.set_geometry_flipped(true)
  container.set_anchor_point(@CoreFoundation.CGPoint::new(0.0, 0.0))
  container.set_bounds(
    @CoreFoundation.CGRect::new(0.0, 0.0, scene.size.0, scene.size.1),
  )
  let bg = scene.background
  cg_color(bg.r, bg.g, bg.b, bg.a).with_raw(c => {
    container.set_background_color(Some(c))
  })
  let (gradients, replicators) = match native {
    Some(n) => (n.gradients, n.replicators)
    None => (@MotionLower.gradient_nodes(scene), [])
  }
  let inside = @set.Set([])
  // Per node inside a native replicator: its instance delay, and how far
  // the last copy lags behind copy 0.
  let delays : Map[Int32, (Double, Double)] = Map([])
  fn mark(id : Int32, delay : (Double, Double)) {
    inside.add(id)
    delays[id] = delay
    for c in scene.nodes[id].children {
      mark(c, delay)
    }
  }

  for r in replicators {
    if scene.nodes[r].kind is Replicator(rep) {
      for c in scene.nodes[r].children {
        mark(c, (rep.delay, (rep.count - 1).to_double() * rep.delay))
      }
    }
  }
  let glyph = (id : Int32) => {
    native is Some(n) &&
    scene.nodes[id].mask is None &&
    scene.nodes[id].kind is Text(_) &&
    n.owns(id, Words)
  }
  let first = @MotionCore.Player::new(scene).frame(0.0)
  let handles = Map([])
  @QuartzCore.CATransaction::begin()
  @QuartzCore.CATransaction::set_disable_actions(true)
  for n in first.nodes {
    if inside.contains(n.node) && n.instance != 0 {
      continue
    }
    let handle = make_handle(
      n,
      scale,
      offscreen,
      gradients.contains(n.node),
      replicators.contains(n.node),
      glyph(n.node),
    )
    handles[n.key] = handle
    match (n.mask_of, n.parent) {
      (Some(m), _) =>
        handles[first.nodes[m].key].layer().set_mask(Some(handle.layer()))
      (None, Some(p)) =>
        handles[first.nodes[p].key].layer().add_sublayer(handle.layer())
      (None, None) => container.add_sublayer(handle.layer())
    }
  }
  let stage = {
    scene,
    container,
    native,
    measure,
    handles,
    animated: Map([]),
    inside,
    running: Map([]),
    pose: Map([]),
    scale,
    glyphs: Map([]),
    boxes: Map([]),
    styles: Map([]),
    delays,
    history: Map([]),
    serial: Ref(0),
  }
  for key, handle in handles {
    if handle is Glyph(_, _) {
      for n in first.nodes {
        if n.key == key && n.kind is Text(style) {
          stage.styles[key] = style
        }
      }
    }
  }
  stage.show(first)
  @QuartzCore.CATransaction::commit()
  stage
}

///|
/// Layer key of a node: its name, or copy 0 inside a native replicator.
fn Stage::key_of(self : Stage, id : Int32) -> String {
  let name = self.scene.nodes[id].name
  if self.inside.contains(id) {
    name + "#0"
  } else {
    name
  }
}

///|
/// A frame node as its layer shows it: copy 0 of a native replicator is a
/// plain child (the replicator places and tints the copies).
fn Stage::layer_frame(
  self : Stage,
  n : @MotionCore.NodeFrame,
) -> @MotionCore.NodeFrame {
  if self.inside.contains(n.node) {
    { ..n, tint: @MotionCore.white, replicated: false, }
  } else {
    n
  }
}

///|
fn Stage::is_animated(
  self : Stage,
  key : String,
  channel : @MotionLower.Channel,
) -> Bool {
  match self.animated.get(key) {
    Some(list) => list.contains(channel)
    None => false
  }
}

///|
fn Stage::own(
  self : Stage,
  key : String,
  channel : @MotionLower.Channel,
) -> Unit {
  match self.animated.get(key) {
    Some(list) => if !list.contains(channel) { list.push(channel) }
    None => self.animated[key] = [channel]
  }
}

///|
/// Axial or radial (not animatable).
fn set_kind(g : @QuartzCore.CAGradientLayer, paint : @MotionCore.Paint) -> Unit {
  let kind = match paint {
    Radial(..) => @QuartzCore.k_ca_gradient_layer_radial()
    _ => @QuartzCore.k_ca_gradient_layer_axial()
  }
  if kind is Some(t) {
    g.set_type(t)
  }
}

///|
/// Sets a gradient layer to a paint (solid colours as a one-colour
/// gradient).
fn set_paint(
  g : @QuartzCore.CAGradientLayer,
  paint : @MotionCore.Paint,
  tint : @MotionCore.Color,
) -> Unit {
  let paint = match @MotionLower.sample_of(Gradient, Paint(paint)) {
    Paint(p) => p
    _ => paint
  }
  let (colors, stops, start, end) = gradient_parts(paint, tint)
  set_kind(g, paint)
  g.set_colors(Some(colors))
  g.set_locations(Some(stops))
  g.set_start_point(start)
  g.set_end_point(end)
}

///|
/// Sets one channel's model value. `tint` multiplies gradient colours
/// (other samples arrive tinted).
fn Stage::set(
  self : Stage,
  key : String,
  handle : Handle,
  channel : @MotionLower.Channel,
  sample : @MotionLower.Sample,
  tint : @MotionCore.Color,
) -> Unit {
  let layer = handle.layer()
  let (shape, fillet) = match handle {
    Shape(s, f) => (Some(s), f)
    _ => (None, None)
  }
  let stroked = match fillet {
    Some(f) => Some(f.stroke)
    None => shape
  }
  let with_pose = (f : ((Double, Double, Double)) -> (Double, Double, Double)) => {
    let now = self.pose.get(key).unwrap_or((0.0, 1.0, 1.0))
    let (r, sx, sy) = f(now)
    self.pose[key] = (r, sx, sy)
    let (cos, sin) = (@math.cos(r), @math.sin(r))
    layer.set_transform({
      ..@QuartzCore.CATransform3D::identity(),
      m11: cos * sx,
      m12: sin * sx,
      m21: -sin * sy,
      m22: cos * sy,
    })
  }
  match (channel, sample) {
    (Position, Point(x, y)) =>
      layer.set_position(@CoreFoundation.CGPoint::new(x, y))
    (Anchor, Point(x, y)) =>
      layer.set_anchor_point(@CoreFoundation.CGPoint::new(x, y))
    (Rotation, Scalar(r)) => with_pose(p => (r, p.1, p.2))
    (ScaleX, Scalar(s)) => with_pose(p => (p.0, s, p.2))
    (ScaleY, Scalar(s)) => with_pose(p => (p.0, p.1, s))
    (Opacity, Scalar(o)) => layer.set_opacity(o)
    (Hidden, Flag(h)) => layer.set_hidden(h)
    (Bounds, Point(w, h)) => {
      let rect = @CoreFoundation.CGRect::new(0.0, 0.0, w, h)
      layer.set_bounds(rect)
      if fillet is Some(f) {
        f.gradient.as_calayer().set_bounds(rect)
      }
    }
    (ShadowColor, Rgba(r, g, b, a)) =>
      cg_color(r, g, b, a).with_raw(c => layer.set_shadow_color(Some(c)))
    (ShadowOpacity, Scalar(x)) => layer.set_shadow_opacity(x)
    (ShadowRadius, Scalar(x)) => layer.set_shadow_radius(x)
    (ShadowOffset, Point(x, y)) =>
      layer.set_shadow_offset(@CoreFoundation.CGSize::new(x, y))
    (Outline, Shape(g)) =>
      outline_path(g).with_raw(p => {
        match fillet {
          Some(f) => {
            f.mask.set_path(Some(p.as_cgpath()))
            f.stroke.set_path(Some(p.as_cgpath()))
          }
          None => if shape is Some(s) { s.set_path(Some(p.as_cgpath())) }
        }
      })
    (Fill, Rgba(r, g, b, a)) =>
      match handle {
        Shape(s, None) =>
          cg_color(r, g, b, a).with_raw(c => s.set_fill_color(Some(c)))
        Words(text) =>
          cg_color(r, g, b, a).with_raw(c => text.set_foreground_color(Some(c)))
        Glyph(host, _) =>
          cg_color(r, g, b, a).with_raw(c => host.set_background_color(Some(c)))
        _ => ()
      }
    (Gradient, Paint(p)) =>
      if fillet is Some(f) {
        set_paint(f.gradient, p, tint)
      }
    (LineWidth, Scalar(w)) => if stroked is Some(s) { s.set_line_width(w) }
    (Stroke, Rgba(r, g, b, a)) =>
      if stroked is Some(s) {
        cg_color(r, g, b, a).with_raw(c => s.set_stroke_color(Some(c)))
      }
    (StrokeStart, Scalar(x)) => if stroked is Some(s) { s.set_stroke_start(x) }
    (StrokeEnd, Scalar(x)) => if stroked is Some(s) { s.set_stroke_end(x) }
    (Dashes, List(xs)) =>
      if stroked is Some(s) {
        s.set_line_dash_pattern(
          if xs.is_empty() {
            None
          } else {
            Some(numbers(xs))
          },
        )
      }
    (DashPhase, Scalar(x)) => if stroked is Some(s) { s.set_line_dash_phase(x) }
    (Words, Text(s)) =>
      match handle {
        Words(text) => text.set_string(Some(ns(s).as_nsobject()))
        Glyph(_, mask) => mask.set_contents(Some(self.glyph_image(key, s)))
        _ => ()
      }
    _ => ()
  }
}

///|
/// Sets every layer's model values to `frame`, except channels animated
/// natively. Call inside a transaction with actions disabled.
pub fn Stage::show(self : Stage, frame : @MotionCore.Frame) -> Unit {
  for raw in frame.nodes {
    guard self.handles.get(raw.key) is Some(handle) else { continue }
    let n = self.layer_frame(raw)
    let layer = handle.layer()
    let skip = (c : @MotionLower.Channel) => {
      // Never skip Words: discrete CA string windows use hold:false and
      // mid-scrub otherwise presents the model (often initial "0%").
      if c is Words {
        false
      } else {
        self.is_animated(n.key, c) || (n.replicated && c is (Position | Anchor))
      }
    }
    if handle is Glyph(_, mask) {
      self.boxes[n.key] = n.size
      mask.set_bounds(@CoreFoundation.CGRect::new(0.0, 0.0, n.size.0, n.size.1))
    }
    let mut width = 0.0
    for entry in @MotionLower.expected(n) {
      let (channel, sample) = entry
      if channel is LineWidth && sample is Scalar(w) {
        width = w
      }
      if skip(channel) {
        continue
      }
      match (channel, sample) {
        (Stroke, Rgba(_, _, _, _)) if width <= 0.0 && !skip(LineWidth) => {
          // Core Graphics strokes a zero width as a hairline; draw nothing.
          let stroked = match handle {
            Shape(_, Some(f)) => Some(f.stroke)
            Shape(s, None) => Some(s)
            _ => None
          }
          if stroked is Some(s) {
            s.set_stroke_color(None)
          }
        }
        _ => self.set(n.key, handle, channel, sample, n.tint)
      }
    }
    if handle is Gpu(_, view) {
      view.draw(n)
    }
    if handle is Words(text) && n.kind is Text(style) {
      // The line is placed from its measured size: left-aligned and shifted
      // by the bounds origin, unless native content animation changes the
      // string behind our back (then CoreText aligns horizontally).
      let (x, y) = @MotionCore.text_origin(
        self.measure,
        n.content,
        style,
        n.size,
      )
      let own = !skip(Words)
      set_alignment(text, if own { Left } else { style.align })
      layer.set_bounds(
        @CoreFoundation.CGRect::new(
          if own {
            -x
          } else {
            0.0
          },
          -y,
          n.size.0,
          n.size.1,
        ),
      )
    }
    if n.clip && n.kind is Rect {
      layer.set_corner_radius(
        @MotionCore.clamp_radius(n.size.0, n.size.1, n.radius),
      )
    }
    if n.replicated {
      // A copy's placement includes the replicator's instance transform:
      // put the whole local matrix in the layer transform.
      layer.set_anchor_point(@CoreFoundation.CGPoint::new(0.0, 0.0))
      layer.set_position(@CoreFoundation.CGPoint::new(0.0, 0.0))
      layer.set_transform(transform_of(n.matrix))
    } else if !(skip(Rotation) || skip(ScaleX) || skip(ScaleY)) {
      self.set(
        n.key,
        handle,
        Rotation,
        Scalar(n.rotation * @math.PI / 180.0),
        n.tint,
      )
      self.set(n.key, handle, ScaleX, Scalar(n.scale.0), n.tint)
      self.set(n.key, handle, ScaleY, Scalar(n.scale.1), n.tint)
    }
  }
}

///|
/// Runs the scene clock from scene time `from` at real speed.
/// Anchors the container to the current media time so plan/live animations
/// (whose `beginTime` is `origin + sceneTime`) keep phase across remount —
/// Host's equivalent of Loom `since` for the scene clock.
pub fn Stage::play(self : Stage, from~ : Double = 0.0) -> Unit {
  let now = @QuartzCore.ca_current_media_time()
  let parent = match self.container.superlayer() {
    Some(p) => p.convert_time_from_layer(now)
    None => now
  }
  let timing = self.container.as_camediatiming()
  timing.set_speed(1.0)
  timing.set_begin_time(parent)
  timing.set_time_offset(origin + from)
}

///|
/// Freezes the scene clock at scene time `t`.
pub fn Stage::seek(self : Stage, t : Double) -> Unit {
  let timing = self.container.as_camediatiming()
  timing.set_speed(0.0)
  timing.set_begin_time(0.0)
  timing.set_time_offset(origin + t)
}

///|
/// Releases offscreen shader images replaced on a previous frame. Call
/// before opening this frame's `CATransaction`, not inside its commit.
pub fn Stage::drop_retired_contents(self : Stage) -> Unit {
  for _, handle in self.handles {
    if handle is Gpu(_, view) {
      view.retired_contents.clear()
    }
  }
}
