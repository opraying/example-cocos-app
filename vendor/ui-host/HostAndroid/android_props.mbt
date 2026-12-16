///|
fn AndroidSurface::rebuild_segmented_items(
  self : AndroidSurface,
  node : AndroidNode,
  ll : @AndroidWidget.LinearLayout,
  buttons : Array[(String, @AndroidWidget.Button)],
  items : Array[(String, String)],
) -> Unit {
  ll.remove_all_views()
  buttons.clear()
  let disp = node.disposed
  let sync = node.syncing
  let lis = node.listener
  for item in items {
    let val = item.0
    let lbl = item.1
    let btn = @AndroidWidget.Button::new(self.activity)
    self.configure_compact_button(btn)
    btn.set_single_line_bool(true)
    btn
    .as_view()
    .set_padding(self.px(6.0), self.px(2.0), self.px(6.0), self.px(2.0))
    btn.set_text_size_int_float(
      @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
      Float::from_double(12.0),
    )
    btn.set_text(lbl)
    let lp = @AndroidWidget.LinearLayout_LayoutParams::new_float(
      @AndroidView.ViewGroup_LayoutParams_WRAP_CONTENT,
      @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
      1.0,
    )
    ll.add_view_layout_params(btn.as_view(), lp)
    try {
      let click = @AndroidView.View_OnClickListener::implement(fn(_v) {
        emit_node_event(disp, sync, lis, ChangeStr(val))
      })
      btn.as_view().set_on_click_listener(Some(click))
    } catch {
      _ => ()
    }
    buttons.push((val, btn))
  }
  self.sync_segmented_selection(node, buttons)
}

///|
fn AndroidSurface::sync_segmented_selection(
  self : AndroidSurface,
  node : AndroidNode,
  buttons : Array[(String, @AndroidWidget.Button)],
) -> Unit {
  for pair in buttons {
    let is_sel = pair.0 == node.selected
    let btn = pair.1
    let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
    gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
    gd.set_color(
      surface_argb(
        if is_sel {
          SelectedRow
        } else {
          SubtleCard
        },
        dark=self.dark_mode,
      ),
    )
    gd.set_corner_radius(Float::from_double(self.px(6.0).to_double()))
    btn.as_view().set_background(gd.as_drawable())
    btn.set_text_color(
      color_argb(if is_sel { Accent } else { Primary }, dark=self.dark_mode),
    )
  }
}

///|
fn AndroidSurface::sync_popover_visibility(
  self : AndroidSurface,
  node : AndroidNode,
  btn : @AndroidWidget.Button,
  pop : @AndroidWidget.PopupWindow,
  inner : @AndroidWidget.FrameLayout,
  dlg_ref : @ref.Ref[@AndroidApp.Dialog?],
) -> Unit {
  let prev = node.syncing.val
  node.syncing.val = true
  let is_modal = node.title.is_empty() && node.symbol.is_empty()
  let w_px = self.px(node.popover_w).max(self.px(160.0))
  let h_px = self.px(node.popover_h).max(self.px(120.0))
  if node.is_open {
    if is_modal {
      let dlg = match dlg_ref.val {
        Some(existing) => existing
        None => {
          let d = @AndroidApp.Dialog::new(self.activity)
          d.set_cancelable(true)
          d.set_content_view(inner.as_view())
          let disp = node.disposed
          let sync = node.syncing
          let lis = node.listener
          try {
            let dl = @AndroidContent.DialogInterface_OnDismissListener::implement(fn(
                _di,
              ) {
                emit_node_event(disp, sync, lis, Dismiss)
              },
            )
            d.set_on_dismiss_listener(Some(dl))
          } catch {
            _ => ()
          }
          dlg_ref.val = Some(d)
          d
        }
      }
      dlg.show()
    } else {
      pop.set_width(w_px)
      pop.set_height(h_px)
      pop.show_as_drop_down(btn.as_view())
    }
  } else {
    pop.dismiss()
    match dlg_ref.val {
      Some(d) => d.dismiss()
      None => ()
    }
  }
  node.syncing.val = prev
}

///|
fn AndroidSurface::sync_slider_value(
  node : AndroidNode,
  sb : @AndroidWidget.SeekBar,
) -> Unit {
  let span = node.max_val - node.min_val
  let ratio = if span > 0.0 {
    clamp_double((node.num_val - node.min_val) / span, 0.0, 1.0)
  } else {
    0.0
  }
  let prev = node.syncing.val
  node.syncing.val = true
  sb.set_progress((ratio * 1000.0).round().to_int())
  node.syncing.val = prev
}

///|
fn AndroidSurface::sync_progress_value(
  node : AndroidNode,
  pb : @AndroidWidget.ProgressBar,
) -> Unit {
  pb.set_indeterminate(node.indeterminate)
  if !node.indeterminate {
    let span = node.max_val - node.min_val
    let ratio = if span > 0.0 {
      clamp_double((node.num_val - node.min_val) / span, 0.0, 1.0)
    } else {
      0.0
    }
    pb.set_progress((ratio * 1000.0).round().to_int())
  }
}

///|
fn AndroidSurface::set_prop(
  self : AndroidSurface,
  id : Int32,
  prop : @UiHostCore.HostProp,
) -> Unit {
  with_jni_frame(fn() {
    guard self.nodes.get(id) is Some(node) else { return }
    self.apply_prop_to_node(id, node, prop)
  })
}

///|
#inline(never)
fn AndroidSurface::apply_prop_to_node(
  self : AndroidSurface,
  id : Int32,
  node : AndroidNode,
  prop : @UiHostCore.HostProp,
) -> Unit {
  let outer = node.outer_view()
  match prop {
    Padding(ins) =>
      match node.widget {
        AText(tv, _) => {
          node.leaf_pad_w = ins.left + ins.right
          node.leaf_pad_h = ins.top + ins.bottom
          tv
          .as_view()
          .set_padding(
            self.px(ins.left),
            self.px(ins.top),
            self.px(ins.right),
            self.px(ins.bottom),
          )
        }
        _ => ()
      }
    Horizontal(is_h) =>
      match node.widget {
        AScroll(outer_fl, sv, hsv, inner, horiz_ref) =>
          if horiz_ref.val != is_h {
            horiz_ref.val = is_h
            outer_fl.remove_all_views()
            sv.remove_all_views()
            hsv.remove_all_views()
            let lp = @AndroidWidget.FrameLayout_LayoutParams::new(
              @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
              @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
            )
            if is_h {
              let inner_lp = @AndroidWidget.FrameLayout_LayoutParams::new(
                @AndroidView.ViewGroup_LayoutParams_WRAP_CONTENT,
                @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
              )
              hsv.add_view_layout_params_void(inner.as_view(), inner_lp)
              outer_fl.add_view_layout_params(hsv.as_view(), lp)
            } else {
              let inner_lp = @AndroidWidget.FrameLayout_LayoutParams::new(
                @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
                @AndroidView.ViewGroup_LayoutParams_WRAP_CONTENT,
              )
              sv.add_view_layout_params(inner.as_view(), inner_lp)
              outer_fl.add_view_layout_params(sv.as_view(), lp)
            }
          }
        _ => ()
      }
    Surface(tok) => {
      node.surface = tok
      self.apply_background(node)
    }
    CornerRadius(r) => {
      node.corner_radius = r
      self.apply_background(node)
    }
    Border(b) => {
      node.has_border = b
      self.apply_background(node)
    }
    Opacity(op) => {
      node.opacity = clamp_double(op, 0.0, 1.0)
      AndroidSurface::apply_opacity(node)
    }
    TranslateX(tx) => {
      node.transform_base = { ..node.transform_base, tx, }
      node.transform_ops = []
      outer.set_translation_x(Float::from_double(self.px(tx).to_double()))
    }
    TranslateY(ty) => {
      node.transform_base = { ..node.transform_base, ty, }
      node.transform_ops = []
      outer.set_translation_y(Float::from_double(self.px(ty).to_double()))
    }
    ScaleX(sx) => {
      node.transform_base = { ..node.transform_base, sx, }
      node.transform_ops = []
      outer.set_scale_x(Float::from_double(sx))
    }
    ScaleY(sy) => {
      node.transform_base = { ..node.transform_base, sy, }
      node.transform_ops = []
      outer.set_scale_y(Float::from_double(sy))
    }
    TextRole(role) => {
      node.text_role = role
      match node.widget {
        AText(tv, _) => self.apply_text_style(tv, node)
        _ => ()
      }
    }
    FontSize(fs) => {
      node.font_size = Some(fs)
      match node.widget {
        AText(tv, _) => self.apply_text_style(tv, node)
        AImage(_, _, tv) =>
          tv.set_text_size_int_float(
            @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
            Float::from_double(fs),
          )
        ACheckbox(cb) =>
          cb.set_text_size_int_float(
            @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
            Float::from_double(fs),
          )
        AButton(btn) =>
          btn.set_text_size_int_float(
            @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
            Float::from_double(fs),
          )
        _ => ()
      }
    }
    FontWeight(fw) => {
      node.font_weight = Some(fw)
      match node.widget {
        AText(tv, _) => self.apply_text_style(tv, node)
        _ => ()
      }
    }
    Color(col) => {
      node.color_token = col
      let argb = color_argb(col, dark=self.dark_mode)
      match node.widget {
        AText(tv, _) => tv.set_text_color(argb)
        AImage(_, iv, tv) => {
          tv.set_text_color(argb)
          iv.set_color_filter_int(argb)
        }
        AButton(btn) => btn.set_text_color(argb)
        ACheckbox(cb) => cb.set_text_color(argb)
        ASwitch(sw) => sw.set_text_color(argb)
        _ => ()
      }
    }
    Wrap(mode) =>
      match node.widget {
        AText(tv, _) =>
          match mode {
            NoWrap => {
              tv.set_single_line_bool(true)
              tv.set_max_lines(1)
            }
            Wrap => {
              tv.set_single_line_bool(false)
              tv.set_max_lines(2147483647)
            }
          }
        _ => ()
      }
    Align(align) =>
      match node.widget {
        AText(tv, _) => {
          let g = match align {
            Start =>
              @AndroidView.Gravity_START | @AndroidView.Gravity_CENTER_VERTICAL
            Center => @AndroidView.Gravity_CENTER
            End =>
              @AndroidView.Gravity_END | @AndroidView.Gravity_CENTER_VERTICAL
            Stretch => @AndroidView.Gravity_FILL_HORIZONTAL
          }
          tv.set_gravity(g)
        }
        _ => ()
      }
    Selectable(sel) =>
      match node.widget {
        AText(tv, _) => tv.set_text_is_selectable(sel)
        _ => ()
      }
    Text(txt) =>
      match node.widget {
        AText(tv, false) => tv.set_text(txt)
        _ => ()
      }
    Title(t) => {
      node.title = t
      match node.widget {
        AButton(_) | AMenuButton(_, _) | APopover(_, _, _, _) =>
          AndroidSurface::apply_button_label(node)
        ACheckbox(cb) => cb.set_text(t)
        ASwitch(sw) => sw.set_text(t)
        _ => ()
      }
    }
    Symbol(sym) => {
      node.symbol = sym
      match node.widget {
        AText(tv, true) => tv.set_text(sf_symbol_to_glyph(sym))
        AButton(_) | AMenuButton(_, _) | APopover(_, _, _, _) =>
          AndroidSurface::apply_button_label(node)
        _ => ()
      }
    }
    Value(v) =>
      match node.widget {
        AEditText(et, shown) =>
          if shown.val != v {
            let prev = node.syncing.val
            node.syncing.val = true
            shown.val = v
            et.set_text(v)
            et.set_selection(v.length())
            node.syncing.val = prev
          }
        _ => ()
      }
    Placeholder(ph) =>
      match node.widget {
        AEditText(et, _) => et.set_hint(ph)
        _ => ()
      }
    Checked(b) =>
      match node.widget {
        ACheckbox(cb) => {
          let prev = node.syncing.val
          node.syncing.val = true
          cb.set_checked(b)
          node.syncing.val = prev
        }
        ASwitch(sw) => {
          let prev = node.syncing.val
          node.syncing.val = true
          sw.set_checked(b)
          node.syncing.val = prev
        }
        ARefresh(pb) =>
          pb
          .as_view()
          .set_visibility(
            if b {
              @AndroidView.View_VISIBLE
            } else {
              @AndroidView.View_GONE
            },
          )
        _ => ()
      }
    Selected(sel) => {
      node.selected = sel
      match node.widget {
        ASegmented(_, buttons) => self.sync_segmented_selection(node, buttons)
        _ => ()
      }
    }
    Items(items) =>
      match node.widget {
        ASegmented(ll, buttons) =>
          self.rebuild_segmented_items(node, ll, buttons, items)
        AMenuButton(_, store) => {
          store.clear()
          for item in items {
            store.push(item)
          }
        }
        _ => ()
      }
    NumValue(nv) => {
      node.num_val = nv
      match node.widget {
        ASlider(sb) => AndroidSurface::sync_slider_value(node, sb)
        AProgress(pb) => AndroidSurface::sync_progress_value(node, pb)
        _ => ()
      }
    }
    Min(mv) => {
      node.min_val = mv
      match node.widget {
        ASlider(sb) => AndroidSurface::sync_slider_value(node, sb)
        AProgress(pb) => AndroidSurface::sync_progress_value(node, pb)
        _ => ()
      }
    }
    Max(mv) => {
      node.max_val = mv
      match node.widget {
        ASlider(sb) => AndroidSurface::sync_slider_value(node, sb)
        AProgress(pb) => AndroidSurface::sync_progress_value(node, pb)
        _ => ()
      }
    }
    Step(sv) => node.step_val = sv
    Indeterminate(ind) => {
      node.indeterminate = ind
      match node.widget {
        AProgress(pb) => AndroidSurface::sync_progress_value(node, pb)
        ARefresh(pb) =>
          pb
          .as_view()
          .set_visibility(
            if ind {
              @AndroidView.View_VISIBLE
            } else {
              @AndroidView.View_GONE
            },
          )
        _ => ()
      }
    }
    ImageSource(src) =>
      match node.widget {
        AImage(_, iv, tv) =>
          match src {
            RawBytes(bytes) => {
              let bmp_opt = match @JniRuntime.JByteArray::from_bytes(bytes) {
                Some(jbytes) =>
                  @AndroidGraphics.BitmapFactory::decode_byte_array(
                    jbytes,
                    0,
                    bytes.length(),
                  )
                None => None
              }
              match bmp_opt {
                Some(bmp) => {
                  iv.set_image_bitmap(bmp)
                  iv.as_view().set_visibility(@AndroidView.View_VISIBLE)
                  tv.as_view().set_visibility(@AndroidView.View_GONE)
                }
                None => ()
              }
            }
            FilePath(path) =>
              if !path.is_empty() {
                match @AndroidGraphics.BitmapFactory::decode_file(path) {
                  Some(bmp) => {
                    iv.set_image_bitmap(bmp)
                    iv.as_view().set_visibility(@AndroidView.View_VISIBLE)
                    tv.as_view().set_visibility(@AndroidView.View_GONE)
                  }
                  None => ()
                }
              }
            Symbol(sym) => {
              tv.set_text(sf_symbol_to_glyph(sym))
              tv.set_text_color(
                color_argb(node.color_token, dark=self.dark_mode),
              )
              tv.as_view().set_visibility(@AndroidView.View_VISIBLE)
              iv.as_view().set_visibility(@AndroidView.View_GONE)
            }
          }
        _ => ()
      }
    ImageFit(fit) =>
      match node.widget {
        AImage(_, iv, _) => {
          let name = match fit {
            Contain => "FIT_CENTER"
            Cover => "CENTER_CROP"
            Fill => "FIT_XY"
            Center => "CENTER"
          }
          match @AndroidWidget.ImageView_ScaleType::value_of(name) {
            Some(st) => iv.set_scale_type(st)
            None => ()
          }
        }
        _ => ()
      }
    Open(is_open) => {
      node.is_open = is_open
      match node.widget {
        APopover(btn, pop, inner, dlg_ref) =>
          self.sync_popover_visibility(node, btn, pop, inner, dlg_ref)
        _ => ()
      }
    }
    Disabled(d) => outer.set_enabled(!d)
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
        outer.set_content_description(tid)
      }
    }
    Tooltip(tip) => if !tip.is_empty() { outer.set_tooltip_text(tip) }
    PanEnabled(en) => {
      node.pan_enabled = en
      if en {
        self.ensure_touch_listener(id, node)
      }
    }
    PanThreshold(th) => node.pan_threshold = th
    PanAxis(ax) => node.pan_axis = ax
    PanCapture(cap) => node.pan_capture = cap
    PanCancelable(can) => node.pan_cancelable = can
    PressedSurface(tok) => {
      node.pressed_surface = Some(tok)
      self.ensure_touch_listener(id, node)
    }
    HoverSurface(_) => ()
    PressedOpacity(po) => {
      node.pressed_opacity = Some(po)
      self.ensure_touch_listener(id, node)
    }
    Variant(v) =>
      if v == "accent" || v == "primary" || v == "suggested" {
        match node.widget {
          AButton(btn) | AMenuButton(btn, _) | APopover(btn, _, _, _) => {
            let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
            gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
            gd.set_color(color_argb(Accent, dark=self.dark_mode))
            gd.set_corner_radius(Float::from_double(self.px(8.0).to_double()))
            btn.as_view().set_background(gd.as_drawable())
            btn.set_text_color((0xFFFFFFFF : UInt32).reinterpret_as_int())
          }
          _ => ()
        }
      } else if v == "destructive" || v == "danger" {
        match node.widget {
          AButton(btn) | AMenuButton(btn, _) | APopover(btn, _, _, _) => {
            let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
            gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
            gd.set_color(color_argb(Danger, dark=self.dark_mode))
            gd.set_corner_radius(Float::from_double(self.px(8.0).to_double()))
            btn.as_view().set_background(gd.as_drawable())
            btn.set_text_color((0xFFFFFFFF : UInt32).reinterpret_as_int())
          }
          _ => ()
        }
      } else if v == "plain" || v == "ghost" || v == "flat" || v == "borderless" {
        match node.widget {
          AButton(btn) | AMenuButton(btn, _) | APopover(btn, _, _, _) => {
            btn.as_view().set_background_color(0x00000000)
            btn.set_text_color(
              color_argb(node.color_token, dark=self.dark_mode),
            )
          }
          _ => ()
        }
      } else if v == "toolbar" {
        match node.widget {
          AButton(btn) | AMenuButton(btn, _) | APopover(btn, _, _, _) => {
            btn
            .as_view()
            .set_padding(self.px(4.0), self.px(2.0), self.px(4.0), self.px(2.0))
            let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
            gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
            gd.set_color(surface_argb(Card, dark=self.dark_mode))
            gd.set_corner_radius(Float::from_double(self.px(6.0).to_double()))
            gd.set_stroke(self.px(1.0).max(1), border_argb(dark=self.dark_mode))
            btn.as_view().set_background(gd.as_drawable())
            btn.set_text_color(
              color_argb(node.color_token, dark=self.dark_mode),
            )
          }
          _ => ()
        }
      }
    HoverEnabled(en) => {
      node.hover_enabled = en
      self.sync_tracked_listeners(node)
    }
    // Layout props are owned by UiNativeReconciler's Taffy engine (`engine_layout = true`).
    Spacing(_)
    | Grow(_)
    | FlexGrow(_)
    | FlexShrink(_)
    | FillCross(_)
    | Justify(_)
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
    | Vertical(_)
    | Sticky(_)
    | ScrollOffsetX(_)
    | ScrollOffsetY(_)
    | AnchorWidth(_)
    | ClassName(_)
    | Chrome(_) => ()
    CustomProp(key, val) =>
      // `UiKitSystem.secure_field`: a TextField carrying `__secure`.
      if key == "__secure" && val is Bool(secure) {
        match node.widget {
          AEditText(et, _) =>
            et.set_input_type(android_text_input_type(secure~, multiline=false))
          _ => ()
        }
      }
  }
}

///|
fn AndroidSurface::set_listener(
  self : AndroidSurface,
  id : Int32,
  listener : ((@UiHostCore.HostEvent) -> Unit)?,
) -> Unit {
  match self.nodes.get(id) {
    Some(node) => {
      node.listener.val = listener
      if listener is Some(_) {
        match node.widget {
          AButton(_) | ARowButton(_) =>
            with_jni_frame(fn() { self.ensure_touch_listener(id, node) })
          _ => ()
        }
      }
    }
    None => ()
  }
}
