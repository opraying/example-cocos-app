///|
fn UIKitSurface::create_node(
  self : UIKitSurface,
  kind : @UiHostCore.NativeKind,
) -> Int32 {
  match kind {
    Custom(name) =>
      match self.custom_views.get(name) {
        Some(spec) => {
          let custom_id = (spec.create)()
          if self.nodes.get(custom_id) is None {
            let v = @UIKit.UIView::new_with_frame(
              @CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0),
            )
            self.nodes.set(custom_id, make_base_node(custom_id, kind, v))
          }
          return custom_id
        }
        None => ()
      }
    _ => ()
  }

  let id = self.alloc_node_id()

  let zero_rect = @CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0)
  let kind = kind.native_fallback_kind()
  let node : UIKitNode = match kind {
    Root
    | VStack
    | HStack
    | ZStack
    | Grid
    | Spacer
    | Form
    | Landmark(_)
    | Custom(_) => {
      let v = @UIKit.UIView::new_with_frame(zero_rect)
      make_base_node(id, kind, v)
    }
    Divider => {
      let v = @UIKit.UIView::new_with_frame(zero_rect)
      v.set_user_interaction_enabled(false)
      v.set_background_color(Some(@UIKit.UIColor::separator_color()))
      make_base_node(id, kind, v)
    }
    Scroll => {
      let sv = @UIKit.UIScrollView::new_with_frame(zero_rect)
      sv.as_uiview().set_clips_to_bounds(true)
      if is_uikit_available() {
        sv.set_content_inset_adjustment_behavior(
          @UIKit.UIScrollViewContentInsetAdjustmentBehavior::never(),
        )
        sv.set_delays_content_touches(false)
        sv.set_can_cancel_content_touches(true)
        sv.set_directional_lock_enabled(true)
        sv.set_keyboard_dismiss_mode(
          @UIKit.UIScrollViewKeyboardDismissMode::interactive(),
        )
      }
      sv.set_shows_vertical_scroll_indicator(true)
      sv.set_shows_horizontal_scroll_indicator(false)
      sv.set_always_bounce_vertical(true)
      sv.set_always_bounce_horizontal(false)
      let doc = @UIKit.UIView::new_with_frame(zero_rect)
      sv.as_uiview().add_subview(doc)
      let base = make_base_node(id, kind, sv.as_uiview(), content_view=doc)
      let n : UIKitNode = { ..base, scroll_view: Some(sv), }
      if is_uikit_available() {
        n.subs.push(
          sv.on_did_scroll(fn(scroll_v) {
            if !n.applying.val {
              self.clear_pending_scroll_for(id)
              let off = scroll_v.content_offset()
              if n.has_last_scroll &&
                n.last_scroll_x == off.x &&
                n.last_scroll_y == off.y {
                return
              }
              n.has_last_scroll = true
              n.last_scroll_x = off.x
              n.last_scroll_y = off.y
              n.target_scroll_x = Some(off.x)
              n.target_scroll_y = Some(off.y)
              self.emit_event(id, Scroll(off.x, off.y))
            }
          }),
        )
      }
      n
    }
    Popover => {
      let anchor = @UIKit.UIButton::button_with_type(
        @UIKit.UIButtonType::system(),
      )
      anchor.as_uiview().set_frame(zero_rect)
      let content = @UIKit.UIView::new_with_frame(
        @CoreFoundation.CGRect::new(0.0, 0.0, 290.0, 200.0),
      )
      content.set_background_color(
        Some(@UIKit.UIColor::secondary_system_background_color()),
      )
      let base = make_base_node(
        id,
        kind,
        anchor.as_uiview(),
        content_view=content,
      )
      let n : UIKitNode = { ..base, button: Some(anchor), }
      let sub = anchor.on_click(fn(_) {
        if !n.applying.val {
          self.emit_event(id, Press)
        }
      })
      n.subs.push(sub)
      configure_uibutton_style(self, n, anchor)
      n
    }
    Label | Paragraph | Heading(_) => {
      let container = @UIKit.UIView::new_with_frame(zero_rect)
      container.set_user_interaction_enabled(false)
      let lbl = @UIKit.UILabel::new_with_frame(zero_rect)
      lbl.set_font(resolve_uifont(Body, 0.0, None))
      lbl.set_text_color(@UIKit.UIColor::label_color())
      if kind == Paragraph {
        lbl.set_number_of_lines(0L)
        lbl.set_line_break_mode(@UIKit.NSLineBreakMode::by_word_wrapping())
      } else {
        lbl.set_number_of_lines(1L)
        lbl.set_line_break_mode(@UIKit.NSLineBreakMode::by_truncating_tail())
      }
      container.add_subview(lbl.as_uiview())
      let base = make_base_node(id, kind, container)
      { ..base, label: Some(lbl), }
    }
    Icon => {
      let iv = @UIKit.UIImageView::new_with_frame(zero_rect)
      iv
      .as_uiview()
      .set_content_mode(@UIKit.UIViewContentMode::scale_aspect_fit())
      iv.as_uiview().set_tint_color(@UIKit.UIColor::label_color())
      let base = make_base_node(id, kind, iv.as_uiview())
      { ..base, image_view: Some(iv), font_size: 16.0, }
    }
    Image => {
      let iv = @UIKit.UIImageView::new_with_frame(zero_rect)
      iv
      .as_uiview()
      .set_content_mode(@UIKit.UIViewContentMode::scale_aspect_fit())
      iv.as_uiview().set_clips_to_bounds(true)
      let base = make_base_node(id, kind, iv.as_uiview())
      { ..base, image_view: Some(iv), }
    }
    Button => {
      let btn = @UIKit.UIButton::button_with_type(@UIKit.UIButtonType::system())
      btn.as_uiview().set_frame(zero_rect)
      let base = make_base_node(id, kind, btn.as_uiview())
      let n : UIKitNode = { ..base, button: Some(btn), }
      n.subs.push(
        btn.on_click(fn(_) { if !n.applying.val { self.emit_event(id, Press) } }),
      )
      if is_uikit_available() {
        n.subs.push(
          btn
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::touch_down(), fn(_) {
            if !n.applying.val && !n.disabled {
              n.is_pressed = true
              if !n.visuals_active &&
                !is_filled_button_variant(n.button_variant) {
                self.apply_node_chrome(n)
              }
              sync_node_alpha(n)
              self.emit_event(id, PressIn)
            }
          }),
        )
        n.subs.push(
          btn
          .as_uicontrol()
          .on_event(
            @UIKit.UIControlEvents::touch_up_inside() |
            @UIKit.UIControlEvents::touch_up_outside(),
            fn(_) {
              if !n.applying.val {
                n.is_pressed = false
                if !n.visuals_active &&
                  !is_filled_button_variant(n.button_variant) {
                  self.apply_node_chrome(n)
                }
                sync_node_alpha(n)
                self.emit_event(id, PressOut)
              }
            },
          ),
        )
        n.subs.push(
          btn
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::touch_cancel(), fn(_) {
            if !n.applying.val {
              n.is_pressed = false
              if !n.visuals_active &&
                !is_filled_button_variant(n.button_variant) {
                self.apply_node_chrome(n)
              }
              sync_node_alpha(n)
              self.emit_event(id, PointerCancel)
            }
          }),
        )
      }
      configure_uibutton_style(self, n, btn)
      n
    }
    RowButton | Link => {
      let container = @UIKit.UIView::new_with_frame(zero_rect)
      let hit = @UIKit.UIButton::button_with_type(@UIKit.UIButtonType::custom())
      hit.as_uiview().set_frame(zero_rect)
      hit.as_uiview().set_background_color(Some(@UIKit.UIColor::clear_color()))
      container.add_subview(hit.as_uiview())
      let base = make_base_node(id, kind, container)
      let n : UIKitNode = { ..base, button: Some(hit), }
      n.subs.push(
        hit.on_click(fn(_) {
          if !n.applying.val && !n.disabled {
            self.emit_event(id, Press)
          }
        }),
      )
      if is_uikit_available() {
        n.subs.push(
          hit
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::touch_down(), fn(_) {
            if !n.applying.val && !n.disabled {
              n.is_pressed = true
              if !n.visuals_active {
                self.apply_node_chrome(n)
              }
              sync_node_alpha(n)
              self.emit_event(id, PressIn)
            }
          }),
        )
        n.subs.push(
          hit
          .as_uicontrol()
          .on_event(
            @UIKit.UIControlEvents::touch_up_inside() |
            @UIKit.UIControlEvents::touch_up_outside(),
            fn(_) {
              if !n.applying.val {
                n.is_pressed = false
                if !n.visuals_active {
                  self.apply_node_chrome(n)
                }
                sync_node_alpha(n)
                self.emit_event(id, PressOut)
              }
            },
          ),
        )
        n.subs.push(
          hit
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::touch_cancel(), fn(_) {
            if !n.applying.val {
              n.is_pressed = false
              if !n.visuals_active {
                self.apply_node_chrome(n)
              }
              sync_node_alpha(n)
              self.emit_event(id, PointerCancel)
            }
          }),
        )
      }
      n
    }
    Checkbox => {
      let btn = @UIKit.UIButton::button_with_type(@UIKit.UIButtonType::custom())
      btn.as_uiview().set_frame(zero_rect)
      let base = make_base_node(id, kind, btn.as_uiview())
      let n : UIKitNode = { ..base, button: Some(btn), }
      n.subs.push(
        btn.on_click(fn(_) {
          if !n.applying.val && !n.disabled {
            let next = !n.checked
            n.checked = next
            configure_checkbox_visual(n, btn)
            self.emit_event(id, ChangeBool(next))
          }
        }),
      )
      configure_checkbox_visual(n, btn)
      n
    }
    Switch => {
      let container = @UIKit.UIView::new_with_frame(zero_rect)
      let sw = @UIKit.UISwitch::new_with_frame(zero_rect)
      let lbl = @UIKit.UILabel::new_with_frame(zero_rect)
      lbl.set_font(resolve_uifont(Body, 0.0, None))
      lbl.set_text_color(@UIKit.UIColor::label_color())
      lbl.as_uiview().set_hidden_flag(true)
      container.add_subview(sw.as_uiview())
      container.add_subview(lbl.as_uiview())
      let base = make_base_node(id, kind, container)
      let n : UIKitNode = { ..base, switch_: Some(sw), label: Some(lbl), }
      if is_uikit_available() {
        n.subs.push(
          sw
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::value_changed(), fn(_) {
            if !n.applying.val {
              let on = sw.is_on()
              n.checked = on
              self.emit_event(id, ChangeBool(on))
            }
          }),
        )
      }
      n
    }
    Segmented => {
      let seg = @UIKit.UISegmentedControl::new_with_frame(zero_rect)
      let base = make_base_node(id, kind, seg.as_uiview())
      let n : UIKitNode = { ..base, segmented: Some(seg), }
      if is_uikit_available() {
        n.subs.push(
          seg
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::value_changed(), fn(_) {
            if !n.applying.val {
              let idx = seg.selected_segment_index().to_int()
              if idx >= 0 && idx < n.items.length() {
                let sel_id = n.items[idx].0
                n.selected_id = sel_id
                self.emit_event(id, ChangeStr(sel_id))
              }
            }
          }),
        )
      }
      n
    }
    MenuButton => {
      let btn = @UIKit.UIButton::button_with_type(@UIKit.UIButtonType::system())
      btn.as_uiview().set_frame(zero_rect)
      let base = make_base_node(id, kind, btn.as_uiview())
      let n : UIKitNode = { ..base, button: Some(btn), }
      configure_uibutton_style(self, n, btn)
      n
    }
    SearchField | TextField => {
      let tf = @UIKit.UITextField::new_with_frame(zero_rect)
      tf.set_border_style(@UIKit.UITextBorderStyle::rounded_rect())
      tf.set_font(Some(resolve_uifont(Body, 13.0, None)))
      tf.set_text_color(Some(@UIKit.UIColor::label_color()))
      if kind == SearchField {
        tf.set_clear_button_mode(@UIKit.UITextFieldViewMode::while_editing())
        match system_symbol_image("magnifyingglass", point_size=13.0) {
          Some(img) => {
            let icon_wrap = @UIKit.UIView::new_with_frame(
              @CoreFoundation.CGRect::new(0.0, 0.0, 26.0, 20.0),
            )
            let iv = @UIKit.UIImageView::new_with_frame(
              @CoreFoundation.CGRect::new(6.0, 2.0, 16.0, 16.0),
            )
            iv.set_image(Some(img))
            iv
            .as_uiview()
            .set_tint_color(@UIKit.UIColor::secondary_label_color())
            iv
            .as_uiview()
            .set_content_mode(@UIKit.UIViewContentMode::scale_aspect_fit())
            icon_wrap.add_subview(iv.as_uiview())
            tf.set_left_view(Some(icon_wrap))
            tf.set_left_view_mode(@UIKit.UITextFieldViewMode::always())
          }
          None => ()
        }
      }
      let base = make_base_node(id, kind, tf.as_uiview())
      let n : UIKitNode = { ..base, field: Some(tf), }
      n.subs.push(
        tf.on_committed_text_changed(fn(_f, text) {
          if !n.applying.val && text != n.last_text_value {
            n.last_text_value = text
            self.emit_event(id, Edit(text))
          }
        }),
      )
      n.subs.push(
        tf.on_submit(fn(_text) {
          if !n.applying.val {
            self.emit_event(id, KeyDown("Enter"))
          }
        }),
      )
      if is_uikit_available() {
        n.subs.push(
          tf
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::editing_did_begin(), fn(_) {
            if self.focused_node != Some(id) {
              match self.focused_node {
                Some(prev) => self.emit_event(prev, Focus(false))
                None => ()
              }
              self.focused_node = Some(id)
              self.emit_event(id, Focus(true))
            }
          }),
        )
        n.subs.push(
          tf
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::editing_did_end(), fn(_) {
            if self.focused_node == Some(id) {
              self.focused_node = None
              self.emit_event(id, Focus(false))
            }
          }),
        )
      }
      n
    }
    Slider => {
      let sl = @UIKit.UISlider::new_with_frame(zero_rect)
      sl.set_minimum_value(0.0)
      sl.set_maximum_value(1.0)
      sl.set_value(0.0)
      let base = make_base_node(id, kind, sl.as_uiview())
      let n : UIKitNode = { ..base, slider: Some(sl), }
      if is_uikit_available() {
        n.subs.push(
          sl
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::value_changed(), fn(_) {
            if !n.applying.val {
              let raw = sl.value()
              let snapped = snap_slider_value(
                raw,
                n.slider_min,
                n.slider_max,
                n.slider_step,
              )
              if snapped != raw {
                n.applying.val = true
                sl.set_value(snapped)
                n.applying.val = false
              }
              n.num_value = snapped
              self.emit_event(id, ChangeNum(snapped))
            }
          }),
        )
      }
      n
    }
    Progress => {
      let container = @UIKit.UIView::new_with_frame(zero_rect)
      let prog = @UIKit.UIProgressView::new_with_frame(zero_rect)
      let sp = @UIKit.UIActivityIndicatorView::new_with_activity_indicator_style(
        @UIKit.UIActivityIndicatorViewStyle::medium(),
      )
      sp.set_hides_when_stopped(true)
      sp.as_uiview().set_hidden_flag(true)
      container.add_subview(prog.as_uiview())
      container.add_subview(sp.as_uiview())
      let base = make_base_node(id, kind, container)
      { ..base, progress: Some(prog), spinner: Some(sp), }
    }
    RefreshControl => {
      let rc = @UIKit.UIRefreshControl::new_with_frame(zero_rect)
      let base = make_base_node(id, kind, rc.as_uiview())
      let n : UIKitNode = { ..base, refresh: Some(rc), }
      if is_uikit_available() {
        n.subs.push(
          rc
          .as_uicontrol()
          .on_event(@UIKit.UIControlEvents::value_changed(), fn(_) {
            if !n.applying.val {
              self.emit_event(id, Refresh)
            }
          }),
        )
      }
      n
    }
  }

  self.nodes.set(id, node)
  id
}

///|
fn remove_child_id(arr : Array[Int32], child_id : Int32) -> Unit {
  for i in 0..<arr.length() {
    if arr[i] == child_id {
      ignore(arr.remove(i))
      return
    }
  }
}

///|
fn unbind_refresh_control(
  sv : @UIKit.UIScrollView,
  rc_opt : @UIKit.UIRefreshControl?,
) -> Unit {
  match rc_opt {
    Some(rc) => if rc.is_refreshing() { rc.end_refreshing() }
    None => ()
  }
  match (sv.refresh_control(), rc_opt) {
    (Some(cur), Some(rc)) =>
      if cur.as_object().raw_ptr() == rc.as_object().raw_ptr() {
        sv.set_refresh_control(None)
      }
    (_, None) => sv.set_refresh_control(None)
    _ => ()
  }
}

///|
fn UIKitSurface::detach_node(self : UIKitSurface, node_id : Int32) -> Unit {
  guard self.nodes.get(node_id) is Some(child) else { return }
  self.cancel_active_pan_if_needed(child)
  let mut unbound_from_parent = false
  if child.parent_id >= 0 {
    match self.nodes.get(child.parent_id) {
      Some(parent) => {
        remove_child_id(parent.children, node_id)
        if child.kind == RefreshControl {
          match parent.scroll_view {
            Some(sv) => {
              unbind_refresh_control(sv, child.refresh)
              unbound_from_parent = true
            }
            None => ()
          }
        }
      }
      None => ()
    }
    child.parent_id = -1
  }
  if child.kind == RefreshControl && !unbound_from_parent {
    match child.refresh {
      Some(rc) => if rc.is_refreshing() { rc.end_refreshing() }
      None => ()
    }
    match child.view.superview() {
      Some(sup) =>
        match @UIKit.UIScrollView::cast(sup) {
          Some(sv) => unbind_refresh_control(sv, child.refresh)
          None => ()
        }
      None => ()
    }
  }
  child.view.remove_from_superview()
}

///|
fn is_uikit_interactive_kind(kind : @UiHostCore.NativeKind) -> Bool {
  match kind {
    Button
    | RowButton
    | MenuButton
    | Popover
    | Checkbox
    | Switch
    | TextField
    | SearchField
    | Slider
    | Scroll
    | RefreshControl
    | Custom(_) => true
    _ => false
  }
}

///|
fn UIKitSurface::has_interactive_descendant(
  self : UIKitSurface,
  node_id : Int32,
  depth~ : Int32 = 0,
) -> Bool {
  if depth > 12 {
    return false
  }
  guard self.nodes.get(node_id) is Some(node) else { return false }
  if is_uikit_interactive_kind(node.kind) || node.pan_enabled {
    return true
  }
  for cid in node.children {
    if self.has_interactive_descendant(cid, depth=depth + 1) {
      return true
    }
  }
  false
}

///|
fn UIKitSurface::sync_row_button_hit_zorder(
  self : UIKitSurface,
  parent : UIKitNode,
) -> Unit {
  if parent.kind != RowButton {
    return
  }
  guard parent.button is Some(hit) else { return }
  parent.content_view.bring_subview_to_front(hit.as_uiview())
  for cid in parent.children {
    if self.has_interactive_descendant(cid) {
      match self.nodes.get(cid) {
        Some(child) => parent.content_view.bring_subview_to_front(child.view)
        None => ()
      }
    }
  }
}

///|
fn UIKitSurface::insert_before(
  self : UIKitSurface,
  parent_id : Int32,
  child_id : Int32,
  before_id : Int32?,
) -> Unit {
  guard self.nodes.get(parent_id) is Some(parent) else { return }
  guard self.nodes.get(child_id) is Some(child) else { return }
  if child.parent_id >= 0 {
    self.detach_node(child_id)
  }
  child.parent_id = parent_id
  child.has_frame = false

  if child.kind == RefreshControl {
    match (parent.scroll_view, child.refresh) {
      (Some(sv), Some(rc)) => {
        parent.children.push(child_id)
        sv.set_refresh_control(Some(rc))
        return
      }
      _ => ()
    }
  }

  match before_id {
    Some(bid) => {
      let mut idx = -1
      for i in 0..<parent.children.length() {
        if parent.children[i] == bid {
          idx = i
          break
        }
      }
      if idx >= 0 {
        parent.children.insert(idx, child_id)
        match self.nodes.get(bid) {
          Some(before_node) =>
            parent.content_view.insert_subview_below_subview(
              child.view,
              before_node.view,
            )
          None => parent.content_view.add_subview(child.view)
        }
      } else {
        parent.children.push(child_id)
        parent.content_view.add_subview(child.view)
      }
    }
    None => {
      parent.children.push(child_id)
      parent.content_view.add_subview(child.view)
    }
  }
  let mut cur_id = parent_id
  let mut depth = 0
  while cur_id >= 0 && depth < 12 {
    match self.nodes.get(cur_id) {
      Some(anc) => {
        if anc.kind == RowButton {
          self.sync_row_button_hit_zorder(anc)
        }
        cur_id = anc.parent_id
      }
      None => break
    }
    depth += 1
  }
}

///|
fn UIKitSurface::destroy_node(self : UIKitSurface, node_id : Int32) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  match node.kind {
    Custom(name) =>
      match self.custom_views.get(name) {
        Some(spec) => (spec.destroy)(node_id)
        None => ()
      }
    _ => ()
  }
  self.detach_node(node_id)
  self.clear_pending_scroll_for(node_id)
  if node.kind == Popover {
    node.want_open = false
    self.untrack_open_popover(node_id)
    self.close_popover_overlay(node)
  }
  clear_uikit_border_layers(node)
  clear_uikit_outline(node)
  clear_uikit_gradient(node)
  clear_uikit_backdrop_blur(node)
  match node.scroll_view {
    Some(sv) => {
      sv.set_refresh_control(None)
      sv.set_delegate(None)
    }
    None => ()
  }
  match node.pan_recognizer_sub {
    Some(sub) => {
      sub.cancel()
      node.pan_recognizer_sub = None
    }
    None => ()
  }
  match node.pan_recognizer_gr {
    Some(gr) => {
      node.view.remove_gesture_recognizer(gr.as_uigesturerecognizer())
      node.pan_recognizer_gr = None
    }
    None => ()
  }
  clear_pan_tap_recognizer(node)
  uikit_input_teardown(node)
  match node.hover_recognizer_sub {
    Some(sub) => {
      sub.cancel()
      node.hover_recognizer_sub = None
    }
    None => ()
  }
  match node.hover_recognizer_gr {
    Some(gr) => {
      node.view.remove_gesture_recognizer(gr.as_uigesturerecognizer())
      node.hover_recognizer_gr = None
    }
    None => ()
  }
  for sub in node.subs {
    sub.cancel()
  }
  node.subs.clear()
  node.listener = None
  if !node.testid.is_empty() {
    match self.by_testid.get(node.testid) {
      Some(existing) if existing == node_id =>
        self.by_testid.remove(node.testid)
      _ => ()
    }
  }
  if self.focused_node == Some(node_id) {
    self.focused_node = None
  }
  self.nodes.remove(node_id)
  if node_id > 0 {
    self.free_node_ids.push(node_id)
  }
}
