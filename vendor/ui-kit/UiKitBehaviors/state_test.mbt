///|
test "table_axis MAX_EXTENT scaling, anchor_at, and reveal" {
  let small = @state.TableAxis::new(1000.0, 200.0)
  assert_eq(small.scaled(), false)
  assert_eq(small.extent(), 1000.0)
  assert_eq(small.ratio(), 1.0)

  let huge = @state.TableAxis::new(30_000_000.0, 600.0)
  assert_true(huge.scaled())
  assert_eq(huge.extent(), @state.MAX_EXTENT)
  assert_true(huge.ratio() > 9.0)
  let anchor = huge.anchor_at(15_000_000.0, pixel_ratio=2.0)
  assert_true(anchor.scroll > 0.0 && anchor.scroll < @state.MAX_EXTENT)
  let c2 = huge.content_offset_from(anchor.scroll + 100.0, anchor)
  assert_true(c2 > 15_000_000.0)
  assert_eq(huge.reveal(500.0, 520.0, 560.0), 500.0)
  assert_eq(huge.reveal(500.0, 400.0, 440.0), 400.0)
}

///|
test "table_columns pinned zones, drag width, sort, and in-zone reorder" {
  let cols = @state.TableColumns::new([
    @state.ColumnSpec::new(
      "name",
      "Name",
      width=160.0,
      pin=@state.Center,
      grow=1.0,
    ),
    @state.ColumnSpec::new("id", "ID", width=60.0, pin=@state.Left),
    @state.ColumnSpec::new("actions", "Actions", width=80.0, pin=@state.Right),
    @state.ColumnSpec::new("role", "Role", width=120.0, pin=@state.Center),
  ])
  assert_eq(cols.fixed_left_len(), 1)
  assert_eq(cols.fixed_right_len(), 1)
  assert_eq(cols.def_at(0), 1)
  assert_eq(cols.def_at(3), 2)
  assert_true(cols.drag_width(0, 220.0) == 220.0)
  assert_eq(cols.reorder_in_zone(0, 1), false)
  assert_true(cols.reorder_in_zone(0, 3))
  assert_eq(cols.toggle_sort("name").1, Some(@state.Asc))
  assert_eq(cols.toggle_sort("name").1, Some(@state.Desc))
  assert_eq(cols.toggle_sort("name").1, None)
}

///|
test "table_selection Row/Rows/Cell/RectRange and navigation" {
  let rsel = @state.TableSelectionState::new(mode=@state.Rows, rows=5, cols=3)
  ignore(rsel.select_row(1))
  ignore(rsel.select_row(3, range=true))
  assert_eq(rsel.selected_rows(), [1, 2, 3])

  let csel = @state.TableSelectionState::new(
    mode=@state.RectRange,
    rows=5,
    cols=4,
  )
  ignore(csel.select_cell(1, 1))
  ignore(csel.select_cell(2, 3, additive=true))
  assert_true(csel.is_cell_selected(2, 2))
  assert_eq(csel.is_cell_selected(0, 2), false)
  ignore(csel.move_selection(@state.Down))
  assert_true(csel.is_cell_selected(3, 3))
}

///|
test "tree filter_keep_ancestors and keyboard navigation" {
  let tree = [
    @state.TreeItem::new("src", "src", "dir", children=[
      @state.TreeItem::new("ui", "ui", "dir", children=[
        @state.TreeItem::new("btn", "button.mbt", "file"),
      ]),
      @state.TreeItem::new("net", "net.mbt", "file"),
    ]),
  ]
  let filtered = @state.TreeFlat::flatten(
    tree,
    Map([]),
    filter_pred=Some(fn(it) { it.label.contains("button") }),
  )
  assert_eq(filtered.len(), 3)
  assert_eq(filtered.rows[0].id, "src")
  assert_eq(filtered.rows[1].id, "ui")
  assert_eq(filtered.rows[2].id, "btn")
  let mv = filtered.key_move(2, @state.ArrowLeft)
  assert_eq(mv.select_index, 1)
  assert_eq(@state.tree_path_to(tree, "btn"), ["src", "ui", "btn"])
}

///|
test "split_tree solver and dock JSON codec round-trip" {
  let root = @state.SplitNode::group(
    @state.Horizontal,
    [@state.Px(200.0), @state.Flex(1.0)],
    [@state.SplitNode::leaf("nav"), @state.SplitNode::leaf("main")],
  )
  let sol = @state.solve_split_tree(root, x=0.0, y=0.0, w=805.0, h=600.0)
  assert_eq(sol.panes.length(), 2)
  assert_eq(sol.dividers.length(), 1)
  assert_eq(sol.panes[0].w, 200.0)
  assert_eq(sol.panes[1].w, 600.0)

  let dock = @state.DockAreaState::new(
    @state.DockPanelState::tabs(["editor", "preview"], active_index=1),
    left_dock=Some({
      panel: @state.DockPanelState::leaf("files"),
      placement: @state.Left,
      size: 240.0,
      open: true,
    }),
  )
  let encoded = dock.to_json_string()
  let decoded = @state.DockAreaState::from_json_string(encoded)
  assert_eq(decoded, Ok(dock))
}

///|
test "menu_aim toward_submenu, combobox IME lock, command, otp, date, color, roving, tooltip" {
  let panel : @state.AimRect = { x: 100.0, y: 100.0, w: 120.0, h: 160.0, }
  assert_true(
    @state.toward_submenu(panel, { x: 80.0, y: 140.0, }, { x: 96.0, y: 145.0, }),
  )
  assert_eq(
    @state.toward_submenu(panel, { x: 80.0, y: 140.0, }, { x: 80.0, y: 200.0, }),
    false,
  )

  let cb = @state.ComboboxState::new([
    @state.SelectOption::new("ap", "Apple"),
    @state.SelectOption::new("ba", "Banana"),
  ])
  cb.composition_start()
  cb.set_query("b")
  assert_eq(cb.filtered_options().length(), 2)
  cb.composition_end("ba")
  assert_eq(cb.filtered_options().length(), 1)

  let otp = @state.OtpState::new(length=4)
  ignore(otp.paste_at(0, "12a34"))
  assert_eq(otp.value(), "1234")
  assert_true(otp.is_complete())

  let d = @state.CalDate::new(2024, 2, 29)
  assert_eq(d.format_iso(), "2024-02-29")
  assert_eq(d.add_days(1).format_iso(), "2024-03-01")
  assert_eq(@state.month_grid(2024, 2).length(), 42)

  // Hue-preserving gray in HSV & OKLCH
  let cm = @state.ColorModel::from_u32(0xef4444U)
  let orig_h = cm.hsv.h
  let black = cm.with_hsv({ h: orig_h, s: 100.0, v: 0.0, a: 1.0, })
  assert_eq(black.hsv.h, orig_h)
  assert_eq(black.rgb.to_u32(), 0x000000U)

  let grp = @state.TooltipGroup::new(warmup_ms=500.0, cooldown_ms=300.0)
  let t1 = @state.TooltipState::new("t1")
  let t2 = @state.TooltipState::new("t2")
  assert_eq(t1.on_hover_enter(grp, 0.0), false)
  assert_true(t1.tick(grp, 500.0))
  ignore(t1.on_hover_leave(grp, 600.0))
  assert_true(t2.on_hover_enter(grp, 750.0))
}
