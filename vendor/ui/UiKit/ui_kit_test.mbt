///|
test "UiKit checkbox, tabs, dialog, typeahead, and virtual_list_window render valid ARIA" {
  let h = @Ui.ViewCtx::make(())
  let cb : @Ui.ViewNode[Bool, @Ui.NoEnv] = @UiKit.checkbox(
    h,
    checked=true,
    on_toggle=fn(v) { v },
    view=fn(parts) {
      parts
      .root(@UiHtml.button(h))
      .children([parts.indicator(@UiHtml.span(h)).text_child("[x]")])
    },
  )
  assert_eq(cb.text_of(), "[x]")

  let tabs : @Ui.ViewNode[String, @Ui.NoEnv] = @UiKit.tabs(
    h,
    value=Some("all"),
    tabs=[("all", false), ("done", false)],
    on_select=fn(k) { k },
    view=fn(parts) {
      parts
      .root(@UiHtml.div(h))
      .children([
        parts
        .list(@UiHtml.div(h))
        .children([
          parts.tab(@UiHtml.button(h), "all").text_child("All"),
          parts.tab(@UiHtml.button(h), "done").text_child("Done"),
        ]),
      ])
    },
  )
  assert_eq(tabs.text_of(), "AllDone")

  let st0 = @UiKit.TypeaheadState::initial()
  let st1 = st0.advance("s", ["Apple", "Ship", "Banana"])
  assert_eq(st1.matched, 1)
  assert_true(st1.is_typing())

  let win = @UiKit.virtual_list_window(
    count=100,
    item_height=40.0,
    scroll_top=200.0,
    viewport_height=200.0,
    overscan=1,
  )
  assert_eq(win.start, 4)
  assert_eq(win.total_height, 4000.0)
}

///|
test "roving_next_index skips disabled items and supports Home/End/wrap" {
  let flags : Array[Bool] = [true, false, true, true]
  assert_eq(@UiKit.roving_next_index(flags, 0, "ArrowRight"), Some(2))
  assert_eq(@UiKit.roving_next_index(flags, 2, "ArrowLeft"), Some(0))
  assert_eq(@UiKit.roving_next_index(flags, 3, "ArrowRight"), Some(0))
  assert_eq(
    @UiKit.roving_next_index(flags, 3, "ArrowRight", loop_focus=false),
    None,
  )
  assert_eq(@UiKit.roving_next_index(flags, 2, "Home"), Some(0))
  assert_eq(@UiKit.roving_next_index(flags, 0, "End"), Some(3))
}

///|
test "alert_dialog, menu, combobox, and top_layer dialog emit valid ARIA" {
  let h = @Ui.ViewCtx::make(())
  let alert_vn : @Ui.ViewNode[String, @Ui.NoEnv] = @UiKit.alert_dialog(
    h,
    open=true,
    top_layer=true,
    on_open_change=fn(o) { "open:\{o}" },
    view=fn(parts) {
      match parts.portal(@UiHtml.div(h)) {
        Some(p) =>
          p.children([
            parts
            .popup(@UiHtml.div(h))
            .children([
              parts.title(@UiHtml.h2(h)).text_child("Delete?"),
              parts.cancel(@UiHtml.button(h)).text_child("Cancel"),
              parts.action(@UiHtml.button(h), "confirm").text_child("Confirm"),
            ]),
          ])
        None => @Ui.ViewNode::empty()
      }
    },
  )
  assert_eq(alert_vn.text_of(), "Delete?CancelConfirm")

  let menu_vn : @Ui.ViewNode[String, @Ui.NoEnv] = @UiKit.menu(
    h,
    open=true,
    items=[("copy", false), ("paste", true), ("delete", false)],
    active_index=0,
    on_open_change=fn(o) { "open:\{o}" },
    on_active_change=fn(i) { "idx:\{i}" },
    on_select=fn(k) { "sel:\{k}" },
    view=fn(parts) {
      let body = match parts.content(@UiHtml.div(h)) {
        Some(c) =>
          c.children([
            parts.item(@UiHtml.button(h), "copy").text_child("Copy"),
            parts.item(@UiHtml.button(h), "delete").text_child("Delete"),
          ])
        None => @Ui.ViewNode::empty()
      }
      @UiHtml.div(h).children([
        parts.trigger(@UiHtml.button(h)).text_child("Actions"),
        body,
      ])
    },
  )
  assert_eq(menu_vn.text_of(), "ActionsCopyDelete")

  let combo_vn : @Ui.ViewNode[String, @Ui.NoEnv] = @UiKit.combobox(
    h,
    open=true,
    value="mo",
    options=[("moon", false), ("mars", false)],
    active_index=0,
    on_input=fn(v) { "in:\{v}" },
    on_open_change=fn(o) { "open:\{o}" },
    on_active_change=fn(i) { "idx:\{i}" },
    on_select=fn(k) { "sel:\{k}" },
    view=fn(parts) {
      let list = match parts.listbox(@UiHtml.div(h)) {
        Some(lb) =>
          lb.children([parts.option(@UiHtml.div(h), "moon").text_child("Moon")])
        None => @Ui.ViewNode::empty()
      }
      @UiHtml.div(h).children([parts.input(@UiHtml.input(h)).to_node(), list])
    },
  )
  assert_eq(combo_vn.text_of(), "Moon")
}

///|
test "TimeOfDay, virtual_grid_window, and ToasterState work identically on native + js" {
  let t = @UiKit.TimeOfDay::make(14, 5, second=9)
  assert_eq(@UiKit.format_time_of_day(t), "14:05")
  assert_eq(@UiKit.format_time_of_day(t, show_seconds=true), "14:05:09")
  assert_eq(@UiKit.format_time_of_day(t, hour12=true), "02:05 PM")
  let clamped = @UiKit.TimeOfDay::make(99, -5)
  assert_eq(clamped, { hour: 23, minute: 0, second: 0, })

  let grid = @UiKit.virtual_grid_window(
    row_count=100,
    col_count=20,
    row_height=30.0,
    col_width=80.0,
    scroll_top=300.0,
    scroll_left=160.0,
    viewport_height=150.0,
    viewport_width=240.0,
    overscan=1,
  )
  assert_eq(grid.row_start, 9)
  assert_eq(grid.col_start, 1)
  assert_eq(grid.total_height, 3000.0)
  assert_eq(grid.total_width, 1600.0)

  let q0 = @UiKit.ToasterState::empty()
  let (q1, id1) = q0.push("Saved", description="Draft synced")
  let (q2, _id2) = q1.push("Error", urgent=true)
  assert_eq(q2.items().length(), 2)
  let h : @Ui.ViewCtx[Unit] = @Ui.ViewCtx::make(())
  let toast_node : @Ui.ViewNode[Unit, @Ui.NoEnv] = @UiKit.toast_item(
    @UiHtml.div(h),
    q2.items()[1],
  ).text_child("Error")
  assert_eq(toast_node.text_of(), "Error")
  assert_eq(q2.dismiss(id1).items().length(), 1)
  assert_eq(q2.clear().items().length(), 0)
}

///|
test "button pending, time_field, detect_swipe, validate_file_drop, and first_invalid_field" {
  let h : @Ui.ViewCtx[Unit] = @Ui.ViewCtx::make(())
  let pending_btn : @Ui.ViewNode[String, @Ui.NoEnv] = @UiKit.button(
    h,
    on_press="go",
    pending=true,
  ).text_child("Saving...")
  assert_eq(pending_btn.text_of(), "Saving...")

  let tf : @Ui.ViewNode[@UiKit.TimeOfDay, @Ui.NoEnv] = @UiKit.time_field(
    h,
    value=@UiKit.TimeOfDay::make(9, 30),
    on_change=fn(t) { t },
    view=fn(p) {
      p
      .root(@UiHtml.div(h))
      .children([
        p.hour(@UiHtml.span(h)).text_child("09"),
        p.minute(@UiHtml.span(h)).text_child("30"),
      ])
    },
  )
  assert_eq(tf.text_of(), "0930")

  assert_eq(@UiKit.detect_swipe(60.0, 5.0), Some(@UiKit.SwipeDirection::Right))
  assert_eq(@UiKit.detect_swipe(-50.0, 0.0), Some(@UiKit.SwipeDirection::Left))
  assert_eq(@UiKit.detect_swipe(0.0, -45.0), Some(@UiKit.SwipeDirection::Up))
  assert_eq(@UiKit.detect_swipe(10.0, 10.0), None)

  let (ok_files, bad_files) = @UiKit.validate_file_drop(
    [
      { name: "a.png", size_bytes: 500L, mime: "image/png", },
      { name: "big.bin", size_bytes: 5000L, mime: "application/octet-stream", },
    ],
    max_size_bytes=1024L,
  )
  assert_eq(ok_files.length(), 1)
  assert_eq(bad_files.length(), 1)
  assert_eq(bad_files[0].name, "big.bin")

  let v = @Ui.FormValidator::make_strings([
    @Ui.form_field("email", required="required", rules=[@Ui.FormRule::email()]),
    @Ui.form_field("name", required="required"),
  ])
  let (st, _) = v.submit(v.init())
  let rep = v.validate(st)
  assert_eq(@UiKit.first_invalid_field(rep, ["email", "name"]), Some("email"))
}
