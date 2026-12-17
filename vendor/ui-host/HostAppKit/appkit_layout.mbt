///|
fn AppKitSurface::viewport_size(
  self : AppKitSurface,
) -> (Double, Double, Double) {
  match self.window {
    Some(win) => {
      let (w, h) = match win.content_view() {
        Some(cv) => {
          let b = cv.bounds()
          match self.nodes.get(0) {
            Some(root_node) =>
              if root_node.last_x != b.origin.x ||
                root_node.last_y != b.origin.y ||
                root_node.last_w != b.size.width ||
                root_node.last_h != b.size.height {
                self.sync_root_frame()
              }
            None => ()
          }
          (b.size.width, b.size.height)
        }
        None => (self.headless_width, self.headless_height)
      }
      let raw_scale = win.backing_scale_factor()
      let scale = if raw_scale > 0.0 { raw_scale } else { self.backing_scale() }
      (w, h, scale)
    }
    None => {
      let b = self.root_view.bounds()
      let w = if b.size.width > 0.0 {
        b.size.width
      } else {
        self.headless_width
      }
      let h = if b.size.height > 0.0 {
        b.size.height
      } else {
        self.headless_height
      }
      (w, h, self.backing_scale())
    }
  }
}

///|
fn AppKitSurface::invalidate_safe_insets(self : AppKitSurface) -> Unit {
  self.cached_safe_insets = None
  self.cached_safe_key = None
}

///|
fn AppKitSurface::titlebar_safe_insets(
  self : AppKitSurface,
) -> @UiHostCore.Insets {
  guard self.window is Some(win) else { return @UiHostCore.Insets::zero() }
  let win_addr = win.as_object().raw_ptr().addr()
  let custom_offset = traffic_light_baselines.contains(win_addr)
  let custom_off = traffic_light_offsets.get(win_addr)
  let mask = win.style_mask()
  let is_rtl = win.window_titlebar_layout_direction() ==
    @AppKit.NSUserInterfaceLayoutDirection::right_to_left()
  let content_opt = win.content_view()
  let content_w = match content_opt {
    Some(cv) => cv.bounds().size.width
    None => -1.0
  }
  let cache_key = (
    mask.val.reinterpret_as_uint64(),
    is_rtl,
    if is_rtl {
      content_w
    } else {
      0.0
    },
    custom_off,
  )
  match (self.cached_safe_insets, self.cached_safe_key) {
    (Some(ins), Some(prev_key)) if prev_key == cache_key => return ins
    _ => ()
  }
  if !mask.contains(@AppKit.NSWindowStyleMask::full_size_content_view()) ||
    mask.contains(@AppKit.NSWindowStyleMask::full_screen()) {
    let z = @UiHostCore.Insets::zero()
    self.cached_safe_insets = Some(z)
    self.cached_safe_key = Some(cache_key)
    return z
  }
  let content = match content_opt {
    Some(cv) => cv
    None => return @UiHostCore.Insets::make(left=76.0)
  }
  let content_w = if content_w >= 0.0 { content_w } else { 0.0 }
  let buttons = [
    @AppKit.NSWindowButton::close_button(),
    @AppKit.NSWindowButton::miniaturize_button(),
    @AppKit.NSWindowButton::zoom_button(),
  ]
  let mut max_right = 0.0
  let mut min_left = content_w
  let mut found = false
  for kind in buttons {
    match win.standard_window_button(kind) {
      Some(btn) => {
        let bv = btn.as_nsview()
        if !bv.is_hidden() && bv.superview() is Some(_) {
          let r = content.convert_rect_from_view(bv.bounds(), view=bv)
          if r.size.width > 0.0 {
            found = true
            let rx = r.origin.x + r.size.width
            if rx > max_right {
              max_right = rx
            }
            if r.origin.x < min_left {
              min_left = r.origin.x
            }
          }
        }
      }
      None => ()
    }
  }
  let out = if is_rtl {
    let inset = if found && content_w > 0.0 {
      let raw = (content_w - min_left + 8.0).ceil()
      if custom_offset {
        raw.max(0.0)
      } else {
        raw.max(76.0)
      }
    } else {
      76.0
    }
    @UiHostCore.Insets::make(right=inset)
  } else {
    let inset = if found && max_right > 0.0 {
      let raw = (max_right + 8.0).ceil()
      if custom_offset {
        raw.max(0.0)
      } else {
        raw.max(76.0)
      }
    } else {
      76.0
    }
    @UiHostCore.Insets::make(left=inset)
  }
  if found {
    self.cached_safe_insets = Some(out)
    self.cached_safe_key = Some(cache_key)
  }
  out
}

///|
fn AppKitSurface::measure_leaf(
  self : AppKitSurface,
  node_id : Int32,
  avail_w : Double?,
  avail_h : Double?,
) -> (Double, Double) {
  guard self.nodes.get(node_id) is Some(node) else { return (0.0, 0.0) }
  measure_leaf_node(self, node, avail_w, avail_h)
}

///|
fn measure_leaf_node(
  surface : AppKitSurface,
  node : AppKitNode,
  avail_w : Double?,
  avail_h : Double?,
) -> (Double, Double) {
  let pad_w = node.insets.left + node.insets.right
  let pad_h = node.insets.top + node.insets.bottom
  let aw = avail_w.unwrap_or(10000.0)
  let ah = avail_h.unwrap_or(10000.0)
  match node.kind {
    Label | Paragraph =>
      match node.field {
        Some(tf) => {
          let inner_avail_w = match avail_w {
            Some(v) => Some((v - pad_w).max(1.0))
            None => None
          }
          let (tw, th) = measure_label_text(surface, node, tf, inner_avail_w)
          (tw + pad_w, th + pad_h)
        }
        None => {
          let inner_avail_w = match avail_w {
            Some(v) => Some((v - pad_w).max(1.0))
            None => None
          }
          let (tw, th) = measure_static_label(surface, node, inner_avail_w)
          (tw + pad_w, th + pad_h)
        }
      }
    Icon => {
      let sz = if node.font_size > 0.0 { node.font_size } else { 16.0 }
      (sz + pad_w, sz + pad_h)
    }
    Button | MenuButton | Popover | Checkbox =>
      match node.button {
        Some(btn) => {
          let sz = btn
            .as_nscontrol()
            .size_that_fits(@CoreFoundation.CGSize::new(aw, ah))
          let w = if sz.width > 0.0 { sz.width.ceil() } else { 24.0 }
          let h = if sz.height > 0.0 { sz.height.ceil() } else { 22.0 }
          (w, h)
        }
        None => (24.0, 22.0)
      }
    Switch =>
      match node.switch_ {
        Some(sw) => {
          let (sw_w, sw_h, tf_w, tf_h, has_title) = measure_switch_parts(
            sw,
            node.field,
          )
          if has_title {
            (sw_w + 8.0 + tf_w, sw_h.max(tf_h))
          } else {
            (sw_w, sw_h)
          }
        }
        None => (38.0, 22.0)
      }
    Segmented =>
      match node.segmented {
        Some(seg) => {
          let sz = seg
            .as_nscontrol()
            .size_that_fits(@CoreFoundation.CGSize::new(aw, ah))
          let w = if sz.width > 0.0 { sz.width.ceil() } else { 80.0 }
          let h = if sz.height > 0.0 { sz.height.ceil() } else { 24.0 }
          (w, h)
        }
        None => (80.0, 24.0)
      }
    SearchField | TextField =>
      match node.field {
        Some(tf) => {
          let sz = tf
            .as_nscontrol()
            .size_that_fits(@CoreFoundation.CGSize::new(aw, ah))
          let min_w = match avail_w {
            Some(v) => 120.0.min(v)
            None => 120.0
          }
          let w = (sz.width.ceil() + pad_w).max(min_w)
          let h = (sz.height.ceil() + pad_h).max(22.0)
          (w, h)
        }
        None => (120.0, 22.0)
      }
    Slider =>
      match node.slider {
        Some(sl) => {
          let sz = sl
            .as_nscontrol()
            .size_that_fits(@CoreFoundation.CGSize::new(aw, ah))
          let min_w = match avail_w {
            Some(v) => 120.0.min(v)
            None => 120.0
          }
          let w = sz.width.ceil().max(min_w)
          let h = sz.height.ceil().max(20.0)
          (w, h)
        }
        None => (120.0, 20.0)
      }
    Progress =>
      match node.progress {
        Some(prog) => {
          let isz = prog.as_nsview().intrinsic_content_size()
          let raw_w = if isz.width > 0.0 { isz.width.ceil() } else { 120.0 }
          let w = match avail_w {
            Some(v) => raw_w.min(v)
            None => raw_w
          }
          let h = if isz.height > 0.0 { isz.height.ceil() } else { 16.0 }
          (w, h)
        }
        None => (120.0, 16.0)
      }
    Image => {
      let w = if node.image_intrinsic_w > 0.0 {
        node.image_intrinsic_w.ceil()
      } else {
        64.0
      }
      let h = if node.image_intrinsic_h > 0.0 {
        node.image_intrinsic_h.ceil()
      } else {
        64.0
      }
      (w, h)
    }
    RefreshControl =>
      match node.props.get("checked") {
        Some(Checked(true)) => (avail_w.unwrap_or(140.0), 36.0)
        _ => (0.0, 0.0)
      }
    _ => (0.0, 0.0)
  }
}

///|
fn appkit_node_has_transform(node : AppKitNode) -> Bool {
  node.translate_x != 0.0 ||
  node.translate_y != 0.0 ||
  node.scale_x != 1.0 ||
  node.scale_y != 1.0 ||
  node.rotate_deg != 0.0 ||
  !node.transform_ops.is_empty()
}

///|
fn apply_node_transform(node : AppKitNode) -> Unit {
  if !appkit_node_has_transform(node) {
    node.view.clear_layer_transform()
    return
  }
  match node.view.superview() {
    Some(sup) => sup.set_wants_layer(true)
    None => ()
  }
  let vis : @FabricStyle.ViewVisuals = {
    ..@FabricStyle.ViewVisuals::default(),
    transform: {
      tx: node.translate_x,
      ty: node.translate_y,
      sx: node.scale_x,
      sy: node.scale_y,
      rotate_deg: node.rotate_deg,
    },
    transform_ops: node.transform_ops,
    transform_origin: node.transform_origin,
  }
  let m = vis.resolve_transform_matrix(
    node.last_w,
    node.last_h,
    centered_anchor=false,
  )
  ignore(
    node.view.set_layer_affine_transform({
      a: m.a,
      b: m.b,
      c: m.c,
      d: m.d,
      tx: m.tx,
      ty: m.ty,
    }),
  )
}

///|
fn node_clips_hit_test(node : AppKitNode) -> Bool {
  match node.kind {
    Root | Scroll | Popover => true
    _ => node.clips_to_bounds || node.clip_container is Some(_)
  }
}

///|
fn child_overflows_parent_frame(
  parent : AppKitNode,
  child : AppKitNode,
) -> Bool {
  if child.is_hidden || child.pointer_events == @AppKit.PointerEvents::None_ {
    return false
  }
  if child.has_overflow_hit_descendant {
    return true
  }
  let cw = child.last_w
  let ch = child.last_h
  if cw <= 0.0 || ch <= 0.0 {
    return false
  }
  let tx = child.translate_x
  let ty = child.translate_y
  child.last_x + tx < -0.5 ||
  child.last_y + ty < -0.5 ||
  child.last_x + cw + tx > parent.last_w + 0.5 ||
  child.last_y + ch + ty > parent.last_h + 0.5
}

///|
fn AppKitSurface::compute_node_has_overflow_hit(
  self : AppKitSurface,
  node : AppKitNode,
) -> Bool {
  if node_clips_hit_test(node) ||
    node.is_hidden ||
    node.pointer_events == @AppKit.PointerEvents::None_ ||
    node.pointer_events == @AppKit.PointerEvents::BoxOnly {
    return false
  }
  for cid in node.logical_children {
    match self.nodes.get(cid) {
      Some(c) => if child_overflows_parent_frame(node, c) { return true }
      None => ()
    }
  }
  false
}

///|
fn AppKitSurface::sync_overflow_hit_upward(
  self : AppKitSurface,
  start_id : Int32,
) -> Unit {
  let mut cur_id = start_id
  for _ in 0..<128 {
    if cur_id <= 0 {
      return
    }
    guard self.nodes.get(cur_id) is Some(node) else { return }
    let next = self.compute_node_has_overflow_hit(node)
    if next == node.has_overflow_hit_descendant {
      return
    }
    node.has_overflow_hit_descendant = next
    set_view_has_overflow_hit(node.view, next)
    if node.parent_id == cur_id {
      return
    }
    cur_id = node.parent_id
  }
}

///|
fn AppKitSurface::mark_overflow_hit_dirty(
  self : AppKitSurface,
  node_id : Int32,
) -> Unit {
  if node_id <= 0 {
    return
  }
  match self.nodes.get(node_id) {
    Some(node) if !node.overflow_dirty => {
      node.overflow_dirty = true
      self.dirty_overflow_nodes.push(node_id)
    }
    _ => ()
  }
}

///|
fn AppKitSurface::flush_dirty_overflow_hit(self : AppKitSurface) -> Unit {
  if self.dirty_overflow_nodes.is_empty() {
    return
  }
  let pending = self.dirty_overflow_nodes
  self.dirty_overflow_nodes = self.dirty_overflow_scratch
  self.dirty_overflow_scratch = pending
  self.dirty_overflow_nodes.clear()
  for id in pending {
    match self.nodes.get(id) {
      Some(node) if node.overflow_dirty => {
        node.overflow_dirty = false
        self.sync_overflow_hit_upward(id)
      }
      _ => ()
    }
  }
  pending.clear()
}

///|
fn AppKitSurface::invalidate_scroll_ancestor_subtree(
  self : AppKitSurface,
  node_id : Int32,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  if node.scroll_ancestor_id == -1 {
    return
  }
  node.scroll_ancestor_id = -1
  for cid in node.logical_children {
    self.invalidate_scroll_ancestor_subtree(cid)
  }
}

///|
fn AppKitSurface::find_enclosing_scroll_id(
  self : AppKitSurface,
  node : AppKitNode,
) -> Int32 {
  if node.scroll_ancestor_id != -1 {
    return node.scroll_ancestor_id
  }
  let mut pid = node.parent_id
  for _ in 0..<256 {
    if pid <= 0 {
      node.scroll_ancestor_id = -2
      return -2
    }
    guard self.nodes.get(pid) is Some(p) else {
      node.scroll_ancestor_id = -2
      return -2
    }
    if p.kind == Scroll {
      node.scroll_ancestor_id = pid
      return pid
    }
    if p.scroll_ancestor_id != -1 {
      node.scroll_ancestor_id = p.scroll_ancestor_id
      return p.scroll_ancestor_id
    }
    if p.parent_id == pid {
      node.scroll_ancestor_id = -2
      return -2
    }
    pid = p.parent_id
  }
  node.scroll_ancestor_id = -2
  -2
}

///|
fn AppKitSurface::can_defer_offscreen_frame(
  self : AppKitSurface,
  node : AppKitNode,
  new_y : Double,
  new_h : Double,
) -> Bool {
  if !self.in_live_resize || node.kind == Scroll || node.kind == Popover {
    return false
  }
  if node.last_w <= 0.0 || node.last_h <= 0.0 {
    return false
  }
  let scroll_id = self.find_enclosing_scroll_id(node)
  if scroll_id < 0 {
    return false
  }
  guard self.nodes.get(scroll_id) is Some(sc) else { return false }
  if sc.last_h <= 0.0 {
    return false
  }
  let mut new_anc_y = 0.0
  let mut old_anc_y = 0.0
  let mut cur_id = node.parent_id
  for _ in 0..<64 {
    if cur_id == scroll_id || cur_id <= 0 {
      break
    }
    guard self.nodes.get(cur_id) is Some(anc) else { return false }
    if anc.has_deferred_frame {
      return true
    }
    new_anc_y = new_anc_y + anc.last_y
    old_anc_y = old_anc_y +
      (if anc.frame_pass_id == self.layout_frame_pass_id {
        anc.prev_frame_y
      } else {
        anc.last_y
      })
    cur_id = anc.parent_id
  }
  let scroll_y = sc.last_scroll_y
  let clip_h = match sc.clip_view {
    Some(cv) => cv.as_nsview().bounds().size.height.max(sc.last_h)
    None => sc.last_h
  }
  let margin = 320.0
  let vis_top = scroll_y - margin
  let vis_bot = scroll_y + clip_h + margin
  let old_top = old_anc_y + node.last_y
  let old_bot = old_top + node.last_h
  let new_top = new_anc_y + new_y
  let new_bot = new_top + new_h
  (old_bot < vis_top || old_top > vis_bot) &&
  (new_bot < vis_top || new_top > vis_bot)
}

///|
fn AppKitSurface::flush_deferred_frames(self : AppKitSurface) -> Unit {
  if self.deferred_frame_nodes.is_empty() {
    return
  }
  let pending = self.deferred_frame_nodes.copy()
  self.deferred_frame_nodes.clear()
  @QuartzCore.CATransaction::without_actions(fn() {
    for id in pending {
      match self.nodes.get(id) {
        Some(node) =>
          if node.has_deferred_frame {
            node.has_deferred_frame = false
            self.apply_frame_now(
              id,
              node,
              node.defer_x,
              node.defer_y,
              node.defer_w,
              node.defer_h,
            )
          }
        None => ()
      }
    }
    self.flush_batched_frames()
    self.flush_dirty_overflow_hit()
  })
}

///|
fn AppKitSurface::set_frame(
  self : AppKitSurface,
  node_id : Int32,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  if !x.is_finite() || !y.is_finite() || !w.is_finite() || !h.is_finite() {
    return
  }
  guard self.nodes.get(node_id) is Some(node) else { return }
  if self.can_defer_offscreen_frame(node, y, h) {
    node.defer_x = x
    node.defer_y = y
    node.defer_w = w
    node.defer_h = h
    if !node.has_deferred_frame {
      node.has_deferred_frame = true
      self.deferred_frame_nodes.push(node_id)
    }
    return
  }
  if node.has_deferred_frame {
    node.has_deferred_frame = false
  }
  self.apply_frame_now(node_id, node, x, y, w, h)
}

///|
fn AppKitSurface::apply_frame_now(
  self : AppKitSurface,
  node_id : Int32,
  node : AppKitNode,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  let prev_w = node.last_w
  let prev_h = node.last_h
  let prev_x = node.last_x
  let prev_y = node.last_y
  let size_changed = prev_w != w ||
    prev_h != h ||
    prev_w <= 0.0 ||
    prev_h <= 0.0
  let pos_changed = prev_x != x || prev_y != y
  if node.frame_pass_id != self.layout_frame_pass_id {
    node.prev_frame_y = prev_y
    node.frame_pass_id = self.layout_frame_pass_id
  }
  node.last_x = x
  node.last_y = y
  node.last_w = w
  node.last_h = h
  let has_fixed_paint = match node.paint_spec {
    Some(p) => p.fixed
    None => false
  }
  let can_batch = node.kind != Scroll &&
    node.kind != Popover &&
    !node.paint_tiled &&
    !has_fixed_paint
  if pos_changed || size_changed {
    if can_batch {
      self.queue_batched_frame(node.view, x, y, w, h, size_changed)
    } else if !size_changed {
      node.view.set_frame_origin(@CoreFoundation.CGPoint::new(x, y))
    } else {
      node.view.set_frame(@CoreFoundation.CGRect::new(x, y, w, h))
    }
    if size_changed &&
      (
        node.has_overflow_hit_descendant ||
        (!node_clips_hit_test(node) && !node.logical_children.is_empty())
      ) {
      self.mark_overflow_hit_dirty(node_id)
    }
    if node.parent_id > 0 {
      match self.nodes.get(node.parent_id) {
        Some(parent) =>
          if parent.has_overflow_hit_descendant ||
            (
              !node_clips_hit_test(parent) &&
              child_overflows_parent_frame(parent, node)
            ) {
            self.mark_overflow_hit_dirty(node.parent_id)
          }
        None => ()
      }
    }
  }
  if size_changed && appkit_node_has_transform(node) {
    apply_node_transform(node)
  }
  if size_changed && node.cursor_mode is Some(_) {
    sync_appkit_cursor(node)
  }
  if node.kind != Popover {
    if size_changed {
      let skip_corners = if node.corner_radius <= 0.0 &&
        !node_has_outer_decoration(node) &&
        node.clip_container is None &&
        !node.clips_to_bounds &&
        node.kind != Image {
        true
      } else {
        let eff = clamp_appkit_corner_radius(node.corner_radius, w, h)
        let fits_cont = corner_curve_fits_continuous(
          node.corner_curve,
          eff,
          w,
          h,
        )
        if node.last_applied_eff_radius == eff &&
          node.last_applied_continuous == fits_cont {
          match node.clip_container {
            Some(cc) =>
              if can_batch {
                self.queue_batched_frame(
                  cc,
                  0.0,
                  0.0,
                  w.max(0.0),
                  h.max(0.0),
                  true,
                )
              } else {
                cc.set_frame(
                  @CoreFoundation.CGRect::new(0.0, 0.0, w.max(0.0), h.max(0.0)),
                )
              }
            None => ()
          }
          true
        } else {
          false
        }
      }
      if !skip_corners && node.kind != Spacer {
        let had_cc = node.clip_container is Some(_)
        sync_appkit_clipping_and_corners(node)
        if (node.clip_container is Some(_)) != had_cc {
          self.mark_overflow_hit_dirty(node_id)
          if node.parent_id > 0 {
            self.mark_overflow_hit_dirty(node.parent_id)
          }
        }
      }
      match node.backdrop_view {
        Some(bv) =>
          if can_batch {
            self.queue_batched_frame(bv, 0.0, 0.0, w, h, true)
          } else {
            bv.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
          }
        None => ()
      }
      match node.border_box {
        Some(bx) =>
          if can_batch {
            self.queue_batched_frame(bx.as_nsview(), 0.0, 0.0, w, h, true)
          } else {
            bx
            .as_nsview()
            .set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
          }
        None => ()
      }
      if node.border_sides_spec is Some(_) {
        sync_appkit_border_layers(node)
      }
      if !node.shadows_spec.is_empty() ||
        node.outer_shadow_layer is Some(_) ||
        node.inset_shadow_layer is Some(_) ||
        node.shadow_bg_cover_layer is Some(_) {
        sync_appkit_shadows(node)
      }
      if node.outline_spec is Some(_) || node.outline_layer is Some(_) {
        sync_appkit_outline(node)
      }
      if node.gradient_spec is Some(_) || node.gradient_layer is Some(_) {
        sync_appkit_gradient(node)
      }
      if node.paint_spec is Some(_) || !node.paint_layers.is_empty() {
        if has_fixed_paint {
          self.flush_batched_frames()
        }
        sync_appkit_paint(node)
      }
      match node.cover_layer {
        Some(cl) =>
          @QuartzCore.CATransaction::without_actions(fn() {
            cl.set_frame_rect(0.0, 0.0, w.max(0.0), h.max(0.0))
          })
        None => ()
      }
    }
  }
  if size_changed {
    if node.kind == RowButton {
      match node.button {
        Some(hit) =>
          if can_batch {
            self.queue_batched_frame(hit.as_nsview(), 0.0, 0.0, w, h, true)
          } else {
            hit
            .as_nsview()
            .set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
          }
        None => ()
      }
    } else if node.kind == Image {
      match node.image_view {
        Some(iv) =>
          if can_batch {
            self.queue_batched_frame(
              iv.as_nsview(),
              0.0,
              0.0,
              w.max(0.0),
              h.max(0.0),
              true,
            )
          } else {
            iv
            .as_nsview()
            .set_frame(
              @CoreFoundation.CGRect::new(0.0, 0.0, w.max(0.0), h.max(0.0)),
            )
          }
        None => ()
      }
    } else if node.kind == Label ||
      node.kind == Paragraph ||
      node.kind == TextField {
      layout_text_child(node, w, h)
    } else if node.kind == Switch {
      layout_switch_children(node, w, h)
    }
  }
}

///|
fn AppKitSurface::apply_layout(
  self : AppKitSurface,
  node_id : Int32,
  layout : @Taffy.LayoutStyle?,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  if node.kind != Label && node.kind != Paragraph && node.kind != TextField {
    return
  }
  let next_insets = match layout {
    Some(st) =>
      @UiHostCore.Insets::make(
        top=st.padding.top + st.border.top,
        right=st.padding.right + st.border.right,
        bottom=st.padding.bottom + st.border.bottom,
        left=st.padding.left + st.border.left,
      )
    None =>
      match node.props.get("padding") {
        Some(Padding(ins)) => ins
        _ => @UiHostCore.Insets::zero()
      }
  }
  if node.insets != next_insets {
    node.insets = next_insets
    if node.last_w > 0.0 || node.last_h > 0.0 {
      layout_text_child(node, node.last_w, node.last_h)
    }
  }
}

///|
fn AppKitSurface::set_scroll_content_size(
  self : AppKitSurface,
  node_id : Int32,
  doc_w : Double,
  doc_h : Double,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  if node.kind != Scroll {
    return
  }
  match node.scroll_view {
    Some(sv) => sv.set_locked_content_size(doc_w, doc_h)
    None =>
      node.content_view.set_frame(
        @CoreFoundation.CGRect::new(0.0, 0.0, doc_w.max(0.0), doc_h.max(0.0)),
      )
  }
}

///|
#inline(never)
fn AppKitSurface::set_scroll_offset_on_node(
  self : AppKitSurface,
  node : AppKitNode,
  x : Double,
  y : Double,
) -> Unit {
  self.flush_deferred_frames()
  self.flush_batched_frames()
  if node.kind != Scroll || node.user_scrolling {
    return
  }
  guard node.scroll_view is Some(sv) else { return }
  guard node.clip_view is Some(clip) else { return }
  // Clamp to the scrollable range like CSS `scrollTop` / `scrollLeft`: a caller
  // may ask for "the end" with a large offset.
  let clip_bounds = clip.as_nsview().bounds()
  let doc_size = node.content_view.frame().size
  let x = x.min((doc_size.width - clip_bounds.size.width).max(0.0)).max(0.0)
  let y = y.min((doc_size.height - clip_bounds.size.height).max(0.0)).max(0.0)
  let cur = clip_bounds.origin
  let scale = self.backing_scale()
  let same_x = (cur.x * scale).round() == (x * scale).round()
  let same_y = (cur.y * scale).round() == (y * scale).round()
  if same_x && same_y {
    return
  }
  node.applying.val = true
  clip.scroll_to_point(@CoreFoundation.CGPoint::new(x, y))
  sv.reflect_scrolled_clip_view(clip)
  node.has_last_scroll = true
  node.last_scroll_x = x
  node.last_scroll_y = y
  node.applying.val = false
}

///|
fn AppKitSurface::set_scroll_offset(
  self : AppKitSurface,
  node_id : Int32,
  x : Double,
  y : Double,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  self.set_scroll_offset_on_node(node, x, y)
  // The offset usually arrives with the patch that also grows the content
  // (new rows, a revealed section): apply it again once this flush has laid
  // the document view out, so the clamp sees the final content size.
  self.pending_scrolls.push((node_id, x, y))
}

///|
fn AppKitSurface::enclosing_scroll_id(
  self : AppKitSurface,
  node_id : Int32,
) -> Int32? {
  guard self.nodes.get(node_id) is Some(node) else { return None }
  let mut pid = node.parent_id
  for _ in 0..<256 {
    guard self.nodes.get(pid) is Some(p) else { return None }
    if p.kind == Scroll {
      return Some(pid)
    }
    if p.parent_id == pid {
      return None
    }
    pid = p.parent_id
  }
  None
}

///|
fn AppKitSurface::clear_pending_scroll_for(
  self : AppKitSurface,
  scroll_id : Int32,
) -> Unit {
  if !self.pending_scrolls.is_empty() {
    let keep : Array[(Int32, Double, Double)] = []
    for entry in self.pending_scrolls {
      if entry.0 != scroll_id {
        keep.push(entry)
      }
    }
    self.pending_scrolls.clear()
    for entry in keep {
      self.pending_scrolls.push(entry)
    }
  }
  if !self.pending_reveals.is_empty() {
    let keep : Array[(Int32, Double)] = []
    for entry in self.pending_reveals {
      if self.enclosing_scroll_id(entry.0) != Some(scroll_id) {
        keep.push(entry)
      }
    }
    self.pending_reveals.clear()
    for entry in keep {
      self.pending_reveals.push(entry)
    }
  }
}

///|
/// Scroll the nearest enclosing `Scroll` so `node_id` starts `margin` points
/// below the top of the viewport (CSS `scrollIntoView()` + `scroll-margin-top`).
fn AppKitSurface::reveal_node(
  self : AppKitSurface,
  node_id : Int32,
  margin : Double,
) -> Bool {
  self.flush_deferred_frames()
  self.flush_batched_frames()
  guard self.nodes.get(node_id) is Some(node) else { return false }
  let mut pid = node.parent_id
  for _ in 0..<256 {
    guard self.nodes.get(pid) is Some(p) else { return false }
    if p.kind == Scroll {
      guard p.clip_view is Some(clip) else { return false }
      let r = node.view.convert_rect_to_view(
        node.view.bounds(),
        view=p.content_view,
      )
      let cur = clip.as_nsview().bounds().origin
      self.set_scroll_offset_on_node(p, cur.x, r.origin.y - margin)
      return true
    }
    if p.parent_id == pid {
      return false
    }
    pid = p.parent_id
  }
  false
}

///|
fn AppKitSurface::flush_pending_scrolls(self : AppKitSurface) -> Unit {
  if !self.pending_reveals.is_empty() {
    let reveals = self.pending_reveals.copy()
    self.pending_reveals.clear()
    for entry in reveals {
      ignore(self.reveal_node(entry.0, entry.1))
    }
  }
  if self.pending_scrolls.is_empty() {
    return
  }
  let pending = self.pending_scrolls.copy()
  self.pending_scrolls.clear()
  for entry in pending {
    let (node_id, x, y) = entry
    match self.nodes.get(node_id) {
      Some(node) => self.set_scroll_offset_on_node(node, x, y)
      None => ()
    }
  }
}

///|
#inline(never)
fn bring_to_front_nodes(parent : AppKitNode, child : AppKitNode) -> Unit {
  // Re-adding a subview to the children host raises it to the front z-order for pinned sticky headers.
  let host = node_children_host(parent)
  if parent.clip_container is None && parent.kind != Scroll {
    match parent.border_box {
      Some(bx) =>
        host.add_subview_positioned(
          child.view,
          @AppKit.NSWindowOrderingMode::below(),
          relative_to=bx.as_nsview(),
        )
      None => host.add_subview(child.view)
    }
  } else {
    host.add_subview(child.view)
  }
  if child.parent_id == parent.id {
    remove_child_id(parent.children, child.id)
    parent.children.push(child.id)
  }
}

///|
fn AppKitSurface::bring_to_front(
  self : AppKitSurface,
  parent_id : Int32,
  child_id : Int32,
) -> Unit {
  guard self.nodes.get(parent_id) is Some(parent) else { return }
  guard self.nodes.get(child_id) is Some(child) else { return }
  bring_to_front_nodes(parent, child)
}

///|
fn AppKitSurface::set_popover_frame(
  self : AppKitSurface,
  node_id : Int32,
  pop_w : Double,
  pop_h : Double,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  if node.kind != Popover {
    return
  }
  let w = if pop_w > 0.0 { pop_w } else { 1.0 }
  let h = if pop_h > 0.0 { pop_h } else { 1.0 }
  node.popover_width = w
  node.popover_height = h
  sync_appkit_corner_radius(node, w, h)
  node.content_view.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
  match node.backdrop_view {
    Some(bv) => bv.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
    None => ()
  }
  match node.border_box {
    Some(bx) =>
      bx.as_nsview().set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
    None => ()
  }
  if node.border_sides_spec is Some(_) {
    sync_appkit_border_layers(node)
  }
  sync_appkit_shadows(node)
  sync_appkit_outline(node)
  sync_appkit_gradient(node)
  sync_appkit_paint(node)
  match node.popover {
    Some(pop) => pop.set_content_size(@CoreFoundation.CGSize::new(w, h))
    None => ()
  }
}

///|
fn focusable_view(node : AppKitNode) -> @AppKit.NSView {
  match node.field {
    Some(tf) if node.kind == TextField || node.kind == SearchField =>
      tf.as_nsview()
    _ =>
      match node.button {
        Some(btn) => btn.as_nsview()
        None =>
          match node.switch_ {
            Some(sw) => sw.as_nsview()
            None =>
              match node.segmented {
                Some(seg) => seg.as_nsview()
                None =>
                  match node.slider {
                    Some(sl) => sl.as_nsview()
                    None => node.view
                  }
              }
          }
      }
  }
}

///|
fn focusable_responder(node : AppKitNode) -> @AppKit.NSResponder {
  focusable_view(node).as_nsresponder()
}

///|
fn AppKitSurface::set_window_title(
  self : AppKitSurface,
  title : String,
) -> Unit {
  self.window_title = title
  match self.window {
    Some(win) if !title.is_empty() => win.set_title(title)
    _ => ()
  }
}

///|
fn AppKitSurface::run_host_effect(
  self : AppKitSurface,
  kind : String,
  target : Int32?,
  arg : String,
) -> String {
  match kind {
    "__begin_commit_tx" => {
      @QuartzCore.CATransaction::begin_without_actions()
      "ok"
    }
    "__end_commit_tx" => {
      @QuartzCore.CATransaction::end_without_actions()
      "ok"
    }
    "window_title" => {
      self.set_window_title(arg)
      "ok"
    }
    "__dark_mode" => {
      let dark = arg == "1" || arg == "true"
      if self.is_dark_mode() != dark {
        self.set_appearance(Some(dark))
      }
      "ok"
    }
    "copy_clipboard" => {
      self.last_clipboard = arg
      ignore(@AppKit.set_clipboard_text(arg))
      "ok"
    }
    "native_focus" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) => {
              let ok = match self.window {
                Some(win) =>
                  win.make_first_responder(Some(focusable_responder(node)))
                None => true
              }
              if ok {
                if self.focused_node != Some(id) {
                  match self.focused_node {
                    Some(prev) if prev != id =>
                      self.emit_event(prev, Focus(false))
                    _ => ()
                  }
                  self.focused_node = Some(id)
                  self.emit_event(id, Focus(true))
                }
                "true"
              } else {
                "false"
              }
            }
            None => "false"
          }
        None => "false"
      }
    "native_blur" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) => {
              let was_tracked = self.focused_node == Some(id)
              let resigned = focusable_view(node).resign_if_focused()
              if resigned || was_tracked {
                if resigned && !was_tracked {
                  if self.focused_node == Some(id) {
                    self.focused_node = None
                  }
                  self.emit_event(id, Focus(false))
                } else if self.focused_node == Some(id) {
                  match self.window {
                    Some(win) if !resigned =>
                      ignore(win.make_first_responder(None))
                    _ => ()
                  }
                  if self.focused_node == Some(id) {
                    self.focused_node = None
                    self.emit_event(id, Focus(false))
                  }
                }
                "true"
              } else {
                "false"
              }
            }
            None => "false"
          }
        None => "false"
      }
    "set_selection" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) =>
              match node.field {
                Some(tf) => {
                  let parts : Array[StringView] = []
                  for p in arg.split(",") {
                    parts.push(p)
                  }
                  if parts.length() == 2 {
                    match
                      (
                        @UiHostCore.parse_double_wire(parts[0]),
                        @UiHostCore.parse_double_wire(parts[1]),
                      ) {
                      (Some(s), Some(e)) => {
                        let start = s.to_int().max(0)
                        let end = e.to_int().max(start)
                        match self.window {
                          Some(win) =>
                            ignore(
                              win.make_first_responder(
                                Some(focusable_responder(node)),
                              ),
                            )
                          None => ()
                        }
                        tf.set_selection_range(start, end - start)
                        "true"
                      }
                      _ => "false"
                    }
                  } else {
                    "false"
                  }
                }
                None => "false"
              }
            None => "false"
          }
        None => "false"
      }
    "clear_text" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) =>
              match node.field {
                Some(tf) => {
                  node.applying.val = true
                  node.last_text_value = ""
                  tf.set_text("")
                  node.applying.val = false
                  self.emit_event(id, Edit(""))
                  "true"
                }
                None => "false"
              }
            None => "false"
          }
        None => "false"
      }
    "scroll_into_view" =>
      match target {
        Some(id) => {
          let margin = @UiHostCore.parse_double_wire(arg).unwrap_or(0.0)
          // Now for an already laid-out target, and again after the flush in
          // flight (the same update may have changed the content above it).
          let ok = self.reveal_node(id, margin)
          self.pending_reveals.push((id, margin))
          if ok {
            "true"
          } else {
            "false"
          }
        }
        None => "false"
      }
    "dismiss_keyboard" => {
      match self.window {
        Some(win) => ignore(win.make_first_responder(None))
        None => ()
      }
      self.focused_node = None
      "true"
    }
    "open_url" =>
      if arg.is_empty() {
        "false"
      } else {
        match @Foundation.NSURL::url_with_string(arg) {
          Some(url) =>
            if @AppKit.NSWorkspace::shared_workspace().open_url(url) {
              "true"
            } else {
              "false"
            }
          None => "false"
        }
      }
    "native_share" => {
      self.last_shared = arg
      match self.share_handler {
        Some(cb) => if cb(arg) { "true" } else { "false" }
        None => {
          let ns_str = @Foundation.NSString::of(arg)
          let items = @Foundation.NSArray::array_with_object(
            ns_str.as_nsobject(),
          )
          let picker = @AppKit.NSSharingServicePicker::alloc().init_with_items(
            items,
          )
          let target_view = match self.window {
            Some(win) => win.content_view()
            None => Some(self.root_view)
          }
          match target_view {
            Some(cv) => {
              let b = cv.bounds()
              picker.show_relative_to_rect(
                @CoreFoundation.CGRect::new(
                  b.size.width * 0.5,
                  b.size.height * 0.5,
                  1.0,
                  1.0,
                ),
                of_view=cv,
                preferred_edge=@Foundation.NSRectEdge::min_y(),
              )
              "true"
            }
            None => "false"
          }
        }
      }
    }
    "native_vibrate" => {
      self.vibrate_count += 1
      let ok = @AppKit.perform_haptic(arg)
      if !ok {
        @AppKit.perform_generic_haptic()
      }
      "true"
    }
    "status_bar_style" => "true"
    "accessibility_announce" => {
      self.last_announcement = arg
      if arg.is_empty() {
        "false"
      } else {
        if @AppKit.ns_accessibility_post_notification_with_user_info_available() {
          let info = @Foundation.NSMutableDictionary::new()
          let msg_key = @AppKit.ns_accessibility_announcement_key().unwrap_or(
            "NSAccessibilityAnnouncementKey",
          )
          let pri_key = @AppKit.ns_accessibility_priority_key().unwrap_or(
            "NSAccessibilityPriorityKey",
          )
          info.set_object_for_key(
            @Foundation.NSString::of(arg).as_nsobject(),
            @Foundation.NSString::of(msg_key).as_nsobject(),
          )
          info.set_object_for_key(
            @Foundation.NSNumber::number_with_integer(
              @AppKit.NSAccessibilityPriorityLevel::medium().to_raw(),
            ).as_nsobject(),
            @Foundation.NSString::of(pri_key).as_nsobject(),
          )
          let note_name = @AppKit.ns_accessibility_announcement_requested_notification().unwrap_or(
            "NSAccessibilityAnnouncementRequestedNotification",
          )
          let target_obj = match self.window {
            Some(win) => win.as_object()
            None => self.root_view.as_object()
          }
          @AppKit.ns_accessibility_post_notification_with_user_info(
            target_obj,
            note_name,
            Some(info.as_nsdictionary()),
          ) catch {
            _ => ()
          }
        }
        "true"
      }
    }
    "back_exit" => "true"
    _ => ""
  }
}
