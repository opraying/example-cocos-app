///|
/// `UiNativeReconciler.HostOps` implementation for `WinUI3Surface`.

///|
fn WinUI3Surface::alloc_node_id(self : WinUI3Surface) -> Int32 {
  if !self.free_node_ids.is_empty() {
    self.free_node_ids.pop().unwrap()
  } else {
    let id = self.next_id
    self.next_id = id + 1
    id
  }
}

///|
fn WinUI3Surface::create_node(
  self : WinUI3Surface,
  kind : @UiHostCore.NativeKind,
) -> Int32 {
  let id = self.alloc_node_id()
  let built : Result[
    (
      WinUI3Widget,
      @Microsoft_UI_Xaml.IUIElement,
      @Microsoft_UI_Xaml.IFrameworkElement,
    ),
    @Win32Runtime.Win32Failure,
  ] = try {
    let kind = kind.native_fallback_kind()
    match kind {
      Root | VStack | HStack | ZStack | Grid | Spacer | RowButton | Popover => {
        let (border, kids, outer, outer_fe) = make_border_canvas()
        if kind == Popover {
          outer.set_visibility(@Microsoft_UI_Xaml.Visibility::Collapsed)
        } else if kind == RowButton {
          match self.make_brush(b'\x00', b'\x00', b'\x00', b'\x00') {
            Some(tr) => border.set_background(tr) catch { _ => () }
            None => ()
          }
          let cb_id = register_event_cb(fn() {
            self.emit_event(id, @UiHostCore.HostEvent::Press)
          })
          ignore(c_subscribe_event(outer.as_com().raw(), 168, cb_id))
        }
        Ok((WContainer(border, kids), outer, outer_fe))
      }
      Scroll => {
        let border_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Border",
        )
        let border = @Microsoft_UI_Xaml_Controls.IBorder::query(border_raw)
        let sv_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.ScrollViewer",
        )
        let sv_cc = @Microsoft_UI_Xaml_Controls.IContentControl::query(sv_raw)
        let canvas_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Canvas",
        )
        let canvas_panel = @Microsoft_UI_Xaml_Controls.IPanel::query(canvas_raw)
        let canvas_fe = @Microsoft_UI_Xaml.IFrameworkElement::query(canvas_raw)
        let kids = match canvas_panel.children() {
          Some(c) => c
          None => @Win32Runtime.raise_hresult(-2147467261)
        }
        sv_cc.set_content(canvas_raw)
        border.set_child(@Microsoft_UI_Xaml.IUIElement::query(sv_raw))
        let sv = @Microsoft_UI_Xaml_Controls.IScrollViewer::query(sv_raw)
        let outer = @Microsoft_UI_Xaml.IUIElement::query(border_raw)
        let outer_fe = @Microsoft_UI_Xaml.IFrameworkElement::query(border_raw)
        Ok((WScroll(border, canvas_fe, kids, sv), outer, outer_fe))
      }
      Divider => {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Border",
        )
        let b = @Microsoft_UI_Xaml_Controls.IBorder::query(raw)
        Ok(
          (
            WDivider(b),
            @Microsoft_UI_Xaml.IUIElement::query(raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
          ),
        )
      }
      Label | Paragraph => {
        // A Border hosts the TextBlock so labels take styled backgrounds,
        // borders and corner radii like containers.
        let border_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Border",
        )
        let border = @Microsoft_UI_Xaml_Controls.IBorder::query(border_raw)
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.TextBlock",
        )
        let tb = @Microsoft_UI_Xaml_Controls.ITextBlock::query(raw)
        tb.set_font_size(13.0)
        if kind == Paragraph {
          tb.set_text_wrapping(2)
        } else {
          tb.set_text_trimming(2)
        }
        border.set_child(@Microsoft_UI_Xaml.IUIElement::query(raw))
        Ok(
          (
            WLabel(tb, border),
            @Microsoft_UI_Xaml.IUIElement::query(border_raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(border_raw),
          ),
        )
      }
      Icon => {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.TextBlock",
        )
        let tb = @Microsoft_UI_Xaml_Controls.ITextBlock::query(raw)
        tb.set_font_size(14.0)
        tb.set_line_height(14.0)
        tb.set_line_stacking_strategy(2)
        tb.set_text_alignment(0)
        match self.icon_font {
          Some(ff) => tb.set_font_family(ff) catch { _ => () }
          None => ()
        }
        Ok(
          (
            WIcon(tb),
            @Microsoft_UI_Xaml.IUIElement::query(raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
          ),
        )
      }
      Button => {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Button",
        )
        let ctrl = @Microsoft_UI_Xaml_Controls.IControl::query(raw)
        let cc = @Microsoft_UI_Xaml_Controls.IContentControl::query(raw)
        let bb = @Microsoft_UI_Xaml_Controls_Primitives.IButtonBase::query(raw)
        ctrl.set_font_size(13.0)
        ctrl.set_padding({ left: 8.0, top: 3.0, right: 8.0, bottom: 3.0, })
        let cb_id = register_event_cb(fn() {
          self.emit_event(id, @UiHostCore.HostEvent::Press)
        })
        ignore(c_subscribe_event(bb.as_com().raw(), 14, cb_id))
        Ok(
          (
            WButton(ctrl, cc),
            @Microsoft_UI_Xaml.IUIElement::query(raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
          ),
        )
      }
      MenuButton => {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Button",
        )
        let ctrl = @Microsoft_UI_Xaml_Controls.IControl::query(raw)
        let cc = @Microsoft_UI_Xaml_Controls.IContentControl::query(raw)
        let btn = @Microsoft_UI_Xaml_Controls.IButton::query(raw)
        ctrl.set_font_size(13.0)
        ctrl.set_padding({ left: 6.0, top: 2.0, right: 6.0, bottom: 2.0, })
        Ok(
          (
            WMenuButton(ctrl, cc, btn),
            @Microsoft_UI_Xaml.IUIElement::query(raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
          ),
        )
      }
      Segmented => {
        let border_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Border",
        )
        let border = @Microsoft_UI_Xaml_Controls.IBorder::query(border_raw)
        let sp_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.StackPanel",
        )
        let sp = @Microsoft_UI_Xaml_Controls.IStackPanel::query(sp_raw)
        sp.set_orientation(@Microsoft_UI_Xaml_Controls.Orientation::Horizontal)
        sp.set_spacing(4.0)
        let panel = @Microsoft_UI_Xaml_Controls.IPanel::query(sp_raw)
        let kids = match panel.children() {
          Some(c) => c
          None => @Win32Runtime.raise_hresult(-2147467261)
        }
        border.set_child(@Microsoft_UI_Xaml.IUIElement::query(sp_raw))
        Ok(
          (
            WSegmented(border, kids, []),
            @Microsoft_UI_Xaml.IUIElement::query(border_raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(border_raw),
          ),
        )
      }
      Checkbox => {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.CheckBox",
        )
        let ctrl = @Microsoft_UI_Xaml_Controls.IControl::query(raw)
        let cc = @Microsoft_UI_Xaml_Controls.IContentControl::query(raw)
        let tb = @Microsoft_UI_Xaml_Controls_Primitives.IToggleButton::query(
          raw,
        )
        ctrl.set_font_size(13.0)
        let on_id = register_event_cb(fn() {
          self.emit_event(id, @UiHostCore.HostEvent::ChangeBool(true))
        })
        let off_id = register_event_cb(fn() {
          self.emit_event(id, @UiHostCore.HostEvent::ChangeBool(false))
        })
        ignore(c_subscribe_event(tb.as_com().raw(), 10, on_id))
        ignore(c_subscribe_event(tb.as_com().raw(), 12, off_id))
        Ok(
          (
            WCheckbox(cc, tb),
            @Microsoft_UI_Xaml.IUIElement::query(raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
          ),
        )
      }
      Switch => {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.ToggleSwitch",
        )
        let ts = @Microsoft_UI_Xaml_Controls.IToggleSwitch::query(raw)
        match self.box_str("") {
          Some(empty) => {
            ts.set_on_content(empty) catch {
              _ => ()
            }
            ts.set_off_content(empty) catch {
              _ => ()
            }
          }
          None => ()
        }
        let cb_id = register_event_cb(fn() {
          let v = ts.is_on() catch { _ => false }
          self.emit_event(id, @UiHostCore.HostEvent::ChangeBool(v))
        })
        ignore(c_subscribe_event(ts.as_com().raw(), 21, cb_id))
        Ok(
          (
            WSwitch(ts),
            @Microsoft_UI_Xaml.IUIElement::query(raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
          ),
        )
      }
      TextField | SearchField => {
        // The Border swaps its child to a PasswordBox for `__secure`.
        let border_raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Border",
        )
        let border = @Microsoft_UI_Xaml_Controls.IBorder::query(border_raw)
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.TextBox",
        )
        let ctrl = @Microsoft_UI_Xaml_Controls.IControl::query(raw)
        let tb = @Microsoft_UI_Xaml_Controls.ITextBox::query(raw)
        ctrl.set_font_size(13.0)
        let cb_id = register_event_cb(fn() {
          let s = tb.text() catch { _ => "" }
          self.emit_event(id, @UiHostCore.HostEvent::Edit(s))
        })
        ignore(c_subscribe_event(tb.as_com().raw(), 58, cb_id))
        border.set_child(@Microsoft_UI_Xaml.IUIElement::query(raw))
        Ok(
          (
            WTextBox(border, tb),
            @Microsoft_UI_Xaml.IUIElement::query(border_raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(border_raw),
          ),
        )
      }
      Slider => {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Slider",
        )
        let rb = @Microsoft_UI_Xaml_Controls_Primitives.IRangeBase::query(raw)
        let cb_id = register_event_cb(fn() {
          let v = rb.value() catch { _ => 0.0 }
          self.emit_event(id, @UiHostCore.HostEvent::ChangeNum(v))
        })
        ignore(c_subscribe_event(rb.as_com().raw(), 16, cb_id))
        Ok(
          (
            WSlider(rb),
            @Microsoft_UI_Xaml.IUIElement::query(raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
          ),
        )
      }
      Image => Ok(self.make_image_widget())
      Progress => {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.ProgressBar",
        )
        let rb = @Microsoft_UI_Xaml_Controls_Primitives.IRangeBase::query(raw)
        rb.set_minimum(0.0)
        rb.set_maximum(100.0)
        Ok(
          (
            WProgress(rb),
            @Microsoft_UI_Xaml.IUIElement::query(raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
          ),
        )
      }
      _ => {
        let raw = @Roapi.ro_activate_instance(
          "Microsoft.UI.Xaml.Controls.Border",
        )
        let b = @Microsoft_UI_Xaml_Controls.IBorder::query(raw)
        Ok(
          (
            WEmpty(b),
            @Microsoft_UI_Xaml.IUIElement::query(raw),
            @Microsoft_UI_Xaml.IFrameworkElement::query(raw),
          ),
        )
      }
    }
  } catch {
    e => Err(e)
  }
  match built {
    Ok((widget, outer, outer_fe)) => {
      self.insert_built_node(id, kind, widget, outer, outer_fe)
      id
    }
    Err(_) => id
  }
}

///|
/// Register a built widget as node `id` (shared by `create_node` and the
/// system extended views in `winui3_system_views.mbt`).
fn WinUI3Surface::insert_built_node(
  self : WinUI3Surface,
  id : Int32,
  kind : @UiHostCore.NativeKind,
  widget : WinUI3Widget,
  outer : @Microsoft_UI_Xaml.IUIElement,
  outer_fe : @Microsoft_UI_Xaml.IFrameworkElement,
) -> Unit {
  let node = new_winui3_node(kind, widget, outer, outer_fe)
  self.nodes.set(id, node)
  self.apply_semantic_surface(node)
  self.apply_semantic_color(node)
}

///|
fn WinUI3Surface::parent_children_vec(
  self : WinUI3Surface,
  parent_id : Int32,
) -> @Win32Runtime.ComPtr? {
  match self.nodes.get(parent_id) {
    Some(p) =>
      match p.widget {
        WContainer(_, kids) | WScroll(_, _, kids, _) => Some(kids)
        _ => None
      }
    None => None
  }
}

///|
fn WinUI3Surface::detach_node(self : WinUI3Surface, child_id : Int32) -> Unit {
  guard self.nodes.get(child_id) is Some(child) else { return }
  match child.parent_id {
    Some(pid) => {
      match self.nodes.get(pid) {
        Some(parent) =>
          match parent.children.search(child_id) {
            Some(idx) => ignore(parent.children.remove(idx))
            None => ()
          }
        None => ()
      }
      match self.parent_children_vec(pid) {
        Some(kids) =>
          match
            (@Microsoft_UI_Xaml.ivector_index_of(kids, child.outer.as_com()) catch {
              _ => None
            }) {
            Some(idx) =>
              @Microsoft_UI_Xaml.ivector_remove_at(kids, idx) catch {
                _ => ()
              }
            None => ()
          }
        None => ()
      }
      child.parent_id = None
    }
    None => ()
  }
}

///|
fn WinUI3Surface::insert_before(
  self : WinUI3Surface,
  parent_id : Int32,
  child_id : Int32,
  anchor_id : Int32?,
) -> Unit {
  self.detach_node(child_id)
  guard self.nodes.get(parent_id) is Some(parent) else { return }
  guard self.nodes.get(child_id) is Some(child) else { return }
  child.parent_id = Some(parent_id)
  child.has_frame = false
  match self.parent_children_vec(parent_id) {
    Some(kids) => {
      let mut inserted = false
      match anchor_id {
        Some(aid) =>
          match self.nodes.get(aid) {
            Some(anchor) =>
              match
                (@Microsoft_UI_Xaml.ivector_index_of(
                  kids,
                  anchor.outer.as_com(),
                ) catch {
                  _ => None
                }) {
                Some(idx) => {
                  @Microsoft_UI_Xaml.ivector_insert_at(
                    kids,
                    idx,
                    child.outer.as_com(),
                  ) catch {
                    _ => ()
                  }
                  inserted = true
                }
                None => ()
              }
            None => ()
          }
        None => ()
      }
      if !inserted {
        @Microsoft_UI_Xaml.ivector_append(kids, child.outer.as_com()) catch {
          _ => ()
        }
      }
    }
    None => ()
  }
  match anchor_id {
    Some(aid) =>
      match parent.children.search(aid) {
        Some(idx) => parent.children.insert(idx, child_id)
        None => parent.children.push(child_id)
      }
    None => parent.children.push(child_id)
  }
}

///|
fn WinUI3Surface::emit_event(
  self : WinUI3Surface,
  id : Int32,
  ev : @UiHostCore.HostEvent,
) -> Unit {
  if self.closed {
    return
  }
  match self.nodes.get(id) {
    Some(node) if !node.suppress_echo =>
      match node.listener {
        Some(cb) => cb(ev)
        None => ()
      }
    _ => ()
  }
}

///|
fn WinUI3Surface::destroy_node(self : WinUI3Surface, id : Int32) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  self.input_teardown(id)
  for cb_id in node.event_cb_ids {
    event_callbacks.remove(cb_id)
  }
  node.event_cb_ids.clear()
  if !node.testid.is_empty() &&
    self.testids.get(node.testid) is Some(owner) &&
    owner == id {
    self.testids.remove(node.testid)
  }
  self.detach_node(id)
  self.nodes.remove(id)
  if id > 0 {
    self.free_node_ids.push(id)
  }
}

///|
fn WinUI3Surface::sync_segmented(
  self : WinUI3Surface,
  node_id : Int32,
  node : WinUI3Node,
) -> Unit {
  guard node.widget is WSegmented(_, kids, btns) else { return }
  @Microsoft_UI_Xaml.ivector_clear(kids) catch {
    _ => ()
  }
  btns.clear()
  for cb_id in node.event_cb_ids {
    event_callbacks.remove(cb_id)
  }
  node.event_cb_ids.clear()
  for pair in node.items {
    let (item_id, label) = pair
    let res : Result[@Win32Runtime.ComPtr, @Win32Runtime.Win32Failure] = Ok(
      @Roapi.ro_activate_instance("Microsoft.UI.Xaml.Controls.Button"),
    ) catch {
      e => Err(e)
    }
    match res {
      Ok(raw) =>
        try {
          let ctrl = @Microsoft_UI_Xaml_Controls.IControl::query(raw)
          ctrl.set_font_size(12.0)
          ctrl.set_padding({ left: 10.0, top: 4.0, right: 10.0, bottom: 4.0, })
          ctrl.set_corner_radius({
            top_left: 6.0,
            top_right: 6.0,
            bottom_right: 6.0,
            bottom_left: 6.0,
          })
          let cc = @Microsoft_UI_Xaml_Controls.IContentControl::query(raw)
          match self.box_str(label) {
            Some(b) => cc.set_content(b)
            None => ()
          }
          if item_id == node.selected {
            match self.make_brush(b'\xFF', b'\x00', b'\x67', b'\xC0') {
              Some(bg) => ctrl.set_background(bg)
              None => ()
            }
            match self.make_brush(b'\xFF', b'\xFF', b'\xFF', b'\xFF') {
              Some(fg) => ctrl.set_foreground(fg)
              None => ()
            }
          }
          let bb = @Microsoft_UI_Xaml_Controls_Primitives.IButtonBase::query(
            raw,
          )
          let chosen = item_id
          let cb_id = register_event_cb(fn() {
            self.emit_event(node_id, @UiHostCore.HostEvent::ChangeStr(chosen))
          })
          node.event_cb_ids.push(cb_id)
          ignore(c_subscribe_event(bb.as_com().raw(), 14, cb_id))
          let ui = @Microsoft_UI_Xaml.IUIElement::query(raw)
          @Microsoft_UI_Xaml.ivector_append(kids, ui.as_com())
          btns.push((item_id, raw))
        } catch {
          _ => ()
        }
      Err(_) => ()
    }
  }
}

///|
fn WinUI3Surface::sync_menu_flyout(
  self : WinUI3Surface,
  node_id : Int32,
  node : WinUI3Node,
  btn : @Microsoft_UI_Xaml_Controls.IButton,
) -> Unit {
  for cb_id in node.event_cb_ids {
    event_callbacks.remove(cb_id)
  }
  node.event_cb_ids.clear()
  try {
    let mf_raw = @Roapi.ro_activate_instance(
      "Microsoft.UI.Xaml.Controls.MenuFlyout",
    )
    let mf = @Microsoft_UI_Xaml_Controls.IMenuFlyout::query(mf_raw)
    match mf.items() {
      Some(items_vec) =>
        for pair in node.items {
          let (item_id, label) = pair
          if label == "---" || label.is_empty() {
            let sep_raw = @Roapi.ro_activate_instance(
              "Microsoft.UI.Xaml.Controls.MenuFlyoutSeparator",
            )
            let base = @Microsoft_UI_Xaml_Controls.IMenuFlyoutItemBase::query(
              sep_raw,
            )
            @Microsoft_UI_Xaml.ivector_append(items_vec, base.as_com())
          } else {
            let mfi_raw = @Roapi.ro_activate_instance(
              "Microsoft.UI.Xaml.Controls.MenuFlyoutItem",
            )
            let mfi = @Microsoft_UI_Xaml_Controls.IMenuFlyoutItem::query(
              mfi_raw,
            )
            mfi.set_text(label)
            let chosen = item_id
            let cb_id = register_event_cb(fn() {
              self.emit_event(node_id, @UiHostCore.HostEvent::ChangeStr(chosen))
            })
            node.event_cb_ids.push(cb_id)
            ignore(c_subscribe_event(mfi.as_com().raw(), 17, cb_id))
            let base = @Microsoft_UI_Xaml_Controls.IMenuFlyoutItemBase::query(
              mfi_raw,
            )
            @Microsoft_UI_Xaml.ivector_append(items_vec, base.as_com())
          }
        }
      None => ()
    }
    btn.set_flyout(mf_raw)
  } catch {
    _ => ()
  }
}

///|
fn WinUI3Surface::sync_button_content(
  self : WinUI3Surface,
  node : WinUI3Node,
  ctrl : @Microsoft_UI_Xaml_Controls.IControl,
  cc : @Microsoft_UI_Xaml_Controls.IContentControl,
) -> Unit {
  if !node.symbol.is_empty() && node.title.is_empty() {
    ctrl.set_padding({ left: 5.0, top: 2.0, right: 5.0, bottom: 2.0, }) catch {
      _ => ()
    }
    let (glyph, fb) = @HostSegoeIcons.sf_symbol_to_segoe_pair(node.symbol)
    try {
      let tb_raw = @Roapi.ro_activate_instance(
        "Microsoft.UI.Xaml.Controls.TextBlock",
      )
      let tb = @Microsoft_UI_Xaml_Controls.ITextBlock::query(tb_raw)
      tb.set_font_size(14.0)
      tb.set_line_height(14.0)
      tb.set_line_stacking_strategy(2)
      let tb_fe = @Microsoft_UI_Xaml.IFrameworkElement::query(tb_raw)
      tb_fe.set_vertical_alignment(@Microsoft_UI_Xaml.VerticalAlignment::Center)
      match self.icon_font {
        Some(ff) => {
          tb.set_font_family(ff)
          tb.set_text(glyph)
        }
        None => tb.set_text(fb)
      }
      cc.set_content(tb_raw)
    } catch {
      _ => ()
    }
    return
  }
  ctrl.set_padding({ left: 10.0, top: 4.0, right: 10.0, bottom: 4.0, }) catch {
    _ => ()
  }
  if !node.symbol.is_empty() && !node.title.is_empty() {
    let (glyph, fb) = @HostSegoeIcons.sf_symbol_to_segoe_pair(node.symbol)
    try {
      let sp_raw = @Roapi.ro_activate_instance(
        "Microsoft.UI.Xaml.Controls.StackPanel",
      )
      let sp = @Microsoft_UI_Xaml_Controls.IStackPanel::query(sp_raw)
      sp.set_orientation(@Microsoft_UI_Xaml_Controls.Orientation::Horizontal)
      sp.set_spacing(6.0)
      let sp_fe = @Microsoft_UI_Xaml.IFrameworkElement::query(sp_raw)
      sp_fe.set_vertical_alignment(@Microsoft_UI_Xaml.VerticalAlignment::Center)
      let panel = @Microsoft_UI_Xaml_Controls.IPanel::query(sp_raw)
      match panel.children() {
        Some(kids) => {
          let ic_raw = @Roapi.ro_activate_instance(
            "Microsoft.UI.Xaml.Controls.TextBlock",
          )
          let ic_tb = @Microsoft_UI_Xaml_Controls.ITextBlock::query(ic_raw)
          ic_tb.set_font_size(13.0)
          ic_tb.set_line_height(13.0)
          ic_tb.set_line_stacking_strategy(2)
          let ic_fe = @Microsoft_UI_Xaml.IFrameworkElement::query(ic_raw)
          ic_fe.set_vertical_alignment(
            @Microsoft_UI_Xaml.VerticalAlignment::Center,
          )
          match self.icon_font {
            Some(ff) => {
              ic_tb.set_font_family(ff)
              ic_tb.set_text(glyph)
            }
            None => ic_tb.set_text(fb)
          }
          let lb_raw = @Roapi.ro_activate_instance(
            "Microsoft.UI.Xaml.Controls.TextBlock",
          )
          let lb_tb = @Microsoft_UI_Xaml_Controls.ITextBlock::query(lb_raw)
          lb_tb.set_font_size(13.0)
          lb_tb.set_text(node.title)
          let lb_fe = @Microsoft_UI_Xaml.IFrameworkElement::query(lb_raw)
          lb_fe.set_vertical_alignment(
            @Microsoft_UI_Xaml.VerticalAlignment::Center,
          )
          lb_fe.set_margin({ left: 0.0, top: -1.0, right: 0.0, bottom: 0.0, })
          @Microsoft_UI_Xaml.ivector_append(
            kids,
            @Microsoft_UI_Xaml.IUIElement::query(ic_raw).as_com(),
          )
          @Microsoft_UI_Xaml.ivector_append(
            kids,
            @Microsoft_UI_Xaml.IUIElement::query(lb_raw).as_com(),
          )
          cc.set_content(sp_raw)
        }
        None => ()
      }
    } catch {
      _ => ()
    }
    return
  }
  match self.box_str(node.title) {
    Some(b) => cc.set_content(b) catch { _ => () }
    None => ()
  }
}

///|
fn WinUI3Surface::set_prop(
  self : WinUI3Surface,
  id : Int32,
  prop : @UiHostCore.HostProp,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  node.suppress_echo = true
  defer {
    node.suppress_echo = false
  }
  match prop {
    Text(s) => {
      node.text = s
      match node.widget {
        WLabel(tb, _) => tb.set_text(s) catch { _ => () }
        WTextBox(_, box) => self.set_field_text(node, box, s)
        WCheckbox(cc, _) | WButton(_, cc) | WMenuButton(_, cc, _) =>
          match self.box_str(s) {
            Some(b) => cc.set_content(b) catch { _ => () }
            None => ()
          }
        _ => ()
      }
    }
    Title(s) => {
      node.title = s
      match node.widget {
        WButton(ctrl, cc) | WMenuButton(ctrl, cc, _) =>
          self.sync_button_content(node, ctrl, cc)
        WCheckbox(cc, _) =>
          match self.box_str(s) {
            Some(b) => cc.set_content(b) catch { _ => () }
            None => ()
          }
        WSwitch(ts) =>
          match self.box_str(s) {
            Some(b) => ts.set_header(b) catch { _ => () }
            None => ()
          }
        _ => ()
      }
    }
    Symbol(sym) => {
      node.symbol = sym
      let (glyph, fb) = @HostSegoeIcons.sf_symbol_to_segoe_pair(sym)
      match node.widget {
        WIcon(tb) =>
          tb.set_text(if self.icon_font is Some(_) { glyph } else { fb }) catch {
            _ => ()
          }
        WButton(ctrl, cc) | WMenuButton(ctrl, cc, _) =>
          self.sync_button_content(node, ctrl, cc)
        _ => ()
      }
    }
    Placeholder(s) => {
      node.placeholder = s
      match node.widget {
        WTextBox(_, box) => {
          box.set_placeholder_text(s) catch {
            _ => ()
          }
          match node.secure_box {
            Some(pb) =>
              com_put_string(pb, PASSWORD_BOX_PUT_PLACEHOLDER, s) catch {
                _ => ()
              }
            None => ()
          }
        }
        _ => ()
      }
    }
    Checked(v) =>
      match node.widget {
        WCheckbox(_, tb) =>
          match self.box_bool(v) {
            Some(b) => tb.set_is_checked(b) catch { _ => () }
            None => ()
          }
        WSwitch(ts) => ts.set_is_on(v) catch { _ => () }
        _ => ()
      }
    Value(s) => {
      node.text = s
      match node.widget {
        WTextBox(_, box) => self.set_field_text(node, box, s)
        _ => ()
      }
    }
    NumValue(v) =>
      match node.widget {
        WSlider(rb) => rb.set_value(v) catch { _ => () }
        WProgress(rb) => {
          let pct = if v <= 1.0 { v * 100.0 } else { v }
          rb.set_value(pct) catch {
            _ => ()
          }
        }
        _ => ()
      }
    Min(v) =>
      match node.widget {
        WSlider(rb) => rb.set_minimum(v) catch { _ => () }
        _ => ()
      }
    Max(v) =>
      match node.widget {
        WSlider(rb) => rb.set_maximum(v) catch { _ => () }
        _ => ()
      }
    Items(arr) => {
      node.items = arr
      match node.widget {
        WSegmented(_, _, _) => self.sync_segmented(id, node)
        WMenuButton(_, _, btn) => self.sync_menu_flyout(id, node, btn)
        _ => ()
      }
    }
    Selected(s) => {
      node.selected = s
      if node.widget is WSegmented(_, _, _) {
        self.sync_segmented(id, node)
      }
    }
    FontSize(sz) => {
      node.font_size = sz
      match node.widget {
        WLabel(tb, _) => tb.set_font_size(sz) catch { _ => () }
        WIcon(tb) => {
          tb.set_font_size(sz) catch {
            _ => ()
          }
          tb.set_line_height(sz) catch {
            _ => ()
          }
        }
        _ => ()
      }
    }
    FontWeight(w) => {
      let wt_i : Int32 = match w {
        Regular => 400
        Medium => 500
        Semibold => 600
        Bold => 700
      }
      node.font_weight = wt_i
      match node.widget {
        WLabel(tb, _) => c_tb_set_fw(tb.as_com().raw(), wt_i.to_uint16())
        _ => ()
      }
    }
    TextRole(r) => {
      let (sz, wt_i) : (Double, Int32) = match r {
        HeroTitle => (24.0, 700)
        Title => (18.0, 600)
        SectionHeader => (12.0, 600)
        Body => (13.0, 400)
        Caption => (11.0, 400)
        Mono => (12.0, 400)
      }
      node.font_size = sz
      node.font_weight = wt_i
      match node.widget {
        WLabel(tb, _) => {
          tb.set_font_size(sz) catch {
            _ => ()
          }
          c_tb_set_fw(tb.as_com().raw(), wt_i.to_uint16())
        }
        _ => ()
      }
    }
    Color(c) => {
      node.color_tok = Some(c)
      self.apply_semantic_color(node)
    }
    Surface(tok) => {
      node.surface_tok = Some(tok)
      self.apply_semantic_surface(node)
    }
    Border(on) => {
      node.border_on = on
      self.apply_semantic_surface(node)
    }
    CornerRadius(r) => {
      node.corner_radius = Some(r)
      self.apply_semantic_surface(node)
    }
    Variant(v) =>
      if node.widget is WButton(ctrl, _) &&
        (v == "primary" || v == "prominent" || v == "accent") {
        match self.make_brush(b'\xFF', b'\x00', b'\x67', b'\xC0') {
          Some(bg) => ctrl.set_background(bg) catch { _ => () }
          None => ()
        }
        match self.make_brush(b'\xFF', b'\xFF', b'\xFF', b'\xFF') {
          Some(fg) => ctrl.set_foreground(fg) catch { _ => () }
          None => ()
        }
      }
    Padding(ins) => {
      node.leaf_pad_w = ins.left + ins.right
      node.leaf_pad_h = ins.top + ins.bottom
      match node.widget {
        WLabel(tb, _) | WIcon(tb) =>
          tb.set_padding({
            left: ins.left,
            top: ins.top,
            right: ins.right,
            bottom: ins.bottom,
          }) catch {
            _ => ()
          }
        _ => ()
      }
    }
    Open(open) => {
      node.popover_open = open
      if node.kind == Popover {
        node.outer.set_visibility(
          if open {
            @Microsoft_UI_Xaml.Visibility::Visible
          } else {
            @Microsoft_UI_Xaml.Visibility::Collapsed
          },
        ) catch {
          _ => ()
        }
      }
    }
    Vertical(v) => node.vertical = v
    TestId(tid) => {
      if !node.testid.is_empty() &&
        node.testid != tid &&
        self.testids.get(node.testid) is Some(owner) &&
        owner == id {
        self.testids.remove(node.testid)
      }
      node.testid = tid
      if !tid.is_empty() {
        self.testids[tid] = id
      }
    }
    ImageSource(src) => self.set_image_source(node, src)
    ImageFit(fit) =>
      match node.widget {
        WImage(_, image, _) =>
          ignore(c_image_set_stretch(image.raw(), winui3_image_stretch(fit)))
        _ => ()
      }
    CustomProp("input_enabled", Bool(en)) => self.set_input_enabled(id, en)
    CustomProp("input_wheel", Str(raw)) => self.set_input_wheel(id, raw)
    CustomProp(key, val) =>
      match winui3_secure_prop(key, val) {
        Some(secure) => self.set_field_secure(id, node, secure)
        None => ()
      }
    _ => ()
  }
}

///|
/// `UiKitSystem.secure_field`: `custom:__secure` (and the legacy
/// `custom:secure`) turn a `TextField` into a `PasswordBox`.
fn winui3_secure_prop(key : String, val : @UiHostCore.HostPropValue) -> Bool? {
  guard key == "__secure" || key == "secure" else { return None }
  match val {
    Bool(b) => Some(b)
    Num(n) => Some(n != 0.0)
    Str(s) => Some(s == "true" || s == "1")
    _ => None
  }
}

///|
fn WinUI3Surface::set_field_text(
  _self : WinUI3Surface,
  node : WinUI3Node,
  box : @Microsoft_UI_Xaml_Controls.ITextBox,
  s : String,
) -> Unit {
  match node.secure_box {
    Some(pb) if node.secure =>
      com_put_string(pb, PASSWORD_BOX_PUT_PASSWORD, s) catch {
        _ => ()
      }
    _ => box.set_text(s) catch { _ => () }
  }
}

///|
/// Swap the field's Border child between its `TextBox` and a
/// `PasswordBox` (created on first use) carrying the same text,
/// placeholder and `Edit` events.
fn WinUI3Surface::set_field_secure(
  self : WinUI3Surface,
  id : Int32,
  node : WinUI3Node,
  secure : Bool,
) -> Unit {
  guard node.widget is WTextBox(host, tb) else { return }
  if node.secure == secure {
    return
  }
  try {
    if secure {
      let current = tb.text() catch { _ => node.text }
      let pb = match node.secure_box {
        Some(pb) => pb
        None => {
          let (_, pb) = activate_as(
            "Microsoft.UI.Xaml.Controls.PasswordBox", iid_password_box,
          )
          @Microsoft_UI_Xaml_Controls.IControl::query(pb).set_font_size(
            node.font_size,
          )
          let cb_id = register_event_cb(fn() {
            let s = com_get_string(pb, PASSWORD_BOX_GET_PASSWORD) catch {
              _ => ""
            }
            self.emit_event(id, @UiHostCore.HostEvent::Edit(s))
          })
          node.event_cb_ids.push(cb_id)
          ignore(
            c_subscribe_event(
              pb.raw(),
              PASSWORD_BOX_ADD_PASSWORD_CHANGED,
              cb_id,
            ),
          )
          node.secure_box = Some(pb)
          pb
        }
      }
      com_put_string(pb, PASSWORD_BOX_PUT_PLACEHOLDER, node.placeholder)
      com_put_string(pb, PASSWORD_BOX_PUT_PASSWORD, current)
      host.set_child(@Microsoft_UI_Xaml.IUIElement::query(pb))
    } else {
      let current = match node.secure_box {
        Some(pb) =>
          com_get_string(pb, PASSWORD_BOX_GET_PASSWORD) catch {
            _ => node.text
          }
        None => node.text
      }
      tb.set_text(current)
      host.set_child(@Microsoft_UI_Xaml.IUIElement::query(tb.as_com()))
    }
    node.secure = secure
  } catch {
    _ => ()
  }
}

///|
/// Per-side border paint from `ViewVisuals.border_sides` (`None` when every
/// width is zero). XAML takes one brush: the first painted side's colour.
fn winui3_border_paint(
  sides : @TailwindTokens.BorderSides?,
) -> WinUI3BorderPaint? {
  guard sides is Some(bs) else { return None }
  let w = bs.top_width
    .max(bs.right_width)
    .max(bs.bottom_width)
    .max(bs.left_width)
  guard w > 0.0 else { return None }
  let color_u32 = if bs.top_width > 0.0 {
    bs.top_color
  } else if bs.right_width > 0.0 {
    bs.right_color
  } else if bs.bottom_width > 0.0 {
    bs.bottom_color
  } else {
    bs.left_color
  }
  Some({
    left: bs.left_width,
    top: bs.top_width,
    right: bs.right_width,
    bottom: bs.bottom_width,
    color: @TailwindTokens.RgbaColor::from_u32(color_u32),
  })
}

///|
/// XAML font weight for a CSS weight (`0` keeps `fallback`).
fn winui3_css_font_weight(weight : Int32, fallback : Int32) -> Int32 {
  if weight <= 0 {
    fallback
  } else {
    weight.max(100).min(900)
  }
}

///|
fn WinUI3Surface::apply_visuals(
  self : WinUI3Surface,
  id : Int32,
  visuals : @FabricStyle.NodeVisuals,
  _patch : @FabricStyle.VisualPatch,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  let collapsed = visuals.view.hidden ||
    (node.kind == Popover && !node.popover_open)
  node.outer.set_visibility(
    if collapsed {
      @Microsoft_UI_Xaml.Visibility::Collapsed
    } else {
      @Microsoft_UI_Xaml.Visibility::Visible
    },
  ) catch {
    _ => ()
  }
  node.visual_opacity = visuals.view.opacity.max(0.0).min(1.0)
  node.outer.set_opacity(node.visual_opacity) catch {
    _ => ()
  }
  let pe_none = visuals.view.pointer_events ==
    Some(@FabricStyle.PointerEventsMode::None_)
  if node.pointer_events_none != pe_none {
    node.pointer_events_none = pe_none
    if node.pres_interactive is None {
      node.outer.set_is_hit_test_visible(!pe_none) catch {
        _ => ()
      }
    }
  }
  // Text: size / weight for every text-bearing node, colour when explicit
  // (Styled), or the system widget colour (System chrome).
  let (font_size, font_weight, text_color) : (
    Double,
    Int32,
    @TailwindTokens.RgbaColor?,
  ) = match visuals.chrome_mode {
    Styled =>
      (
        visuals.text.font_size,
        visuals.text.font_weight,
        // Own (explicit) or inherited (`text-*` on an ancestor, alpha > 0)
        // colour, exactly like AppKit: a label inside a `bg-primary
        // text-primary-foreground` chip must not fall back to the theme
        // foreground (dark text on the accent fill).
        if visuals.text.color_explicit || visuals.text.color.a() > 0 {
          Some(visuals.text.color)
        } else {
          None
        },
      )
    System(_) =>
      match visuals.system {
        Some(sys) => (sys.font_size, sys.font_weight, sys.text_color)
        None => (0.0, 0, None)
      }
  }
  self.apply_visual_text(node, font_size, font_weight, text_color)
  match visuals.chrome_mode {
    Styled => {
      node.visual_bg = if visuals.view.background.a() > 0 {
        Some(visuals.view.background)
      } else {
        None
      }
      node.visual_border = winui3_border_paint(visuals.view.border_sides)
      let had_radii = node.styled_radii is Some(_)
      node.styled_radii = match visuals.view.corner_radii {
        Some(cr) => Some((cr.tl, cr.tr, cr.br, cr.bl))
        None => None
      }
      match node.widget {
        WContainer(b, _)
        | WScroll(b, _, _, _)
        | WLabel(_, b)
        | WSegmented(b, _, _)
        | WEmpty(b)
        | WImage(b, _, _) => {
          if had_radii &&
            node.styled_radii is None &&
            node.corner_radius is None &&
            winui3_token_radius(node.surface_tok) is None {
            b.set_corner_radius({
              top_left: 0.0,
              top_right: 0.0,
              bottom_right: 0.0,
              bottom_left: 0.0,
            }) catch {
              _ => ()
            }
          }
          self.apply_semantic_surface(node)
        }
        WButton(ctrl, _) | WMenuButton(ctrl, _, _) =>
          self.apply_control_paint(node, ctrl)
        WTextBox(_, box) =>
          self.apply_control_paint(
            node,
            @Microsoft_UI_Xaml_Controls.IControl::query(box.as_com()) catch {
              _ => return
            },
          )
        _ => ()
      }
    }
    System(_) => ()
  }
}

///|
/// Readable text over a styled control background when no text colour is
/// given: the theme foreground follows the window theme, so a light `bg-*`
/// in dark mode would otherwise carry white text (Rec. 601 luma split).
fn winui3_contrast_fg(
  bg : @TailwindTokens.RgbaColor,
) -> @TailwindTokens.RgbaColor? {
  if bg.a() < 128 {
    return None
  }
  let luma = bg.r() * 299 + bg.g() * 587 + bg.b() * 114
  Some(
    @TailwindTokens.RgbaColor::from_u32(
      if luma > 140000 {
        0x1A1A1AFFU
      } else {
        0xFFFFFFFFU
      },
    ),
  )
}

///|
/// Styled background / border on a native XAML `Control` (only painted
/// values are written, so controls keep their Fluent chrome otherwise).
fn WinUI3Surface::apply_control_paint(
  self : WinUI3Surface,
  node : WinUI3Node,
  ctrl : @Microsoft_UI_Xaml_Controls.IControl,
) -> Unit {
  match node.visual_bg {
    Some(c) =>
      match self.make_brush_rgba(c) {
        Some(br) => ctrl.set_background(br) catch { _ => () }
        None => ()
      }
    None => ()
  }
  // Text colour: explicit (`apply_visual_text`) or contrasting the bg.
  let fg = match node.visual_fg {
    Some(_) => node.visual_fg
    None =>
      match node.visual_bg {
        Some(bg) => winui3_contrast_fg(bg)
        None => None
      }
  }
  match fg {
    Some(c) => {
      if node.visual_fg is None {
        match self.make_brush_rgba(c) {
          Some(br) => ctrl.set_foreground(br) catch { _ => () }
          None => ()
        }
      }
      match node.widget {
        WTextBox(_, box) =>
          match
            self.make_brush_rgba(
              @TailwindTokens.RgbaColor::from_u32(
                (c.r().reinterpret_as_uint() << 24) |
                (c.g().reinterpret_as_uint() << 16) |
                (c.b().reinterpret_as_uint() << 8) |
                0x99U,
              ),
            ) {
            Some(br) => box.set_placeholder_foreground(br) catch { _ => () }
            None => ()
          }
        _ => ()
      }
    }
    None => ()
  }
  match node.visual_border {
    Some(bp) => {
      match self.make_brush_rgba(bp.color) {
        Some(br) => ctrl.set_border_brush(br) catch { _ => () }
        None => ()
      }
      ctrl.set_border_thickness({
        left: bp.left,
        top: bp.top,
        right: bp.right,
        bottom: bp.bottom,
      }) catch {
        _ => ()
      }
    }
    None => ()
  }
  match node.styled_radii {
    Some((tl, tr, br, bl)) =>
      ctrl.set_corner_radius({
        top_left: tl,
        top_right: tr,
        bottom_right: br,
        bottom_left: bl,
      }) catch {
        _ => ()
      }
    None => ()
  }
}

///|
/// Font size / weight / colour from `apply_visuals` onto labels and the
/// text of native controls (`measure_leaf` reads the same size/weight).
fn WinUI3Surface::apply_visual_text(
  self : WinUI3Surface,
  node : WinUI3Node,
  font_size : Double,
  font_weight : Int32,
  color : @TailwindTokens.RgbaColor?,
) -> Unit {
  match node.widget {
    WLabel(tb, _) => {
      if font_size > 0.0 && font_size != node.font_size {
        node.font_size = font_size
        tb.set_font_size(font_size) catch {
          _ => ()
        }
      }
      let fw = winui3_css_font_weight(font_weight, node.font_weight)
      if fw != node.font_weight {
        node.font_weight = fw
        c_tb_set_fw(tb.as_com().raw(), fw.to_uint16())
      }
      if node.visual_fg != color {
        node.visual_fg = color
        self.apply_semantic_color(node)
      }
    }
    WIcon(_) | WImage(_, _, _) =>
      if node.visual_fg != color {
        node.visual_fg = color
        self.apply_semantic_color(node)
      }
    WButton(ctrl, _) | WMenuButton(ctrl, _, _) =>
      match color {
        Some(c) => {
          node.visual_fg = color
          match self.make_brush_rgba(c) {
            Some(br) => ctrl.set_foreground(br) catch { _ => () }
            None => ()
          }
        }
        None => ()
      }
    WTextBox(_, box) => {
      let ctrl = @Microsoft_UI_Xaml_Controls.IControl::query(box.as_com()) catch {
        _ => return
      }
      if font_size > 0.0 && font_size != node.font_size {
        node.font_size = font_size
        ctrl.set_font_size(font_size) catch {
          _ => ()
        }
        match node.secure_box {
          Some(pb) =>
            (@Microsoft_UI_Xaml_Controls.IControl::query(pb) catch {
              _ => return
            }).set_font_size(font_size) catch {
              _ => ()
            }
          None => ()
        }
      }
      match color {
        Some(c) => {
          node.visual_fg = color
          match self.make_brush_rgba(c) {
            Some(br) => ctrl.set_foreground(br) catch { _ => () }
            None => ()
          }
        }
        None => ()
      }
    }
    _ => ()
  }
}

///|
fn WinUI3Surface::measure_leaf(
  self : WinUI3Surface,
  id : Int32,
  avail_w : Double?,
  _avail_h : Double?,
) -> (Double, Double) {
  guard self.nodes.get(id) is Some(node) else { return (0.0, 0.0) }
  match node.widget {
    WLabel(_, _) => {
      let inner_max = match avail_w {
        Some(aw) => Some((aw - node.leaf_pad_w).max(0.0))
        None => None
      }
      let (tw, th) = self.measure_text(
        node.text,
        node.font_size,
        node.font_weight,
        inner_max,
        node.multiline,
      )
      (tw + node.leaf_pad_w, th + node.leaf_pad_h)
    }
    WIcon(_) => {
      let sz = if node.font_size > 0.0 { node.font_size } else { 14.0 }
      (sz + node.leaf_pad_w, sz + node.leaf_pad_h)
    }
    WButton(_, _) | WMenuButton(_, _, _) => {
      let lbl = if node.title.is_empty() { node.text } else { node.title }
      if lbl.is_empty() && !node.symbol.is_empty() {
        (30.0, 28.0)
      } else {
        let (tw, _) = self.measure_text(lbl, 13.0, 400, None, false)
        let icon_extra = if node.symbol.is_empty() { 0.0 } else { 20.0 }
        let w = (tw + 24.0 + icon_extra).max(34.0)
        (w, 32.0)
      }
    }
    WSegmented(_, _, _) => {
      let mut total = 0.0
      for pair in node.items {
        let (tw, _) = self.measure_text(pair.1, 12.0, 400, None, false)
        total += (tw + 24.0).max(46.0)
      }
      (total.max(96.0), 30.0)
    }
    WCheckbox(_, _) => {
      let lbl = if node.title.is_empty() { node.text } else { node.title }
      let (tw, _) = self.measure_text(lbl, 13.0, 400, None, false)
      let raw_w = tw + 34.0
      let w = match avail_w {
        Some(mw) if mw > 40.0 && raw_w > mw => mw
        _ => raw_w
      }
      (w, 30.0)
    }
    WSwitch(_) =>
      if node.title.is_empty() {
        (52.0, 32.0)
      } else {
        (140.0, 62.0)
      }
    WTextBox(_, _) => (180.0, 34.0)
    WSlider(_) => (140.0, 32.0)
    WProgress(_) => (140.0, 6.0)
    WDivider(_) => if node.vertical { (1.0, 16.0) } else { (16.0, 1.0) }
    _ => (0.0, 0.0)
  }
}

///|
fn WinUI3Surface::set_scroll_content_size(
  self : WinUI3Surface,
  id : Int32,
  w : Double,
  h : Double,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  if node.widget is WScroll(_, inner_fe, _, _) {
    inner_fe.set_width(w.max(0.0)) catch {
      _ => ()
    }
    inner_fe.set_height(h.max(0.0)) catch {
      _ => ()
    }
  }
}

///|
fn WinUI3Surface::apply_clamped_corner_radius(
  _self : WinUI3Surface,
  node : WinUI3Node,
  border : @Microsoft_UI_Xaml_Controls.IBorder,
) -> Unit {
  let max_r = if node.frame_w > 0.0 && node.frame_h > 0.0 {
    node.frame_w.min(node.frame_h) * 0.5
  } else {
    999.0
  }
  match node.styled_radii {
    Some((tl, tr, br, bl)) =>
      border.set_corner_radius({
        top_left: tl.min(max_r),
        top_right: tr.min(max_r),
        bottom_right: br.min(max_r),
        bottom_left: bl.min(max_r),
      }) catch {
        _ => ()
      }
    None =>
      match node.corner_radius {
        Some(r) => {
          let cr = r.min(max_r)
          border.set_corner_radius({
            top_left: cr,
            top_right: cr,
            bottom_right: cr,
            bottom_left: cr,
          }) catch {
            _ => ()
          }
        }
        None => ()
      }
  }
}

///|
fn WinUI3Surface::set_frame(
  self : WinUI3Surface,
  id : Int32,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  let cw = w.max(0.0)
  let ch = h.max(0.0)
  if node.has_frame &&
    node.frame_x == x &&
    node.frame_y == y &&
    node.frame_w == cw &&
    node.frame_h == ch {
    return
  }
  node.frame_x = x
  node.frame_y = y
  node.frame_w = cw
  node.frame_h = ch
  node.has_frame = true
  if id != 0 {
    let y_off = match node.widget {
      WLabel(_, _) if !node.multiline => -1.0
      _ => 0.0
    }
    self.canvas_statics.set_left(node.outer, x) catch {
      _ => ()
    }
    self.canvas_statics.set_top(node.outer, y + y_off) catch {
      _ => ()
    }
  }
  node.outer_fe.set_width(node.frame_w) catch {
    _ => ()
  }
  node.outer_fe.set_height(node.frame_h) catch {
    _ => ()
  }
  if node.styled_radii is Some(_) || node.corner_radius is Some(_) {
    match node.widget {
      WContainer(b, _)
      | WScroll(b, _, _, _)
      | WSegmented(b, _, _)
      | WLabel(_, b)
      | WImage(b, _, _) => self.apply_clamped_corner_radius(node, b)
      _ => ()
    }
  }
  if node.widget is WImage(_, _, _) {
    self.sync_image_glyph_size(node)
  }
}

///|
fn WinUI3Surface::set_scroll_offset(
  self : WinUI3Surface,
  id : Int32,
  x : Double,
  y : Double,
) -> Unit {
  guard self.nodes.get(id) is Some(node) else { return }
  if node.widget is WScroll(_, _, _, sv) {
    sv.scroll_to_horizontal_offset(x.max(0.0)) catch {
      _ => ()
    }
    sv.scroll_to_vertical_offset(y.max(0.0)) catch {
      _ => ()
    }
  }
}

///|
pub let surface_slot : @UiHostCore.SurfaceSlot[WinUI3Surface] = @UiHostCore.SurfaceSlot::new(
  "winui3",
)

///|
/// Build a `@HostDriverCore.HostOps[Int32]` table backed by this WinUI 3 surface.
pub fn WinUI3Surface::host_ops(
  self : WinUI3Surface,
) -> @HostDriverCore.HostOps[Int32] {
  @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(kind) { self.create_node(kind) },
    insert_before=fn(p, c, a) { self.insert_before(p, c, a) },
    detach_node=fn(c) { self.detach_node(c) },
    destroy_node=fn(id) { self.destroy_node(id) },
    set_prop=fn(id, prop) { self.set_prop(id, prop) },
    set_listener=fn(id, cb) {
      match self.nodes.get(id) {
        Some(n) => n.listener = cb
        None => ()
      }
    },
    run_host_effect=fn(kind, target, arg) {
      self.run_host_effect(kind, target, arg)
    },
    set_window_title=fn(title) {
      self.window.set_title(title) catch {
        _ => ()
      }
    },
    schedule_flush=fn(flush_cb) { if !self.closed { flush_cb() } },
    schedule_frame=fn(frame_cb) {
      if !self.closed {
        schedule_winui3_frame(frame_cb)
      }
    },
    engine_layout=true,
    viewport_size=fn() { (self.viewport_w, self.viewport_h, self.scale) },
    titlebar_safe_insets=fn() { @UiHostCore.Insets::zero() },
    measure_leaf=fn(id, aw, ah) { self.measure_leaf(id, aw, ah) },
    set_frame=fn(id, x, y, w, h) { self.set_frame(id, x, y, w, h) },
    apply_visuals=fn(id, vis, patch) { self.apply_visuals(id, vis, patch) },
    set_tracked_states=fn(_id, _mask) { () },
    set_scroll_content_size=fn(id, w, h) {
      self.set_scroll_content_size(id, w, h)
    },
    set_scroll_offset=fn(id, x, y) { self.set_scroll_offset(id, x, y) },
    bring_to_front=fn(p, c) { self.insert_before(p, c, None) },
    set_popover_frame=fn(_id, _w, _h) { () },
    custom_views=self.custom_views,
    motion?=self.motion_ops,
    surface=surface_slot.pack(self),
  )
}

///|
/// Attach an imperative `UiHostSession[Int32]` onto a WinUI 3 `IWindow`.
pub fn mount_session(
  window : @Microsoft_UI_Xaml.IWindow,
  width~ : Double = 1180.0,
  height~ : Double = 780.0,
  dark~ : Bool = false,
  device_hub? : @UiHostCore.HostDeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  setup? : (WinUI3Surface) -> Unit,
) -> (WinUI3Surface, @UiHost.UiHostSession[Int32]) raise @Win32Runtime.Win32Failure {
  let surface = WinUI3Surface::new(window, width~, height~, dark~)
  match device_hub {
    Some(hub) => surface.attach_device_hub(hub)
    None => ()
  }
  match setup {
    Some(f) => f(surface)
    None => ()
  }
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    device?=device_hub,
    design?,
  )
  let (d, r) = bind_window_lifecycle(
    surface,
    on_relayout=fn() { session.relayout() },
    on_dark_mode=fn(v) { session.set_dark_mode(v) },
    on_reduce_motion=fn(v) { session.set_reduce_motion(v) },
  )
  session.set_dark_mode(d)
  session.set_reduce_motion(r)
  session.set_safe_area(@UiHostCore.Insets::zero())
  session.relayout()
  (surface, session)
}
