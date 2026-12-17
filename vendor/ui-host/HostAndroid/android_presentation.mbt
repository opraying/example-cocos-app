///|
/// Presentation layer for compositor motion backends (`HostMotionAndroid`).
///
/// The session writes terminal *model* values through `host_ops`
/// (`set_frame`, `apply_visuals`); a motion backend then overrides the
/// rendered *presentation* of a node for the duration of an animation and
/// restores the model when it settles:
///
/// - opacity: `View.setAlpha`
/// - position offset + affine transform: the view's render-node
///   translation / scale / rotation (no layout pass)
/// - size: the node's `FrameLayout.LayoutParams`
/// - paint: a `GradientDrawable` background (fill, corner radius, stroke)
/// - hit testing: `View.setEnabled` (off while a node retires)

///|
/// Presentation paint of one node while a paint channel animates.
priv struct AndroidPresentationPaint {
  drawable : @AndroidGraphicsDrawable.GradientDrawable
  mut argb : Int32
  mut radius : Double
  mut border_width : Double
  mut border_argb : Int32
}

///|
fn android_unit_argb(c : (Double, Double, Double, Double)) -> Int32 {
  let byte = fn(v : Double) {
    (clamp_double(v, 0.0, 1.0) * 255.0 + 0.5).to_int()
  }
  let (r, g, b, a) = c
  (byte(a) << 24) | (byte(r) << 16) | (byte(g) << 8) | byte(b)
}

///|
/// Model paint of `node`: fill ARGB, corner radius, border width and border
/// ARGB, as `apply_visuals` / the surface token last left them.
fn AndroidSurface::model_paint(
  self : AndroidSurface,
  node : AndroidNode,
) -> (Int32, Double, Double, Int32) {
  match node.visuals {
    Some(vis) if vis.chrome_mode is Styled => {
      let bg = vis.view.background
      let argb = if bg.a() > 0 {
        android_rgba_to_argb(bg)
      } else {
        surface_argb(node.surface, dark=self.dark_mode)
      }
      let (bw, bc) = match android_border_from_visuals(vis.view.border_sides) {
        Some((w, c)) => (w, android_rgba_to_argb(c))
        None => (0.0, 0)
      }
      (argb, node.corner_radius, bw, bc)
    }
    _ => {
      let (bw, bc) = if node.has_border {
        (1.0, border_argb(dark=self.dark_mode))
      } else {
        (0.0, 0)
      }
      (
        surface_argb(node.surface, dark=self.dark_mode),
        node.corner_radius,
        bw,
        bc,
      )
    }
  }
}

///|
/// Model frame `(x, y, w, h)` of `id` in its parent's coordinates (the last
/// `set_frame`), or `None` for an unknown node.
pub fn AndroidSurface::model_frame_of(
  self : AndroidSurface,
  id : Int32,
) -> (Double, Double, Double, Double)? {
  match self.nodes.get(id) {
    Some(n) => Some((n.frame_x, n.frame_y, n.frame_w, n.frame_h))
    None => None
  }
}

///|
/// Whether the system animator duration scale is off (reduce motion), from
/// the attached device hub or read from the settings.
pub fn AndroidSurface::reduce_motion(self : AndroidSurface) -> Bool {
  match self.device_hub {
    Some(hub) => hub.state().accessibility.reduce_motion
    None => {
      let mut reduce = false
      with_jni_frame(fn() {
        reduce = read_accessibility_state(self.activity).reduce_motion
      })
      reduce
    }
  }
}

///|
/// Run `cb(frame_ms)` on the next display frame (`AChoreographer` vsync,
/// `uptimeMillis` clock), or after 16 ms when vsync is unavailable.
pub fn AndroidSurface::request_frame(
  self : AndroidSurface,
  cb : (Double) -> Unit,
) -> Unit {
  if self.closed {
    return
  }
  let run = fn() {
    if !self.closed {
      with_jni_frame(fn() { cb(@AndroidOs.uptime_millis().to_double()) })
    }
  }
  @JniRuntime.post_vsync_frame(fn(_ns) { run() }) catch {
    _ =>
      with_jni_frame(fn() {
        try {
          let r = @JavaLang.Runnable::implement(fn() { run() })
          ignore(self.root_frame.as_view().post_delayed(r, 16L))
        } catch {
          _ => ()
        }
      })
  }
}

///|
/// Override the rendered opacity of `id` (`None` restores the model opacity
/// from the last `apply_visuals`).
pub fn AndroidSurface::set_presentation_opacity(
  self : AndroidSurface,
  id : Int32,
  opacity : Double?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  with_jni_frame(fn() {
    match opacity {
      Some(v) =>
        node
        .outer_view()
        .set_alpha(Float::from_double(clamp_double(v, 0.0, 1.0)))
      None => AndroidSurface::apply_opacity(node)
    }
  })
}

///|
/// Override the rendered 2D transform of `id` (`(a, b, c, d, e, f)` in
/// node-local points, origin at the top-left; `None` restores the model
/// transform). A pure translation offsets the model transform; otherwise the
/// matrix is decomposed into translation, rotation and scale (Android views
/// have no skew).
pub fn AndroidSurface::set_presentation_transform(
  self : AndroidSurface,
  id : Int32,
  m : (Double, Double, Double, Double, Double, Double)?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  with_jni_frame(fn() {
    let v = node.outer_view()
    let f = fn(x : Double) { Float::from_double(x) }
    match m {
      None => {
        v.set_pivot_x(f(self.density * node.frame_w * 0.5))
        v.set_pivot_y(f(self.density * node.frame_h * 0.5))
        self.apply_node_transform(node)
      }
      Some((1.0, 0.0, 0.0, 1.0, ox, oy)) => {
        v.set_pivot_x(f(self.density * node.frame_w * 0.5))
        v.set_pivot_y(f(self.density * node.frame_h * 0.5))
        self.apply_node_transform(node, ox~, oy~)
      }
      Some((a, b, c, d, e, ty)) => {
        let sx = (a * a + b * b).sqrt()
        let rot = if sx > 0.0 { @math.atan2(b, a) } else { 0.0 }
        let sy = if sx > 0.0 {
          (a * d - b * c) / sx
        } else {
          (c * c + d * d).sqrt()
        }
        v.set_pivot_x(f(0.0))
        v.set_pivot_y(f(0.0))
        v.set_translation_x(f(e * self.density))
        v.set_translation_y(f(ty * self.density))
        v.set_scale_x(f(sx))
        v.set_scale_y(f(sy))
        v.set_rotation(f(rot * 180.0 / @math.PI))
      }
    }
  })
}

///|
/// Override the rendered size of `id` (`None` restores the model size).
pub fn AndroidSurface::set_presentation_size(
  self : AndroidSurface,
  id : Int32,
  size : (Double, Double)?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  if id == 0 {
    return
  }
  let (w, h) = size.unwrap_or((node.frame_w, node.frame_h))
  with_jni_frame(fn() {
    let lp = @AndroidWidget.FrameLayout_LayoutParams::new(
      self.px(w.max(0.0)),
      self.px(h.max(0.0)),
    )
    lp.set_gravity(@AndroidView.Gravity_TOP | @AndroidView.Gravity_LEFT)
    lp.set_margins(self.px(node.frame_x), self.px(node.frame_y), 0, 0)
    node.outer_view().set_layout_params(lp)
  })
}

///|
/// Override the rendered paint of `id`: background / border colour as
/// `(r, g, b, a)` in `0..1`, a uniform corner radius and border width.
/// Channels left `None` keep their current presentation (or model) value.
pub fn AndroidSurface::set_presentation_paint(
  self : AndroidSurface,
  id : Int32,
  background? : (Double, Double, Double, Double),
  corner_radius? : Double,
  border_width? : Double,
  border_color? : (Double, Double, Double, Double),
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  match node.widget {
    AFrame(_)
    | ARowButton(_)
    | AScroll(_, _, _, _, _)
    | AText(_, _)
    | AImage(_, _, _) => ()
    _ => return
  }
  with_jni_frame(fn() {
    let p = match self.presentation_paints.get(id) {
      Some(p) => p
      None => {
        let (argb, radius, bw, bc) = self.model_paint(node)
        let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
        gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
        let p : AndroidPresentationPaint = {
          drawable: gd,
          argb,
          radius,
          border_width: bw,
          border_argb: bc,
        }
        self.presentation_paints[id] = p
        node.outer_view().set_background(gd.as_drawable())
        p
      }
    }
    if background is Some(c) {
      p.argb = android_unit_argb(c)
    }
    if corner_radius is Some(r) {
      let max_r = if node.frame_w > 0.0 && node.frame_h > 0.0 {
        node.frame_w.min(node.frame_h) * 0.5
      } else {
        r
      }
      p.radius = r.max(0.0).min(max_r)
    }
    if border_width is Some(w) {
      p.border_width = w.max(0.0)
    }
    if border_color is Some(c) {
      p.border_argb = android_unit_argb(c)
    }
    p.drawable.set_color(p.argb)
    p.drawable.set_corner_radius(Float::from_double(p.radius * self.density))
    if p.border_width > 0.0 {
      p.drawable.set_stroke(self.px(p.border_width).max(1), p.border_argb)
    } else {
      p.drawable.set_stroke(0, 0)
    }
  })
}

///|
/// Restore the model paint of `id` (background, corner radius, border) as
/// `apply_visuals` / the semantic surface token last left it.
pub fn AndroidSurface::reset_presentation_paint(
  self : AndroidSurface,
  id : Int32,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  if !self.presentation_paints.contains(id) {
    return
  }
  self.presentation_paints.remove(id)
  with_jni_frame(fn() {
    match node.visuals {
      Some(vis) if vis.chrome_mode is Styled =>
        ignore(self.apply_styled_paint(node, vis))
      _ => self.apply_background(node)
    }
  })
}

///|
/// Enable / disable `id` for input (a retiring node stops taking taps).
pub fn AndroidSurface::set_presentation_interactive(
  self : AndroidSurface,
  id : Int32,
  interactive : Bool,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  with_jni_frame(fn() { node.outer_view().set_enabled(interactive) })
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn model_frame_of(
  self,
  id,
) {
  AndroidSurface::model_frame_of(self, id)
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn set_presentation_opacity(
  self,
  id,
  v,
) {
  AndroidSurface::set_presentation_opacity(self, id, v)
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn set_presentation_transform(
  self,
  id,
  m,
) {
  AndroidSurface::set_presentation_transform(self, id, m)
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn set_presentation_size(
  self,
  id,
  s,
) {
  AndroidSurface::set_presentation_size(self, id, s)
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn set_presentation_paint_parts(
  self,
  id,
  bg,
  radius,
  bw,
  bc,
) {
  self.set_presentation_paint(
    id,
    background?=bg,
    corner_radius?=radius,
    border_width?=bw,
    border_color?=bc,
  )
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn reset_presentation_paint(
  self,
  id,
) {
  AndroidSurface::reset_presentation_paint(self, id)
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn set_presentation_interactive(
  self,
  id,
  on,
) {
  AndroidSurface::set_presentation_interactive(self, id, on)
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn request_frame(
  self,
  cb,
) {
  AndroidSurface::request_frame(self, cb)
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn reduce_motion(
  self,
) {
  AndroidSurface::reduce_motion(self)
}

///|
pub impl @HostDriverCore.PresentationHost for AndroidSurface with fn set_motion_ops(
  self,
  ops,
) {
  AndroidSurface::set_motion_ops(self, ops)
}
