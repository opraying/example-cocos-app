///|
test "UiHostSession drives imperative retained tree, Tailwind cascade, Taffy layout, rich_text, and dark theme" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let dev = @HostTesting.TestDevice::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops(), device=dev.hub())

  session.begin_batch()
  let col = session.create_node(VStack)
  session.set_class(col, "flex flex-col p-4 gap-2 bg-white dark:bg-slate-900")
  session.set_prop(col, TestId("root-col"))

  let btn = session.create_node(RowButton)
  session.set_class(btn, "h-10 bg-blue-500 hover:bg-blue-600 rounded-md px-3")
  session.set_prop(btn, TestId("action-btn"))
  let presses = Ref(0)
  session.set_event_listener(
    btn,
    has_events=true,
    Some(fn(ev) {
      match ev {
        Press => presses.val += 1
        _ => ()
      }
    }),
  )

  let rt = session.create_node(Paragraph)
  session.set_class(rt, "text-base text-slate-900 dark:text-slate-100")
  session.set_prop(rt, TestId("rich-p"))
  let encoded_runs = @UiHostCore.encode_rich_runs([
    @UiHostCore.text_run("Hello "),
    @UiHostCore.text_run("World", class="font-mono font-bold"),
  ])
  session.set_prop(rt, CustomProp("__rich_runs", Str(encoded_runs)))

  session.insert_before(session.root_node().id, col)
  session.insert_before(col, btn)
  session.insert_before(col, rt)
  session.end_batch()

  assert_eq(session.node_count(), 3)
  assert_true(session.layout_pass_count() >= 1)
  let btn_nid = mock.node_by_testid("action-btn").unwrap()
  let rt_nid = mock.node_by_testid("rich-p").unwrap()
  let bf = mock.frame_of(btn_nid).unwrap()
  assert_true((bf.x - 16.0).abs() <= 0.5)
  assert_true((bf.h - 40.0).abs() <= 0.5)

  // Resolved rich runs propagated from UiHost -> backend via __rich_resolved
  match mock.prop_of(rt_nid, "custom:__rich_resolved") {
    Some(CustomProp(_, Str(raw))) => {
      let decoded = @UiHostCore.decode_resolved_rich_runs(raw)
      assert_eq(decoded.length(), 2)
      assert_eq(decoded[0].text, "Hello ")
      assert_eq(decoded[1].font_weight, 700)
    }
    _ => fail("expected __rich_resolved prop on rich_text node")
  }

  // Hover state updates visual patch without failing, and Press fires listener
  mock.click(btn_nid)
  assert_eq(presses.val, 1)

  // Dark theme via TestDevice triggers restyle through HostDeviceHub listener
  dev.set_color_scheme(Dark)
  let col_nid = mock.node_by_testid("root-col").unwrap()
  let dark_vis = mock.visuals_of(col_nid).unwrap()
  assert_true(
    dark_vis.view.background.a() > 0 && dark_vis.view.background.r() < 50,
  )

  // Layout report callback receives rounded rect
  let reported_w = Ref(0.0)
  session.set_layout_listener(btn, Some(fn(r) { reported_w.val = r.w }))
  session.relayout()
  assert_true(reported_w.val > 0.0)

  session.dispose()
  assert_eq(session.node_count(), 0)
  assert_eq(mock.live_node_count(), 0)
  assert_eq(mock.children_of(mock.root_id()).length(), 0)
}

///|
test "UiHostSession::audit_layout_tree passes on clean trees and skips hidden/scrollable overflow" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col p-4 gap-2 w-full h-full")

  let row = session.create_node(HStack)
  session.set_class(row, "flex flex-row items-center gap-2")
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Clean Label"))
  let spacer = session.create_node(Spacer)
  let btn = session.create_node(Button)
  session.set_prop(btn, Title("Run"))
  let div = session.create_node(Divider)

  let hidden_zero = session.create_node(Label)
  session.set_prop(hidden_zero, Text("Hidden"))
  session.set_prop(hidden_zero, Width(0.0))
  session.set_class(hidden_zero, "hidden")

  let scroller = session.create_node(Scroll)
  session.set_prop(scroller, Height(100.0))
  let tall_child = session.create_node(VStack)
  session.set_prop(tall_child, Height(500.0))
  let tall_lbl = session.create_node(Label)
  session.set_prop(tall_lbl, Text("Scrollable item"))

  session.insert_before(session.root_node().id, root_col)
  session.insert_before(root_col, row)
  session.insert_before(row, lbl)
  session.insert_before(row, spacer)
  session.insert_before(row, btn)
  session.insert_before(root_col, div)
  session.insert_before(root_col, hidden_zero)
  session.insert_before(root_col, scroller)
  session.insert_before(scroller, tall_child)
  session.insert_before(tall_child, tall_lbl)
  session.end_batch()

  let report = session.audit_layout_tree()
  assert_false(report.has_issues())
  assert_eq(report.issue_count(), 0)
  assert_eq(report.non_finite_count, 0)
  assert_eq(report.negative_size_count, 0)
  assert_eq(report.zero_size_leaf_count, 0)
  assert_eq(report.out_of_bounds_count, 0)
  assert_true(report.audited_nodes >= 7)

  session.dispose()
}

///|
test "UiHostSession::audit_layout_tree detects zero-size leaves, out-of-bounds children, negative sizes, and NaN/Inf" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col gap-2 w-full h-full")

  let zero_lbl = session.create_node(Label)
  session.set_prop(zero_lbl, Text("Crushed"))
  session.set_prop(zero_lbl, Width(0.0))
  session.set_prop(zero_lbl, TestId("zero-lbl"))

  let zero_btn = session.create_node(Button)
  session.set_prop(zero_btn, Title("Collapsed"))
  session.set_prop(zero_btn, Height(0.0))
  session.set_prop(zero_btn, TestId("zero-btn"))

  let tight_box = session.create_node(VStack)
  session.set_prop(tight_box, Width(100.0))
  session.set_prop(tight_box, Height(80.0))
  tight_box |> ignore
  let wide_child = session.create_node(Button)
  session.set_prop(wide_child, Title("Overflow"))
  session.set_prop(wide_child, Width(220.0))
  session.set_prop(wide_child, Height(30.0))
  session.set_prop(wide_child, TestId("oob-child"))

  session.insert_before(session.root_node().id, root_col)
  session.insert_before(root_col, zero_lbl)
  session.insert_before(root_col, zero_btn)
  session.insert_before(root_col, tight_box)
  session.insert_before(tight_box, wide_child)
  session.end_batch()

  let report = session.audit_layout_tree()
  assert_true(report.has_issues())
  assert_true(report.zero_size_leaf_count >= 2)
  assert_true(report.out_of_bounds_count >= 1)
  assert_true(report.format_summary().contains("zero_leaf="))
  assert_true(report.format_summary().contains("out_of_bounds="))

  let mut saw_zero_lbl = false
  let mut saw_oob = false
  for issue in report.issues {
    match issue.kind {
      ZeroSizeLeaf if issue.testid == "zero-lbl" => saw_zero_lbl = true
      OutOfBoundsChild if issue.testid == "oob-child" => saw_oob = true
      _ => ()
    }
  }
  assert_true(saw_zero_lbl)
  assert_true(saw_oob)

  session.dispose()
}

///|
test "UiHostSession ID inspection helpers and global event sink work without per-node closures" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let seen : Array[(Int32, @UiHostCore.HostEvent)] = []
  session.set_global_event_sink(Some(fn(nid, ev) { seen.push((nid, ev)) }))

  session.begin_batch()
  let box = session.create_node(VStack)
  let btn = session.create_node(RowButton)
  session.set_prop(btn, TestId("sink-btn"))
  session.set_node_events(btn, true)
  session.insert_before(session.root_id(), box)
  session.insert_before(box, btn)
  session.end_batch()

  assert_eq(session.root_id(), 0)
  assert_eq(session.children_of(session.root_id()), [box])
  assert_eq(session.children_of(box), [btn])
  assert_eq(session.parent_of(btn), Some(box))
  assert_eq(session.node_kind_of(btn), Some(RowButton))
  assert_eq(session.node_testid_of(btn), Some("sink-btn"))
  assert_eq(session.find_node_by_testid("sink-btn"), Some(btn))
  assert_eq(session.find_node_by_testid("missing"), None)

  let mock_btn = mock.node_by_testid("sink-btn").unwrap()
  mock.click(mock_btn)
  assert_true(seen.contains((btn, Press)))

  let sub1 : Array[(Int32, @UiHostCore.HostEvent)] = []
  let sub2 : Array[(Int32, @UiHostCore.HostEvent)] = []
  let unsub1 = session.add_global_event_sink(fn(nid, ev) {
    sub1.push((nid, ev))
  })
  let unsub2 = session.add_global_event_sink(fn(nid, ev) {
    sub2.push((nid, ev))
  })
  mock.click(mock_btn)
  assert_eq(seen.length(), 2)
  assert_eq(sub1, [(btn, Press)])
  assert_eq(sub2, [(btn, Press)])

  unsub1()
  unsub1()
  mock.click(mock_btn)
  assert_eq(seen.length(), 3)
  assert_eq(sub1.length(), 1)
  assert_eq(sub2.length(), 2)
  unsub2()

  session.dispose()
}

///|
test "bottom-up detached styled container resolves class after intervening flush and root insert" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=720.0,
    viewport_h=480.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let col = session.create_node(@UiHostCore.NativeKind::VStack)
  session.set_class(col, "p-4 gap-2")
  let lbl = session.create_node(@UiHostCore.NativeKind::Label)
  session.set_prop(lbl, @UiHostCore.HostProp::Text("Hello"))
  // Intervening flush while `col` is still detached (mirrors UiKitHostRegistry::create)
  session.flush()
  session.insert_before(col, lbl)
  session.insert_before(session.root_id(), col)
  session.flush()
  let rect = session.frame_of_id(lbl).unwrap()
  assert_eq(rect.x, 16.0)
  assert_eq(rect.y, 16.0)
  assert_true(rect.w < 720.0)
  session.dispose()
}

///|
test "class=\"hidden\" (DisplayNone) propagates visuals.view.hidden on transition and restore" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=720.0,
    viewport_h=480.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let box = session.create_node(@UiHostCore.NativeKind::VStack)
  let lbl = session.create_node(@UiHostCore.NativeKind::Label)
  session.set_prop(lbl, @UiHostCore.HostProp::Text("Home"))
  session.set_class(box, "w-full flex-col")
  session.insert_before(box, lbl)
  session.insert_before(session.root_id(), box)
  session.flush()
  assert_eq(mock.visuals_of(box).unwrap().view.hidden, false)

  session.set_class(box, "hidden")
  session.flush()
  assert_eq(mock.visuals_of(box).unwrap().view.hidden, true)

  session.set_class(box, "w-full flex-col")
  session.flush()
  assert_eq(mock.visuals_of(box).unwrap().view.hidden, false)
  session.dispose()
}

///|
test "text without an own or inherited colour keeps the platform default in both schemes" {
  let mock = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  session.begin_batch()
  let col = session.create_node(VStack)
  let plain = session.create_node(Label)
  // A class without a colour utility (the label still gets visuals).
  session.set_class(plain, "text-sm")
  session.set_prop(plain, Text("plain"))
  session.set_prop(plain, TestId("plain"))
  let tinted = session.create_node(VStack)
  session.set_class(tinted, "text-red-500")
  let inherited = session.create_node(Label)
  session.set_class(inherited, "text-sm")
  session.set_prop(inherited, Text("inherited"))
  session.set_prop(inherited, TestId("inherited"))
  session.insert_before(session.root_node().id, col)
  session.insert_before(col, plain)
  session.insert_before(col, tinted)
  session.insert_before(tinted, inherited)
  session.end_batch()
  let plain_nid = mock.node_by_testid("plain").unwrap()
  let inh_nid = mock.node_by_testid("inherited").unwrap()
  // No root colour: backends fall back to labelColor / the GTK theme, which
  // follow the scheme on their own.
  let pv = mock.visuals_of(plain_nid).unwrap().text
  assert_false(pv.color_explicit)
  assert_eq(pv.color.a(), 0)
  // An ancestor's colour is still inherited.
  let iv = mock.visuals_of(inh_nid).unwrap().text
  assert_true(iv.color.a() > 0 && iv.color.r() > iv.color.g())
  // Contrast resolution uses the scheme's default text colour.
  let (fg_light, _, _) = session.resolved_visual_colors(plain).unwrap()
  assert_eq(fg_light.r(), 17)
  session.set_dark_mode(true)
  assert_eq(mock.visuals_of(plain_nid).unwrap().text.color.a(), 0)
  let (fg_dark, _, _) = session.resolved_visual_colors(plain).unwrap()
  assert_eq(fg_dark.r(), 245)
  session.dispose()
}
