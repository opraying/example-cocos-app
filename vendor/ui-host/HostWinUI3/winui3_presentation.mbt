///|
/// Presentation layer for compositor motion backends (`HostMotionWinUI3`).
///
/// The session writes terminal *model* values through `host_ops`
/// (`set_frame`, `apply_visuals`); a motion backend then overrides the
/// rendered *presentation* of a node for the duration of an animation and
/// restores the model when it settles:
///
/// - opacity: `UIElement.Opacity`
/// - position offset + affine transform: the composition-backed
///   `UIElement.TransformMatrix` facade (no layout pass)
/// - size: `FrameworkElement.Width` / `Height`
/// - paint: `Border.Background` / `CornerRadius` / `BorderBrush` /
///   `BorderThickness` (or the `Control` equivalents)
/// - hit testing: `UIElement.IsHitTestVisible` (off while a node retires)

///|
/// `IUIElement::put_TransformMatrix` (slot 102) with the 2D affine
/// `x' = a x + c y + e`, `y' = b x + d y + f` as a row-vector `Matrix4x4`.
extern "C" fn c_set_transform_matrix(
  el_raw : UInt64,
  a : Double,
  b : Double,
  c : Double,
  d : Double,
  e : Double,
  f : Double,
) -> Int32 = "uin_winui3_set_transform_matrix"

///|
/// Model frame `(x, y, w, h)` of `id` in its parent's coordinates (the last
/// `set_frame`), or `None` for an unknown node.
pub fn WinUI3Surface::model_frame_of(
  self : WinUI3Surface,
  id : Int32,
) -> (Double, Double, Double, Double)? {
  match self.nodes.get(id) {
    Some(n) => Some((n.frame_x, n.frame_y, n.frame_w, n.frame_h))
    None => None
  }
}

///|
/// Whether the OS "Animation effects" setting is off (reduce motion), as
/// last read at creation or from a `WM_SETTINGCHANGE` broadcast.
pub fn WinUI3Surface::reduce_motion(self : WinUI3Surface) -> Bool {
  self.reduce_motion
}

///|
/// Override the rendered opacity of `id` (`None` restores the model opacity
/// from the last `apply_visuals`).
pub fn WinUI3Surface::set_presentation_opacity(
  self : WinUI3Surface,
  id : Int32,
  opacity : Double?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  let v = opacity.unwrap_or(node.visual_opacity).max(0.0).min(1.0)
  node.outer.set_opacity(v) catch {
    _ => ()
  }
}

///|
/// Override the rendered 2D transform of `id` (`(a, b, c, d, e, f)` in
/// node-local DIPs, origin at the top-left; `None` restores identity).
pub fn WinUI3Surface::set_presentation_transform(
  self : WinUI3Surface,
  id : Int32,
  m : (Double, Double, Double, Double, Double, Double)?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  let (a, b, c, d, e, f) = m.unwrap_or((1.0, 0.0, 0.0, 1.0, 0.0, 0.0))
  ignore(c_set_transform_matrix(node.outer.as_com().raw(), a, b, c, d, e, f))
}

///|
/// Override the rendered size of `id` (`None` restores the model size).
pub fn WinUI3Surface::set_presentation_size(
  self : WinUI3Surface,
  id : Int32,
  size : (Double, Double)?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  let (w, h) = size.unwrap_or((node.frame_w, node.frame_h))
  node.outer_fe.set_width(w.max(0.0)) catch {
    _ => ()
  }
  node.outer_fe.set_height(h.max(0.0)) catch {
    _ => ()
  }
}

///|
fn winui3_unit_byte(v : Double) -> Byte {
  let x = (v.max(0.0).min(1.0) * 255.0 + 0.5).to_int()
  x.max(0).min(255).to_byte()
}

///|
/// Override the rendered paint of `id`: background / border colour as
/// `(r, g, b, a)` in `0..1`, a uniform corner radius and border width.
/// Channels left `None` are untouched.
pub fn WinUI3Surface::set_presentation_paint(
  self : WinUI3Surface,
  id : Int32,
  background? : (Double, Double, Double, Double),
  corner_radius? : Double,
  border_width? : Double,
  border_color? : (Double, Double, Double, Double),
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  let brush = fn(c : (Double, Double, Double, Double)) {
    let (r, g, b, a) = c
    self.make_brush(
      winui3_unit_byte(a),
      winui3_unit_byte(r),
      winui3_unit_byte(g),
      winui3_unit_byte(b),
    )
  }
  let radius = match corner_radius {
    Some(r) => {
      let max_r = if node.frame_w > 0.0 && node.frame_h > 0.0 {
        node.frame_w.min(node.frame_h) * 0.5
      } else {
        r
      }
      Some(r.max(0.0).min(max_r))
    }
    None => None
  }
  let bw = border_width.map(fn(w) { w.max(0.0) })
  match node.widget {
    WContainer(bd, _)
    | WScroll(bd, _, _, _)
    | WLabel(_, bd)
    | WSegmented(bd, _, _)
    | WEmpty(bd)
    | WImage(bd, _, _) => {
      if background is Some(c) && brush(c) is Some(br) {
        bd.set_background(br) catch {
          _ => ()
        }
      }
      if radius is Some(cr) {
        bd.set_corner_radius({
          top_left: cr,
          top_right: cr,
          bottom_right: cr,
          bottom_left: cr,
        }) catch {
          _ => ()
        }
      }
      if border_color is Some(c) && brush(c) is Some(br) {
        bd.set_border_brush(br) catch {
          _ => ()
        }
      }
      if bw is Some(t) {
        bd.set_border_thickness({ left: t, top: t, right: t, bottom: t, }) catch {
          _ => ()
        }
      }
    }
    WButton(ctrl, _) | WMenuButton(ctrl, _, _) => {
      if background is Some(c) && brush(c) is Some(br) {
        ctrl.set_background(br) catch {
          _ => ()
        }
      }
      if radius is Some(cr) {
        ctrl.set_corner_radius({
          top_left: cr,
          top_right: cr,
          bottom_right: cr,
          bottom_left: cr,
        }) catch {
          _ => ()
        }
      }
      if border_color is Some(c) && brush(c) is Some(br) {
        ctrl.set_border_brush(br) catch {
          _ => ()
        }
      }
      if bw is Some(t) {
        ctrl.set_border_thickness({ left: t, top: t, right: t, bottom: t, }) catch {
          _ => ()
        }
      }
    }
    _ => ()
  }
}

///|
/// Restore the model paint of `id` (background, corner radius, border) as
/// `apply_visuals` / the semantic surface token last left it.
pub fn WinUI3Surface::reset_presentation_paint(
  self : WinUI3Surface,
  id : Int32,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  match node.widget {
    WContainer(_, _)
    | WScroll(_, _, _, _)
    | WLabel(_, _)
    | WSegmented(_, _, _)
    | WEmpty(_)
    | WImage(_, _, _) => self.apply_semantic_surface(node)
    WButton(ctrl, _) | WMenuButton(ctrl, _, _) =>
      self.apply_control_paint(node, ctrl)
    _ => ()
  }
}

///|
/// Enable / disable hit testing on `id` (a retiring node stops taking input).
pub fn WinUI3Surface::set_presentation_interactive(
  self : WinUI3Surface,
  id : Int32,
  interactive : Bool,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  node.pres_interactive = if interactive { None } else { Some(false) }
  node.outer.set_is_hit_test_visible(interactive && !node.pointer_events_none) catch {
    _ => ()
  }
}

///|
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn model_frame_of(
  self,
  id,
) {
  WinUI3Surface::model_frame_of(self, id)
}

///|
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn set_presentation_opacity(
  self,
  id,
  v,
) {
  WinUI3Surface::set_presentation_opacity(self, id, v)
}

///|
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn set_presentation_transform(
  self,
  id,
  m,
) {
  WinUI3Surface::set_presentation_transform(self, id, m)
}

///|
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn set_presentation_size(
  self,
  id,
  s,
) {
  WinUI3Surface::set_presentation_size(self, id, s)
}

///|
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn set_presentation_paint_parts(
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
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn reset_presentation_paint(
  self,
  id,
) {
  WinUI3Surface::reset_presentation_paint(self, id)
}

///|
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn set_presentation_interactive(
  self,
  id,
  on,
) {
  WinUI3Surface::set_presentation_interactive(self, id, on)
}

///|
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn request_frame(
  self,
  cb,
) {
  WinUI3Surface::request_frame(self, cb)
}

///|
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn reduce_motion(
  self,
) {
  WinUI3Surface::reduce_motion(self)
}

///|
pub impl @HostDriverCore.PresentationHost for WinUI3Surface with fn set_motion_ops(
  self,
  ops,
) {
  WinUI3Surface::set_motion_ops(self, ops)
}
