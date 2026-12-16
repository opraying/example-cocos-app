///|
fn refresh_button_tint(node : AppKitNode) -> Unit {
  guard node.button is Some(btn) else { return }
  if node.kind == RowButton {
    return
  }
  if is_filled_button_variant(node.button_variant) {
    btn.set_content_tint_color(Some(@AppKit.NSColor::white_color()))
  } else {
    btn.set_content_tint_color(Some(resolve_color(node.color)))
  }
}

///|
fn layout_text_child(node : AppKitNode, w : Double, h : Double) -> Unit {
  guard node.field is Some(tf) else {
    if appkit_node_is_label(node) {
      layout_static_label(node, w, h)
    }
    return
  }
  flush_label_text(node)
  let pad = node.insets
  let inner_w = (w - pad.left - pad.right).max(0.0)
  let inner_h = (h - pad.top - pad.bottom).max(0.0)
  if node.kind == TextField {
    if tf.is_bezeled() {
      tf.as_nsview().set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
    } else if inner_h >= 54.0 {
      tf
      .as_nsview()
      .set_frame(
        @CoreFoundation.CGRect::new(pad.left, pad.top, inner_w, inner_h),
      )
    } else {
      tf.set_preferred_max_layout_width(0.0)
      let fit = tf
        .as_nscontrol()
        .size_that_fits(@CoreFoundation.CGSize::new(inner_w.max(1.0), 10000.0))
      let text_h = if inner_h > 0.0 {
        fit.height.ceil().max(18.0).min(inner_h)
      } else {
        0.0
      }
      let y_off = pad.top + ((inner_h - text_h) / 2.0).max(0.0)
      tf
      .as_nsview()
      .set_frame(@CoreFoundation.CGRect::new(pad.left, y_off, inner_w, text_h))
    }
  } else if appkit_label_single_line(node) {
    // Outset by the cell's own text padding so glyphs start at the CSS content edge.
    let cp = appkit_text_cell_pad
    tf.set_preferred_max_layout_width(0.0)
    let fit_h = if node.text_eff_line_height > 0.0 {
      node.text_eff_line_height
    } else {
      tf
      .as_nscontrol()
      .size_that_fits(@CoreFoundation.CGSize::new(10000.0, 10000.0)).height.ceil()
    }
    let text_h = if inner_h > 0.0 { fit_h.min(inner_h) } else { 0.0 }
    let y_off = pad.top + ((inner_h - text_h) / 2.0).max(0.0)
    tf
    .as_nsview()
    .set_frame(
      @CoreFoundation.CGRect::new(
        pad.left - cp,
        y_off,
        inner_w + cp * 2.0,
        text_h,
      ),
    )
  } else {
    let cp = appkit_text_cell_pad
    tf.set_preferred_max_layout_width((inner_w + cp * 2.0).max(1.0))
    tf
    .as_nsview()
    .set_frame(
      @CoreFoundation.CGRect::new(
        pad.left - cp,
        pad.top,
        inner_w + cp * 2.0,
        inner_h,
      ),
    )
  }
}

///|
fn measure_switch_parts(
  sw : @AppKit.NSSwitch,
  title_tf : @AppKit.NSTextField?,
) -> (Double, Double, Double, Double, Bool) {
  let raw_sw = sw
    .as_nscontrol()
    .size_that_fits(@CoreFoundation.CGSize::new(10000.0, 10000.0))
  let sw_w = if raw_sw.width > 0.0 { raw_sw.width.ceil() } else { 38.0 }
  let sw_h = if raw_sw.height > 0.0 { raw_sw.height.ceil() } else { 22.0 }
  match title_tf {
    Some(tf) if !tf.text().is_empty() => {
      let raw_tf = tf
        .as_nscontrol()
        .size_that_fits(@CoreFoundation.CGSize::new(10000.0, 10000.0))
      (sw_w, sw_h, raw_tf.width.ceil(), raw_tf.height.ceil(), true)
    }
    _ => (sw_w, sw_h, 0.0, 0.0, false)
  }
}

///|
fn switch_control_size_for_width(w : Double) -> @AppKit.NSControlSize {
  if w <= 40.0 {
    @AppKit.NSControlSize::mini()
  } else if w <= 49.0 {
    @AppKit.NSControlSize::small()
  } else if w >= 60.0 {
    @AppKit.NSControlSize::large()
  } else {
    @AppKit.NSControlSize::regular()
  }
}

///|
fn layout_switch_children(node : AppKitNode, w : Double, h : Double) -> Unit {
  guard node.switch_ is Some(sw) else { return }
  let has_title_text = match node.field {
    Some(tf) => !tf.text().is_empty()
    None => false
  }
  if !has_title_text && w > 0.0 {
    let cur_raw = sw
      .as_nscontrol()
      .size_that_fits(@CoreFoundation.CGSize::new(10000.0, 10000.0))
    if cur_raw.width > w + 1.0 ||
      ((w - cur_raw.width).abs() > 1.0 && appkit_node_has_class(node)) {
      let target_sz = switch_control_size_for_width(w)
      if sw.as_nscontrol().control_size() != target_sz {
        sw.as_nscontrol().set_control_size(target_sz)
      }
    }
  }
  let (sw_w, sw_h, _tf_w, tf_h, has_title) = measure_switch_parts(
    sw,
    node.field,
  )
  let sw_y = ((h - sw_h) / 2.0).max(0.0)
  sw.as_nsview().set_frame(@CoreFoundation.CGRect::new(0.0, sw_y, sw_w, sw_h))
  match node.field {
    Some(tf) =>
      if has_title {
        let tf_x = sw_w + 8.0
        let tf_avail_w = (w - tf_x).max(0.0)
        let eff_tf_h = tf_h.min(h).max(0.0)
        let tf_y = ((h - eff_tf_h) / 2.0).max(0.0)
        tf
        .as_nsview()
        .set_frame(
          @CoreFoundation.CGRect::new(tf_x, tf_y, tf_avail_w, eff_tf_h),
        )
      } else {
        tf
        .as_nsview()
        .set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0))
      }
    None => ()
  }
}

///|
fn AppKitSurface::create_node(
  self : AppKitSurface,
  kind : @UiHostCore.NativeKind,
) -> Int32 {
  let id = self.alloc_node_id()
  let backing_scale = self.backing_scale()
  let kind = kind.native_fallback_kind()

  let node : AppKitNode = match kind {
    Root | VStack | HStack | ZStack | Grid | Form | Landmark(_) => {
      let v = make_flipped_container_view()
      make_base_node(id, kind, v, backing_scale~)
    }
    Spacer => {
      // Bare FlippedContainerView: zero subviews, zero layer, 100% transparent.
      let v = make_flipped_container_view()
      make_base_node(id, kind, v, backing_scale~)
    }
    Scroll => {
      let sv = @AppKit.NSScrollView::new()
      sv.set_scroller_style(@AppKit.NSScrollerStyle::overlay())
      sv.set_autohides_scrollers(true)
      sv.set_draws_background(false)
      // Layout owns every inset (`titlebar_safe_area`, padding). Under a
      // full-size content view AppKit would otherwise add the title-bar height
      // as an automatic top content inset to any scroll view that reaches the
      // top edge, pushing the content 32pt down from where CSS puts it.
      sv.set_automatically_adjusts_content_insets(false)
      let clip = make_flipped_clip_view()
      clip.set_draws_background(false)
      sv.set_content_view(clip)
      let doc_view = make_flipped_container_view()
      sv.set_document_view(Some(doc_view))
      sv.set_scroll_axes(horizontal=false, vertical=true)
      sv.as_nsview().set_wants_layer(true)
      sv.as_nsview().set_clips_to_bounds(true)
      clip.as_nsview().set_wants_layer(true)
      clip.as_nsview().set_clips_to_bounds(true)
      match clip.as_nsview().layer() {
        Some(l) => l.set_masks_to_bounds(true)
        None => ()
      }
      doc_view.set_wants_layer(true)
      let base = make_base_node(
        id,
        kind,
        sv.as_nsview(),
        content_view=doc_view,
        backing_scale~,
      )
      let applying = base.applying
      base.subs.push(
        sv.on_did_scroll(fn(s) {
          self.flush_deferred_frames()
          if !applying.val {
            self.clear_pending_scroll_for(id)
            cancel_all_interactive_presses()
            let b = s.content_view().as_nsview().bounds()
            let sx = b.origin.x
            let sy = b.origin.y
            match self.nodes.get(id) {
              Some(n) => {
                if n.has_last_scroll &&
                  n.last_scroll_x == sx &&
                  n.last_scroll_y == sy {
                  return
                }
                n.has_last_scroll = true
                n.last_scroll_x = sx
                n.last_scroll_y = sy
              }
              None => ()
            }
            self.emit_event(id, Scroll(sx, sy))
          }
        }),
      )
      let weak_sv = @Objc2Runtime.WeakRef::new(sv)
      let style_note = @AppKit.ns_preferred_scroller_style_did_change_notification().unwrap_or(
        "NSPreferredScrollerStyleDidChangeNotification",
      )
      base.subs.push(
        @Foundation.NSNotificationCenter::default_center().on_notification(
          style_note,
          fn(_) {
            match weak_sv.get() {
              Some(s) => {
                s.set_scroller_style(@AppKit.NSScrollerStyle::overlay())
                s.tile()
              }
              None => ()
            }
          },
        ),
      )
      let live_start_note = @AppKit.ns_scroll_view_will_start_live_scroll_notification().unwrap_or(
        "NSScrollViewWillStartLiveScrollNotification",
      )
      base.subs.push(
        @Foundation.NSNotificationCenter::default_center().on_notification(
          live_start_note,
          object=sv.as_nsobject(),
          fn(_) {
            match self.nodes.get(id) {
              Some(n) =>
                if !n.user_scrolling {
                  n.user_scrolling = true
                  self.active_live_scrolls += 1
                }
              None => ()
            }
            self.clear_all_hovered_nodes()
            cancel_all_interactive_presses()
            self.emit_event(id, Custom("scroll_begin", []))
          },
        ),
      )
      let live_end_note = @AppKit.ns_scroll_view_did_end_live_scroll_notification().unwrap_or(
        "NSScrollViewDidEndLiveScrollNotification",
      )
      base.subs.push(
        @Foundation.NSNotificationCenter::default_center().on_notification(
          live_end_note,
          object=sv.as_nsobject(),
          fn(_) {
            match self.nodes.get(id) {
              Some(n) =>
                if n.user_scrolling {
                  n.user_scrolling = false
                  if self.active_live_scrolls > 0 {
                    self.active_live_scrolls -= 1
                  }
                }
              None => ()
            }
            self.emit_event(id, Custom("scroll_end", []))
          },
        ),
      )
      base.scroll_view = Some(sv)
      base.clip_view = Some(clip)
      base
    }
    Divider => {
      let bx = @AppKit.NSBox::new()
      bx.set_box_type(@AppKit.NSBoxType::separator())
      make_base_node(id, kind, bx.as_nsview(), backing_scale~)
    }
    Popover => {
      let btn = @AppKit.NSButton::button_with_title("")
      btn.set_bordered(false)
      btn.set_content_tint_color(Some(resolve_color(Primary)))
      ignore(
        btn
        .as_nsview()
        .set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
      let pop = @AppKit.NSPopover::new()
      pop.set_behavior(@AppKit.NSPopoverBehavior::transient())
      let vc = @AppKit.NSViewController::new()
      let pop_content = make_flipped_container_view()
      pop_content.set_wants_layer(true)
      vc.set_view(pop_content)
      pop.set_content_view_controller(Some(vc))
      let base = make_base_node(
        id,
        kind,
        btn.as_nsview(),
        content_view=pop_content,
        backing_scale~,
      )
      let applying = base.applying
      base.subs.push(btn.on_click(fn(_) { self.emit_event(id, Press) }))
      let close_name = @AppKit.ns_popover_did_close_notification().unwrap_or(
        "NSPopoverDidCloseNotification",
      )
      base.subs.push(
        @Foundation.NSNotificationCenter::default_center().on_notification(
          close_name,
          object=pop.as_nsobject(),
          fn(_) {
            if !applying.val {
              match self.nodes.get(id) {
                Some(n) => {
                  n.want_open = false
                  self.restore_popover_focus(n)
                }
                None => ()
              }
              self.emit_event(id, Dismiss)
            }
          },
        ),
      )
      base.button = Some(btn)
      base.popover = Some(pop)
      base.button_variant = "plain"
      base
    }
    Label | Heading(_) => {
      // Display-only text view: the node's own view draws the string. A
      // selectable label swaps in an NSTextField (`upgrade_label_to_field`).
      let v = @AppKit.NSView::static_text()
      v.set_translates_autoresizing_mask_into_constraints(false)
      make_base_node(id, kind, v, backing_scale~)
    }
    Paragraph => {
      let v = @AppKit.NSView::static_text()
      v.set_translates_autoresizing_mask_into_constraints(false)
      let base = make_base_node(id, kind, v, backing_scale~)
      base.wrap_mode = Wrap
      base
    }
    Icon => {
      let iv = @AppKit.NSImageView::new()
      iv.set_image_scaling(
        @AppKit.NSImageScaling::scale_proportionally_up_or_down(),
      )
      iv.set_content_tint_color(Some(resolve_color(Primary)))
      let base = make_base_node(id, kind, iv.as_nsview(), backing_scale~)
      base.image_view = Some(iv)
      base
    }
    Button => {
      let btn = @AppKit.NSButton::button_with_title("")
      btn.set_content_tint_color(Some(resolve_color(Primary)))
      ignore(
        btn
        .as_nsview()
        .set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
      let base = make_base_node(id, kind, btn.as_nsview(), backing_scale~)
      base.subs.push(btn.on_click(fn(_) { self.emit_event(id, Press) }))
      base.button = Some(btn)
      base
    }
    RowButton | Link => {
      // One pointer-interactive view, no NSButton: mouse-down / mouse-up drive
      // PressIn / PressOut / Press + Pointer* (for PanRecognizer), so `active:`,
      // `PressedSurface`, `PressedOpacity`, and pan gestures all follow the mouse.
      let (view, sub) = make_interactive_flipped_view(
        fn(ev) {
          match self.nodes.get(id) {
            Some(n) =>
              match ev {
                PressIn =>
                  if !n.disabled {
                    if !n.is_pressed {
                      n.is_pressed = true
                      sync_node_alpha(n)
                      if !n.visuals_applied && n.pressed_surface != None {
                        apply_surface_and_chrome(n)
                      }
                    }
                    self.emit_event(id, ev)
                  }
                PressOut | PointerCancel => {
                  if n.is_pressed {
                    n.is_pressed = false
                    sync_node_alpha(n)
                    if !n.visuals_applied && n.pressed_surface != None {
                      apply_surface_and_chrome(n)
                    }
                  }
                  self.emit_event(id, ev)
                }
                Press | PointerDown(_, _, _) | PointerMove(_, _, _) =>
                  if !n.disabled {
                    self.emit_event(id, ev)
                  }
                PointerUp(_, _, _) => self.emit_event(id, ev)
                Hover(entered) =>
                  if !entered {
                    if n.is_hovered {
                      n.is_hovered = false
                      self.hovered_nodes.remove(id)
                      if !n.visuals_applied && n.hover_surface != None {
                        apply_surface_and_chrome(n)
                      }
                      self.emit_event(id, Hover(false))
                    }
                  } else if !n.disabled &&
                    self.active_live_scrolls == 0 &&
                    !n.is_hovered &&
                    n.hover_sub is Some(_) {
                    n.is_hovered = true
                    self.hovered_nodes[id] = true
                    if !n.visuals_applied && n.hover_surface != None {
                      apply_surface_and_chrome(n)
                    }
                    self.emit_event(id, Hover(true))
                  }
                _ => ()
              }
            None => ()
          }
        },
        track_pointer=false,
        role_button=true,
      )
      let base = make_base_node(id, kind, view, backing_scale~)
      base.subs.push(sub)
      base
    }
    Checkbox => {
      let btn = @AppKit.NSButton::checkbox_with_title("")
      ignore(
        btn
        .as_nsview()
        .set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
      let base = make_base_node(id, kind, btn.as_nsview(), backing_scale~)
      let applying = base.applying
      base.subs.push(
        btn.on_click(fn(b) {
          if !applying.val {
            self.emit_event(id, ChangeBool(b.state() == 1L))
          }
        }),
      )
      base.button = Some(btn)
      base
    }
    Switch => {
      let host = make_flipped_container_view()
      @AppKit.NSAccessibility::from_object(host.as_object()).set_accessibility_element(
        false,
      )
      let sw = @AppKit.NSSwitch::new()
      ignore(
        sw
        .as_nsview()
        .set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
      let title_tf = @AppKit.NSTextField::label("")
      title_tf.as_nsview().set_hidden(true)
      host.add_subview(sw.as_nsview())
      host.add_subview(title_tf.as_nsview())
      let base = make_base_node(id, kind, host, backing_scale~)
      let applying = base.applying
      base.subs.push(
        sw
        .as_nscontrol()
        .on_action(fn(_) {
          if !applying.val {
            self.emit_event(id, ChangeBool(sw.state() == 1L))
          }
        }),
      )
      base.switch_ = Some(sw)
      base.field = Some(title_tf)
      base
    }
    Segmented => {
      let seg = @AppKit.NSSegmentedControl::new()
      ignore(
        seg
        .as_nsview()
        .set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
      let base = make_base_node(id, kind, seg.as_nsview(), backing_scale~)
      let applying = base.applying
      base.subs.push(
        seg
        .as_nscontrol()
        .on_action(fn(_) {
          if !applying.val {
            match self.nodes.get(id) {
              Some(n) => {
                let idx = seg.selected_segment().to_int()
                if idx >= 0 && idx < n.items.length() {
                  let sel_id = n.items[idx].0
                  n.selected_id = sel_id
                  self.emit_event(id, ChangeStr(sel_id))
                }
              }
              None => ()
            }
          }
        }),
      )
      base.segmented = Some(seg)
      base
    }
    MenuButton => {
      let btn = @AppKit.NSButton::button_with_title("")
      btn.set_bordered(true)
      btn.set_bezel_style(@AppKit.NSBezelStyle::toolbar())
      btn.set_content_tint_color(Some(resolve_color(Primary)))
      ignore(
        btn
        .as_nsview()
        .set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
      let base = make_base_node(id, kind, btn.as_nsview(), backing_scale~)
      base.subs.push(
        btn.on_click(fn(b) {
          match self.nodes.get(id) {
            Some(n) => {
              for ms in n.menu_subs {
                ms.cancel()
              }
              n.menu_subs.clear()
              let menu = @AppKit.NSMenu::new_popup()
              for pair in n.items {
                let (item_id, item_label) = pair
                if item_id == "---" ||
                  (item_id.is_empty() && item_label == "---") {
                  menu.add_separator()
                } else if item_id.has_prefix("__disabled:") {
                  let sub = menu.add_action_item(
                    item_label,
                    fn(_) { () },
                    enabled=false,
                  )
                  n.menu_subs.push(sub)
                } else {
                  let is_checked = !n.selected_id.is_empty() &&
                    item_id == n.selected_id
                  let sub = menu.add_action_item(
                    item_label,
                    fn(_) { self.emit_event(id, ChangeStr(item_id)) },
                    checked=is_checked,
                  )
                  n.menu_subs.push(sub)
                }
              }
              let h = b.as_nsview().bounds().size.height
              ignore(menu.popup_in_view(b.as_nsview(), 0.0, h + 4.0))
            }
            None => ()
          }
        }),
      )
      base.button = Some(btn)
      base.button_variant = "toolbar"
      base
    }
    SearchField => {
      let sf = @AppKit.NSSearchField::new_with_overlay()
      let tf = sf.as_nstextfield()
      ignore(
        tf
        .as_nsview()
        .set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
      let base = make_base_node(id, kind, tf.as_nsview(), backing_scale~)
      let applying = base.applying
      base.subs.push(
        tf.on_committed_change(fn(_, txt) {
          if !applying.val {
            match self.nodes.get(id) {
              Some(n) => n.last_text_value = txt
              None => ()
            }
            self.emit_event(id, Edit(txt))
          }
        }),
      )
      base.subs.push(
        tf.on_submit(fn(txt) {
          if !applying.val {
            let changed = match self.nodes.get(id) {
              Some(n) =>
                if n.last_text_value != txt {
                  n.last_text_value = txt
                  true
                } else {
                  false
                }
              None => false
            }
            if changed {
              self.emit_event(id, Edit(txt))
            }
            if !txt.is_empty() {
              self.emit_event(id, KeyDown("Enter"))
            }
          }
        }),
      )
      self.attach_field_focus_notifications(id, base, tf)
      base.field = Some(tf)
      base
    }
    TextField => {
      let host = make_flipped_container_view()
      @AppKit.NSAccessibility::from_object(host.as_object()).set_accessibility_element(
        false,
      )
      let tf = @AppKit.NSTextField::text_field_with_string("")
      ignore(
        tf
        .as_nsview()
        .set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
      host.add_subview(tf.as_nsview())
      let base = make_base_node(id, kind, host, backing_scale~)
      self.attach_text_field_callbacks(id, base, tf)
      base.field = Some(tf)
      base
    }
    Slider => {
      let sl = @AppKit.NSSlider::slider_with_value(
        0.0,
        min_value=0.0,
        max_value=1.0,
      )
      sl.as_nscontrol().set_continuous(true)
      ignore(
        sl
        .as_nsview()
        .set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
      let base = make_base_node(id, kind, sl.as_nsview(), backing_scale~)
      let applying = base.applying
      base.subs.push(
        sl
        .as_nscontrol()
        .on_action(fn(_) {
          if !applying.val {
            match self.nodes.get(id) {
              Some(n) => {
                let raw = sl.as_nscontrol().double_value()
                let val = snap_slider_value(
                  raw,
                  n.slider_min,
                  n.slider_max,
                  n.slider_step,
                )
                if val != raw {
                  applying.val = true
                  sl.as_nscontrol().set_double_value(val)
                  applying.val = false
                }
                self.emit_event(id, ChangeNum(val))
              }
              None => ()
            }
          }
        }),
      )
      base.slider = Some(sl)
      base
    }
    Progress => {
      let prog = @AppKit.NSProgressIndicator::new()
      prog.set_style(@AppKit.NSProgressIndicatorStyle::bar())
      prog.set_indeterminate(false)
      prog.set_min_value(0.0)
      prog.set_max_value(1.0)
      prog.set_double_value(0.0)
      let base = make_base_node(id, kind, prog.as_nsview(), backing_scale~)
      base.progress = Some(prog)
      base
    }
    Image => {
      let host = make_flipped_container_view()
      @AppKit.NSAccessibility::from_object(host.as_object()).set_accessibility_element(
        false,
      )
      let iv = @AppKit.NSImageView::new()
      iv.set_image_scaling(
        @AppKit.NSImageScaling::scale_proportionally_up_or_down(),
      )
      ignore(
        iv
        .as_nsview()
        .set_first_mouse_behavior(
          @AppKit.FirstMouseBehavior::PropagateToSuperview,
        ),
      )
      ignore(iv.as_nsview().set_pointer_events(@AppKit.PointerEvents::None_))
      host.add_subview(iv.as_nsview())
      let base = make_base_node(id, kind, host, backing_scale~)
      base.image_view = Some(iv)
      base
    }
    RefreshControl => {
      let prog = @AppKit.NSProgressIndicator::new()
      prog.set_style(@AppKit.NSProgressIndicatorStyle::spinning())
      prog.set_indeterminate(true)
      prog.as_nsview().set_hidden(true)
      let base = make_base_node(id, kind, prog.as_nsview(), backing_scale~)
      base.progress = Some(prog)
      base
    }
    Custom(_) => {
      let (view, sub) = make_interactive_flipped_view(fn(ev) {
        match ev {
          Hover(entered) =>
            match self.nodes.get(id) {
              Some(n) =>
                if entered {
                  if self.active_live_scrolls == 0 &&
                    !n.disabled &&
                    !n.is_hovered {
                    n.is_hovered = true
                    self.hovered_nodes[id] = true
                    self.emit_event(id, Hover(true))
                  }
                } else if n.is_hovered {
                  n.is_hovered = false
                  self.hovered_nodes.remove(id)
                  self.emit_event(id, Hover(false))
                }
              None => ()
            }
          PointerDown(_, _, _) | PointerMove(_, _, _) | Press | PressIn =>
            match self.nodes.get(id) {
              Some(n) if !n.disabled => self.emit_event(id, ev)
              _ => ()
            }
          _ => self.emit_event(id, ev)
        }
      })
      let base = make_base_node(id, kind, view, backing_scale~)
      base.subs.push(sub)
      base
    }
  }
  self.nodes.set(id, node)
  id
}

///|
fn remove_child_id(children : Array[Int32], child_id : Int32) -> Unit {
  let mut idx = -1
  for i in 0..<children.length() {
    if children[i] == child_id {
      idx = i
      break
    }
  }
  if idx >= 0 {
    ignore(children.remove(idx))
  }
}

///|
fn AppKitSurface::detach_node(self : AppKitSurface, node_id : Int32) -> Unit {
  self.flush_batched_frames()
  guard self.nodes.get(node_id) is Some(node) else { return }
  self.detach_node_inner(node_id, node)
}

///|
#inline(never)
fn AppKitSurface::detach_node_inner(
  self : AppKitSurface,
  node_id : Int32,
  node : AppKitNode,
) -> Unit {
  let old_parent_id = node.parent_id
  if old_parent_id >= 0 {
    let mut old_parent_had_overflow = false
    match self.nodes.get(old_parent_id) {
      Some(parent) => {
        old_parent_had_overflow = parent.has_overflow_hit_descendant
        remove_child_from_node(parent, node_id)
        remove_child_id(parent.logical_children, node_id)
      }
      None => ()
    }
    node.parent_id = -1
    self.invalidate_scroll_ancestor_subtree(node_id)
    self.mark_ancestor_row_button_ax_dirty(old_parent_id)
    if old_parent_id > 0 && old_parent_had_overflow {
      self.sync_overflow_hit_upward(old_parent_id)
    }
  }
  if node.has_key_view_link {
    focusable_view(node).set_next_key_view(None)
    node.has_key_view_link = false
    self.key_view_loop_dirty = true
  } else if is_native_key_view_kind(node.kind) ||
    node.tab_index_focusable ||
    !node.logical_children.is_empty() {
    self.key_view_loop_dirty = true
  }
  node.view.remove_from_superview()
  self.release_subtree_layer_contents(node)
}

///|
#inline(never)
fn remove_child_from_node(parent : AppKitNode, node_id : Int32) -> Unit {
  remove_child_id(parent.children, node_id)
}

///|
fn AppKitSurface::insert_before(
  self : AppKitSurface,
  parent_id : Int32,
  child_id : Int32,
  before_id : Int32?,
) -> Unit {
  guard self.nodes.get(parent_id) is Some(parent) else { return }
  guard self.nodes.get(child_id) is Some(child) else { return }
  self.insert_before_nodes(parent_id, parent, child_id, child, before_id)
}

///|
fn AppKitSurface::attach_child_view_to_parent(
  self : AppKitSurface,
  parent : AppKitNode,
  child : AppKitNode,
  logical_idx : Int32,
  hint_relative~ : @AppKit.NSView? = None,
  check_wants_layer~ : Bool = true,
) -> Unit {
  let host = node_children_host(parent)
  let mut relative_view : @AppKit.NSView? = hint_relative
  if relative_view is None {
    for i = logical_idx + 1; i < parent.children.length(); i = i + 1 {
      match self.nodes.get(parent.children[i]) {
        Some(next_node) =>
          if next_node.view.superview() is Some(_) {
            relative_view = Some(next_node.view)
            break
          }
        None => ()
      }
    }
  }
  if relative_view is None && parent.clip_container is None {
    relative_view = if parent.kind != Scroll {
      match parent.border_box {
        Some(bx) => Some(bx.as_nsview())
        None => None
      }
    } else {
      None
    }
  }
  match relative_view {
    Some(rel) =>
      host.add_subview_positioned(
        child.view,
        @AppKit.NSWindowOrderingMode::below(),
        relative_to=rel,
      )
    None => host.add_subview(child.view)
  }
  if check_wants_layer && !host.wants_layer() {
    host.set_wants_layer(true)
  }
  self.mark_subtree_needs_display(child)
}

///|
fn AppKitSurface::flush_pending_attaches(self : AppKitSurface) -> Unit {
  if self.pending_attaches.is_empty() {
    return
  }
  let pending = self.pending_attaches.copy()
  self.pending_attaches.clear()
  let scale = self.backing_scale()
  let mut last_parent_id : Int32 = -1
  let mut hint_idx : Int32 = -1
  let mut last_attached_view : @AppKit.NSView? = None
  let mut last_host_layered = false
  // Iterate in reverse so sibling attachments to the same parent see the next
  // sibling already attached at `logical_idx + 1` in O(1) instead of scanning O(N).
  for pi = pending.length() - 1; pi >= 0; pi = pi - 1 {
    let (parent_id, child_id) = pending[pi]
    guard self.nodes.get(parent_id) is Some(parent) else { continue }
    guard self.nodes.get(child_id) is Some(child) else { continue }
    if child.parent_id != parent_id || child.view.superview() is Some(_) {
      continue
    }
    let mut logical_idx = -1
    let mut hint_relative : @AppKit.NSView? = None
    let same_parent_prev = parent_id == last_parent_id
    if same_parent_prev &&
      hint_idx >= 0 &&
      hint_idx < parent.children.length() &&
      parent.children[hint_idx] == child_id {
      logical_idx = hint_idx
      hint_relative = last_attached_view
    } else {
      if same_parent_prev {
        last_attached_view = None
      } else {
        last_host_layered = false
      }
      for i in 0..<parent.children.length() {
        if parent.children[i] == child_id {
          logical_idx = i
          break
        }
      }
    }
    if logical_idx < 0 {
      continue
    }
    self.attach_child_view_to_parent(
      parent,
      child,
      logical_idx,
      hint_relative~,
      check_wants_layer=!last_host_layered,
    )
    last_parent_id = parent_id
    hint_idx = logical_idx - 1
    last_attached_view = Some(child.view)
    last_host_layered = true
    if child.backing_scale != scale {
      child.backing_scale = scale
      sync_node_decoration_scales(child, scale)
    }
  }
}

///|
fn AppKitSurface::insert_before_nodes(
  self : AppKitSurface,
  parent_id : Int32,
  parent : AppKitNode,
  child_id : Int32,
  child : AppKitNode,
  before_id : Int32?,
) -> Unit {
  if child.parent_id >= 0 {
    self.detach_node(child_id)
  }

  let mut logical_idx = parent.children.length()
  match before_id {
    Some(bid) =>
      for i in 0..<parent.children.length() {
        if parent.children[i] == bid {
          logical_idx = i
          break
        }
      }
    None => ()
  }
  if logical_idx < parent.children.length() {
    parent.children.insert(logical_idx, child_id)
  } else {
    parent.children.push(child_id)
  }
  let mut dom_idx = parent.logical_children.length()
  match before_id {
    Some(bid) =>
      for i in 0..<parent.logical_children.length() {
        if parent.logical_children[i] == bid {
          dom_idx = i
          break
        }
      }
    None => ()
  }
  if dom_idx < parent.logical_children.length() {
    parent.logical_children.insert(dom_idx, child_id)
  } else {
    parent.logical_children.push(child_id)
  }

  child.parent_id = parent_id
  self.invalidate_scroll_ancestor_subtree(child_id)
  if is_native_key_view_kind(child.kind) ||
    child.tab_index_focusable ||
    !child.logical_children.is_empty() {
    self.key_view_loop_dirty = true
  }
  if parent_id > 0 {
    self.mark_ancestor_row_button_ax_dirty(parent_id)
  }
  if child.kind == RowButton && child.aria_label.is_empty() {
    self.mark_row_button_ax_dirty(child_id)
  }
  if parent_id > 0 &&
    (
      parent.has_overflow_hit_descendant ||
      child_overflows_parent_frame(parent, child)
    ) {
    self.sync_overflow_hit_upward(parent_id)
  }
  if child.view.window() is None && parent.content_view.window() is Some(_) {
    self.pending_attaches.push((parent_id, child_id))
  } else {
    self.attach_child_view_to_parent(parent, child, logical_idx)
  }
  if appkit_node_has_transform(child) {
    apply_node_transform(child)
  }
  if child.border_sides_spec is Some(_) {
    sync_appkit_border_layers(child)
  }
  if child.kind == Image {
    sync_appkit_image_presentation(child)
  }
}

///|
fn AppKitSurface::destroy_node(self : AppKitSurface, node_id : Int32) -> Unit {
  self.flush_batched_frames()
  self.detach_node(node_id)
  match self.nodes.get(node_id) {
    Some(node) => {
      self.destroy_node_inner(node_id, node)
      self.nodes.remove(node_id)
      if node_id > 0 && node_id < APPKIT_NODE_TABLE_DENSE_CAP {
        self.free_node_ids.push(node_id)
      }
    }
    None => ()
  }
}

///|
#inline(never)
fn AppKitSurface::destroy_node_inner(
  self : AppKitSurface,
  node_id : Int32,
  node : AppKitNode,
) -> Unit {
  cancel_interactive_press_for_view(node.view)
  set_view_window_drag(node.view, false)
  set_view_pan_handler(node.view, None)
  set_view_input_handler(node.view, None)
  set_view_cursor(node.view, None)
  set_view_drag_cursor(node.view, None)
  set_view_zoom_handler(
    if node.kind == Scroll {
      node.content_view
    } else {
      node.view
    },
    None,
  )
  set_view_has_overflow_hit(node.view, false)
  node.has_overflow_hit_descendant = false
  node.overflow_dirty = false
  node.has_deferred_frame = false
  node.defer_x = 0.0
  node.defer_y = 0.0
  node.defer_w = 0.0
  node.defer_h = 0.0
  node.last_applied_eff_radius = -1.0
  node.last_applied_continuous = false
  node.prev_frame_y = 0.0
  node.frame_pass_id = -1
  if node.user_scrolling && self.active_live_scrolls > 0 {
    self.active_live_scrolls -= 1
    node.user_scrolling = false
  }
  if !self.hovered_nodes.is_empty() {
    self.hovered_nodes.remove(node_id)
  }
  if node.has_key_view_link {
    focusable_view(node).set_next_key_view(None)
    node.has_key_view_link = false
    self.key_view_loop_dirty = true
  } else if is_native_key_view_kind(node.kind) ||
    node.tab_index_focusable ||
    !node.logical_children.is_empty() {
    self.key_view_loop_dirty = true
  }
  teardown_clip_container(node)
  match node.popover {
    Some(pop) => {
      node.want_open = false
      node.popover_prev_responder = None
      node.popover_prev_focused_node = None
      if pop.is_shown() {
        node.applying.val = true
        pop.close()
        node.applying.val = false
      }
    }
    None => ()
  }
  match node.backdrop_view {
    Some(bv) => {
      bv.remove_from_superview()
      node.backdrop_view = None
    }
    None => ()
  }
  match node.border_box {
    Some(bx) => {
      bx.as_nsview().remove_from_superview()
      node.border_box = None
    }
    None => ()
  }
  clear_appkit_border_layers(node)
  clear_appkit_inset_shadow(node)
  clear_appkit_outer_shadow(node)
  clear_appkit_outline(node)
  clear_appkit_gradient(node)
  clear_appkit_paint(node)
  match node.cover_layer {
    Some(cl) => {
      @QuartzCore.CATransaction::without_actions(fn() {
        cl.remove_from_superlayer()
      })
      node.cover_layer = None
    }
    None => ()
  }
  node.loaded_image = None
  match node.hover_sub {
    Some(sub) => {
      sub.cancel()
      node.hover_sub = None
    }
    None => ()
  }
  for sub in node.subs {
    sub.cancel()
  }
  node.subs.clear()
  for sub in node.field_subs {
    sub.cancel()
  }
  node.field_subs.clear()
  for sub in node.menu_subs {
    sub.cancel()
  }
  node.menu_subs.clear()
  if !node.testid.is_empty() {
    match self.by_testid.get(node.testid) {
      Some(existing_id) if existing_id == node_id =>
        self.by_testid.remove(node.testid)
      _ => ()
    }
  }
  if self.focused_node == Some(node_id) {
    self.focused_node = None
  }
  if !self.pending_scrolls.is_empty() {
    let keep : Array[(Int32, Double, Double)] = []
    for entry in self.pending_scrolls {
      if entry.0 != node_id {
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
      if entry.0 != node_id {
        keep.push(entry)
      }
    }
    self.pending_reveals.clear()
    for entry in keep {
      self.pending_reveals.push(entry)
    }
  }
  node.label_dirty = false
  node.label_attr = None
  clear_label_measures(node)
  node.listener = None
}

///|
fn AppKitSurface::should_recycle(
  self : AppKitSurface,
  kind : @UiHostCore.NativeKind,
  node_id : Int32,
) -> Bool {
  guard self.nodes.get(node_id) is Some(node) else { return false }
  if !node.children.is_empty() {
    return false
  }
  match kind.native_fallback_kind() {
    VStack | HStack | ZStack | Grid | RowButton | Button | Spacer | Divider =>
      true
    // Static-text labels recycle cleanly; labels upgraded to selectable
    // NSTextFields opt out to avoid field-editor state leaks.
    Label | Paragraph => node.field is None
    // Opt out stateful/complex views (Popover, Scroll, TextField, SearchField,
    // Custom, Image, Slider, Switch, Checkbox, Segmented, MenuButton, etc.).
    _ => false
  }
}

///|
fn is_releasable_backing_kind(kind : @UiHostCore.NativeKind) -> Bool {
  match kind {
    Label | Paragraph | VStack | HStack | ZStack | Grid | RowButton | Spacer =>
      true
    _ => false
  }
}

///|
fn release_node_layer_contents(node : AppKitNode) -> Unit {
  if !is_releasable_backing_kind(node.kind) {
    return
  }
  if (node.kind == Label || node.kind == Paragraph) && node.field is Some(_) {
    return
  }
  let layer_opt = match node.cached_layer {
    Some(l) => Some(l)
    None => surface_target_view(node).layer()
  }
  match layer_opt {
    Some(l) => l.set_contents(None)
    None => ()
  }
  match node.clip_container {
    Some(cc) =>
      match cc.layer() {
        Some(cl) => cl.set_contents(None)
        None => ()
      }
    None => ()
  }
}

///|
fn AppKitSurface::release_subtree_layer_contents(
  self : AppKitSurface,
  root : AppKitNode,
) -> Unit {
  fn walk(node : AppKitNode) -> Unit {
    release_node_layer_contents(node)
    for cid in node.children {
      match self.nodes.get(cid) {
        Some(ch) => walk(ch)
        None => ()
      }
    }
  }
  @QuartzCore.CATransaction::without_actions(fn() { walk(root) })
}

///|
fn AppKitSurface::mark_subtree_needs_display(
  self : AppKitSurface,
  root : AppKitNode,
) -> Unit {
  fn walk(node : AppKitNode) -> Unit {
    if (node.kind == Label || node.kind == Paragraph) && node.field is None {
      node.view.set_needs_display(true)
    }
    for cid in node.children {
      match self.nodes.get(cid) {
        Some(ch) => walk(ch)
        None => ()
      }
    }
  }
  walk(root)
}

///|
fn AppKitSurface::prepare_for_recycle(
  self : AppKitSurface,
  kind : @UiHostCore.NativeKind,
  node_id : Int32,
) -> Unit {
  self.flush_batched_frames()
  guard self.nodes.get(node_id) is Some(node) else { return }
  cancel_interactive_press_for_view(node.view)
  set_view_window_drag(node.view, false)
  set_view_pan_handler(node.view, None)
  set_view_input_handler(node.view, None)
  set_view_cursor(node.view, None)
  set_view_drag_cursor(node.view, None)
  set_view_zoom_handler(
    if node.kind == Scroll {
      node.content_view
    } else {
      node.view
    },
    None,
  )
  set_view_has_overflow_hit(node.view, false)
  node.has_overflow_hit_descendant = false
  node.overflow_dirty = false
  node.has_deferred_frame = false
  node.defer_x = 0.0
  node.defer_y = 0.0
  node.defer_w = 0.0
  node.defer_h = 0.0
  node.last_applied_eff_radius = -1.0
  node.last_applied_continuous = false
  node.prev_frame_y = 0.0
  node.frame_pass_id = -1
  if !self.hovered_nodes.is_empty() {
    self.hovered_nodes.remove(node_id)
  }
  if node.has_key_view_link {
    focusable_view(node).set_next_key_view(None)
    node.has_key_view_link = false
    self.key_view_loop_dirty = true
  } else if is_native_key_view_kind(node.kind) ||
    node.tab_index_focusable ||
    !node.logical_children.is_empty() {
    self.key_view_loop_dirty = true
  }
  node.pan_enabled = false
  node.hover_enabled = false
  node.tracked_states = 0U
  match node.hover_sub {
    Some(sub) => {
      sub.cancel()
      node.hover_sub = None
    }
    None => ()
  }
  node.listener = None
  if !node.testid.is_empty() {
    match self.by_testid.get(node.testid) {
      Some(existing_id) if existing_id == node_id =>
        self.by_testid.remove(node.testid)
      _ => ()
    }
    node.testid = ""
  }
  if self.focused_node == Some(node_id) {
    self.focused_node = None
  }
  teardown_clip_container(node)
  match node.backdrop_view {
    Some(bv) => {
      bv.remove_from_superview()
      node.backdrop_view = None
    }
    None => ()
  }
  match node.border_box {
    Some(bx) => {
      bx.as_nsview().remove_from_superview()
      node.border_box = None
    }
    None => ()
  }
  clear_appkit_border_layers(node)
  clear_appkit_inset_shadow(node)
  clear_appkit_outer_shadow(node)
  clear_appkit_outline(node)
  clear_appkit_gradient(node)
  clear_appkit_paint(node)
  node.view.clear_layer_transform()
  ignore(node.view.set_pointer_events(@AppKit.PointerEvents::Auto))
  node.view.clear_cursor()
  if node.focus_ring_rad_set {
    ignore(node.view.set_focus_ring_corner_radius(None))
    node.focus_ring_rad_set = false
  }
  if node.tab_index_override || node.tab_index_focusable {
    ignore(node.view.set_accepts_first_responder(None))
    ignore(node.view.set_needs_panel_to_become_key(None))
    node.tab_index_override = false
    node.tab_index_focusable = false
  }
  ignore(focusable_view(node).set_can_become_key_view(None))
  node.tab_index_val = None
  node.aria_role = ""
  node.aria_label = ""
  node.aria_checked = ""
  node.aria_selected = ""
  node.derived_ax_label = ""
  node.ax_dirty = false
  match kind.native_fallback_kind() {
    RowButton | Button =>
      ignore(
        node.view.set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Accept),
      )
    VStack | HStack | ZStack | Grid | Spacer =>
      ignore(
        node.view.set_first_mouse_behavior(
          @AppKit.FirstMouseBehavior::PropagateToSuperview,
        ),
      )
    _ =>
      ignore(
        node.view.set_first_mouse_behavior(@AppKit.FirstMouseBehavior::Inherit),
      )
  }
  node.view.set_tool_tip(None)
  node.view.set_hidden(false)
  node.view.set_alpha_value(1.0)
  node.view.set_clips_to_bounds(false)
  match node_cached_layer(node) {
    Some(layer) =>
      @QuartzCore.CATransaction::without_actions(fn() {
        if is_releasable_backing_kind(node.kind) && node.field is None {
          layer.set_contents(None)
        }
        layer.set_background_color(None)
        layer.set_corner_radius(0.0)
        layer.set_masked_corners(all_ca_corners())
        apply_appkit_corner_curve(layer, Circular, fw=0.0, fh=0.0, eff_rad=0.0)
        layer.set_masks_to_bounds(false)
        layer.set_border_width(0.0)
        layer.set_border_color(None)
        layer.set_shadow_opacity(0.0)
        layer.set_shadow_path(None)
        layer.set_filters(None)
        layer.set_background_filters(None)
        layer.set_compositing_filter(None)
        layer.set_opacity(1.0)
      })
    None => ()
  }
  node.cached_layer = None
  node.view.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0))
  node.surface_token = None
  node.pressed_surface = None
  node.hover_surface = None
  node.pressed_opacity = 1.0
  node.is_pressed = false
  node.is_hovered = false
  node.corner_radius = 0.0
  node.corner_mask = all_ca_corners()
  node.corner_curve = Circular
  node.has_border = false
  node.insets = @UiHostCore.Insets::zero()
  node.wrap_mode = if kind == Paragraph { Wrap } else { NoWrap }
  node.text_role = Body
  node.font_size = 0.0
  node.font_weight = None
  node.color = Primary
  node.last_x = 0.0
  node.last_y = 0.0
  node.last_w = 0.0
  node.last_h = 0.0
  node.disabled = false
  node.is_hidden = false
  node.opacity = 1.0
  node.applied_alpha = 1.0
  node.translate_x = 0.0
  node.translate_y = 0.0
  node.scale_x = 1.0
  node.scale_y = 1.0
  node.rotate_deg = 0.0
  node.transform_ops = []
  node.transform_origin = None
  node.clips_to_bounds = false
  node.shadows_spec = []
  node.bg_alpha = 0
  node.bg_rgba = 0U
  node.bg_opaque = false
  node.shadow_ver = 0
  node.shadow_sig = None
  node.has_last_scroll = false
  node.last_scroll_x = 0.0
  node.last_scroll_y = 0.0
  node.outline_spec = None
  node.gradient_spec = None
  node.paint_spec = None
  node.pointer_events = @AppKit.PointerEvents::Auto
  node.cursor_mode = None
  node.prop_cursor_mode = None
  node.visual_cursor_mode = None
  node.drag_cursor_mode = None
  node.zoom_enabled = false
  node.has_backdrop_blur = false
  node.backdrop_amounts = (0.0, 1.0)
  node.parent_id = -1
  node.children.clear()
  node.logical_children.clear()
  node.props.clear()
  node.applying.val = false
  node.visuals_applied = false
  node.text_line_height = 0.0
  node.text_letter_spacing = 0.0
  node.text_max_lines = 0
  node.text_decoration = 0
  node.text_transform = 0
  node.text_shadows = []
  node.label_layer_shadow = false
  node.text_eff_line_height = 0.0
  node.label_text = ""
  node.label_shown = ""
  node.label_font = None
  node.font_key = default_appkit_font_key()
  node.label_color = None
  node.label_color_key = -1L
  node.label_align = @AppKit.NSTextAlignment::left()
  node.label_attr = None
  node.label_dirty = false
  clear_label_measures(node)
  node.text_raw_baseline = None
  node.rich_runs.clear()
  node.rich_raw = ""
  match kind {
    Label | Paragraph =>
      node.view.set_static_text(
        None,
        @CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0),
      )
    Button =>
      match node.button {
        Some(btn) => {
          btn.set_title("")
          btn.set_image(None)
          btn.set_image_position(@AppKit.NSCellImagePosition::no_image())
          btn.set_bordered(true)
          btn.set_bezel_style(@AppKit.NSBezelStyle::push())
          btn.set_bezel_color(None)
          btn.as_nscontrol().set_control_size(@AppKit.NSControlSize::regular())
          btn
          .as_nscontrol()
          .set_font(Some(@AppKit.NSFont::system_font_of_size(13.0)))
          btn.as_nscontrol().set_enabled(true)
          btn.set_content_tint_color(Some(resolve_color(Primary)))
          node.button_variant = ""
          node.button_title = ""
          node.button_symbol = ""
        }
        None => ()
      }
    _ => ()
  }
  self.sync_node_accessibility(node)
}

///|
fn AppKitSurface::on_reuse_recycled(
  self : AppKitSurface,
  _kind : @UiHostCore.NativeKind,
  node_id : Int32,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  node.backing_scale = self.backing_scale()
  node.applying.val = false
  node.parent_id = -1
}
