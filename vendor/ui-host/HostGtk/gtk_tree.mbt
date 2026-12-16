///|
fn GtkSurface::create_node(
  self : GtkSurface,
  kind : @UiHostCore.NativeKind,
) -> Int32 {
  let id = self.alloc_node_id()
  let kind = kind.native_fallback_kind()
  let widget : GtkWidgetKind = match kind {
    Root
    | VStack
    | HStack
    | ZStack
    | Grid
    | Spacer
    | Form
    | Landmark(_)
    | Custom(_) => WFixed(@Gtk.Fixed::new())
    Scroll => {
      let sw = @Gtk.ScrolledWindow::new()
      sw.set_policy(@Gtk.PolicyType::Never, @Gtk.PolicyType::Automatic)
      sw.as_gtk_widget().set_overflow(@Gtk.Overflow::Hidden)
      let inner = @Gtk.Fixed::new()
      sw.set_child(Some(inner))
      WScroll(sw, inner)
    }
    Divider => WSeparator(@Gtk.Separator::new(@Gtk.Orientation::Horizontal))
    Popover => {
      let btn = @Gtk.Button::new()
      let pop = @Gtk.Popover::new()
      let inner = @Gtk.Fixed::new()
      pop.set_autohide(true)
      pop.set_child(Some(inner))
      pop.set_parent(btn)
      WPopover(btn, pop, inner)
    }
    Label | Heading(_) => {
      let lbl = @Gtk.Label::new("")
      lbl.set_xalign(0.0F)
      lbl.set_wrap(false)
      WLabel(lbl)
    }
    Paragraph => {
      let lbl = @Gtk.Label::new("")
      lbl.set_xalign(0.0F)
      lbl.set_wrap(true)
      lbl.set_wrap_mode(@Pango.WrapMode::WordChar)
      WLabel(lbl)
    }
    Icon => {
      let img = @Gtk.Image::new()
      let (holder, area) = gtk_symbol_holder(img.as_gtk_widget())
      area.set_content_width(16)
      area.set_content_height(16)
      WImage(holder, img, area)
    }
    Image => {
      let pic = @Gtk.Picture::new()
      pic.set_can_shrink(true)
      pic.set_content_fit(@Gtk.ContentFit::Contain)
      let (holder, area) = gtk_symbol_holder(pic.as_gtk_widget())
      WPicture(holder, pic, area)
    }
    RefreshControl => {
      let sp = @Gtk.Spinner::new()
      sp.set_visible(false)
      WRefresh(sp)
    }
    Button => {
      let btn = @Gtk.Button::new()
      btn.add_css_class("uin-button")
      WButton(btn)
    }
    RowButton | Link => {
      let btn = @Gtk.Button::new()
      btn.set_has_frame(false)
      btn.add_css_class("uin-row-button")
      let inner = @Gtk.Fixed::new()
      btn.set_child(Some(inner))
      WRowButton(btn, inner)
    }
    Checkbox => WCheckbox(@Gtk.CheckButton::new())
    Switch => {
      let box_ = @Gtk.Box::new(@Gtk.Orientation::Horizontal, 8)
      let lbl = @Gtk.Label::new("")
      lbl.set_xalign(0.0F)
      lbl.set_visible(false)
      let sw = @Gtk.Switch::new()
      sw.set_valign(@Gtk.Align::Center)
      box_.append(lbl)
      box_.append(sw)
      WSwitch(box_, sw, lbl)
    }
    Segmented => {
      let box_ = @Gtk.Box::new(@Gtk.Orientation::Horizontal, 0)
      box_.add_css_class("linked")
      WSegmented(box_, [])
    }
    MenuButton => {
      let mb = @Gtk.MenuButton::new()
      mb.add_css_class("uin-menu-button")
      let pop = @Gtk.Popover::new()
      let inner = @Gtk.Box::new(@Gtk.Orientation::Vertical, 2)
      pop.set_child(Some(inner))
      mb.set_popover(Some(pop))
      WMenuButton(mb, pop, inner)
    }
    SearchField => WSearchField(@Gtk.SearchEntry::new())
    TextField => WTextField(@Gtk.Entry::new())
    Slider => {
      let scale = @Gtk.Scale::new_with_range(
        @Gtk.Orientation::Horizontal,
        0.0,
        1.0,
        0.01,
      )
      scale.set_draw_value(false)
      WSlider(scale)
    }
    Progress => WProgress(@Gtk.ProgressBar::new())
  }
  let node = new_gtk_node(widget)
  // Wire native GTK4 signals once; callbacks inspect `node.listener` and `node.syncing`.
  match widget {
    WScroll(sw, _) => {
      let hadj = sw.hadjustment()
      let vadj = sw.vadjustment()
      let sub_h = hadj
        .connect_value_changed(fn(_a) {
          node.emit(Scroll(hadj.value(), vadj.value()))
        })
        .to_subscription(hadj)
      let sub_v = vadj
        .connect_value_changed(fn(_a) {
          node.emit(Scroll(hadj.value(), vadj.value()))
        })
        .to_subscription(vadj)
      node.subs.push(sub_h)
      node.subs.push(sub_v)
    }
    WButton(btn) | WRowButton(btn, _) => {
      let sub = btn
        .connect_clicked(fn(_b) {
          if node.press_cancelled {
            node.press_cancelled = false
          } else {
            node.emit(Press)
          }
        })
        .to_subscription(btn)
      node.subs.push(sub)
    }
    WPopover(btn, pop, _) => {
      let sub_click = btn
        .connect_clicked(fn(_b) {
          if node.press_cancelled {
            node.press_cancelled = false
          } else {
            node.emit(Press)
          }
        })
        .to_subscription(btn)
      let sub_closed = pop
        .connect_closed(fn(_p) { node.emit(Dismiss) })
        .to_subscription(pop)
      node.subs.push(sub_click)
      node.subs.push(sub_closed)
    }
    WCheckbox(cb) => {
      let sub = cb
        .connect_toggled(fn(c) { node.emit(ChangeBool(c.active())) })
        .to_subscription(cb)
      node.subs.push(sub)
    }
    WSwitch(_, sw, _) => {
      let sub = sw
        .connect_state_set(fn(_s, state) {
          node.emit(ChangeBool(state))
          false
        })
        .to_subscription(sw)
      node.subs.push(sub)
    }
    WSearchField(se) => {
      let sub_ch = se
        .connect_changed(fn(e) { node.emit(Edit(e.text())) })
        .to_subscription(se)
      let sub_act = se
        .connect_activate(fn(_e) { node.emit(KeyDown("Enter")) })
        .to_subscription(se)
      node.subs.push(sub_ch)
      node.subs.push(sub_act)
      attach_key_controller(node, se.as_gtk_widget())
      ensure_gtk_focus_controller(node, se.as_gtk_widget())
    }
    WTextField(e) => {
      let sub_ch = e
        .connect_changed(fn(en) { node.emit(Edit(en.text())) })
        .to_subscription(e)
      let sub_act = e
        .connect_activate(fn(_en) { node.emit(KeyDown("Enter")) })
        .to_subscription(e)
      node.subs.push(sub_ch)
      node.subs.push(sub_act)
      attach_key_controller(node, e.as_gtk_widget())
      ensure_gtk_focus_controller(node, e.as_gtk_widget())
    }
    WSlider(scale) => {
      let sub = scale
        .connect_value_changed(fn(s) { node.emit(ChangeNum(s.value())) })
        .to_subscription(scale)
      node.subs.push(sub)
    }
    _ => ()
  }
  self.nodes.set(id, node)
  id
}

///|
fn GtkSurface::container_fixed_of(node : GtkNode) -> @Gtk.Fixed? {
  match node.widget {
    WFixed(f) | WScroll(_, f) | WPopover(_, _, f) | WRowButton(_, f) => Some(f)
    _ => None
  }
}

///|
fn GtkSurface::detach_node(self : GtkSurface, child_id : Int32) -> Unit {
  let child = match self.nodes.get(child_id) {
    Some(n) => n
    None => return
  }
  let parent_id = match child.parent_id {
    Some(pid) => pid
    None => return
  }
  child.parent_id = None
  let parent = match self.nodes.get(parent_id) {
    Some(p) => p
    None => return
  }
  let mut idx = -1
  for i in 0..<parent.children.length() {
    if parent.children[i] == child_id {
      idx = i
      break
    }
  }
  if idx >= 0 {
    ignore(parent.children.remove(idx))
  }
  match GtkSurface::container_fixed_of(parent) {
    Some(fixed) => {
      let w = child.outer_widget()
      match w.parent() {
        Some(_) => fixed.remove(w)
        None => ()
      }
    }
    None => ()
  }
}

///|
fn GtkSurface::insert_before(
  self : GtkSurface,
  parent_id : Int32,
  child_id : Int32,
  anchor : Int32?,
) -> Unit {
  let parent = match self.nodes.get(parent_id) {
    Some(p) => p
    None => return
  }
  let child = match self.nodes.get(child_id) {
    Some(c) => c
    None => return
  }
  let same_parent = child.parent_id == Some(parent_id)
  if !same_parent {
    if child.parent_id is Some(_) {
      self.detach_node(child_id)
    }
    child.has_frame = false
  }
  if same_parent {
    // Remove from old logical position in parent.children.
    for i in 0..<parent.children.length() {
      if parent.children[i] == child_id {
        ignore(parent.children.remove(i))
        break
      }
    }
  }
  let mut insert_idx = parent.children.length()
  match anchor {
    Some(aid) =>
      for i in 0..<parent.children.length() {
        if parent.children[i] == aid {
          insert_idx = i
          break
        }
      }
    None => ()
  }
  parent.children.insert(insert_idx, child_id)
  child.parent_id = Some(parent_id)
  match GtkSurface::container_fixed_of(parent) {
    Some(fixed) => {
      let child_w = child.outer_widget()
      if !same_parent {
        fixed.put(child_w, child.frame_x, child.frame_y)
      }
      if insert_idx > 0 {
        match self.nodes.get(parent.children[insert_idx - 1]) {
          Some(prev_n) =>
            child_w.insert_after(fixed, previous_sibling=prev_n.outer_widget())
          None => ()
        }
      } else if insert_idx + 1 < parent.children.length() {
        match self.nodes.get(parent.children[insert_idx + 1]) {
          Some(next_n) =>
            child_w.insert_before(fixed, next_sibling=next_n.outer_widget())
          None => ()
        }
      }
    }
    None => ()
  }
}

///|
fn GtkSurface::destroy_node(self : GtkSurface, id : Int32) -> Unit {
  if id == 0 {
    return
  }
  self.detach_node(id)
  let node = match self.nodes.get(id) {
    Some(n) => n
    None => return
  }
  node.disposed = true
  node.listener = None
  stop_progress_pulse(node)
  for sub in node.subs {
    sub.cancel()
  }
  node.subs.clear()
  for sub in node.item_subs {
    sub.cancel()
  }
  node.item_subs.clear()
  cleanup_gtk_node_tracked_and_css(node)
  if !node.testid.is_empty() {
    match self.testids.get(node.testid) {
      Some(existing) if existing == id => self.testids.remove(node.testid)
      _ => ()
    }
  }
  match node.widget {
    WPopover(_, pop, _) => pop.unparent()
    _ => ()
  }
  self.nodes.remove(id)
  self.free_node_ids.push(id)
}
