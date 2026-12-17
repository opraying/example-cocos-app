///|
fn font_key_for_role(
  role : @UiHostCore.TextRole,
  explicit_size : Double,
  explicit_weight : @UiHostCore.FontWeight?,
) -> AppKitFontKey {
  let sz = if explicit_size > 0.0 {
    explicit_size
  } else {
    role.default_font_size()
  }
  let weight = match explicit_weight.unwrap_or(role.default_weight()) {
    Regular => 400
    Medium => 500
    Semibold => 600
    Bold => 700
  }
  let family = if role == Mono { "mono" } else { "" }
  { size_bits: sz.reinterpret_as_int64(), weight, family, italic: false, }
}

///|
fn refresh_text_style(node : AppKitNode) -> Unit {
  let key = font_key_for_role(node.text_role, node.font_size, node.font_weight)
  if appkit_node_is_label(node) {
    appkit_label_set_font(
      node,
      resolve_font(node.text_role, node.font_size, node.font_weight),
      key,
    )
    appkit_label_set_color(
      node,
      resolve_color(node.color),
      color_key=color_token_key(node.color),
    )
    sync_label_text(node)
    if node.last_w > 0.0 || node.last_h > 0.0 {
      layout_text_child(node, node.last_w, node.last_h)
    }
    return
  }
  guard node.field is Some(tf) else { return }
  node.font_key = key
  tf
  .as_nscontrol()
  .set_font(
    Some(resolve_font(node.text_role, node.font_size, node.font_weight)),
  )
  tf.set_text_color(Some(resolve_color(node.color)))
  sync_label_text(node)
  if (node.kind == Label || node.kind == Paragraph) &&
    (node.last_w > 0.0 || node.last_h > 0.0) {
    layout_text_child(node, node.last_w, node.last_h)
  }
}

///|
fn sync_segmented_selection(
  node : AppKitNode,
  seg : @AppKit.NSSegmentedControl,
) -> Unit {
  if node.selected_id.is_empty() {
    return
  }
  let mut target = -1L
  for i in 0..<node.items.length() {
    if node.items[i].0 == node.selected_id {
      target = i.to_int64()
      break
    }
  }
  if target >= 0L && seg.selected_segment() != target {
    node.applying.val = true
    seg.set_selected_segment(target)
    node.applying.val = false
  }
}

///|
fn AppKitSurface::try_open_popover(
  self : AppKitSurface,
  node : AppKitNode,
) -> Unit {
  guard node.popover is Some(pop) else { return }
  guard node.button is Some(btn) else { return }
  if pop.is_shown() {
    return
  }
  let anchor = btn.as_nsview()
  guard anchor.window() is Some(_) else { return }
  node.popover_prev_responder = match self.window {
    Some(win) => win.first_responder()
    None => None
  }
  node.popover_prev_focused_node = self.focused_node
  let w = if node.popover_width > 0.0 { node.popover_width } else { 240.0 }
  let h = if node.popover_height > 0.0 { node.popover_height } else { 120.0 }
  node.content_view.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
  pop.set_content_size(@CoreFoundation.CGSize::new(w, h))
  pop.show_relative_to_rect(
    anchor.bounds(),
    of_view=anchor,
    preferred_edge=@Foundation.NSRectEdge::max_y(),
  )
}

///|
fn AppKitSurface::restore_popover_focus(
  self : AppKitSurface,
  node : AppKitNode,
) -> Unit {
  let prev_resp = node.popover_prev_responder
  let prev_focus_id = node.popover_prev_focused_node
  node.popover_prev_responder = None
  node.popover_prev_focused_node = None
  if self.closed {
    return
  }
  guard self.window is Some(win) else { return }
  match prev_focus_id {
    Some(fid) =>
      match self.nodes.get(fid) {
        Some(target_node) => {
          let ok = win.make_first_responder(
            Some(focusable_responder(target_node)),
          )
          if ok {
            self.focused_node = Some(fid)
            return
          }
        }
        None => ()
      }
    None => ()
  }
  match prev_resp {
    Some(resp) => ignore(win.make_first_responder(Some(resp)))
    None => ()
  }
}

///|
fn AppKitSurface::swap_text_field_secure(
  self : AppKitSurface,
  node : AppKitNode,
  is_secure : Bool,
) -> Unit {
  if node.kind != TextField || node.secure_field == is_secure {
    return
  }
  node.secure_field = is_secure
  for sub in node.field_subs {
    sub.cancel()
  }
  node.field_subs.clear()
  let mut was_bezeled = true
  let mut was_bordered = false
  let mut was_draws_bg = true
  let mut old_bg : @AppKit.NSColor? = None
  let mut old_focus_ring = @AppKit.NSFocusRingType::default()
  let mut old_font : @AppKit.NSFont? = None
  let mut old_color : @AppKit.NSColor? = None
  let mut old_align = @AppKit.NSTextAlignment::left()
  let mut was_focused = self.focused_node == Some(node.id)
  let mut old_sel : (Int32, Int32)? = None
  match node.field {
    Some(old_tf) => {
      if old_tf.as_nsview().is_first_responder_or_field_editor() {
        was_focused = true
      }
      old_sel = old_tf.selection_range()
      was_bezeled = old_tf.is_bezeled()
      was_bordered = old_tf.is_bordered()
      was_draws_bg = old_tf.draws_background()
      old_bg = old_tf.background_color()
      old_focus_ring = old_tf.as_nsview().focus_ring_type()
      old_font = old_tf.as_nscontrol().font()
      old_color = old_tf.text_color()
      old_align = old_tf.as_nscontrol().alignment()
      old_tf.as_nsview().remove_from_superview()
    }
    None => ()
  }
  let new_tf = if is_secure {
    @AppKit.NSSecureTextField::new().as_nstextfield()
  } else {
    @AppKit.NSTextField::text_field_with_string("")
  }
  new_tf.set_bezeled(was_bezeled)
  new_tf.set_bordered(was_bordered)
  new_tf.set_draws_background(was_draws_bg)
  new_tf.set_background_color(old_bg)
  new_tf.as_nsview().set_focus_ring_type(old_focus_ring)
  ignore(
    new_tf
    .as_nsview()
    .set_first_mouse_behavior(
      if node.disabled {
        @AppKit.FirstMouseBehavior::Reject
      } else {
        @AppKit.FirstMouseBehavior::Accept
      },
    ),
  )
  if old_font is Some(f) {
    new_tf.as_nscontrol().set_font(Some(f))
  }
  if old_color is Some(c) {
    new_tf.set_text_color(Some(c))
  }
  new_tf.as_nscontrol().set_alignment(old_align)
  new_tf.as_nscontrol().set_enabled(!node.disabled)
  node.applying.val = true
  if !node.last_text_value.is_empty() {
    new_tf.set_text(node.last_text_value)
  }
  node.applying.val = false
  node.view.add_subview(new_tf.as_nsview())
  node.field = Some(new_tf)
  self.attach_text_field_callbacks(node.id, node, new_tf)
  sync_field_placeholder(node)
  ignore(
    new_tf
    .as_nsview()
    .set_can_become_key_view(
      if node.disabled {
        Some(false)
      } else if node.tab_index_override {
        Some(node.tab_index_focusable)
      } else {
        None
      },
    ),
  )
  self.sync_node_accessibility(node)
  self.key_view_loop_dirty = true
  let (fw, fh) = node_layout_size(node)
  sync_appkit_focus_ring_radius(
    node,
    clamp_appkit_corner_radius(node.corner_radius, fw, fh),
  )
  if node.last_w > 0.0 || node.last_h > 0.0 {
    layout_text_child(node, node.last_w, node.last_h)
  }
  if was_focused {
    self.focused_node = Some(node.id)
    match self.window {
      Some(win) =>
        ignore(win.make_first_responder(Some(new_tf.as_nsresponder())))
      None => ()
    }
    match old_sel {
      Some((loc, len)) => new_tf.set_selection_range(loc, len)
      None => ()
    }
  }
}

///|
fn sync_appkit_image_presentation(node : AppKitNode) -> Unit {
  guard node.image_view is Some(iv) else { return }
  let (scaling, gravity) = match node.image_fit {
    Contain =>
      (
        @AppKit.NSImageScaling::scale_proportionally_up_or_down(),
        @QuartzCore.k_ca_gravity_resize_aspect().unwrap_or("resizeAspect"),
      )
    Cover =>
      (
        @AppKit.NSImageScaling::scale_proportionally_up_or_down(),
        @QuartzCore.k_ca_gravity_resize_aspect_fill().unwrap_or(
          "resizeAspectFill",
        ),
      )
    Fill =>
      (
        @AppKit.NSImageScaling::scale_axes_independently(),
        @QuartzCore.k_ca_gravity_resize().unwrap_or("resize"),
      )
    Center =>
      (
        @AppKit.NSImageScaling::scale_none(),
        @QuartzCore.k_ca_gravity_center().unwrap_or("center"),
      )
  }
  iv.set_image_scaling(scaling)
  let view = iv.as_nsview()
  let clip = node.kind == Image ||
    node.image_fit == Cover ||
    node.clips_to_bounds
  view.set_clips_to_bounds(clip)
  match view.ensure_layer() {
    Some(layer) => {
      layer.set_contents_gravity(gravity)
      layer.set_masks_to_bounds(clip)
      if node.image_fit == Cover {
        iv.set_image(None)
        match node.loaded_image {
          Some(img) => {
            let scale = node_effective_scale(node, view)
            let cl = match node.cover_layer {
              Some(existing) => {
                if existing.superlayer() != Some(layer) {
                  layer.add_sublayer(existing)
                }
                existing
              }
              None => {
                let fresh = @QuartzCore.CALayer::layer()
                configure_decoration_layer(fresh, scale)
                layer.add_sublayer(fresh)
                node.cover_layer = Some(fresh)
                fresh
              }
            }
            @QuartzCore.CATransaction::without_actions(fn() {
              cl.set_contents_scale(scale)
              cl.set_contents_gravity(gravity)
              cl.set_masks_to_bounds(true)
              cl.set_frame_rect(
                0.0,
                0.0,
                node.last_w.max(0.0),
                node.last_h.max(0.0),
              )
              img.with_cg_image(fn(cg_opt) {
                match cg_opt {
                  Some(_) => cl.set_contents_cgimage(cg_opt)
                  None => cl.set_contents(Some(img.as_nsobject()))
                }
              })
            })
          }
          None =>
            match node.cover_layer {
              Some(cl) => {
                @QuartzCore.CATransaction::without_actions(fn() {
                  cl.remove_from_superlayer()
                })
                node.cover_layer = None
              }
              None => ()
            }
        }
      } else {
        match node.cover_layer {
          Some(cl) => {
            @QuartzCore.CATransaction::without_actions(fn() {
              cl.remove_from_superlayer()
            })
            node.cover_layer = None
          }
          None => ()
        }
        iv.set_image(node.loaded_image)
        if node.loaded_image is Some(_) && node.color != Primary {
          iv.set_content_tint_color(Some(resolve_color(node.color)))
        }
      }
    }
    None => {
      iv.set_image(node.loaded_image)
      if node.loaded_image is Some(_) && node.color != Primary {
        iv.set_content_tint_color(Some(resolve_color(node.color)))
      }
    }
  }
}

///|
fn AppKitSurface::set_prop(
  self : AppKitSurface,
  node_id : Int32,
  prop : @UiHostCore.HostProp,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  self.set_prop_on_node(node_id, node, prop)
}

///|
/// `NSSlider` clamps `doubleValue` into its current range, and a new node is
/// created with `[0, 1]`: a `num_value` that arrives before `min` / `max`
/// (the order `@UiKit.slider` emits them) would stick at the old bound and
/// render the knob at 0%. Re-apply the declared value once the range moves.
fn resync_slider_value(node : AppKitNode, sl : @AppKit.NSSlider) -> Unit {
  guard node.props.get("num_value") is Some(NumValue(v)) else { return }
  if sl.as_nscontrol().double_value() != v {
    node.applying.val = true
    sl.as_nscontrol().set_double_value(v)
    node.applying.val = false
  }
}

///|
fn AppKitSurface::set_prop_on_node(
  self : AppKitSurface,
  node_id : Int32,
  node : AppKitNode,
  prop : @UiHostCore.HostProp,
) -> Unit {
  node.props[prop.key()] = prop

  match prop {
    TestId(id_str) => {
      if !node.testid.is_empty() {
        match self.by_testid.get(node.testid) {
          Some(existing) if existing == node_id =>
            self.by_testid.remove(node.testid)
          _ => ()
        }
      }
      node.testid = id_str
      if !id_str.is_empty() {
        self.by_testid[id_str] = node_id
      }
    }
    Tooltip(tip) =>
      if tip.is_empty() {
        node.view.set_tool_tip(None)
      } else {
        node.view.set_tool_tip(Some(@Foundation.NSString::of(tip)))
      }
    Padding(insets) => {
      node.insets = insets
      if (
          node.kind == Label || node.kind == Paragraph || node.kind == TextField
        ) &&
        (node.last_w > 0.0 || node.last_h > 0.0) {
        layout_text_child(node, node.last_w, node.last_h)
      }
    }
    Align(a) =>
      if appkit_node_is_label(node) {
        appkit_label_set_alignment(node, resolve_text_alignment(a))
        sync_label_text(node)
      }
    Wrap(w) => {
      node.wrap_mode = w
      if node.kind == Label {
        sync_label_text(node)
        if node.last_w > 0.0 || node.last_h > 0.0 {
          layout_text_child(node, node.last_w, node.last_h)
        }
      }
    }
    Width(w) => if node.kind == Popover && w > 0.0 { node.popover_width = w }
    Height(h) => if node.kind == Popover && h > 0.0 { node.popover_height = h }
    Spacing(_)
    | Grow(_)
    | FlexGrow(_)
    | FlexShrink(_)
    | FillCross(_)
    | Justify(_)
    | MinWidth(_)
    | MaxWidth(_)
    | MinHeight(_)
    | MaxHeight(_)
    | GridColumns(_)
    | GridRows(_)
    | RowGap(_)
    | ColumnGap(_)
    | TitlebarSafeArea(_)
    | AnchorWidth(_) => ()
    Vertical(v) =>
      match node.slider {
        Some(sl) => sl.set_vertical(v)
        None => ()
      }
    Horizontal(h) =>
      if node.kind == Scroll {
        match node.scroll_view {
          Some(sv) => sv.set_scroll_axes(horizontal=h, vertical=!h)
          None => ()
        }
      }
    Surface(tok) =>
      if node.kind != Spacer && node.surface_token != tok {
        node.surface_token = tok
        apply_surface_and_chrome(node)
      }
    CornerRadius(r) =>
      if node.kind != Spacer {
        let had_cc = node.clip_container is Some(_)
        node.corner_radius = if r > 0.0 { r } else { 0.0 }
        node.corner_mask = all_ca_corners()
        sync_appkit_clipping_and_corners(node)
        if (node.clip_container is Some(_)) != had_cc {
          self.sync_overflow_hit_upward(node.id)
          if node.parent_id > 0 {
            self.sync_overflow_hit_upward(node.parent_id)
          }
        }
      }
    Border(b) =>
      if node.kind != Spacer && node.has_border != b {
        node.has_border = b
        apply_surface_and_chrome(node)
      }
    Variant(v) => {
      node.button_variant = v
      match node.button {
        Some(btn) if node.kind != RowButton && node.kind != Checkbox => {
          configure_button_variant(btn, v, is_menu=node.kind == MenuButton)
          refresh_button_tint(node)
        }
        _ => ()
      }
    }
    TextRole(role) => {
      node.text_role = role
      refresh_text_style(node)
    }
    FontSize(sz) => {
      node.font_size = sz
      if node.kind == Icon {
        ()
      } else if node.kind == Checkbox ||
        node.kind == Button ||
        node.kind == MenuButton ||
        node.kind == Popover {
        match node.button {
          Some(btn) => {
            let eff = if sz > 0.0 { sz } else { 13.0 }
            btn
            .as_nscontrol()
            .set_font(Some(@AppKit.NSFont::system_font_of_size(eff)))
          }
          None => ()
        }
      } else {
        refresh_text_style(node)
      }
    }
    FontWeight(w) => {
      node.font_weight = Some(w)
      refresh_text_style(node)
    }
    Color(c) => {
      node.color = c
      if node.kind == Icon {
        match node.image_view {
          Some(iv) => iv.set_content_tint_color(Some(resolve_color(c)))
          None => ()
        }
      } else if node.kind == Image {
        sync_appkit_image_presentation(node)
      } else if node.kind == Button ||
        node.kind == MenuButton ||
        node.kind == Popover ||
        node.kind == Checkbox {
        refresh_button_tint(node)
      } else {
        refresh_text_style(node)
      }
    }
    Selectable(sel) =>
      if appkit_node_is_label(node) {
        if sel {
          upgrade_label_to_field(node)
        }
        match node.field {
          Some(tf) => tf.set_selectable(sel)
          None => ()
        }
      }
    Text(txt) =>
      if appkit_node_is_label(node) {
        if node.label_text != txt {
          node.label_text = txt
          sync_label_text(node)
          if node.parent_id > 0 {
            self.mark_ancestor_row_button_ax_dirty(node_id)
          }
        }
      } else {
        match node.field {
          Some(tf) => if tf.text() != txt { tf.set_text(txt) }
          None => ()
        }
      }
    Title(t) =>
      if node.kind == Switch {
        match node.field {
          Some(tf) => {
            tf.set_text(t)
            tf.as_nsview().set_hidden(t.is_empty())
            if node.last_w > 0.0 || node.last_h > 0.0 {
              layout_switch_children(node, node.last_w, node.last_h)
            }
          }
          None => ()
        }
      } else {
        match node.button {
          Some(btn) => {
            node.button_title = t
            btn.set_title(t)
            if !node.button_symbol.is_empty() {
              configure_button_symbol(btn, node.button_symbol, !t.is_empty())
              refresh_button_tint(node)
            }
          }
          None => ()
        }
      }
    Value(v) =>
      match node.field {
        Some(tf) if node.kind == TextField || node.kind == SearchField => {
          node.applying.val = true
          if tf.set_text_unless_composing(v) {
            node.last_text_value = v
          }
          node.applying.val = false
        }
        Some(tf) => if tf.text() != v { tf.set_text(v) }
        None => ()
      }
    NumValue(v) => {
      match node.slider {
        Some(sl) =>
          if sl.as_nscontrol().double_value() != v {
            node.applying.val = true
            sl.as_nscontrol().set_double_value(v)
            node.applying.val = false
          }
        None => ()
      }
      match node.progress {
        Some(prog) => prog.set_double_value(v)
        None => ()
      }
    }
    Checked(b) => {
      let target_state = if b { 1L } else { 0L }
      if node.kind == Checkbox {
        match node.button {
          Some(btn) =>
            if btn.state() != target_state {
              node.applying.val = true
              btn.set_state(target_state)
              node.applying.val = false
            }
          None => ()
        }
      } else if node.kind == Switch {
        match node.switch_ {
          Some(sw) =>
            if sw.state() != target_state {
              node.applying.val = true
              sw.set_state(target_state)
              node.applying.val = false
            }
          None => ()
        }
      } else if node.kind == RefreshControl {
        match node.progress {
          Some(prog) => {
            prog.as_nsview().set_hidden(!b)
            if b {
              prog.start_animation()
            } else {
              prog.stop_animation()
            }
          }
          None => ()
        }
      }
    }
    Selected(sel_id) => {
      node.selected_id = sel_id
      match node.segmented {
        Some(seg) => sync_segmented_selection(node, seg)
        None => ()
      }
    }
    Min(v) => {
      node.slider_min = v
      match node.slider {
        Some(sl) => {
          sl.set_min_value(v)
          resync_slider_value(node, sl)
        }
        None => ()
      }
      match node.progress {
        Some(prog) => prog.set_min_value(v)
        None => ()
      }
    }
    Max(v) => {
      node.slider_max = v
      match node.slider {
        Some(sl) => {
          sl.set_max_value(v)
          resync_slider_value(node, sl)
        }
        None => ()
      }
      match node.progress {
        Some(prog) => prog.set_max_value(v)
        None => ()
      }
    }
    Step(s) => {
      node.slider_step = s
      match node.slider {
        Some(sl) => if s > 0.0 { sl.set_alt_increment_value(s) }
        None => ()
      }
    }
    Indeterminate(ind) =>
      match node.progress {
        Some(prog) => {
          prog.set_indeterminate(ind)
          if ind {
            prog.start_animation()
          } else {
            prog.stop_animation()
          }
        }
        None => ()
      }
    Placeholder(ph) =>
      if node.kind == TextField || node.kind == SearchField {
        node.placeholder_text = ph
        sync_field_placeholder(node)
      } else {
        match node.field {
          Some(tf) =>
            tf.set_placeholder_string(
              if ph.is_empty() {
                None
              } else {
                Some(@Foundation.NSString::of(ph))
              },
            )
          None => ()
        }
      }
    Symbol(sym) => {
      match node.image_view {
        Some(iv) =>
          if sym.is_empty() {
            iv.set_image(None)
          } else {
            match @AppKit.NSImage::image_with_system_symbol_name(sym) {
              Some(img) => {
                img.set_template(true)
                iv.set_image(Some(img))
                iv.set_content_tint_color(Some(resolve_color(node.color)))
              }
              None => iv.set_image(None)
            }
          }
        None => ()
      }
      match node.button {
        Some(btn) if node.kind != RowButton && node.kind != Checkbox => {
          node.button_symbol = sym
          configure_button_symbol(btn, sym, !node.button_title.is_empty())
          refresh_button_tint(node)
        }
        _ => ()
      }
    }
    Items(pairs) => {
      node.items = pairs
      match node.segmented {
        Some(seg) => {
          node.applying.val = true
          seg.set_segment_count(pairs.length().to_int64())
          for i in 0..<pairs.length() {
            seg.set_label(pairs[i].1, for_segment=i.to_int64())
          }
          node.applying.val = false
          sync_segmented_selection(node, seg)
        }
        None => ()
      }
    }
    Open(is_open) =>
      match node.popover {
        Some(pop) => {
          node.want_open = is_open
          if is_open {
            self.has_pending_popovers = true
          }
          if !is_open && pop.is_shown() {
            node.applying.val = true
            pop.perform_close()
            if pop.is_shown() {
              pop.close()
            }
            node.applying.val = false
            self.restore_popover_focus(node)
          }
        }
        None => ()
      }
    Disabled(d) => {
      node.disabled = d
      let enabled = !d
      if d {
        cancel_interactive_press_for_view(node.view)
        if node.is_pressed {
          node.is_pressed = false
          if !node.visuals_applied && node.pressed_surface != None {
            apply_surface_and_chrome(node)
          }
        }
      }
      match node.button {
        Some(btn) => btn.as_nscontrol().set_enabled(enabled)
        None => ()
      }
      match node.switch_ {
        Some(sw) => sw.as_nscontrol().set_enabled(enabled)
        None => ()
      }
      match node.segmented {
        Some(seg) => seg.as_nscontrol().set_enabled(enabled)
        None => ()
      }
      match node.slider {
        Some(sl) => sl.as_nscontrol().set_enabled(enabled)
        None => ()
      }
      match node.field {
        Some(tf) if node.kind == TextField || node.kind == SearchField =>
          tf.as_nscontrol().set_enabled(enabled)
        _ => ()
      }
      let fm = if d {
        @AppKit.FirstMouseBehavior::Reject
      } else {
        @AppKit.FirstMouseBehavior::Accept
      }
      match node.kind {
        RowButton
        | Button
        | Checkbox
        | Segmented
        | Slider
        | MenuButton
        | Popover
        | SearchField
        | Custom(_) => ignore(node.view.set_first_mouse_behavior(fm))
        Switch =>
          match node.switch_ {
            Some(sw) => ignore(sw.as_nsview().set_first_mouse_behavior(fm))
            None => ()
          }
        TextField =>
          match node.field {
            Some(tf) => ignore(tf.as_nsview().set_first_mouse_behavior(fm))
            None => ()
          }
        Root | VStack | HStack | ZStack | Grid | Spacer | Image =>
          if node.pan_enabled {
            ignore(node.view.set_first_mouse_behavior(fm))
          }
        _ => ()
      }
      sync_node_alpha(node)
      ignore(
        focusable_view(node).set_can_become_key_view(
          if d {
            Some(false)
          } else if node.tab_index_override {
            Some(node.tab_index_focusable)
          } else {
            None
          },
        ),
      )
      self.sync_node_accessibility(node)
      self.key_view_loop_dirty = true
    }
    Opacity(op) => {
      let clamped = if op < 0.0 { 0.0 } else if op > 1.0 { 1.0 } else { op }
      node.opacity = clamped
      sync_node_alpha(node)
      let next_opaque = node_compute_bg_opaque(node)
      if next_opaque != node.bg_opaque {
        node.bg_opaque = next_opaque
        if !node.shadows_spec.is_empty() {
          sync_appkit_shadows(node)
        }
      }
    }
    TranslateX(tx) => {
      let changed = node.translate_x != tx
      node.translate_x = tx
      node.transform_ops = []
      apply_node_transform(node)
      if changed && node.parent_id > 0 {
        self.sync_overflow_hit_upward(node.parent_id)
      }
    }
    TranslateY(ty) => {
      let changed = node.translate_y != ty
      node.translate_y = ty
      node.transform_ops = []
      apply_node_transform(node)
      if changed && node.parent_id > 0 {
        self.sync_overflow_hit_upward(node.parent_id)
      }
    }
    ScaleX(sx) => {
      node.scale_x = sx
      node.transform_ops = []
      apply_node_transform(node)
    }
    ScaleY(sy) => {
      node.scale_y = sy
      node.transform_ops = []
      apply_node_transform(node)
    }
    ImageSource(src) =>
      match node.image_view {
        Some(_) => {
          let loaded : @AppKit.NSImage? = match src {
            FilePath(path) =>
              if path.is_empty() {
                None
              } else {
                let url = @Foundation.NSURL::file_url_with_path(path)
                @AppKit.NSImage::new_with_contents_of_url(url)
              }
            RawBytes(data) =>
              if data.length() == 0 {
                None
              } else {
                @AppKit.NSImage::from_bytes(data)
              }
            Symbol(sym) =>
              if sym.is_empty() {
                None
              } else {
                match @AppKit.NSImage::image_with_system_symbol_name(sym) {
                  Some(img) => {
                    img.set_template(true)
                    Some(img)
                  }
                  None => None
                }
              }
          }
          match loaded {
            Some(img) => {
              let sz = img.size()
              node.image_intrinsic_w = sz.width
              node.image_intrinsic_h = sz.height
              node.loaded_image = Some(img)
            }
            None => {
              node.image_intrinsic_w = 0.0
              node.image_intrinsic_h = 0.0
              node.loaded_image = None
            }
          }
          sync_appkit_image_presentation(node)
        }
        None => ()
      }
    ImageFit(fit) => {
      node.image_fit = fit
      node.last_applied_eff_radius = -1.0
      sync_appkit_image_presentation(node)
      sync_appkit_clipping_and_corners(node)
    }
    HoverEnabled(en) => {
      node.hover_enabled = en
      self.sync_hover_tracking(node)
    }
    PanEnabled(en) => {
      node.pan_enabled = en
      match node.kind {
        Root | VStack | HStack | ZStack | Grid | Spacer | Image =>
          if en {
            ignore(
              node.view.set_first_mouse_behavior(
                if node.disabled {
                  @AppKit.FirstMouseBehavior::Reject
                } else {
                  @AppKit.FirstMouseBehavior::Accept
                },
              ),
            )
            set_view_pan_handler(
              node.view,
              Some(fn(ev) {
                match self.nodes.get(node_id) {
                  Some(n) =>
                    match ev {
                      PointerUp(_, _, _) | PointerCancel =>
                        self.emit_event(node_id, ev)
                      _ => if !n.disabled { self.emit_event(node_id, ev) }
                    }
                  None => ()
                }
              }),
            )
          } else {
            set_view_pan_handler(node.view, None)
            ignore(
              node.view.set_first_mouse_behavior(
                @AppKit.FirstMouseBehavior::PropagateToSuperview,
              ),
            )
          }
        Custom(_) =>
          if en {
            ignore(
              node.view.set_first_mouse_behavior(
                if node.disabled {
                  @AppKit.FirstMouseBehavior::Reject
                } else {
                  @AppKit.FirstMouseBehavior::Accept
                },
              ),
            )
            let vkey = node.view.as_object().raw_ptr().addr()
            if !interactive_view_handlers.contains(vkey) {
              set_view_pan_handler(
                node.view,
                Some(fn(ev) {
                  match self.nodes.get(node_id) {
                    Some(n) =>
                      match ev {
                        PointerUp(_, _, _) | PointerCancel =>
                          self.emit_event(node_id, ev)
                        _ => if !n.disabled { self.emit_event(node_id, ev) }
                      }
                    None => ()
                  }
                }),
              )
            }
          } else {
            set_view_pan_handler(node.view, None)
          }
        _ => ()
      }
    }
    PressedSurface(tok) => {
      node.pressed_surface = tok
      if node.is_pressed && !node.visuals_applied {
        apply_surface_and_chrome(node)
      }
    }
    HoverSurface(tok) => {
      node.hover_surface = tok
      self.sync_hover_tracking(node)
      if node.is_hovered && !node.visuals_applied {
        apply_surface_and_chrome(node)
      }
    }
    PressedOpacity(op) => {
      let clamped = if op < 0.0 { 0.0 } else if op > 1.0 { 1.0 } else { op }
      node.pressed_opacity = clamped
      if node.is_pressed {
        sync_node_alpha(node)
      }
    }
    PanThreshold(_)
    | PanAxis(_)
    | PanCapture(_)
    | PanCancelable(_)
    | Sticky(_)
    | ScrollOffsetX(_)
    | ScrollOffsetY(_)
    | ClassName(_)
    | Chrome(_) => ()
    CustomProp(ck, Str(raw)) =>
      if ck == "__rich_resolved" && raw != node.rich_raw {
        node.rich_raw = raw
        node.rich_runs.clear()
        if !raw.is_empty() {
          for r in @UiHostCore.decode_resolved_rich_runs(raw) {
            let fam = if r.font_family.is_empty() {
              None
            } else {
              Some(r.font_family)
            }
            let rfont = self.resolve_cached_font(
              r.font_size,
              r.font_weight,
              fam,
              r.italic,
            )
            let fg_col : @AppKit.NSColor? = if r.fg_a > 0 {
              Some(
                rgba_to_nscolor(
                  @TailwindTokens.RgbaColor::rgba(
                    r.fg_r,
                    r.fg_g,
                    r.fg_b,
                    a=r.fg_a,
                  ),
                ),
              )
            } else {
              None
            }
            let bg_col : @AppKit.NSColor? = if r.bg_a > 0 {
              Some(
                rgba_to_nscolor(
                  @TailwindTokens.RgbaColor::rgba(
                    r.bg_r,
                    r.bg_g,
                    r.bg_b,
                    a=r.bg_a,
                  ),
                ),
              )
            } else {
              None
            }
            node.rich_runs.push({
              text: r.text,
              font: rfont,
              color: fg_col,
              bg_color: bg_col,
              decoration: r.decoration,
              letter_spacing: r.letter_spacing,
              text_transform: r.text_transform,
            })
          }
        }
        sync_label_text(node)
      } else if ck == "role" {
        if node.aria_role != raw {
          node.aria_role = raw
          self.sync_node_accessibility(node)
        }
      } else if ck == "aria-label" || ck == "aria_label" {
        if node.aria_label != raw {
          node.aria_label = raw
          self.sync_node_accessibility(node)
          if node.parent_id > 0 {
            self.mark_ancestor_row_button_ax_dirty(node_id)
          }
        }
      } else if ck == "aria-checked" || ck == "aria_checked" {
        if node.aria_checked != raw {
          node.aria_checked = raw
          self.sync_node_accessibility(node)
        }
      } else if ck == "aria-selected" || ck == "aria_selected" {
        if node.aria_selected != raw {
          node.aria_selected = raw
          self.sync_node_accessibility(node)
        }
      } else if ck == "input_wheel" {
        match @UiHostCore.WheelCapture::from_token(raw) {
          Some(w) => set_view_input_wheel(node.view, w)
          None => ()
        }
      } else if ck == "cursor" {
        node.prop_cursor_mode = @FabricStyle.parse_cursor_mode(raw)
        sync_appkit_cursor(node)
      } else if ck == "drag_cursor" {
        node.drag_cursor_mode = @FabricStyle.parse_cursor_mode(raw)
        sync_appkit_cursor(node)
      }
    CustomProp(ck, Bool(b)) =>
      if ck == "__window_drag" {
        set_view_window_drag(node.view, b)
      } else if ck == "__secure" {
        self.swap_text_field_secure(node, b)
      } else if ck == "input_enabled" {
        if b {
          set_view_input_handler(
            node.view,
            Some(fn(ev) {
              match self.nodes.get(node_id) {
                Some(n) => if !n.disabled { self.emit_event(node_id, ev) }
                None => ()
              }
            }),
          )
        } else {
          set_view_input_handler(node.view, None)
        }
      } else if ck == "zoom_enabled" {
        node.zoom_enabled = b
        let zview = if node.kind == Scroll {
          node.content_view
        } else {
          node.view
        }
        if b {
          set_view_zoom_handler(
            zview,
            Some(fn(ev) {
              match self.nodes.get(node_id) {
                Some(n) => if !n.disabled { self.emit_event(node_id, ev) }
                None => ()
              }
            }),
          )
        } else {
          set_view_zoom_handler(zview, None)
        }
      } else if ck == "aria-checked" || ck == "aria_checked" {
        let s = if b { "true" } else { "false" }
        if node.aria_checked != s {
          node.aria_checked = s
          self.sync_node_accessibility(node)
        }
      } else if ck == "aria-selected" || ck == "aria_selected" {
        let s = if b { "true" } else { "false" }
        if node.aria_selected != s {
          node.aria_selected = s
          self.sync_node_accessibility(node)
        }
      }
    CustomProp(_, _) => ()
  }
}

///|
fn AppKitSurface::set_listener(
  self : AppKitSurface,
  node_id : Int32,
  listener : ((@UiHostCore.HostEvent) -> Unit)?,
) -> Unit {
  match self.nodes.get(node_id) {
    Some(node) => node.listener = listener
    None => ()
  }
}
