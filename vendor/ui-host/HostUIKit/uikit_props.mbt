///|
fn UIKitSurface::set_prop(
  self : UIKitSurface,
  node_id : Int32,
  prop : @UiHostCore.HostProp,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  node.props[prop.key()] = prop

  match node.kind {
    Custom(name) =>
      match self.custom_views.get(name) {
        Some(spec) => (spec.set_prop)(node_id, prop)
        None => ()
      }
    _ => ()
  }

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
      node.view.set_accessibility_label(
        if tip.is_empty() {
          None
        } else {
          Some(tip)
        },
      )
    Padding(insets) => {
      node.insets = insets
      uikit_clear_label_measures(node)
      if (node.kind == Label || node.kind == Paragraph) &&
        (node.last_w > 0.0 || node.last_h > 0.0) {
        layout_text_child(node, node.last_w, node.last_h)
      }
    }
    Align(a) =>
      match node.label {
        Some(lbl) if node.kind == Label || node.kind == Paragraph =>
          lbl.set_text_alignment(resolve_text_alignment(a))
        _ => ()
      }
    Wrap(w) =>
      if node.kind == Label {
        uikit_clear_label_measures(node)
        node.label_lines = match w {
          Wrap => 0
          NoWrap => 1
        }
        match node.label {
          Some(lbl) =>
            match w {
              Wrap => {
                lbl.set_number_of_lines(0L)
                lbl.set_line_break_mode(
                  @UIKit.NSLineBreakMode::by_word_wrapping(),
                )
              }
              NoWrap => {
                lbl.set_number_of_lines(1L)
                lbl.set_line_break_mode(
                  @UIKit.NSLineBreakMode::by_truncating_tail(),
                )
              }
            }
          None => ()
        }
        if node.last_w > 0.0 || node.last_h > 0.0 {
          layout_text_child(node, node.last_w, node.last_h)
        }
      }
    Width(w) => if node.kind == Popover && w > 0.0 { node.popover_width = w }
    Height(h) => if node.kind == Popover && h > 0.0 { node.popover_height = h }
    Horizontal(h) =>
      if node.kind == Scroll {
        match node.scroll_view {
          Some(sv) => {
            sv.set_shows_horizontal_scroll_indicator(h)
            sv.set_shows_vertical_scroll_indicator(!h)
            sv.set_always_bounce_horizontal(h)
            sv.set_always_bounce_vertical(!h)
          }
          None => ()
        }
      }
    Surface(tok) =>
      if node.kind != Spacer && node.surface_token != tok {
        node.surface_token = tok
        self.apply_node_chrome(node)
      }
    CornerRadius(r) =>
      if node.kind != Spacer {
        node.corner_radius = if r > 0.0 { r } else { 0.0 }
        self.apply_node_chrome(node)
      }
    Border(b) =>
      if node.kind != Spacer && node.has_border != b {
        node.has_border = b
        self.apply_node_chrome(node)
      }
    Variant(v) => {
      node.button_variant = v
      match node.button {
        Some(btn) if node.kind == Button ||
          node.kind == MenuButton ||
          node.kind == Popover => configure_uibutton_style(self, node, btn)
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
        if !node.button_symbol.is_empty() {
          match node.image_view {
            Some(iv) =>
              iv.set_image(
                system_symbol_image(
                  node.button_symbol,
                  point_size=if sz > 0.0 { sz } else { 16.0 },
                ),
              )
            None => ()
          }
        }
      } else if node.kind == Checkbox {
        match node.button {
          Some(btn) => configure_checkbox_visual(node, btn)
          None => ()
        }
      } else if node.kind == Button ||
        node.kind == MenuButton ||
        node.kind == Popover {
        match node.button {
          Some(btn) => configure_uibutton_style(self, node, btn)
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
          Some(iv) => iv.as_uiview().set_tint_color(resolve_uicolor(c))
          None => ()
        }
      } else if node.kind == Image {
        match node.image_view {
          Some(iv) => iv.as_uiview().set_tint_color(resolve_uicolor(c))
          None => ()
        }
      } else if node.kind == Checkbox {
        match node.button {
          Some(btn) => configure_checkbox_visual(node, btn)
          None => ()
        }
      } else if node.kind == Button ||
        node.kind == MenuButton ||
        node.kind == Popover {
        match node.button {
          Some(btn) => configure_uibutton_style(self, node, btn)
          None => ()
        }
      } else if node.kind == RefreshControl {
        match node.refresh {
          Some(rc) => rc.set_tint_color(resolve_uicolor(c))
          None => ()
        }
      } else {
        refresh_text_style(node)
      }
    }
    Text(txt) =>
      match node.label {
        Some(lbl) => {
          node.label_text = txt
          uikit_clear_label_measures(node)
          lbl.set_text(Some(@Foundation.NSString::of(txt)))
          if (node.kind == Label || node.kind == Paragraph) &&
            (node.last_w > 0.0 || node.last_h > 0.0) {
            layout_text_child(node, node.last_w, node.last_h)
          }
        }
        None => ()
      }
    Title(t) =>
      if node.kind == Switch {
        match node.label {
          Some(lbl) => {
            lbl.set_text(Some(@Foundation.NSString::of(t)))
            lbl.as_uiview().set_hidden_flag(t.is_empty())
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
            btn.set_title(
              title=@Foundation.NSString::of(t),
              for_state=@UIKit.UIControlState::normal(),
            )
            if node.kind == Checkbox {
              configure_checkbox_visual(node, btn)
            } else if node.kind != RowButton {
              configure_uibutton_style(self, node, btn)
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
          } else if !is_uikit_available() {
            node.last_text_value = v
          }
          node.applying.val = false
        }
        _ => ()
      }
    NumValue(v) => {
      node.num_value = v
      match node.slider {
        Some(sl) =>
          if sl.value() != v {
            node.applying.val = true
            sl.set_value(v)
            node.applying.val = false
          }
        None => ()
      }
      match node.progress {
        Some(prog) => {
          let span = node.slider_max - node.slider_min
          let ratio = if span > 0.0 {
            ((v - node.slider_min) / span).max(0.0).min(1.0)
          } else {
            0.0
          }
          prog.set_progress(ratio)
        }
        None => ()
      }
    }
    Checked(b) => {
      node.checked = b
      if node.kind == Checkbox {
        match node.button {
          Some(btn) => configure_checkbox_visual(node, btn)
          None => ()
        }
      } else if node.kind == Switch {
        match node.switch_ {
          Some(sw) =>
            if sw.is_on() != b {
              node.applying.val = true
              sw.set_on(b)
              node.applying.val = false
            }
          None => ()
        }
      } else if node.kind == RefreshControl {
        match node.refresh {
          Some(rc) =>
            if b {
              rc.begin_refreshing()
            } else {
              rc.end_refreshing()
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
        Some(sl) => sl.set_minimum_value(v)
        None => ()
      }
      match node.progress {
        Some(prog) => {
          let span = node.slider_max - node.slider_min
          let ratio = if span > 0.0 {
            ((node.num_value - node.slider_min) / span).max(0.0).min(1.0)
          } else {
            0.0
          }
          prog.set_progress(ratio)
        }
        None => ()
      }
    }
    Max(v) => {
      node.slider_max = v
      match node.slider {
        Some(sl) => sl.set_maximum_value(v)
        None => ()
      }
      match node.progress {
        Some(prog) => {
          let span = node.slider_max - node.slider_min
          let ratio = if span > 0.0 {
            ((node.num_value - node.slider_min) / span).max(0.0).min(1.0)
          } else {
            0.0
          }
          prog.set_progress(ratio)
        }
        None => ()
      }
    }
    Step(s) => node.slider_step = s
    Indeterminate(ind) => {
      node.indeterminate = ind
      match (node.progress, node.spinner) {
        (Some(prog), Some(sp)) => {
          prog.as_uiview().set_hidden_flag(ind)
          sp.as_uiview().set_hidden_flag(!ind)
          if ind {
            sp.start_animating()
          } else {
            sp.stop_animating()
          }
        }
        _ => ()
      }
    }
    Placeholder(ph) =>
      match node.field {
        Some(tf) =>
          tf.set_placeholder(
            if ph.is_empty() {
              None
            } else {
              Some(@Foundation.NSString::of(ph))
            },
          )
        None => ()
      }
    Symbol(sym) => {
      node.button_symbol = sym
      match node.image_view {
        Some(iv) => {
          let sz = if node.font_size > 0.0 { node.font_size } else { 16.0 }
          iv.set_image(system_symbol_image(sym, point_size=sz))
          iv.as_uiview().set_tint_color(resolve_uicolor(node.color))
        }
        None => ()
      }
      match node.button {
        Some(btn) if node.kind == Button ||
          node.kind == MenuButton ||
          node.kind == Popover => configure_uibutton_style(self, node, btn)
        _ => ()
      }
    }
    Items(pairs) => {
      node.items = pairs
      match node.segmented {
        Some(seg) => {
          node.applying.val = true
          seg.remove_all_segments()
          for i in 0..<pairs.length() {
            seg.insert_segment_with_title(
              Some(@Foundation.NSString::of(pairs[i].1)),
              at_index=i.to_uint64(),
              animated=false,
            )
          }
          node.applying.val = false
          sync_segmented_selection(node, seg)
        }
        None => ()
      }
      if node.kind == MenuButton {
        match node.button {
          Some(btn) => rebuild_menu_button_menu(self, node, btn)
          None => ()
        }
      }
    }
    Open(is_open) =>
      if node.kind == Popover {
        node.want_open = is_open
        if is_open {
          self.track_open_popover(node.id)
        } else {
          self.untrack_open_popover(node.id)
          if node.popover_shown {
            node.applying.val = true
            self.close_popover_overlay(node)
            node.applying.val = false
          }
        }
      }
    Disabled(d) => {
      node.disabled = d
      let enabled = !d
      if d {
        if node.is_pressed {
          node.is_pressed = false
          if !node.visuals_active &&
            (
              node.kind == RowButton ||
              (
                node.kind == Button &&
                !is_filled_button_variant(node.button_variant)
              )
            ) {
            self.apply_node_chrome(node)
          }
          self.emit_event(node_id, PressOut)
        }
        if node.is_hovered {
          node.is_hovered = false
          self.emit_event(node_id, Hover(false))
        }
      }
      match node.button {
        Some(btn) => btn.as_uicontrol().set_enabled(enabled)
        None => ()
      }
      match node.switch_ {
        Some(sw) => sw.as_uicontrol().set_enabled(enabled)
        None => ()
      }
      match node.segmented {
        Some(seg) => seg.as_uicontrol().set_enabled(enabled)
        None => ()
      }
      match node.slider {
        Some(sl) => sl.as_uicontrol().set_enabled(enabled)
        None => ()
      }
      match node.field {
        Some(tf) => tf.as_uicontrol().set_enabled(enabled)
        None => ()
      }
      sync_node_alpha(node)
    }
    Opacity(op) => {
      let clamped = if op < 0.0 { 0.0 } else if op > 1.0 { 1.0 } else { op }
      node.opacity = clamped
      sync_node_alpha(node)
    }
    TranslateX(tx) => {
      node.translate_x = tx
      node.transform_ops = []
      apply_node_transform(node)
    }
    TranslateY(ty) => {
      node.translate_y = ty
      node.transform_ops = []
      apply_node_transform(node)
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
        Some(iv) => {
          let loaded : @UIKit.UIImage? = match src {
            FilePath(path) =>
              if path.is_empty() {
                None
              } else {
                match @UIKit.UIImage::image_with_contents_of_file(path) {
                  Some(img) => Some(img)
                  None => {
                    let url = @Foundation.NSURL::file_url_with_path(path)
                    match @Foundation.NSData::data_with_contents_of_url(url) {
                      Some(data) => @UIKit.UIImage::from_data(data)
                      None => None
                    }
                  }
                }
              }
            RawBytes(data) =>
              if data.length() == 0 {
                None
              } else {
                @UIKit.UIImage::from_bytes(data)
              }
            Symbol(sym) => system_symbol_image(sym, point_size=24.0)
          }
          match loaded {
            Some(img) => {
              let sz = img.size()
              let (iw, ih) = if sz.width > 0.0 && sz.height > 0.0 {
                (sz.width, sz.height)
              } else {
                let (pw, ph) = img.pixel_size()
                uikit_image_logical_size_from_metrics(
                  sz.width,
                  sz.height,
                  pw,
                  ph,
                  img.scale(),
                )
              }
              node.image_intrinsic_w = iw
              node.image_intrinsic_h = ih
              iv.set_image(Some(img))
              if node.color != Primary {
                iv.as_uiview().set_tint_color(resolve_uicolor(node.color))
              }
            }
            None => {
              node.image_intrinsic_w = 0.0
              node.image_intrinsic_h = 0.0
              iv.set_image(None)
            }
          }
        }
        None => ()
      }
    ImageFit(fit) =>
      match node.image_view {
        Some(iv) => {
          let mode = match fit {
            Contain => @UIKit.UIViewContentMode::scale_aspect_fit()
            Cover => @UIKit.UIViewContentMode::scale_aspect_fill()
            Fill => @UIKit.UIViewContentMode::scale_to_fill()
            Center => @UIKit.UIViewContentMode::center()
          }
          iv.as_uiview().set_content_mode(mode)
        }
        None => ()
      }
    PanEnabled(en) => {
      node.pan_enabled = en
      if en && !node.pointer_events_none {
        node.view.set_user_interaction_enabled(true)
      }
      self.ensure_pan_gesture(node)
    }
    PanAxis(ax) => node.pan_axis = ax
    PanThreshold(t) => {
      node.pan_threshold = t
      self.ensure_pan_gesture(node)
    }
    PanCancelable(c) => {
      node.pan_cancelable = c
      match node.pan_recognizer_gr {
        Some(gr) => gr.as_uigesturerecognizer().set_cancels_touches_in_view(c)
        None => ()
      }
    }
    PressedSurface(tok) => {
      node.pressed_surface = tok
      if node.is_pressed &&
        !node.visuals_active &&
        (
          node.kind == RowButton ||
          (
            node.kind == Button &&
            !is_filled_button_variant(node.button_variant)
          )
        ) {
        self.apply_node_chrome(node)
      }
    }
    PressedOpacity(op) => {
      node.pressed_opacity = if op < 0.0 {
        0.0
      } else if op > 1.0 {
        1.0
      } else {
        op
      }
      if node.is_pressed {
        sync_node_alpha(node)
      }
    }
    HoverEnabled(en) => {
      node.hover_enabled = en
      if en && !node.pointer_events_none {
        node.view.set_user_interaction_enabled(true)
      }
      self.ensure_hover_gesture(node)
    }
    PanCapture(_)
    | Spacing(_)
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
    | Vertical(_)
    | Sticky(_)
    | ScrollOffsetX(_)
    | ScrollOffsetY(_)
    | Selectable(_)
    | AnchorWidth(_)
    | HoverSurface(_)
    | Chrome(_) => ()
    CustomProp("input_enabled", Bool(en)) => {
      node.input_enabled = en
      self.sync_input_recognizers(node)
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
    CustomProp(ck, val) =>
      // `UiKitSystem.secure_field`: a TextField carrying `__secure`.
      if ck == "__secure" && val is Bool(secure) {
        match node.field {
          Some(tf) => tf.set_secure_text_entry(secure)
          None => ()
        }
      }
    ClassName(cls) =>
      if cls.is_empty() && node.props.get("chrome") is None {
        node.visuals_active = false
      }
  }
}

///|
fn UIKitSurface::set_listener(
  self : UIKitSurface,
  node_id : Int32,
  listener : ((@UiHostCore.HostEvent) -> Unit)?,
) -> Unit {
  match self.nodes.get(node_id) {
    Some(node) => node.listener = listener
    None => ()
  }
}
