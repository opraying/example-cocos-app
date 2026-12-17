///|
/// Pure unit tests for `UiKitReactive` helpers & controllers ported from Holt:
/// `ReorderController`, `LazyGridState`, `number_roller`, `emoji_picker`,
/// `terminal_view`, `numeric/carousel/AspectRatio`, `OverlayStackController`,
/// and `compute_submenu_flip`.

///|
test "ReorderController: drag start, threshold, live cross-item swap, cancel/revert, and commit" {
  let ctrl = @UiKitReactive.ReorderController::new(
    item_count=5,
    item_extent=44.0,
    spacing=6.0,
    drag_threshold=4.0,
  )
  assert_true(ctrl.begin_drag(1, start_x=10.0, start_y=100.0))
  assert_false(ctrl.is_dragging())

  assert_false(ctrl.update_drag(11.0, 102.0))
  assert_false(ctrl.is_dragging())

  assert_false(ctrl.update_drag(10.0, 106.0))
  assert_true(ctrl.is_dragging())
  assert_eq(ctrl.dragged_from(), Some(1))
  assert_eq(ctrl.dragged_current(), Some(1))
  assert_eq(ctrl.display_order(), [0, 1, 2, 3, 4])

  assert_true(ctrl.update_drag(10.0, 205.0))
  assert_eq(ctrl.dragged_current(), Some(3))
  assert_eq(ctrl.display_order(), [0, 2, 3, 1, 4])
  assert_eq(ctrl.visual_offset_for(0), 0.0)
  assert_eq(ctrl.visual_offset_for(1), 105.0)
  assert_eq(ctrl.visual_offset_for(2), -50.0)
  assert_eq(ctrl.visual_offset_for(3), -50.0)
  assert_eq(ctrl.visual_offset_for(4), 0.0)

  assert_true(ctrl.cancel())
  assert_false(ctrl.is_dragging())
  assert_eq(ctrl.display_order(), [0, 1, 2, 3, 4])
  assert_eq(ctrl.visual_offset_for(1), 0.0)
  assert_eq(ctrl.visual_offset_for(2), 0.0)

  assert_true(ctrl.begin_drag(1, start_x=0.0, start_y=0.0))
  assert_true(ctrl.update_drag(0.0, 100.0))
  let commit = ctrl.commit().unwrap()
  assert_eq(commit.from_index, 1)
  assert_eq(commit.to_index, 3)
  assert_false(ctrl.is_dragging())
  assert_eq(
    @UiKitReactive.reorder_array(
      ["A", "B", "C", "D", "E"],
      commit.from_index,
      commit.to_index,
    ),
    ["A", "C", "D", "B", "E"],
  )
}

///|
test "ReorderController: clamps legal interval at disabled_indices and computes edge scroll" {
  let ctrl = @UiKitReactive.ReorderController::new(
    item_count=5,
    item_extent=40.0,
    spacing=10.0,
    drag_threshold=0.0,
    disabled_indices=[0, 4],
  )
  assert_false(ctrl.begin_drag(0))
  assert_false(ctrl.begin_drag(4))
  assert_true(ctrl.begin_drag(2, start_x=0.0, start_y=120.0))
  assert_eq(ctrl.legal_bounds(), (1, 3))

  assert_true(ctrl.update_drag(0.0, 10.0, viewport_y=0.0, viewport_h=240.0))
  assert_eq(ctrl.dragged_current(), Some(1))
  assert_true(ctrl.edge_scroll_velocity() < 0.0)

  assert_true(ctrl.update_drag(0.0, 230.0, viewport_y=0.0, viewport_h=240.0))
  assert_eq(ctrl.dragged_current(), Some(3))
  assert_true(ctrl.edge_scroll_velocity() > 0.0)
}

///|
test "LazyGridState: shares row y, resolves responsive columns, and windows large grids" {
  let cfg = @UiKitReactive.LazyGridConfig::new(
    columns=2,
    min_cell_width=140.0,
    col_spacing=10.0,
    row_spacing=12.0,
    cell_height=80.0,
    overscan=80.0,
  )
  let st = @UiKitReactive.LazyGridState::new(
    count=1000,
    config=cfg,
    container_width=450.0,
  )
  assert_eq(st.effective_columns(), 3)
  assert_eq(st.item_offset(0), 0.0)
  assert_eq(st.item_offset(1), 0.0)
  assert_eq(st.item_offset(2), 0.0)
  assert_eq(st.item_offset(3), 92.0)
  assert_eq(st.item_offset(4), 92.0)
  assert_eq(st.item_offset(5), 92.0)

  let win0 = st.visible_window(0.0, 260.0).unwrap()
  assert_eq(win0.first, 0)
  assert_eq(win0.last, 11)
  assert_eq(win0.columns, 3)
  assert_eq(win0.top_spacer, 0.0)
  assert_true(win0.bottom_spacer > 20000.0)
  assert_true(win0.last - win0.first + 1 <= 15)

  let win_mid = st.visible_window(9200.0, 260.0).unwrap()
  assert_eq(win_mid.first % 3, 0)
  assert_true(win_mid.first >= 294 && win_mid.first <= 300)
  assert_true(win_mid.last - win_mid.first + 1 <= 21)
  assert_true(win_mid.top_spacer > 8000.0)

  assert_eq(st.set_container_width(610.0), 4)
  assert_eq(st.effective_columns(), 4)
  assert_eq(st.item_offset(3), 0.0)
  assert_eq(st.item_offset(4), 92.0)

  assert_eq(st.hit_index_at(100.0, 170.0), Some(5))
}

///|
test "number_roller_format handles grouping, negatives, prefix, and suffix" {
  assert_eq(@UiKitReactive.number_roller_format(0), "0")
  assert_eq(@UiKitReactive.number_roller_format(42), "42")
  assert_eq(@UiKitReactive.number_roller_format(1234567), "1,234,567")
  assert_eq(
    @UiKitReactive.number_roller_format(-9876, prefix="$", suffix=" USD"),
    "$-9,876 USD",
  )
  assert_eq(@UiKitReactive.number_roller_format(12345, grouping=false), "12345")
}

///|
test "number_roller_slots and number_roller_digit_offset_y compute exact reel offsets" {
  let slots = @UiKitReactive.number_roller_slots("$1,042")
  assert_eq(slots, ["$", "1", ",", "0", "4", "2"])
  assert_eq(@UiKitReactive.number_roller_digit_offset_y('0', 28.0), 0.0)
  assert_eq(@UiKitReactive.number_roller_digit_offset_y('5', 28.0), -140.0)
  assert_eq(@UiKitReactive.number_roller_digit_offset_y('9', 28.0), -252.0)
  assert_eq(@UiKitReactive.number_roller_digit_offset_y(',', 28.0), 0.0)
}

///|
test "emoji_picker pure helpers: filter_emojis & push_recent_emoji" {
  let cat = @UiKitReactive.default_emoji_catalog()
  assert_true(cat.length() >= 32)

  let smileys = @UiKitReactive.filter_emojis(
    cat,
    @UiKitReactive.EmojiCategory::Smileys,
    "",
  )
  assert_true(smileys.length() >= 8)
  for item in smileys {
    assert_eq(item.category, @UiKitReactive.EmojiCategory::Smileys)
  }

  let gestures = @UiKitReactive.filter_emojis(
    cat,
    @UiKitReactive.EmojiCategory::Gestures,
    "",
  )
  assert_true(gestures.length() >= 8)

  let hits = @UiKitReactive.filter_emojis(
    cat,
    @UiKitReactive.EmojiCategory::Smileys,
    "SECURE",
  )
  assert_true(hits.length() >= 1)
  assert_eq(hits[0].name, "lock")

  let none_hits = @UiKitReactive.filter_emojis(
    cat,
    @UiKitReactive.EmojiCategory::Objects,
    "zzzz-no-match",
  )
  assert_eq(none_hits.length(), 0)

  let r1 = @UiKitReactive.push_recent_emoji(
    ["👍", "🚀", "✨"],
    "🚀",
    limit=3,
  )
  assert_eq(r1, ["🚀", "👍", "✨"])
  let r2 = @UiKitReactive.push_recent_emoji(r1, "🔥", limit=3)
  assert_eq(r2, ["🔥", "🚀", "👍"])
}

///|
test "terminal_view pure helpers: parse_ansi_terminal_line & append_terminal_line" {
  let ok_line = @UiKitReactive.parse_ansi_terminal_line(
    "\u001b[32mbuild passed\u001b[0m",
  )
  assert_eq(ok_line.tone, @UiKitReactive.TerminalTone::Success)
  assert_eq(ok_line.text, "build passed")

  let err_line = @UiKitReactive.parse_ansi_terminal_line(
    "\u001b[31mfatal: failed\u001b[0m",
  )
  assert_eq(err_line.tone, @UiKitReactive.TerminalTone::Error)
  assert_eq(err_line.text, "fatal: failed")

  let warn_line = @UiKitReactive.parse_ansi_terminal_line(
    "\u001b[33mdeprecated\u001b[0m",
  )
  assert_eq(warn_line.tone, @UiKitReactive.TerminalTone::Warn)
  assert_eq(warn_line.text, "deprecated")

  let dim_line = @UiKitReactive.parse_ansi_terminal_line(
    "\u001b[90mtrace\u001b[0m",
  )
  assert_eq(dim_line.tone, @UiKitReactive.TerminalTone::Dim)
  assert_eq(dim_line.text, "trace")

  let mut buf : Array[@UiKitReactive.TerminalLine] = []
  for i in 0..<5 {
    buf = @UiKitReactive.append_terminal_line(
      buf,
      @UiKitReactive.TerminalLine::new(
        "line-\{i}",
        tone=@UiKitReactive.TerminalTone::Info,
      ),
      max_lines=3,
    )
  }
  assert_eq(buf.length(), 3)
  assert_eq(buf[0].text, "line-2")
  assert_eq(buf[2].text, "line-4")
}

///|
test "pure helpers: clamp_number, parse_number_text, format_number_text, carousel_step_index, AspectRatio" {
  assert_eq(
    @UiKitReactive.clamp_number(5.0, min=Some(0.0), max=Some(10.0)),
    5.0,
  )
  assert_eq(
    @UiKitReactive.clamp_number(-4.0, min=Some(0.0), max=Some(10.0)),
    0.0,
  )
  assert_eq(
    @UiKitReactive.clamp_number(15.0, min=Some(0.0), max=Some(10.0)),
    10.0,
  )

  assert_eq(@UiKitReactive.parse_number_text("42"), Some(42.0))
  assert_eq(@UiKitReactive.parse_number_text(" -3.5 "), Some(-3.5))
  assert_eq(@UiKitReactive.parse_number_text(""), None)
  assert_eq(@UiKitReactive.parse_number_text("abc"), None)
  assert_eq(@UiKitReactive.parse_number_text("1.2.3"), None)

  assert_eq(@UiKitReactive.format_number_text(12.0), "12")
  assert_eq(@UiKitReactive.format_number_text(3.25), "3.25")

  assert_eq(@UiKitReactive.carousel_step_index(0, -1, 3, looping=true), 2)
  assert_eq(@UiKitReactive.carousel_step_index(2, 1, 3, looping=true), 0)
  assert_eq(@UiKitReactive.carousel_step_index(0, -1, 3, looping=false), 0)
  assert_eq(@UiKitReactive.carousel_step_index(2, 1, 3, looping=false), 2)

  assert_true(
    (@UiKitReactive.AspectRatio::Ratio16x9.value() - 16.0 / 9.0).abs() < 0.001,
  )
  assert_true(
    (@UiKitReactive.AspectRatio::Ratio4x3.value() - 4.0 / 3.0).abs() < 0.001,
  )
  assert_eq(@UiKitReactive.AspectRatio::Ratio1x1.value(), 1.0)
  assert_eq(@UiKitReactive.AspectRatio::Custom(2.0).value(), 2.0)
  assert_eq(@UiKitReactive.AspectRatio::Custom(-1.0).value(), 1.0)
}

///|
test "OverlayStackController: top-of-stack Escape and ModalOutsidePressGuard cooperation" {
  let stack = @UiKitReactive.OverlayStackController::new()
  let closed : Array[String] = []
  stack.push("modal-a", close_on_escape=true, on_close=fn() {
    closed.push("modal-a")
  })
  stack.push("submenu-b", close_on_escape=true, on_close=fn() {
    closed.push("submenu-b")
  })
  assert_eq(stack.depth(), 2)
  assert_true(stack.is_top("submenu-b"))
  assert_false(stack.is_top("modal-a"))

  stack.on_pointer_down_outside(false, window_x=10.0, window_y=20.0)
  assert_true(stack.is_outside_press_armed())
  assert_true(stack.handle_escape())
  assert_false(stack.is_outside_press_armed())
  assert_eq(closed, ["submenu-b"])
  assert_true(stack.is_top("modal-a"))

  assert_false(stack.on_pointer_up_outside(false, window_x=10.0, window_y=20.0))
  assert_eq(stack.depth(), 1)

  stack.on_pointer_down_outside(false, window_x=10.0, window_y=20.0)
  assert_false(stack.on_pointer_up_outside(false, window_x=35.0, window_y=20.0))
  assert_eq(stack.depth(), 1)

  stack.on_pointer_down_outside(false, window_x=10.0, window_y=20.0)
  assert_true(stack.on_pointer_up_outside(false, window_x=10.0, window_y=20.0))
  assert_eq(closed, ["submenu-b", "modal-a"])
  assert_eq(stack.depth(), 0)
}

///|
test "compute_submenu_flip: multi-level submenu edge flipping and growth_origin_x reversal" {
  let right_room = @UiKitReactive.compute_submenu_flip(
    @UiKitBehaviors.OverlayRect::new(120.0, 40.0, 160.0, 30.0),
    submenu_w=180.0,
    submenu_h=120.0,
    viewport_w=800.0,
    viewport_h=600.0,
  )
  assert_eq(right_room.placement, @UiKitBehaviors.OverlaySide::Right)
  assert_false(right_room.flipped)
  assert_eq(right_room.growth_origin_x, 0.0)

  let near_right = @UiKitReactive.compute_submenu_flip(
    @UiKitBehaviors.OverlayRect::new(610.0, 40.0, 160.0, 30.0),
    submenu_w=180.0,
    submenu_h=120.0,
    viewport_w=800.0,
    viewport_h=600.0,
  )
  assert_eq(near_right.placement, @UiKitBehaviors.OverlaySide::Left)
  assert_true(near_right.flipped)
  assert_eq(near_right.growth_origin_x, 1.0)
}
