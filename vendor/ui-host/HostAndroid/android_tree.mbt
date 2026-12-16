///|
fn AndroidSurface::configure_compact_button(
  self : AndroidSurface,
  btn : @AndroidWidget.Button,
) -> Unit {
  btn.set_all_caps(false)
  btn.set_min_width(0)
  btn.set_min_height(0)
  btn.as_view().set_minimum_width(0)
  btn.as_view().set_minimum_height(0)
  btn.set_gravity(@AndroidView.Gravity_CENTER)
  btn
  .as_view()
  .set_padding(self.px(8.0), self.px(2.0), self.px(8.0), self.px(2.0))
  btn.set_text_size_int_float(
    @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
    Float::from_double(13.0),
  )
  btn.set_text_color(color_argb(Primary, dark=self.dark_mode))
  let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
  gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
  gd.set_color(surface_argb(SubtleCard, dark=self.dark_mode))
  gd.set_corner_radius(Float::from_double(self.px(6.0).to_double()))
  gd.set_stroke(self.px(1.0).max(1), border_argb(dark=self.dark_mode))
  btn.as_view().set_background(gd.as_drawable())
}

///|
fn AndroidSurface::create_node(
  self : AndroidSurface,
  kind : @UiHostCore.NativeKind,
) -> Int32 {
  with_jni_frame(fn() {
    let id = self.alloc_node_id()
    let act = self.activity
    let kind = kind.native_fallback_kind()
    let node = match kind {
      Root
      | VStack
      | HStack
      | ZStack
      | Grid
      | Spacer
      | Form
      | Landmark(_)
      | Custom(_) => {
        let fl = @AndroidWidget.FrameLayout::new(act)
        new_android_node(AFrame(fl))
      }
      Divider => {
        let v = @AndroidView.View::new(act)
        v.set_background_color(border_argb(dark=self.dark_mode))
        new_android_node(ADivider(v))
      }
      Scroll => {
        let outer = @AndroidWidget.FrameLayout::new(act)
        outer.as_view_group().set_clip_children(true)
        let sv = @AndroidWidget.ScrollView::new(act)
        sv.set_fill_viewport(true)
        sv.as_view_group().set_clip_children(true)
        let hsv = @AndroidWidget.HorizontalScrollView::new(act)
        hsv.set_fill_viewport(true)
        hsv.as_view_group().set_clip_children(true)
        let inner = @AndroidWidget.FrameLayout::new(act)
        let inner_lp = @AndroidWidget.FrameLayout_LayoutParams::new(
          @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
          @AndroidView.ViewGroup_LayoutParams_WRAP_CONTENT,
        )
        sv.add_view_layout_params(inner.as_view(), inner_lp)
        let sv_lp = @AndroidWidget.FrameLayout_LayoutParams::new(
          @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
          @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
        )
        outer.add_view_layout_params(sv.as_view(), sv_lp)
        let is_horiz = @ref.Ref(false)
        let n = new_android_node(AScroll(outer, sv, hsv, inner, is_horiz))
        let disp = n.disposed
        let sync = n.syncing
        let lis = n.listener
        try {
          let sv_scroll = @AndroidView.View_OnScrollChangeListener::implement(fn(
            _v,
            sx,
            sy,
            _osx,
            _osy,
          ) {
            emit_node_event(
              disp,
              sync,
              lis,
              Scroll(px_to_dp(sx, self.density), px_to_dp(sy, self.density)),
            )
          })
          sv.as_view().set_on_scroll_change_listener(sv_scroll)
          let hsv_scroll = @AndroidView.View_OnScrollChangeListener::implement(fn(
            _v,
            sx,
            sy,
            _osx,
            _osy,
          ) {
            emit_node_event(
              disp,
              sync,
              lis,
              Scroll(px_to_dp(sx, self.density), px_to_dp(sy, self.density)),
            )
          })
          hsv.as_view().set_on_scroll_change_listener(hsv_scroll)
        } catch {
          _ => ()
        }
        n
      }
      Popover => {
        let btn = @AndroidWidget.Button::new(act)
        self.configure_compact_button(btn)
        let inner = @AndroidWidget.FrameLayout::new(act)
        let pop = @AndroidWidget.PopupWindow::new()
        pop.set_content_view(inner.as_view())
        pop.set_focusable(true)
        pop.set_outside_touchable(true)
        let dlg_ref : @ref.Ref[@AndroidApp.Dialog?] = @ref.Ref(None)
        let n = new_android_node(APopover(btn, pop, inner, dlg_ref))
        let disp = n.disposed
        let sync = n.syncing
        let lis = n.listener
        try {
          let click = @AndroidView.View_OnClickListener::implement(fn(_v) {
            emit_node_event(disp, sync, lis, Press)
          })
          btn.as_view().set_on_click_listener(Some(click))
          let on_dismiss = @AndroidWidget.PopupWindow_OnDismissListener::implement(fn() {
              emit_node_event(disp, sync, lis, Dismiss)
            },
          )
          pop.set_on_dismiss_listener(on_dismiss)
        } catch {
          _ => ()
        }
        n
      }
      Label | Paragraph | Heading(_) | Icon => {
        let tv = @AndroidWidget.TextView::new(act)
        let is_icon = kind == Icon
        let n = new_android_node(AText(tv, is_icon))
        tv.set_single_line_bool(false)
        if is_icon {
          tv.set_gravity(@AndroidView.Gravity_CENTER)
        }
        self.apply_text_style(tv, n)
        n
      }
      Image => {
        let fl = @AndroidWidget.FrameLayout::new(act)
        let iv = @AndroidWidget.ImageView::new(act)
        let tv = @AndroidWidget.TextView::new(act)
        tv.set_gravity(@AndroidView.Gravity_CENTER)
        tv.set_visibility(@AndroidView.View_GONE)
        let lp1 = @AndroidWidget.FrameLayout_LayoutParams::new(
          @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
          @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
        )
        let lp2 = @AndroidWidget.FrameLayout_LayoutParams::new(
          @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
          @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
        )
        fl.add_view_layout_params(iv.as_view(), lp1)
        fl.add_view_layout_params(tv.as_view(), lp2)
        new_android_node(AImage(fl, iv, tv))
      }
      Button => {
        let btn = @AndroidWidget.Button::new(act)
        self.configure_compact_button(btn)
        let n = new_android_node(AButton(btn))
        let disp = n.disposed
        let sync = n.syncing
        let lis = n.listener
        try {
          let click = @AndroidView.View_OnClickListener::implement(fn(_v) {
            emit_node_event(disp, sync, lis, Press)
          })
          btn.as_view().set_on_click_listener(Some(click))
        } catch {
          _ => ()
        }
        n
      }
      RowButton | Link => {
        let fl = @AndroidWidget.FrameLayout::new(act)
        fl.as_view().set_clickable(true)
        let n = new_android_node(ARowButton(fl))
        let disp = n.disposed
        let sync = n.syncing
        let lis = n.listener
        try {
          let click = @AndroidView.View_OnClickListener::implement(fn(_v) {
            emit_node_event(disp, sync, lis, Press)
          })
          fl.as_view().set_on_click_listener(Some(click))
        } catch {
          _ => ()
        }
        n
      }
      Checkbox => {
        let cb = @AndroidWidget.CheckBox::new(act)
        cb.set_text_color(color_argb(Primary, dark=self.dark_mode))
        let n = new_android_node(ACheckbox(cb))
        let disp = n.disposed
        let sync = n.syncing
        let lis = n.listener
        try {
          let l = @AndroidWidget.CompoundButton_OnCheckedChangeListener::implement(fn(
              _b,
              checked,
            ) {
              emit_node_event(disp, sync, lis, ChangeBool(checked))
            },
          )
          cb.set_on_checked_change_listener(Some(l))
        } catch {
          _ => ()
        }
        n
      }
      Switch => {
        let sw = @AndroidWidget.Switch::new(act)
        sw.set_text_color(color_argb(Primary, dark=self.dark_mode))
        let n = new_android_node(ASwitch(sw))
        let disp = n.disposed
        let sync = n.syncing
        let lis = n.listener
        try {
          let l = @AndroidWidget.CompoundButton_OnCheckedChangeListener::implement(fn(
              _b,
              checked,
            ) {
              emit_node_event(disp, sync, lis, ChangeBool(checked))
            },
          )
          sw.set_on_checked_change_listener(Some(l))
        } catch {
          _ => ()
        }
        n
      }
      Segmented => {
        let ll = @AndroidWidget.LinearLayout::new(act)
        ll.set_orientation(@AndroidWidget.LinearLayout_HORIZONTAL)
        new_android_node(ASegmented(ll, []))
      }
      MenuButton => {
        let btn = @AndroidWidget.Button::new(act)
        self.configure_compact_button(btn)
        let items : Array[(String, String)] = []
        let n = new_android_node(AMenuButton(btn, items))
        let disp = n.disposed
        let sync = n.syncing
        let lis = n.listener
        try {
          let click = @AndroidView.View_OnClickListener::implement(fn(_v) {
            if disp.val {
              return
            }
            let pm = @AndroidWidget.PopupMenu::new(act, btn.as_view())
            match pm.menu() {
              Some(menu) =>
                for i = 0; i < items.length(); i = i + 1 {
                  ignore(
                    menu.add_int_int_int_char_sequence(0, i, i, items[i].1),
                  )
                }
              None => ()
            }
            try {
              let item_click = @AndroidWidget.PopupMenu_OnMenuItemClickListener::implement(fn(
                  mi_opt,
                ) {
                  match mi_opt {
                    Some(mi) => {
                      let idx = mi.item_id()
                      if idx >= 0 && idx < items.length() {
                        emit_node_event(
                          disp,
                          sync,
                          lis,
                          ChangeStr(items[idx].0),
                        )
                        true
                      } else {
                        false
                      }
                    }
                    None => false
                  }
                },
              )
              pm.set_on_menu_item_click_listener(item_click)
            } catch {
              _ => ()
            }
            pm.show()
          })
          btn.as_view().set_on_click_listener(Some(click))
        } catch {
          _ => ()
        }
        n
      }
      TextField | SearchField => {
        let et = @AndroidWidget.EditText::new(act)
        et.set_single_line_bool(true)
        et.set_text_size_int_float(
          @AndroidUtil.TypedValue_COMPLEX_UNIT_SP,
          Float::from_double(13.0),
        )
        et.set_text_color(color_argb(Primary, dark=self.dark_mode))
        et.set_hint_text_color_int(color_argb(Tertiary, dark=self.dark_mode))
        et
        .as_view()
        .set_padding(self.px(10.0), self.px(4.0), self.px(10.0), self.px(4.0))
        let gd = @AndroidGraphicsDrawable.GradientDrawable::new()
        gd.set_shape(@AndroidGraphicsDrawable.GradientDrawable_RECTANGLE)
        gd.set_color(surface_argb(Card, dark=self.dark_mode))
        gd.set_corner_radius(Float::from_double(self.px(7.0).to_double()))
        gd.set_stroke(self.px(1.0).max(1), border_argb(dark=self.dark_mode))
        et.as_view().set_background(gd.as_drawable())
        let shown = @ref.Ref("")
        let n = new_android_node(AEditText(et, shown))
        let disp = n.disposed
        let sync = n.syncing
        let lis = n.listener
        // Controlled-widget TextWatcher via @JniRuntime.implement with Ref[Bool] syncing guard
        try {
          let proxy = @JniRuntime.implement([b"android/text/TextWatcher"], fn(
            name,
            args,
          ) {
            if name == "afterTextChanged" && args.length() > 0 {
              match args[0] {
                Some(obj) => {
                  let text = @AndroidText.Editable::from_jobject(obj).to_string_()
                  shown.val = text
                  emit_node_event(disp, sync, lis, Edit(text))
                }
                None => ()
              }
            }
            None
          })
          let watcher = @AndroidText.TextWatcher::from_jobject(proxy)
          et.add_text_changed_listener(watcher)
          n.text_watcher = Some(watcher)
        } catch {
          _ => ()
        }
        // KeyDown listener for Enter / Escape / Tab / arrows
        try {
          let key_listener = @AndroidView.View_OnKeyListener::implement(fn(
            _v,
            keycode,
            ev_opt,
          ) {
            match ev_opt {
              Some(ev) =>
                if ev.action() == @AndroidView.KeyEvent_ACTION_DOWN {
                  match normalize_android_keycode(keycode) {
                    Some(key_name) => {
                      emit_node_event(disp, sync, lis, KeyDown(key_name))
                      false
                    }
                    None => false
                  }
                } else {
                  false
                }
              None => false
            }
          })
          et.as_view().set_on_key_listener(key_listener)
          n.focus_bound = true
          let focus_listener = @AndroidView.View_OnFocusChangeListener::implement(fn(
              _v,
              has_focus,
            ) {
              emit_node_event(disp, sync, lis, Focus(has_focus))
            },
          )
          et.as_view().set_on_focus_change_listener(focus_listener)
        } catch {
          _ => ()
        }
        n
      }
      Slider => {
        let sb = @AndroidWidget.SeekBar::new(act)
        sb.set_max(1000)
        let n = new_android_node(ASlider(sb))
        let disp = n.disposed
        let sync = n.syncing
        let lis = n.listener
        try {
          let proxy = @JniRuntime.implement(
            [b"android/widget/SeekBar$OnSeekBarChangeListener"],
            fn(name, args) {
              if name == "onProgressChanged" && args.length() >= 3 {
                let prog = @JniRuntime.unbox_int(args[1])
                let from_user = @JniRuntime.unbox_bool(args[2])
                if from_user {
                  match self.nodes.get(id) {
                    Some(cur) => {
                      let span = cur.max_val - cur.min_val
                      let ratio = prog.to_double() / 1000.0
                      let raw = cur.min_val + span * ratio
                      let stepped = if cur.step_val > 0.0 {
                        let steps = ((raw - cur.min_val) / cur.step_val).round()
                        clamp_double(
                          cur.min_val + steps * cur.step_val,
                          cur.min_val,
                          cur.max_val,
                        )
                      } else {
                        clamp_double(raw, cur.min_val, cur.max_val)
                      }
                      cur.num_val = stepped
                      emit_node_event(disp, sync, lis, ChangeNum(stepped))
                    }
                    None => ()
                  }
                }
              }
              None
            },
          )
          sb.set_on_seek_bar_change_listener(
            @AndroidWidget.SeekBar_OnSeekBarChangeListener::from_jobject(proxy),
          )
        } catch {
          _ => ()
        }
        n
      }
      Progress => {
        let null_attrs = @AndroidUtil.AttributeSet::from_jobject(
          @JniRuntime.null_object(),
        )
        let pb = @AndroidWidget.ProgressBar::new_attribute_set_int(
          act, null_attrs, 0x01010078,
        )
        pb.set_indeterminate(false)
        pb.set_max(1000)
        new_android_node(AProgress(pb))
      }
      RefreshControl => {
        let pb = @AndroidWidget.ProgressBar::new(act)
        pb.set_indeterminate(true)
        pb.as_view().set_visibility(@AndroidView.View_GONE)
        new_android_node(ARefresh(pb))
      }
    }
    self.nodes.set(id, node)
    id
  })
}

///|
fn AndroidSurface::insert_before(
  self : AndroidSurface,
  parent_id : Int32,
  child_id : Int32,
  anchor : Int32?,
) -> Unit {
  with_jni_frame(fn() {
    match (self.nodes.get(parent_id), self.nodes.get(child_id)) {
      (Some(parent), Some(child)) =>
        match parent.container_frame() {
          Some(fl) => {
            // Detach from any previous parent first
            match child.parent_id {
              Some(old_pid) => self.detach_from_parent(old_pid, child_id, child)
              None => ()
            }
            let idx = match anchor {
              Some(aid) => {
                let mut found = parent.children.length()
                for i = 0; i < parent.children.length(); i = i + 1 {
                  if parent.children[i] == aid {
                    found = i
                    break
                  }
                }
                found
              }
              None => parent.children.length()
            }
            if idx >= parent.children.length() {
              parent.children.push(child_id)
            } else {
              parent.children.insert(idx, child_id)
            }
            child.parent_id = Some(parent_id)
            child.has_frame = false
            let w_px = self.px(child.frame_w).max(0)
            let h_px = self.px(child.frame_h).max(0)
            let lp = @AndroidWidget.FrameLayout_LayoutParams::new(w_px, h_px)
            lp.set_gravity(@AndroidView.Gravity_TOP | @AndroidView.Gravity_LEFT)
            lp.set_margins(self.px(child.frame_x), self.px(child.frame_y), 0, 0)
            fl.add_view_int_layout_params(child.outer_view(), idx, lp)
            // Ensure Scroll parent listens to touch gestures if a RefreshControl is added
            match (parent.widget, child.widget) {
              (AScroll(_, _, _, _, _), ARefresh(_)) =>
                self.ensure_touch_listener(parent_id, parent)
              _ => ()
            }
          }
          None => ()
        }
      _ => ()
    }
  })
}

///|
fn AndroidSurface::detach_from_parent(
  self : AndroidSurface,
  parent_id : Int32,
  child_id : Int32,
  child : AndroidNode,
) -> Unit {
  match self.nodes.get(parent_id) {
    Some(parent) => {
      let next_children : Array[Int32] = []
      for cid in parent.children {
        if cid != child_id {
          next_children.push(cid)
        }
      }
      parent.children.clear()
      for cid in next_children {
        parent.children.push(cid)
      }
      match parent.container_frame() {
        Some(fl) => fl.remove_view(child.outer_view())
        None => ()
      }
    }
    None => ()
  }
  child.parent_id = None
}

///|
fn AndroidSurface::detach_node(self : AndroidSurface, child_id : Int32) -> Unit {
  with_jni_frame(fn() {
    match self.nodes.get(child_id) {
      Some(child) =>
        match child.parent_id {
          Some(pid) => self.detach_from_parent(pid, child_id, child)
          None => ()
        }
      None => ()
    }
  })
}

///|
fn AndroidSurface::destroy_node(self : AndroidSurface, id : Int32) -> Unit {
  if id == 0 {
    return
  }
  with_jni_frame(fn() {
    match self.nodes.get(id) {
      Some(node) => {
        node.disposed.val = true
        node.listener.val = None
        if !node.testid.is_empty() {
          match self.testids.get(node.testid) {
            Some(existing) if existing == id => self.testids.remove(node.testid)
            _ => ()
          }
        }
        match node.parent_id {
          Some(pid) => self.detach_from_parent(pid, id, node)
          None => ()
        }
        // Clear JNI listeners so Java views cannot retain or invoke destroyed MoonBit closures.
        let outer = node.outer_view()
        let null_click : @AndroidView.View_OnClickListener? = None
        outer.set_on_click_listener(null_click)
        if node.touch_bound {
          outer.set_on_touch_listener(
            @AndroidView.View_OnTouchListener::from_jobject(
              @JniRuntime.null_object(),
            ),
          )
          node.touch_bound = false
        }
        if node.hover_bound {
          outer.set_on_hover_listener(
            @AndroidView.View_OnHoverListener::from_jobject(
              @JniRuntime.null_object(),
            ),
          )
          node.hover_bound = false
        }
        if node.focus_bound {
          outer.set_on_focus_change_listener(
            @AndroidView.View_OnFocusChangeListener::from_jobject(
              @JniRuntime.null_object(),
            ),
          )
          node.focus_bound = false
        }
        match node.widget {
          AScroll(_, sv, hsv, _, _) => {
            let null_scroll = @AndroidView.View_OnScrollChangeListener::from_jobject(
              @JniRuntime.null_object(),
            )
            sv.as_view().set_on_scroll_change_listener(null_scroll)
            hsv.as_view().set_on_scroll_change_listener(null_scroll)
          }
          APopover(btn, pop, _, dlg_ref) => {
            btn.as_view().set_on_click_listener(null_click)
            pop.set_on_dismiss_listener(
              @AndroidWidget.PopupWindow_OnDismissListener::from_jobject(
                @JniRuntime.null_object(),
              ),
            )
            pop.dismiss()
            match dlg_ref.val {
              Some(dlg) => {
                dlg.dismiss()
                dlg_ref.val = None
              }
              None => ()
            }
          }
          ACheckbox(cb) => {
            let null_chk : @AndroidWidget.CompoundButton_OnCheckedChangeListener? = None
            cb.set_on_checked_change_listener(null_chk)
          }
          ASwitch(sw) => {
            let null_chk : @AndroidWidget.CompoundButton_OnCheckedChangeListener? = None
            sw.set_on_checked_change_listener(null_chk)
          }
          ASegmented(_, btns) =>
            for pair in btns {
              pair.1.as_view().set_on_click_listener(null_click)
            }
          AEditText(et, _) => {
            et
            .as_view()
            .set_on_key_listener(
              @AndroidView.View_OnKeyListener::from_jobject(
                @JniRuntime.null_object(),
              ),
            )
            et
            .as_view()
            .set_on_focus_change_listener(
              @AndroidView.View_OnFocusChangeListener::from_jobject(
                @JniRuntime.null_object(),
              ),
            )
            match node.text_watcher {
              Some(w) => {
                et.remove_text_changed_listener(w)
                node.text_watcher = None
              }
              None => ()
            }
          }
          ASlider(sb) =>
            sb.set_on_seek_bar_change_listener(
              @AndroidWidget.SeekBar_OnSeekBarChangeListener::from_jobject(
                @JniRuntime.null_object(),
              ),
            )
          _ => ()
        }
        self.nodes.remove(id)
        if id > 0 {
          self.free_node_ids.push(id)
        }
      }
      None => ()
    }
  })
}
