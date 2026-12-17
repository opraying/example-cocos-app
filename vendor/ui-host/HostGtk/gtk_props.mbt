///|
fn GtkSurface::rebuild_segmented_items(
  node : GtkNode,
  box_ : @Gtk.Box,
  buttons : Array[(String, @Gtk.ToggleButton)],
  items : Array[(String, String)],
) -> Unit {
  for sub in node.item_subs {
    sub.cancel()
  }
  node.item_subs.clear()
  buttons.clear()
  clear_box_children(box_)
  let prev = node.syncing
  node.syncing = true
  let mut first_btn : @Gtk.ToggleButton? = None
  for pair in items {
    let item_id = pair.0
    let item_label = pair.1
    let tb = @Gtk.ToggleButton::new_with_label(item_label)
    match first_btn {
      Some(fb) => tb.set_group(Some(fb))
      None => first_btn = Some(tb)
    }
    if item_id == node.selected {
      tb.set_active(true)
    }
    let sub = tb
      .connect_toggled(fn(btn) {
        if btn.active() {
          node.emit(ChangeStr(item_id))
        }
      })
      .to_subscription(tb)
    node.item_subs.push(sub)
    box_.append(tb)
    buttons.push((item_id, tb))
  }
  node.syncing = prev
}

///|
fn GtkSurface::rebuild_menu_items(
  node : GtkNode,
  pop : @Gtk.Popover,
  menu_box : @Gtk.Box,
  items : Array[(String, String)],
) -> Unit {
  for sub in node.item_subs {
    sub.cancel()
  }
  node.item_subs.clear()
  clear_box_children(menu_box)
  for pair in items {
    let item_id = pair.0
    let item_label = pair.1
    let btn = @Gtk.Button::new_with_label(item_label)
    btn.add_css_class("flat")
    btn.set_halign(@Gtk.Align::Fill)
    let sub = btn
      .connect_clicked(fn(_b) {
        pop.popdown()
        node.emit(ChangeStr(item_id))
      })
      .to_subscription(btn)
    node.item_subs.push(sub)
    menu_box.append(btn)
  }
}

///|
fn GtkSurface::set_prop(
  self : GtkSurface,
  id : Int32,
  prop : @UiHostCore.HostProp,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  self.apply_prop_to_node(id, node, prop)
}

///|
#inline(never)
fn GtkSurface::apply_prop_to_node(
  self : GtkSurface,
  id : Int32,
  node : GtkNode,
  prop : @UiHostCore.HostProp,
) -> Unit {
  let outer = node.outer_widget()
  match prop {
    Padding(insets) =>
      match node.widget {
        WLabel(_) => {
          node.leaf_pad_w = insets.left + insets.right
          node.leaf_pad_h = insets.top + insets.bottom
        }
        _ => ()
      }
    Spacing(_)
    | Grow(_)
    | FlexGrow(_)
    | FlexShrink(_)
    | FillCross(_)
    | Justify(_)
    | Wrap(_)
    | Width(_)
    | Height(_)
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
    Align(a) =>
      match node.widget {
        WLabel(lbl) => {
          let (xalign, just) = match a {
            Start | Stretch => (0.0F, @Gtk.Justification::Left)
            Center => (0.5F, @Gtk.Justification::Center)
            End => (1.0F, @Gtk.Justification::Right)
          }
          lbl.set_xalign(xalign)
          lbl.set_justify(just)
        }
        _ => ()
      }
    Vertical(v) =>
      match node.widget {
        WSeparator(sep) =>
          sep.set_orientation(
            if v {
              @Gtk.Orientation::Vertical
            } else {
              @Gtk.Orientation::Horizontal
            },
          )
        _ => ()
      }
    Horizontal(h) =>
      match node.widget {
        WScroll(sw, _) =>
          if h {
            sw.set_policy(@Gtk.PolicyType::Automatic, @Gtk.PolicyType::Never)
          } else {
            sw.set_policy(@Gtk.PolicyType::Never, @Gtk.PolicyType::Automatic)
          }
        _ => ()
      }
    Surface(tok) => {
      let target = match node.widget {
        WPopover(_, pop, _) => pop.as_gtk_widget()
        _ => outer
      }
      node.surface_class = replace_css_class(
        target,
        node.surface_class,
        surface_css_class(tok),
      )
    }
    CornerRadius(r) => {
      let target = match node.widget {
        WPopover(_, pop, _) => pop.as_gtk_widget()
        _ => outer
      }
      node.radius_class = replace_css_class(
        target,
        node.radius_class,
        radius_css_class(r),
      )
      match node.widget {
        WFixed(_) | WRowButton(_, _) =>
          target.set_overflow(
            if r > 0.0 {
              @Gtk.Overflow::Hidden
            } else {
              @Gtk.Overflow::Visible
            },
          )
        _ => ()
      }
    }
    Border(flag) =>
      if flag {
        outer.add_css_class("uin-border")
      } else {
        outer.remove_css_class("uin-border")
      }
    Variant(v) => apply_button_variant(node, outer, v)
    TextRole(r) =>
      node.role_class = replace_css_class(
        outer,
        node.role_class,
        Some(text_role_css_class(r)),
      )
    FontSize(sz) =>
      match node.widget {
        WImage(_, img, area) =>
          if sz > 0.0 {
            img.set_pixel_size(sz.to_int())
            area.set_content_width(sz.ceil().to_int())
            area.set_content_height(sz.ceil().to_int())
          } else {
            img.set_pixel_size(-1)
            area.set_content_width(16)
            area.set_content_height(16)
          }
        _ => gtk_apply_font_size(node, id, sz)
      }
    FontWeight(w) =>
      node.weight_class = replace_css_class(
        outer,
        node.weight_class,
        Some(font_weight_css_class(w)),
      )
    Color(c) =>
      node.color_class = replace_css_class(
        outer,
        node.color_class,
        Some(color_token_css_class(c)),
      )
    Selectable(sel) =>
      match node.widget {
        WLabel(lbl) => lbl.set_selectable(sel)
        _ => ()
      }
    Text(t) =>
      match node.widget {
        WLabel(lbl) => lbl.set_text(t)
        _ => ()
      }
    Title(t) => {
      node.title = t
      match node.widget {
        WButton(btn) | WPopover(btn, _, _) =>
          sync_button_chrome(btn, node.title, node.symbol)
        WMenuButton(mb, _, _) =>
          sync_menu_button_chrome(mb, node.title, node.symbol)
        WCheckbox(cb) => cb.set_label(Some(t))
        WSwitch(_, _, lbl) => {
          lbl.set_text(t)
          lbl.set_visible(!t.is_empty())
        }
        _ => ()
      }
    }
    Value(v) => {
      let prev = node.syncing
      node.syncing = true
      match node.widget {
        WSearchField(se) => if se.text() != v { se.set_text(v) }
        WTextField(e) => if e.text() != v { e.set_text(v) }
        _ => ()
      }
      node.syncing = prev
    }
    NumValue(v) => {
      node.num_val = v
      match node.widget {
        WSlider(scale) => {
          let prev = node.syncing
          node.syncing = true
          scale.set_value(clamp_double(v, node.min_val, node.max_val))
          node.syncing = prev
        }
        WProgress(pb) => sync_progress_fraction(node, pb)
        _ => ()
      }
    }
    Checked(b) => {
      let prev = node.syncing
      node.syncing = true
      match node.widget {
        WCheckbox(cb) => if cb.active() != b { cb.set_active(b) }
        WSwitch(_, sw, _) => {
          if sw.active() != b {
            sw.set_active(b)
          }
          if sw.state() != b {
            sw.set_state(b)
          }
        }
        WRowButton(btn, _) =>
          if b {
            btn.add_css_class("uin-row-button-selected")
          } else {
            btn.remove_css_class("uin-row-button-selected")
          }
        WRefresh(sp) => {
          sp.set_visible(b)
          sp.set_spinning(b)
        }
        _ => ()
      }
      node.syncing = prev
    }
    Selected(sel) => {
      node.selected = sel
      match node.widget {
        WSegmented(_, buttons) => {
          let prev = node.syncing
          node.syncing = true
          for pair in buttons {
            let should_active = pair.0 == sel
            if pair.1.active() != should_active {
              pair.1.set_active(should_active)
            }
          }
          node.syncing = prev
        }
        _ => ()
      }
    }
    Min(v) => {
      node.min_val = v
      match node.widget {
        WSlider(scale) => sync_scale_range(node, scale)
        WProgress(pb) => sync_progress_fraction(node, pb)
        _ => ()
      }
    }
    Max(v) => {
      node.max_val = v
      match node.widget {
        WSlider(scale) => sync_scale_range(node, scale)
        WProgress(pb) => sync_progress_fraction(node, pb)
        _ => ()
      }
    }
    Step(v) => {
      node.step_val = v
      match node.widget {
        WSlider(scale) => sync_scale_range(node, scale)
        _ => ()
      }
    }
    Indeterminate(ind) => {
      node.indeterminate = ind
      match node.widget {
        WProgress(pb) =>
          if ind {
            start_progress_pulse(node, pb)
          } else {
            stop_progress_pulse(node)
            sync_progress_fraction(node, pb)
          }
        _ => ()
      }
    }
    Placeholder(ph) => {
      let opt = if ph.is_empty() { None } else { Some(ph) }
      match node.widget {
        WSearchField(se) => se.set_placeholder_text(opt)
        WTextField(e) => e.set_placeholder_text(opt)
        _ => ()
      }
    }
    Symbol(sym) => {
      node.symbol = sym
      match node.widget {
        WImage(_, img, area) => gtk_image_set_symbol(img, area, sym)
        WButton(btn) | WPopover(btn, _, _) =>
          sync_button_chrome(btn, node.title, node.symbol)
        WMenuButton(mb, _, _) =>
          sync_menu_button_chrome(mb, node.title, node.symbol)
        _ => ()
      }
    }
    Items(items) =>
      match node.widget {
        WSegmented(box_, buttons) =>
          GtkSurface::rebuild_segmented_items(node, box_, buttons, items)
        WMenuButton(_, pop, menu_box) =>
          GtkSurface::rebuild_menu_items(node, pop, menu_box, items)
        _ => ()
      }
    Open(is_open) =>
      match node.widget {
        WPopover(_, pop, _) => {
          let prev = node.syncing
          node.syncing = true
          if is_open {
            pop.popup()
          } else {
            pop.popdown()
          }
          node.syncing = prev
        }
        _ => ()
      }
    Disabled(d) => outer.set_sensitive(!d)
    TestId(tid) => {
      if !node.testid.is_empty() {
        match self.testids.get(node.testid) {
          Some(existing) if existing == id => self.testids.remove(node.testid)
          _ => ()
        }
      }
      node.testid = tid
      if !tid.is_empty() {
        self.testids[tid] = id
        outer.set_name(tid)
      }
    }
    Tooltip(tip) =>
      outer.set_tooltip_text(if tip.is_empty() { None } else { Some(tip) })
    Opacity(op) => {
      node.model_opacity = clamp_double(op, 0.0, 1.0)
      if node.pres_opacity is None {
        outer.set_opacity(node.model_opacity)
      }
    }
    TranslateX(tx) => {
      node.translate_x = tx
      self.apply_node_frame(node)
    }
    TranslateY(ty) => {
      node.translate_y = ty
      self.apply_node_frame(node)
    }
    ScaleX(sx) => {
      node.scale_x = sx
      self.apply_node_frame(node)
    }
    ScaleY(sy) => {
      node.scale_y = sy
      self.apply_node_frame(node)
    }
    ImageSource(src) =>
      match node.widget {
        WPicture(_, pic, area) =>
          match src {
            FilePath(p) => {
              ignore(gtk_holder_show_symbol(pic.as_gtk_widget(), area, ""))
              pic.set_filename(if p.is_empty() { None } else { Some(p) })
            }
            RawBytes(bytes) => {
              ignore(gtk_holder_show_symbol(pic.as_gtk_widget(), area, ""))
              let tex : @Gdk.Texture? = Some(
                @Gdk.Texture::new_from_bytes(bytes),
              ) catch {
                _ => None
              }
              match tex {
                Some(t) => pic.set_paintable(Some(t))
                None => pic.set_paintable(None)
              }
            }
            Symbol(sym) =>
              gtk_picture_set_symbol(
                pic,
                area,
                sym,
                node.frame_w.min(node.frame_h),
              )
          }
        _ => ()
      }
    ImageFit(fit) =>
      match node.widget {
        WPicture(_, pic, _) => {
          let cf = match fit {
            Contain => @Gtk.ContentFit::Contain
            Cover => @Gtk.ContentFit::Cover
            Fill => @Gtk.ContentFit::Fill
            Center => @Gtk.ContentFit::ScaleDown
          }
          pic.set_content_fit(cf)
        }
        _ => ()
      }
    HoverEnabled(en) => {
      node.hover_enabled = en
      sync_gtk_tracked_controllers(node)
    }
    PanEnabled(en) => {
      node.pan_enabled = en
      sync_gtk_tracked_controllers(node)
    }
    PanThreshold(th) => node.pan_threshold = th
    PanCapture(cap) => node.pan_capture = cap
    PanAxis(_)
    | PanCancelable(_)
    | PressedSurface(_)
    | HoverSurface(_)
    | PressedOpacity(_)
    | Sticky(_)
    | ScrollOffsetX(_)
    | ScrollOffsetY(_)
    | ClassName(_)
    | Chrome(_) => ()
    CustomProp("input_enabled", Bool(en)) => {
      node.input_enabled = en
      sync_gtk_input_controllers(node)
    }
    CustomProp("input_wheel", Str(raw)) => {
      node.input_wheel = @UiHostCore.WheelCapture::from_token(raw).unwrap_or(
        Horizontal,
      )
      match node.input {
        Some(s) => s.set_wheel_capture(node.input_wheel)
        None => ()
      }
    }
    CustomProp("cursor", Str(raw)) =>
      node
      .outer_widget()
      .set_cursor_from_name(
        match @FabricStyle.parse_cursor_mode(raw) {
          Some(cm) => Some(cm.to_css())
          None => None
        },
      )
    CustomProp(key, val) =>
      // `UiKitSystem.secure_field`: a TextField carrying `__secure`.
      if key == "__secure" && val is Bool(secure) {
        match node.widget {
          WTextField(e) => e.set_visibility(!secure)
          _ => ()
        }
      }
  }
}

///|
fn gtk_rgba_css(c : @TailwindTokens.RgbaColor) -> String {
  let a = c.a().to_double() / 255.0
  "rgba(\{c.r()}, \{c.g()}, \{c.b()}, \{a})"
}

///|
fn gtk_border_from_visuals(
  border_sides : @TailwindTokens.BorderSides?,
) -> (Double, @TailwindTokens.RgbaColor)? {
  match border_sides {
    Some(bs) => {
      let w = bs.top_width
        .max(bs.right_width)
        .max(bs.bottom_width)
        .max(bs.left_width)
      if w > 0.0 {
        let color_u32 = if bs.top_width > 0.0 {
          bs.top_color
        } else if bs.right_width > 0.0 {
          bs.right_color
        } else if bs.bottom_width > 0.0 {
          bs.bottom_color
        } else {
          bs.left_color
        }
        Some((w, @TailwindTokens.RgbaColor::from_u32(color_u32)))
      } else {
        None
      }
    }
    None => None
  }
}

///|
fn ensure_gtk_focus_controller(node : GtkNode, widget : @Gtk.Widget) -> Unit {
  if node.focus_ctrl is Some(_) {
    return
  }
  let ctrl = @Gtk.EventControllerFocus::new()
  let s_enter = ctrl
    .connect_enter(fn(_c) { node.emit(Focus(true)) })
    .to_subscription(ctrl)
  let s_leave = ctrl
    .connect_leave(fn(_c) { node.emit(Focus(false)) })
    .to_subscription(ctrl)
  node.focus_subs.push(s_enter)
  node.focus_subs.push(s_leave)
  widget.add_controller(ctrl)
  node.focus_ctrl = Some(ctrl)
}

///|
fn sync_gtk_tracked_controllers(node : GtkNode) -> Unit {
  let w = node.outer_widget()
  let want_hover = node.hover_enabled ||
    (node.tracked_states & @UiHostCore.TRACKED_STATE_HOVERED) != 0U
  if want_hover {
    if node.motion_ctrl is None {
      let ctrl = @Gtk.EventControllerMotion::new()
      let s_enter = ctrl
        .connect_enter(fn(_c, _x, _y) { node.emit(Hover(true)) })
        .to_subscription(ctrl)
      let s_leave = ctrl
        .connect_leave(fn(_c) { node.emit(Hover(false)) })
        .to_subscription(ctrl)
      node.motion_subs.push(s_enter)
      node.motion_subs.push(s_leave)
      w.add_controller(ctrl)
      node.motion_ctrl = Some(ctrl)
    }
  } else {
    for sub in node.motion_subs {
      sub.cancel()
    }
    node.motion_subs.clear()
    match node.motion_ctrl {
      Some(ctrl) => {
        w.remove_controller(ctrl)
        node.motion_ctrl = None
      }
      None => ()
    }
  }
  if (node.tracked_states & @UiHostCore.TRACKED_STATE_FOCUSED) != 0U {
    ensure_gtk_focus_controller(node, w)
  }
  let want_press = (node.tracked_states & @UiHostCore.TRACKED_STATE_PRESSED) !=
    0U
  if want_press {
    if node.click_ctrl is None {
      let ctrl = @Gtk.GestureClick::new()
      let s_press = ctrl
        .connect_pressed(fn(_g, _n, _x, _y) {
          node.press_cancelled = false
          node.emit(PressIn)
        })
        .to_subscription(ctrl)
      let s_rel = ctrl
        .connect_released(fn(_g, _n, _x, _y) { node.emit(PressOut) })
        .to_subscription(ctrl)
      let s_cancel = ctrl
        .connect_cancel(fn(_g, _seq) {
          node.press_cancelled = true
          node.emit(PointerCancel)
        })
        .to_subscription(ctrl)
      let s_stop = ctrl
        .connect_stopped(fn(_g) { node.emit(PressOut) })
        .to_subscription(ctrl)
      let s_unpaired = ctrl
        .connect_unpaired_release(fn(_g, _x, _y, _btn, _seq) {
          node.emit(PressOut)
        })
        .to_subscription(ctrl)
      node.click_subs.push(s_press)
      node.click_subs.push(s_rel)
      node.click_subs.push(s_cancel)
      node.click_subs.push(s_stop)
      node.click_subs.push(s_unpaired)
      w.add_controller(ctrl)
      node.click_ctrl = Some(ctrl)
    }
  } else {
    for sub in node.click_subs {
      sub.cancel()
    }
    node.click_subs.clear()
    match node.click_ctrl {
      Some(ctrl) => {
        w.remove_controller(ctrl)
        node.click_ctrl = None
      }
      None => ()
    }
  }
  if node.pan_enabled {
    if node.drag_ctrl is None {
      let drag = @Gtk.GestureDrag::new()
      let start_x = Ref(0.0)
      let start_y = Ref(0.0)
      let s_begin = drag
        .connect_drag_begin(fn(g, sx, sy) {
          start_x.val = sx
          start_y.val = sy
          node.press_cancelled = false
          node.emit(PointerDown(sx, sy, g.current_event_time().to_double()))
        })
        .to_subscription(drag)
      let s_update = drag
        .connect_drag_update(fn(g, ox, oy) {
          let threshold = if node.pan_threshold > 0.0 {
            node.pan_threshold
          } else {
            10.0
          }
          if ox.abs() >= threshold || oy.abs() >= threshold {
            node.press_cancelled = true
            ignore(g.set_state(@Gtk.EventSequenceState::Claimed))
          } else if node.pan_capture {
            ignore(g.set_state(@Gtk.EventSequenceState::Claimed))
          }
          node.emit(
            PointerMove(
              start_x.val + ox,
              start_y.val + oy,
              g.current_event_time().to_double(),
            ),
          )
        })
        .to_subscription(drag)
      let s_end = drag
        .connect_drag_end(fn(g, ox, oy) {
          node.emit(
            PointerUp(
              start_x.val + ox,
              start_y.val + oy,
              g.current_event_time().to_double(),
            ),
          )
        })
        .to_subscription(drag)
      let s_cancel = drag
        .connect_cancel(fn(_g, _seq) {
          node.press_cancelled = true
          node.emit(PointerCancel)
        })
        .to_subscription(drag)
      node.drag_subs.push(s_begin)
      node.drag_subs.push(s_update)
      node.drag_subs.push(s_end)
      node.drag_subs.push(s_cancel)
      w.add_controller(drag)
      node.drag_ctrl = Some(drag)
    }
  } else {
    for sub in node.drag_subs {
      sub.cancel()
    }
    node.drag_subs.clear()
    match node.drag_ctrl {
      Some(drag) => {
        w.remove_controller(drag)
        node.drag_ctrl = None
      }
      None => ()
    }
  }
}

///|
fn cleanup_gtk_node_tracked_and_css(node : GtkNode) -> Unit {
  let w = node.outer_widget()
  gtk_input_teardown(node)
  match node.font_css_provider {
    Some(prov) => {
      @Gtk.StyleContext::remove_provider_for_display(w.display(), prov)
      node.font_css_provider = None
      node.last_font_css = ""
    }
    None => ()
  }
  for sub in node.motion_subs {
    sub.cancel()
  }
  node.motion_subs.clear()
  match node.motion_ctrl {
    Some(ctrl) => {
      w.remove_controller(ctrl)
      node.motion_ctrl = None
    }
    None => ()
  }
  for sub in node.focus_subs {
    sub.cancel()
  }
  node.focus_subs.clear()
  match node.focus_ctrl {
    Some(ctrl) => {
      w.remove_controller(ctrl)
      node.focus_ctrl = None
    }
    None => ()
  }
  for sub in node.click_subs {
    sub.cancel()
  }
  node.click_subs.clear()
  match node.click_ctrl {
    Some(ctrl) => {
      w.remove_controller(ctrl)
      node.click_ctrl = None
    }
    None => ()
  }
  for sub in node.drag_subs {
    sub.cancel()
  }
  node.drag_subs.clear()
  match node.drag_ctrl {
    Some(drag) => {
      w.remove_controller(drag)
      node.drag_ctrl = None
    }
    None => ()
  }
  match node.node_css_provider {
    Some(prov) => {
      let target = match node.widget {
        WPopover(_, pop, _) => pop.as_gtk_widget()
        _ => w
      }
      @Gtk.StyleContext::remove_provider_for_display(target.display(), prov)
      node.node_css_provider = None
      node.last_visual_css = ""
    }
    None => ()
  }
}

///|
fn GtkSurface::set_tracked_states(
  self : GtkSurface,
  id : Int32,
  mask : UInt32,
) -> Unit {
  match self.nodes.get(id) {
    Some(node) =>
      if node.tracked_states != mask {
        node.tracked_states = mask
        sync_gtk_tracked_controllers(node)
      }
    None => ()
  }
}

///|
fn GtkSurface::apply_visuals(
  self : GtkSurface,
  id : Int32,
  visuals : @FabricStyle.NodeVisuals,
  _patch : @FabricStyle.VisualPatch,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  self.apply_visuals_to_node(id, node, visuals)
}

///|
#inline(never)
fn GtkSurface::apply_visuals_to_node(
  self : GtkSurface,
  id : Int32,
  node : GtkNode,
  visuals : @FabricStyle.NodeVisuals,
) -> Unit {
  let w = node.outer_widget()
  w.set_visible(!visuals.view.hidden)
  let op = if visuals.view.opacity < 0.0 {
    0.0
  } else if visuals.view.opacity > 1.0 {
    1.0
  } else {
    visuals.view.opacity
  }
  node.model_opacity = op
  if node.pres_opacity is None {
    w.set_opacity(op)
  }
  let pe_none = visuals.view.pointer_events ==
    Some(@FabricStyle.PointerEventsMode::None_)
  if node.pointer_events_none != pe_none {
    node.pointer_events_none = pe_none
    if node.pres_interactive is None {
      w.set_can_target(!pe_none)
    }
  }
  let tr = visuals.view.transform
  if node.translate_x != tr.tx ||
    node.translate_y != tr.ty ||
    node.scale_x != tr.sx ||
    node.scale_y != tr.sy {
    node.translate_x = tr.tx
    node.translate_y = tr.ty
    node.scale_x = tr.sx
    node.scale_y = tr.sy
    self.apply_node_frame(node)
  }
  let target = match node.widget {
    WPopover(_, pop, _) => pop.as_gtk_widget()
    _ => w
  }
  let cls = "uin-v-\{id}"
  if node.visual_css_class != Some(cls) {
    target.add_css_class(cls)
    node.visual_css_class = Some(cls)
  }
  let decls = StringBuilder()
  match visuals.chrome_mode {
    Styled => {
      if visuals.view.background.a() > 0 {
        decls.write_string("background-image: none; background-color: ")
        decls.write_string(gtk_rgba_css(visuals.view.background))
        decls.write_string("; ")
      }
      let rad = match visuals.view.corner_radii {
        Some(cr) => {
          decls.write_string(
            "border-radius: \{cr.tl}px \{cr.tr}px \{cr.br}px \{cr.bl}px; ",
          )
          cr.tl.max(cr.tr).max(cr.br).max(cr.bl)
        }
        None => 0.0
      }
      match node.widget {
        WScroll(sw, _) => sw.as_gtk_widget().set_overflow(@Gtk.Overflow::Hidden)
        WFixed(_) | WRowButton(_, _) =>
          target.set_overflow(
            if rad > 0.0 || visuals.view.clips {
              @Gtk.Overflow::Hidden
            } else {
              @Gtk.Overflow::Visible
            },
          )
        _ => ()
      }
      match gtk_border_from_visuals(visuals.view.border_sides) {
        Some((bw, bc)) =>
          decls.write_string("border: \{bw}px solid \{gtk_rgba_css(bc)}; ")
        None => ()
      }
      if visuals.text.color_explicit {
        decls.write_string("color: \{gtk_rgba_css(visuals.text.color)}; ")
      }
      if visuals.text.font_size > 0.0 {
        decls.write_string("font-size: \{visuals.text.font_size}px; ")
      }
      if visuals.text.font_weight > 0 {
        decls.write_string("font-weight: \{visuals.text.font_weight}; ")
      }
      if visuals.text.italic {
        decls.write_string("font-style: italic; ")
      }
    }
    System(_) => {
      match node.widget {
        WScroll(sw, _) => sw.as_gtk_widget().set_overflow(@Gtk.Overflow::Hidden)
        WFixed(_) | WRowButton(_, _) =>
          target.set_overflow(@Gtk.Overflow::Visible)
        _ => ()
      }
      // Preserve native GTK4/libadwaita system chrome without double-boxing.
      match visuals.system {
        Some(sys) => {
          match sys.text_color {
            Some(tc) => decls.write_string("color: \{gtk_rgba_css(tc)}; ")
            None => ()
          }
          match sys.tint_color {
            Some(tc) => decls.write_string("caret-color: \{gtk_rgba_css(tc)}; ")
            None => ()
          }
          if sys.font_size > 0.0 {
            decls.write_string("font-size: \{sys.font_size}px; ")
          }
          if sys.font_weight > 0 {
            decls.write_string("font-weight: \{sys.font_weight}; ")
          }
        }
        None => ()
      }
    }
  }
  let body = decls.to_string()
  let rule = if body.is_empty() { "" } else { ".\{cls} { \{body} }" }
  if node.last_visual_css != rule {
    node.last_visual_css = rule
    if rule.is_empty() {
      match node.node_css_provider {
        Some(prov) => prov.load_from_string("")
        None => ()
      }
    } else {
      let prov = match node.node_css_provider {
        Some(existing) => existing
        None => {
          let fresh = @Gtk.CssProvider::new()
          @Gtk.StyleContext::add_provider_for_display(
            target.display(),
            fresh,
            @Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION.reinterpret_as_uint() + 1U,
          )
          node.node_css_provider = Some(fresh)
          fresh
        }
      }
      prov.load_from_string(rule)
    }
  }
}

///|
fn GtkSurface::set_listener(
  self : GtkSurface,
  id : Int32,
  listener : ((@UiHostCore.HostEvent) -> Unit)?,
) -> Unit {
  match self.nodes.get(id) {
    Some(node) => node.listener = listener
    None => ()
  }
}

///|
/// `FontSize` on a text widget: its own CSS rule (`.uin-fs-<id>`), apart
/// from the visuals rule, so either can change without the other.
fn gtk_apply_font_size(node : GtkNode, id : Int32, size : Double) -> Unit {
  let w = node.outer_widget()
  let cls = "uin-fs-\{id}"
  let rule = if size > 0.0 { ".\{cls} { font-size: \{size}px; }" } else { "" }
  if node.last_font_css == rule {
    return
  }
  node.last_font_css = rule
  match node.font_css_provider {
    Some(prov) => prov.load_from_string(rule)
    None => {
      if rule.is_empty() {
        return
      }
      let prov = @Gtk.CssProvider::new()
      @Gtk.StyleContext::add_provider_for_display(
        w.display(),
        prov,
        @Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION.reinterpret_as_uint() + 1U,
      )
      w.add_css_class(cls)
      prov.load_from_string(rule)
      node.font_css_provider = Some(prov)
    }
  }
}
