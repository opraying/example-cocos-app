///|
/// Presentation layer for motion hosts (`@HostMotionGtk.GtkMotion`):
/// sampled opacity / affine / size / paint values are drawn over a node's
/// model values (`GtkWidget` opacity, `GtkFixed` child transform, size
/// request, a per-node CSS provider) and `None` restores the model. Same
/// surface API as `HostWinUI3`'s presentation methods, plus the GTK frame
/// clock (`request_frame`).

///|
/// `v` with at most 4 decimals, never in exponent form (GSK / CSS parsers).
fn gtk_pres_num(v : Double) -> String {
  let r = (v * 10000.0).round() / 10000.0
  if r.abs() < 0.0001 {
    "0"
  } else {
    r.to_string()
  }
}

///|
/// GSK transform for a child at `(x, y)` in its `GtkFixed` drawn with the
/// node-local affine `(a, b, c, d, e, f)`.
fn gtk_presentation_transform(
  x : Double,
  y : Double,
  m : (Double, Double, Double, Double, Double, Double),
) -> @Gsk.Transform? {
  let (a, b, c, d, e, f) = m
  @Gsk.Transform::parse(
    "translate(\{gtk_pres_num(x)}, \{gtk_pres_num(y)}) matrix(\{gtk_pres_num(a)}, \{gtk_pres_num(b)}, \{gtk_pres_num(c)}, \{gtk_pres_num(d)}, \{gtk_pres_num(e)}, \{gtk_pres_num(f)})",
  )
}

///|
/// Model frame `(x, y, w, h)` of node `id` in its parent.
pub fn GtkSurface::model_frame_of(
  self : GtkSurface,
  id : Int32,
) -> (Double, Double, Double, Double)? {
  match self.nodes.get(id) {
    Some(n) => Some((n.frame_x, n.frame_y, n.frame_w, n.frame_h))
    None => None
  }
}

///|
/// Presentation opacity of node `id`; `None` restores the model opacity.
pub fn GtkSurface::set_presentation_opacity(
  self : GtkSurface,
  id : Int32,
  value : Double?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  node.pres_opacity = value
  let op = match value {
    Some(v) => v.max(0.0).min(1.0)
    None => node.model_opacity
  }
  node.outer_widget().set_opacity(op)
}

///|
/// Presentation affine `(a, b, c, d, e, f)` of node `id` (node-local,
/// top-left origin); `None` = identity.
pub fn GtkSurface::set_presentation_transform(
  self : GtkSurface,
  id : Int32,
  m : (Double, Double, Double, Double, Double, Double)?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  node.pres_affine = m
  self.apply_node_frame(node)
}

///|
/// Presentation size of node `id`; `None` restores the model size.
pub fn GtkSurface::set_presentation_size(
  self : GtkSurface,
  id : Int32,
  size : (Double, Double)?,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  node.pres_size = size
  self.apply_node_frame(node)
}

///|
fn gtk_pres_rgba(c : (Double, Double, Double, Double)) -> String {
  let (r, g, b, a) = c
  let ch = fn(v : Double) { (v.max(0.0).min(1.0) * 255.0).round().to_int() }
  "rgba(\{ch(r)}, \{ch(g)}, \{ch(b)}, \{gtk_pres_num(a.max(0.0).min(1.0))})"
}

///|
/// Presentation paint of node `id` (rgba `0..1`, DIPs): a CSS rule on a
/// per-node class above the model's visual rule.
pub fn GtkSurface::set_presentation_paint(
  self : GtkSurface,
  id : Int32,
  background? : (Double, Double, Double, Double),
  corner_radius? : Double,
  border_width? : Double,
  border_color? : (Double, Double, Double, Double),
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  let decls = StringBuilder()
  match background {
    Some(c) => {
      decls.write_string("background-color: \{gtk_pres_rgba(c)}; ")
      decls.write_string("background-image: none; ")
    }
    None => ()
  }
  match corner_radius {
    Some(r) =>
      decls.write_string("border-radius: \{gtk_pres_num(r.max(0.0))}px; ")
    None => ()
  }
  match border_width {
    Some(w) =>
      decls.write_string(
        "border-width: \{gtk_pres_num(w.max(0.0))}px; border-style: solid; ",
      )
    None => ()
  }
  match border_color {
    Some(c) => decls.write_string("border-color: \{gtk_pres_rgba(c)}; ")
    None => ()
  }
  let body = decls.to_string()
  if body.is_empty() {
    return
  }
  let w = node.outer_widget()
  let cls = "uin-p-\{id}"
  w.add_css_class(cls)
  let prov = match node.pres_css_provider {
    Some(p) => p
    None => {
      let fresh = @Gtk.CssProvider::new()
      @Gtk.StyleContext::add_provider_for_display(
        w.display(),
        fresh,
        @Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION.reinterpret_as_uint() + 2U,
      )
      node.pres_css_provider = Some(fresh)
      fresh
    }
  }
  prov.load_from_string(".\{cls} { \{body}}")
}

///|
/// Drop node `id`'s presentation paint (the model paint shows again).
pub fn GtkSurface::reset_presentation_paint(
  self : GtkSurface,
  id : Int32,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  match node.pres_css_provider {
    Some(prov) => {
      let w = node.outer_widget()
      w.remove_css_class("uin-p-\{id}")
      @Gtk.StyleContext::remove_provider_for_display(w.display(), prov)
      node.pres_css_provider = None
    }
    None => ()
  }
}

///|
/// Whether node `id` takes pointer input (retiring nodes do not).
pub fn GtkSurface::set_presentation_interactive(
  self : GtkSurface,
  id : Int32,
  on : Bool,
) -> Unit {
  match self.nodes.get(id) {
    Some(node) => {
      node.pres_interactive = if on { None } else { Some(false) }
      node.outer_widget().set_can_target(on && !node.pointer_events_none)
    }
    None => ()
  }
}

///|
/// Run `cb(frame_time_ms)` once on the next GTK frame clock tick (the
/// clock only runs while something asks for frames).
pub fn GtkSurface::request_frame(
  self : GtkSurface,
  cb : (Double) -> Unit,
) -> Unit {
  if self.closed {
    return
  }
  ignore(
    self.root_box.add_tick_callback(fn(_w, clock) {
      if !self.closed {
        cb(clock.frame_time().to_double() / 1000.0)
      }
      false
    }),
  )
}

///|
/// Reduce motion: `GTK_REDUCE_MOTION=1` in the environment (GTK 4 has no
/// portable reduced-motion setting; `gtk-enable-animations` only governs
/// GTK's own widget animations).
pub fn GtkSurface::reduce_motion(_self : GtkSurface) -> Bool {
  match @env.get_env_var("GTK_REDUCE_MOTION") {
    Some(v) => v == "1" || v == "true"
    None => false
  }
}

///|
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn model_frame_of(
  self,
  id,
) {
  GtkSurface::model_frame_of(self, id)
}

///|
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn set_presentation_opacity(
  self,
  id,
  v,
) {
  GtkSurface::set_presentation_opacity(self, id, v)
}

///|
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn set_presentation_transform(
  self,
  id,
  m,
) {
  GtkSurface::set_presentation_transform(self, id, m)
}

///|
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn set_presentation_size(
  self,
  id,
  s,
) {
  GtkSurface::set_presentation_size(self, id, s)
}

///|
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn set_presentation_paint_parts(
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
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn reset_presentation_paint(
  self,
  id,
) {
  GtkSurface::reset_presentation_paint(self, id)
}

///|
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn set_presentation_interactive(
  self,
  id,
  on,
) {
  GtkSurface::set_presentation_interactive(self, id, on)
}

///|
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn request_frame(
  self,
  cb,
) {
  GtkSurface::request_frame(self, cb)
}

///|
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn reduce_motion(
  self,
) {
  GtkSurface::reduce_motion(self)
}

///|
pub impl @HostDriverCore.PresentationHost for GtkSurface with fn set_motion_ops(
  self,
  ops,
) {
  GtkSurface::set_motion_ops(self, ops)
}
