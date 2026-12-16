///|
fn GtkSurface::viewport_size(self : GtkSurface) -> (Double, Double, Double) {
  let mut w = self.root_box.width()
  let mut h = self.root_box.height()
  if w <= 0 || h <= 0 {
    let fw = self.root_fixed.width()
    let fh = self.root_fixed.height()
    if fw > 0 {
      w = fw
    }
    if fh > 0 {
      h = fh
    }
  }
  if w <= 0 || h <= 0 {
    match self.window {
      Some(win) => {
        if w <= 0 {
          w = win.width()
        }
        if h <= 0 {
          h = win.height()
        }
        if w <= 0 || h <= 0 {
          let (dw, dh) = win.default_size()
          if w <= 0 && dw > 0 {
            w = dw
          }
          if h <= 0 && dh > 0 {
            h = dh
          }
        }
      }
      None => ()
    }
  }
  let vw = if w > 0 { w.to_double() } else { 800.0 }
  let vh = if h > 0 { h.to_double() } else { 600.0 }
  let sf = self.root_box.scale_factor()
  let scale = if sf > 0 { sf.to_double() } else { 1.0 }
  (vw, vh, scale)
}

///|
fn GtkSurface::measure_leaf(
  self : GtkSurface,
  id : Int32,
  avail_w : Double?,
  _avail_h : Double?,
) -> (Double, Double) {
  let node = match self.nodes.get(id) {
    Some(n) => n
    None => return (0.0, 0.0)
  }
  let outer = node.outer_widget()
  let (prev_w, prev_h) = outer.size_request()
  outer.set_size_request(-1, -1)
  let (min_w, nat_w, _, _) = outer.measure(@Gtk.Orientation::Horizontal, -1)
  let for_w : Int32 = match avail_w {
    Some(aw) => {
      let target = aw.floor().to_int()
      if target > 0 {
        if target < min_w {
          min_w
        } else {
          target
        }
      } else {
        -1
      }
    }
    None => -1
  }
  let (_min_h, nat_h, _, _) = outer.measure(@Gtk.Orientation::Vertical, for_w)
  outer.set_size_request(prev_w, prev_h)
  let raw_w = nat_w.to_double() + node.leaf_pad_w
  let w = match avail_w {
    Some(aw) if aw > 0.0 && raw_w > aw => aw
    _ => raw_w
  }
  let h = nat_h.to_double() + node.leaf_pad_h
  (w.max(0.0), h.max(0.0))
}

///|
fn GtkSurface::apply_node_frame(self : GtkSurface, node : GtkNode) -> Unit {
  let sx = if node.scale_x > 0.0 { node.scale_x } else { 1.0 }
  let sy = if node.scale_y > 0.0 { node.scale_y } else { 1.0 }
  // A motion presentation size replaces the model size while it animates.
  let (bw, bh) = match node.pres_size {
    Some(s) => s
    None => (node.frame_w, node.frame_h)
  }
  let w = bw * sx
  let h = bh * sy
  let x = node.frame_x + node.translate_x + (bw - w) * 0.5
  let y = node.frame_y + node.translate_y + (bh - h) * 0.5
  let wi = w.round().to_int().max(0)
  let hi = h.round().to_int().max(0)
  let outer = node.outer_widget()
  outer.set_size_request(wi, hi)
  match node.widget {
    WRowButton(_, inner) => inner.set_size_request(wi, hi)
    _ => ()
  }
  match node.parent_id {
    Some(pid) =>
      match self.nodes.get(pid) {
        Some(parent) =>
          match GtkSurface::container_fixed_of(parent) {
            Some(fixed) =>
              match outer.parent() {
                Some(_) =>
                  match node.pres_affine {
                    // Motion affine (node-local, top-left origin) on top of
                    // the model position: a render transform, no relayout.
                    Some(m) =>
                      fixed.set_child_transform(
                        outer,
                        transform?=gtk_presentation_transform(x, y, m),
                      )
                    None => fixed.move_(outer, x, y)
                  }
                None => ()
              }
            None => ()
          }
        None => ()
      }
    None => ()
  }
}

///|
fn GtkSurface::set_frame(
  self : GtkSurface,
  id : Int32,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  let node = match self.nodes.get(id) {
    Some(n) => n
    None => return
  }
  if node.has_frame &&
    node.frame_x == x &&
    node.frame_y == y &&
    node.frame_w == w &&
    node.frame_h == h {
    return
  }
  node.frame_x = x
  node.frame_y = y
  node.frame_w = w
  node.frame_h = h
  node.has_frame = true
  self.apply_node_frame(node)
}

///|
fn GtkSurface::set_scroll_content_size(
  self : GtkSurface,
  id : Int32,
  w : Double,
  h : Double,
) -> Unit {
  match self.nodes.get(id) {
    Some(node) =>
      match node.widget {
        WScroll(_, inner) =>
          inner.set_size_request(
            w.round().to_int().max(0),
            h.round().to_int().max(0),
          )
        _ => ()
      }
    None => ()
  }
}

///|
fn GtkSurface::set_scroll_offset(
  self : GtkSurface,
  id : Int32,
  x : Double,
  y : Double,
) -> Unit {
  match self.nodes.get(id) {
    Some(node) =>
      match node.widget {
        WScroll(sw, _) => {
          let prev = node.syncing
          node.syncing = true
          sw.hadjustment().set_value(x)
          sw.vadjustment().set_value(y)
          node.syncing = prev
        }
        _ => ()
      }
    None => ()
  }
}

///|
fn GtkSurface::bring_to_front(
  self : GtkSurface,
  parent_id : Int32,
  child_id : Int32,
) -> Unit {
  match (self.nodes.get(parent_id), self.nodes.get(child_id)) {
    (Some(parent), Some(child)) =>
      match GtkSurface::container_fixed_of(parent) {
        Some(fixed) => {
          let outer = child.outer_widget()
          match fixed.last_child() {
            Some(last) =>
              outer.insert_after(fixed.as_gtk_widget(), previous_sibling=last)
            None => ()
          }
        }
        None => ()
      }
    _ => ()
  }
}

///|
fn GtkSurface::set_popover_frame(
  self : GtkSurface,
  id : Int32,
  w : Double,
  h : Double,
) -> Unit {
  match self.nodes.get(id) {
    Some(node) =>
      match node.widget {
        WPopover(_, pop, inner) => {
          let wi = w.round().to_int().max(0)
          let hi = h.round().to_int().max(0)
          inner.set_size_request(wi, hi)
          pop.set_size_request(wi, hi)
        }
        _ => ()
      }
    None => ()
  }
}

///|
fn GtkSurface::attach_resize_relayout(
  self : GtkSurface,
  relayout : () -> Unit,
) -> Unit {
  let pending : Ref[Bool] = Ref(false)
  fn schedule_relayout() -> Unit {
    if self.closed || pending.val {
      return
    }
    pending.val = true
    @GLib.MainContext::default().invoke_full(@GLib.PRIORITY_DEFAULT_IDLE, fn() {
      pending.val = false
      if !self.closed {
        self.sync_device_hub()
        relayout()
      }
      false
    })
  }
  let sub_map = self.root_box
    .connect_map(fn(_w) { schedule_relayout() })
    .to_subscription(self.root_box)
  self.resize_subs.push(sub_map)
  let sub_scale = self.root_box
    .connect_notify(detail="scale-factor", fn(_w, _p) { schedule_relayout() })
    .to_subscription(self.root_box)
  self.resize_subs.push(sub_scale)
  match self.window {
    Some(win) =>
      for
        detail in [
          "default-width", "default-height", "maximized", "fullscreened",
        ] {
        let sub = win
          .connect_notify(detail~, fn(_w, _p) { schedule_relayout() })
          .to_subscription(win)
        self.resize_subs.push(sub)
      }
    None => ()
  }
}
