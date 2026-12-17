///|
test "UiKitHostRegistry mounts Button and Switch onto UiHostSession and emits events" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  assert_true(@UiKitHost.UiKitHostRegistry::supported_tags().contains("Button"))
  assert_true(
    reg.create("NonExistent") is Err(@UiKitHost.KitHostError::UnknownTag(_)),
  )

  let btn_id = reg.create("Button").unwrap()
  assert_true(reg.is_component(btn_id))
  ignore(reg.set_prop(btn_id, "label", Str("Save")))
  ignore(reg.set_prop(btn_id, "testid", Str("kh-btn")))
  session.insert_before(session.root_id(), btn_id)

  let sw_id = reg.create("Switch").unwrap()
  ignore(reg.set_prop(sw_id, "label", Str("Auto Save")))
  ignore(reg.set_prop(sw_id, "checked", Bool(false)))
  ignore(reg.set_prop(sw_id, "testid", Str("kh-sw")))
  session.insert_before(session.root_id(), sw_id)
  session.flush()

  let btn_nid = mock.node_by_testid("kh-btn").unwrap()
  mock.click(btn_nid)
  let ev1 = reg.drain_events()
  assert_eq(ev1, [{ node: btn_id, name: "press", args: [], }])

  let sw_nid = mock.node_by_testid("kh-sw").unwrap()
  mock.click(sw_nid)
  let ev2 = reg.drain_events()
  assert_eq(ev2, [{ node: sw_id, name: "change", args: [Bool(true)], }])

  reg.dispose()
  session.dispose()
}

///|
test "UiKitHostRegistry handles commands, component_specs, and slot child persistence" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=640.0,
    viewport_h=480.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  let sel_id = reg.create("Select").unwrap()
  ignore(
    reg.set_prop(sel_id, "options", Str("[[\"a\",\"Alpha\"],[\"b\",\"Beta\"]]")),
  )
  ignore(reg.set_prop(sel_id, "value", Str("a")))
  session.insert_before(session.root_id(), sel_id)
  ignore(reg.command(sel_id, "open", ""))
  assert_eq(reg.command(sel_id, "select", "b"), Ok("b"))
  let specs_json = reg.command(sel_id, "component_specs", "").unwrap()
  assert_true(specs_json.contains("\"Button\""))

  let card_id = reg.create("Card").unwrap()
  ignore(reg.set_prop(card_id, "title", Str("Profile")))
  session.insert_before(session.root_id(), card_id)

  let guest_lbl = session.create_node(Label)
  session.set_prop(guest_lbl, Text("Nested Child"))
  session.set_prop(guest_lbl, TestId("kh-slot-child"))
  ignore(reg.insert_child(card_id, guest_lbl, Some("body"), None))

  // Subsequent prop updates re-render Card without detaching guest slot child.
  ignore(reg.set_prop(card_id, "title", Str("Updated Profile")))
  session.flush()
  assert_eq(session.node_testid_of(guest_lbl), Some("kh-slot-child"))
  let slot_parent = session.parent_of(guest_lbl).unwrap()
  assert_eq(session.parent_of(slot_parent), Some(card_id))

  ignore(reg.remove_child(card_id, guest_lbl))
  assert_eq(session.parent_of(guest_lbl), None)
  reg.destroy(card_id)
  assert_false(reg.is_component(card_id))

  reg.dispose()
  session.dispose()
}

///|
test "UiKitHostRegistry matches all 69 UiKitSpec catalog tags and Textarea alias" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=640.0,
    viewport_h=480.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  let specs = @UiKitSpec.all_component_specs()
  let supported = @UiKitHost.UiKitHostRegistry::supported_tags()
  assert_eq(specs.length(), 69)
  assert_eq(supported.length(), specs.length())
  for spec in specs {
    assert_true(supported.contains(spec.host_tag()))
    assert_true(reg.create(spec.host_tag()) is Ok(_))
  }
  // All 30 canonical actions match supported_actions().
  let host_actions = @UiKitHost.UiKitHostRegistry::supported_actions()
  for act in @UiKitSpec.all_canonical_actions() {
    assert_true(host_actions.contains(act))
  }
  // Legacy alias and Field smoke check
  assert_true(reg.create("Textarea") is Ok(_))
  assert_true(reg.create("Field") is Ok(_))
  session.flush()

  reg.dispose()
  session.dispose()
}

///|
test "UiKitHostRegistry bottom-up mount preserves parent class layout" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=720.0,
    viewport_h=480.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  let col = session.create_node(VStack)
  session.set_class(col, "p-4 gap-2")
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Hello"))
  let card = reg.create("Card").unwrap()
  ignore(reg.set_prop(card, "title", Str("Card Title")))

  session.insert_before(col, lbl)
  session.insert_before(col, card)
  session.insert_before(session.root_id(), col)
  session.flush()

  let lbl_rect = session.frame_of_id(lbl).unwrap()
  let card_rect = session.frame_of_id(card).unwrap()
  assert_eq(lbl_rect.x, 16.0)
  assert_eq(lbl_rect.y, 16.0)
  assert_true(lbl_rect.w < 720.0)
  assert_eq(card_rect.x, 16.0)
  assert_true(card_rect.y >= lbl_rect.y + lbl_rect.h + 7.5)

  reg.dispose()
  session.dispose()
}

///|
test "UiKitHostRegistry NavStack and NavScreen manage screen stack, header chrome, and back events" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=720.0,
    viewport_h=480.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  let stack = reg.create("NavStack").unwrap()
  ignore(reg.set_prop(stack, "testid", Str("ns")))
  session.insert_before(session.root_id(), stack)

  let s1 = reg.create("NavScreen").unwrap()
  ignore(reg.set_prop(s1, "screen_key", Str("home")))
  ignore(reg.set_prop(s1, "title", Str("Library")))
  let l1 = session.create_node(Label)
  session.set_prop(l1, Text("Home Body"))
  ignore(reg.insert_child(s1, l1, None, None))
  ignore(reg.insert_child(stack, s1, None, None))

  let s2 = reg.create("NavScreen").unwrap()
  ignore(reg.set_prop(s2, "screen_key", Str("detail")))
  ignore(reg.set_prop(s2, "title", Str("Inspector")))
  let l2 = session.create_node(Label)
  session.set_prop(l2, Text("Detail Body"))
  ignore(reg.insert_child(s2, l2, None, None))
  ignore(reg.insert_child(stack, s2, None, None))
  session.flush()

  let report1 = session.audit_layout_tree()
  assert_eq(report1.issue_count(), 0)
  assert_eq(mock.visuals_of(s1).unwrap().view.hidden, true)
  assert_eq(mock.visuals_of(s2).unwrap().view.hidden, false)
  let r2 = session.frame_of_id(l2).unwrap()
  assert_true(r2.w > 100.0 && r2.h > 0.0)

  let back_btn = mock.node_by_testid("ns-back").unwrap()
  mock.click(back_btn)
  assert_eq(reg.drain_events(), [{ node: stack, name: "back", args: [], }])

  assert_eq(reg.command(stack, "pop", ""), Ok(""))
  assert_eq(reg.command(stack, "pop_to_root", ""), Ok(""))
  let evs = reg.drain_events()
  assert_eq(evs, [
    { node: stack, name: "back", args: [], },
    { node: stack, name: "pop_to_root", args: [], },
  ])

  ignore(reg.remove_child(stack, s2))
  session.flush()
  assert_true(mock.node_by_testid("ns-back") is None)
  assert_eq(mock.visuals_of(s1).unwrap().view.hidden, false)
  let report2 = session.audit_layout_tree()
  assert_eq(report2.issue_count(), 0)

  reg.dispose()
  session.dispose()
}

///|
test "UiKitHostRegistry NavTabs switches panels on click/select and supports bottom bar placement" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=640.0,
    viewport_h=400.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  let tabs = reg.create("NavTabs").unwrap()
  ignore(reg.set_prop(tabs, "testid", Str("nt")))
  ignore(
    reg.set_prop(
      tabs,
      "items",
      Str(
        "[{\"value\":\"home\",\"label\":\"Home\"},{\"value\":\"settings\",\"label\":\"Settings\"}]",
      ),
    ),
  )
  ignore(reg.set_prop(tabs, "active", Str("home")))
  ignore(reg.set_prop(tabs, "placement", Str("bottom")))
  session.insert_before(session.root_id(), tabs)

  let p_home = reg.create("NavScreen").unwrap()
  ignore(reg.set_prop(p_home, "screen_key", Str("home")))
  let p_set = reg.create("NavScreen").unwrap()
  ignore(reg.set_prop(p_set, "screen_key", Str("settings")))
  let l_set = session.create_node(Label)
  session.set_prop(l_set, Text("Settings Content"))
  ignore(reg.insert_child(p_set, l_set, None, None))
  ignore(reg.insert_child(tabs, p_home, None, None))
  ignore(reg.insert_child(tabs, p_set, None, None))
  session.flush()

  let bar_id = mock.node_by_testid("nt-bar").unwrap()
  let bar_host_id = session.parent_of(bar_id).unwrap()
  let bar_y = session.frame_of_id(bar_host_id).unwrap().y
  assert_true(bar_y > 200.0)

  let tab_set_btn = mock.node_by_testid("tabs-settings").unwrap()
  mock.click(tab_set_btn)
  session.flush()
  assert_eq(reg.drain_events(), [
    { node: tabs, name: "change", args: [Str("settings")], },
  ])
  let l_set_r = session.frame_of_id(l_set).unwrap()
  assert_true(l_set_r.h > 0.0)

  assert_eq(reg.command(tabs, "select", "home"), Ok("home"))
  session.flush()
  assert_eq(session.audit_layout_tree().issue_count(), 0)

  reg.dispose()
  session.dispose()
}

///|
test "UiKitHostRegistry NavSplit manages sidebar, main, trailing widths and toggle commands" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=960.0,
    viewport_h=540.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  let split = reg.create("NavSplit").unwrap()
  ignore(reg.set_prop(split, "testid", Str("nsplit")))
  ignore(reg.set_prop(split, "sidebar_width", Num(240.0)))
  ignore(reg.set_prop(split, "trailing_width", Num(280.0)))
  session.insert_before(session.root_id(), split)

  let sb = session.create_node(Label)
  session.set_prop(sb, Text("Sidebar"))
  let main_lbl = session.create_node(Label)
  session.set_prop(main_lbl, Text("Main Content"))
  let tr_lbl = session.create_node(Label)
  session.set_prop(tr_lbl, Text("Inspector"))
  ignore(reg.insert_child(split, tr_lbl, Some("trailing"), None))
  ignore(reg.insert_child(split, main_lbl, None, None))
  ignore(reg.insert_child(split, sb, Some("sidebar"), None))
  session.flush()

  let sb_rect = session.frame_of_id(session.parent_of(sb).unwrap()).unwrap()
  let main_rect = session
    .frame_of_id(session.parent_of(main_lbl).unwrap())
    .unwrap()
  assert_eq(sb_rect.w, 240.0)
  assert_eq(main_rect.w, 720.0)
  assert_eq(session.audit_layout_tree().issue_count(), 0)

  assert_eq(reg.command(split, "toggle_trailing", ""), Ok("true"))
  session.flush()
  assert_eq(reg.drain_events(), [
    { node: split, name: "trailing_open_change", args: [Bool(true)], },
  ])
  let tr_rect = session.frame_of_id(session.parent_of(tr_lbl).unwrap()).unwrap()
  let main_rect2 = session
    .frame_of_id(session.parent_of(main_lbl).unwrap())
    .unwrap()
  assert_eq(tr_rect.w, 280.0)
  assert_eq(main_rect2.w, 440.0)
  assert_eq(session.audit_layout_tree().issue_count(), 0)

  reg.dispose()
  session.dispose()
}

///|
test "B-P0-08-HOST: UiKitHostRegistry achieves 100% UiKitSpec tag & action parity (69 tags, 91/91 actions)" {
  let parity_issues = @UiKitCodegen.check_host_parity(
    supported_tags=@UiKitHost.UiKitHostRegistry::supported_tags(),
    supported_actions=@UiKitHost.UiKitHostRegistry::supported_actions(),
  )
  assert_eq(parity_issues, [])

  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=720.0,
    viewport_h=480.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  let entries = @UiKitCodegen.host_parity_entries()
  assert_eq(entries.length(), 69)
  let mut total_actions = 0
  let mut supported_actions = 0
  for entry in entries {
    let cid = reg.create(entry.host_tag).unwrap()
    session.insert_before(session.root_id(), cid)
    for act in entry.actions {
      total_actions += 1
      let sample_arg = match act.arg {
        Bool => "true"
        Int | Float => "42"
        Text =>
          if act.name == "select_day" {
            "2026-12-15"
          } else if entry.host_tag == "TimeField" && act.name == "set_value" {
            "09:30"
          } else {
            "item-1"
          }
        Void | Json | Structured(_) => ""
      }
      match reg.command(cid, act.name, sample_arg) {
        Ok(_) => supported_actions += 1
        Err(_) => fail("action \{act.name} on \{entry.host_tag} failed")
      }
    }
  }
  session.flush()
  assert_eq(total_actions, 91)
  assert_eq(supported_actions, 91)

  reg.dispose()
  session.dispose()
}

///|
test "B-P0-08-HOST: all 6 newly wired canonical actions and #55 handoff semantics" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=720.0,
    viewport_h=480.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  // 1. Button press (respects disabled)
  let btn_id = reg.create("Button").unwrap()
  ignore(reg.set_prop(btn_id, "label", Str("Go")))
  session.insert_before(session.root_id(), btn_id)
  assert_eq(reg.command(btn_id, "press", ""), Ok(""))
  assert_eq(reg.drain_events(), [{ node: btn_id, name: "press", args: [], }])
  ignore(reg.set_prop(btn_id, "disabled", Bool(true)))
  assert_eq(reg.command(btn_id, "press", ""), Ok(""))
  assert_eq(reg.drain_events(), [])

  // 2. Switch & Checkbox set_checked (+ legacy setChecked alias & BadArgs validation)
  let sw_id = reg.create("Switch").unwrap()
  let cb_id = reg.create("Checkbox").unwrap()
  session.insert_before(session.root_id(), sw_id)
  session.insert_before(session.root_id(), cb_id)
  assert_eq(reg.command(sw_id, "set_checked", "true"), Ok("true"))
  assert_eq(reg.command(cb_id, "setChecked", "true"), Ok("true"))
  assert_eq(reg.command(cb_id, "set_checked", "false"), Ok("false"))
  assert_true(
    reg.command(sw_id, "set_checked", "not-a-bool")
    is Err(@UiKitHost.KitHostError::BadArgs(_)),
  )
  assert_eq(reg.drain_events(), [
    { node: sw_id, name: "change", args: [Bool(true)], },
    { node: cb_id, name: "change", args: [Bool(true)], },
    { node: cb_id, name: "change", args: [Bool(false)], },
  ])

  // 3. Input & TextArea set_value + clear
  let inp_id = reg.create("Input").unwrap()
  let ta_id = reg.create("TextArea").unwrap()
  session.insert_before(session.root_id(), inp_id)
  session.insert_before(session.root_id(), ta_id)
  assert_eq(reg.command(inp_id, "setValue", "hello"), Ok("hello"))
  assert_eq(reg.command(inp_id, "clear", ""), Ok(""))
  assert_eq(reg.command(ta_id, "set_value", "multi\nline"), Ok("multi\nline"))
  assert_eq(reg.command(ta_id, "clear", ""), Ok(""))
  assert_eq(reg.drain_events(), [
    { node: inp_id, name: "input", args: [Str("hello")], },
    { node: inp_id, name: "input", args: [Str("")], },
    { node: ta_id, name: "input", args: [Str("multi\nline")], },
    { node: ta_id, name: "input", args: [Str("")], },
  ])

  // 4. Slider increment / decrement clamped to [min, max] by step
  let sl_id = reg.create("Slider").unwrap()
  ignore(reg.set_prop(sl_id, "min", Num(10.0)))
  ignore(reg.set_prop(sl_id, "max", Num(20.0)))
  ignore(reg.set_prop(sl_id, "step", Num(4.0)))
  ignore(reg.set_prop(sl_id, "value", Num(18.0)))
  session.insert_before(session.root_id(), sl_id)
  assert_eq(reg.command(sl_id, "increment", ""), Ok("20"))
  assert_eq(reg.command(sl_id, "decrement", ""), Ok("16"))
  assert_eq(reg.command(sl_id, "set_value", "5"), Ok("10"))
  assert_eq(reg.command(sl_id, "decrement", ""), Ok("10"))
  assert_eq(reg.drain_events(), [
    { node: sl_id, name: "change", args: [Num(20.0)], },
    { node: sl_id, name: "change", args: [Num(16.0)], },
    { node: sl_id, name: "change", args: [Num(10.0)], },
    { node: sl_id, name: "change", args: [Num(10.0)], },
  ])

  // 5. Toast, Dialog, Sheet dismiss
  let toast_id = reg.create("Toast").unwrap()
  let dlg_id = reg.create("Dialog").unwrap()
  let sheet_id = reg.create("Sheet").unwrap()
  ignore(reg.set_prop(dlg_id, "open", Bool(true)))
  ignore(reg.set_prop(sheet_id, "open", Bool(true)))
  session.insert_before(session.root_id(), toast_id)
  session.insert_before(session.root_id(), dlg_id)
  session.insert_before(session.root_id(), sheet_id)
  assert_eq(reg.command(toast_id, "dismiss", ""), Ok(""))
  assert_eq(reg.command(dlg_id, "dismiss", ""), Ok(""))
  assert_eq(reg.command(sheet_id, "dismiss", ""), Ok(""))
  assert_eq(reg.drain_events(), [
    { node: toast_id, name: "dismiss", args: [], },
    { node: dlg_id, name: "dismiss", args: [], },
    { node: sheet_id, name: "dismiss", args: [], },
  ])

  // 6. #55 handoff: ToggleGroup / Accordion / TreeView item-id toggle
  let tg_id = reg.create("ToggleGroup").unwrap()
  ignore(
    reg.set_prop(
      tg_id,
      "options",
      Str("[[\"bold\",\"Bold\"],[\"italic\",\"Italic\"]]"),
    ),
  )
  let acc_id = reg.create("Accordion").unwrap()
  ignore(
    reg.set_prop(
      acc_id,
      "items",
      Str("[[\"s1\",\"Section 1\"],[\"s2\",\"Section 2\"]]"),
    ),
  )
  let tv_id = reg.create("TreeView").unwrap()
  ignore(
    reg.set_prop(
      tv_id,
      "rows",
      Str(
        "[{\"id\":\"dir-1\",\"label\":\"src\",\"depth\":0,\"has_children\":true,\"expanded\":false}]",
      ),
    ),
  )
  session.insert_before(session.root_id(), tg_id)
  session.insert_before(session.root_id(), acc_id)
  session.insert_before(session.root_id(), tv_id)
  assert_eq(reg.command(tg_id, "toggle", "bold"), Ok("true"))
  assert_eq(reg.command(tg_id, "toggle", "bold"), Ok("false"))
  assert_eq(reg.command(acc_id, "toggle", "s1"), Ok("true"))
  assert_eq(reg.command(acc_id, "toggle", "s1"), Ok("false"))
  assert_eq(reg.command(tv_id, "toggle", "dir-1"), Ok("true"))
  assert_eq(reg.command(tv_id, "toggle", "dir-1"), Ok("false"))
  assert_eq(reg.drain_events(), [
    { node: tg_id, name: "toggle", args: [Str("bold")], },
    { node: tg_id, name: "toggle", args: [Str("bold")], },
    { node: acc_id, name: "toggle", args: [Str("s1")], },
    { node: acc_id, name: "toggle", args: [Str("s1")], },
    { node: tv_id, name: "toggle", args: [Str("dir-1")], },
    { node: tv_id, name: "toggle", args: [Str("dir-1")], },
  ])

  // 7. #55 handoff: Combobox & CommandPalette set_value updates query so render reflects it
  let combo_id = reg.create("Combobox").unwrap()
  ignore(reg.set_prop(combo_id, "testid", Str("combo-q")))
  ignore(reg.set_prop(combo_id, "open", Bool(true)))
  ignore(
    reg.set_prop(
      combo_id,
      "options",
      Str("[[\"a\",\"Alpha\"],[\"b\",\"Beta\"]]"),
    ),
  )
  let cmd_id = reg.create("CommandPalette").unwrap()
  ignore(reg.set_prop(cmd_id, "open", Bool(true)))
  ignore(
    reg.set_prop(
      cmd_id,
      "commands",
      Str("[{\"id\":\"open\",\"label\":\"Open File\"}]"),
    ),
  )
  session.insert_before(session.root_id(), combo_id)
  session.insert_before(session.root_id(), cmd_id)
  assert_eq(reg.command(combo_id, "set_value", "Bet"), Ok("Bet"))
  assert_eq(reg.command(cmd_id, "set_value", "Open"), Ok("Open"))
  session.flush()
  let combo_input = mock.node_by_testid("combo-q").unwrap()
  assert_eq(mock.text_of(combo_input), "Bet")
  assert_eq(reg.drain_events(), [
    { node: combo_id, name: "query", args: [Str("Bet")], },
    { node: cmd_id, name: "query", args: [Str("Open")], },
  ])

  reg.dispose()
  session.dispose()
}

///|
test "UiKitHostRegistry matches 100% parity across all 69 UiKitSpec catalog tags" {
  let issues = @UiKitCodegen.check_host_parity(
    supported_tags=@UiKitHost.UiKitHostRegistry::supported_tags(),
    supported_actions=@UiKitHost.UiKitHostRegistry::supported_actions(),
  )
  assert_eq(issues, [])
  assert_eq(@UiKitHost.UiKitHostRegistry::supported_tags().length(), 69)
}

///|
test "UiKitHostRegistry supports pluggable register_component custom tags, commands, slots, and events" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  assert_false(reg.has_tag("acme:CustomCounter"))
  // Bare non-built-in names and the retired kit: prefix are rejected (§3.5).
  let noop = @UiKitHost.KitComponentHandler::make(
    render=fn(_) { @Ui.ViewBuilder::make("ui:vstack").to_node() },
    command=fn(_, name, _) {
      Err(@UiKitHost.KitHostError::UnsupportedAction(name))
    },
  )
  assert_true(reg.register_component("CustomCounter", noop) is Err(_))
  assert_true(reg.register_component("kit:CustomCounter", noop) is Err(_))
  assert_false(reg.has_tag("CustomCounter"))
  assert_true(reg.create("kit:Button") is Err(_))
  reg
  .register_component(
    "acme:CustomCounter",
    @UiKitHost.KitComponentHandler::make(
      render=fn(ctx) {
        let count = ctx.prop_num("count", default=0.0).to_int()
        @Ui.ViewBuilder::make("ui:row_button")
        .prop_str("testid", "custom-counter-btn")
        .prop_str("label", "Count:\{count}")
        .on_click(1)
        .text_child("Count:\{count}")
      },
      command=fn(ctx, name, _arg) {
        if name == "bump" {
          let next = ctx.prop_num("count", default=0.0) + 1.0
          ctx.set_prop_state("count", Num(next))
          ctx.emit("changed", [Num(next)])
          Ok(next.to_string())
        } else {
          Err(@UiKitHost.KitHostError::UnsupportedAction(name))
        }
      },
    ),
  )
  .unwrap()
  assert_true(reg.has_tag("acme:CustomCounter"))

  let id = reg.create("acme:CustomCounter").unwrap()
  ignore(reg.set_prop(id, "count", Num(3.0)))
  session.insert_before(session.root_id(), id)

  let slot_child = session.create_node(Label)
  session.set_prop(slot_child, Text("Footer"))
  session.set_prop(slot_child, TestId("custom-slot-lbl"))
  ignore(reg.insert_child(id, slot_child, None, None))
  session.flush()

  assert_eq(
    mock.text_of(mock.node_by_testid("custom-counter-btn").unwrap()),
    "Count:3",
  )
  assert_eq(session.node_testid_of(slot_child), Some("custom-slot-lbl"))
  assert_eq(reg.command(id, "bump", ""), Ok("4"))
  session.flush()
  assert_eq(
    mock.text_of(mock.node_by_testid("custom-counter-btn").unwrap()),
    "Count:4",
  )
  assert_eq(reg.drain_events(), [
    { node: id, name: "changed", args: [Num(4.0)], },
  ])

  reg.destroy(id)
  assert_false(reg.is_component(id))
  reg.dispose()
  session.dispose()
}

///|
test "UiKitHostRegistry Layer 3 widgets emit zero-copy HDB1 bytes to ui:custom:canvas" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  @HostTesting.register_canvas_view(mock, session)
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  let icon_id = reg.create("Icon").unwrap()
  ignore(reg.set_prop(icon_id, "name", Str("search")))
  ignore(reg.set_prop(icon_id, "size", Num(24.0)))
  session.insert_before(session.root_id(), icon_id)

  let icon2_id = reg.create("Icon").unwrap()
  ignore(reg.set_prop(icon2_id, "name", Str("check")))
  ignore(reg.set_prop(icon2_id, "size", Num(20.0)))
  session.insert_before(session.root_id(), icon2_id)
  session.flush()

  let info = match session.run_op("canvas:info") {
    Ok(Str(s)) => s
    other => {
      ignore(other)
      fail("expected canvas:info Str result")
    }
  }
  assert_true(info.contains("\"nodes\":2"))

  fn collect_canvas_ids(
    s : @UiHost.UiHostSession[Int32],
    node : Int32,
    acc : Array[Int32],
  ) -> Unit {
    match s.node_kind_of(node) {
      Some(k) if k.tag() == "ui:custom:canvas" => acc.push(node)
      _ => ()
    }
    for child in s.children_of(node) {
      collect_canvas_ids(s, child, acc)
    }
  }

  let canvas_ids : Array[Int32] = []
  collect_canvas_ids(session, session.root_id(), canvas_ids)
  assert_eq(canvas_ids.length(), 2)
  for cid in canvas_ids {
    let stats = match session.run_op("stats", target_id=cid) {
      Ok(Str(s)) => s
      other => {
        ignore(other)
        fail("expected per-node canvas stats Str result")
      }
    }
    assert_false(stats.contains("\"ops\":0"))
  }

  reg.dispose()
  session.dispose()
}

///|
fn pilot_tree(mock : @HostTesting.MockNativeHost, id : Int32) -> String {
  let kind = match mock.kind_of(id) {
    Some(k) => k.tag()
    None => "?"
  }
  let kids = mock.children_of(id)
  if kids.is_empty() {
    kind + "\"" + mock.text_of(id) + "\""
  } else {
    kind + "(" + kids.map(fn(c) { pilot_tree(mock, c) }).join(",") + ")"
  }
}

///|
priv struct PilotNativeModel {
  env_ref : @UiKitAuthoring.KitEnvRef
  checked : @Reactive.Signal[Bool]
  open : @Reactive.Signal[Bool]
}

///|
fn pilot_native_app(
  m : PilotNativeModel,
) -> @Ui.UiComp[Unit, PilotNativeModel, Unit, @Ui.NoEnv] {
  @Ui.UiComp::make(
    "PilotParityNative",
    init=fn(ctx) { ctx.set(m) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    shares=[
      @UiKitAuthoring.kit_env_share(fn(m : PilotNativeModel) { Some(m.env_ref) }),
    ],
    view=fn(h, model) {
      h
      .el("ui:vstack")
      .children([
        @UiKitAuthoring.button(h, "Save", variant="secondary", testid="p-btn"),
        @UiKitAuthoring.switch(h, checked=model.checked, testid="p-sw"),
        @UiKitAuthoring.dialog(
          h,
          h.el("ui:vstack").to_node(),
          open=model.open,
          testid="p-dlg",
        ),
      ])
    },
  )
}

///|
test "P2 parity: bare-name guest path and MoonBit-native path render the pilots identically" {
  let design = @UiKitSkinCore.default_skin()
  // Guest path: bare wire names through UiKitHostRegistry.
  let mock_g = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock_g.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)
  let btn = reg.create("Button").unwrap()
  ignore(reg.set_prop(btn, "label", Str("Save")))
  ignore(reg.set_prop(btn, "variant", Str("secondary")))
  ignore(reg.set_prop(btn, "testid", Str("p-btn")))
  let sw = reg.create("Switch").unwrap()
  ignore(reg.set_prop(sw, "checked", Bool(true)))
  ignore(reg.set_prop(sw, "testid", Str("p-sw")))
  let dlg = reg.create("Dialog").unwrap()
  ignore(reg.set_prop(dlg, "testid", Str("p-dlg")))
  ignore(reg.command(dlg, "open", ""))
  for n in [btn, sw, dlg] {
    session.insert_before(session.root_id(), n)
  }
  session.flush()
  // Native path: the same components called as MoonBit functions.
  let mock_n = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let env = @UiKitAuthoring.builtin_env(design)
  let model : PilotNativeModel = {
    env_ref: @UiKitAuthoring.KitEnvRef::new(env),
    checked: @Reactive.Signal::new(true),
    open: @Reactive.Signal::new(true),
  }
  let root = @UiNativeReconciler.mount_root_host(
    mock_n.host_ops(),
    pilot_native_app(model),
    (),
  )
  root.flush()
  for tid in ["p-btn", "p-sw", "p-dlg"] {
    let g = mock_g.node_by_testid(tid).unwrap()
    let n = mock_n.node_by_testid(tid).unwrap()
    let tree = pilot_tree(mock_g, g)
    assert_true(tree.contains("("))
    assert_eq(tree, pilot_tree(mock_n, n))
  }
  // Agent snapshots agree above the element layer.
  let snaps_g = reg.kit_env().unwrap().agents.snapshot()
  let snaps_n = env.agents.snapshot()
  assert_eq(snaps_g.length(), 3)
  for i in 0..<3 {
    assert_eq(snaps_g[i].component, snaps_n[i].component)
    assert_eq(snaps_g[i].role, snaps_n[i].role)
    assert_eq(snaps_g[i].state, snaps_n[i].state)
    assert_eq(snaps_g[i].actions, snaps_n[i].actions)
  }
  // Guest events: press and change arrive on the bare-name instance.
  mock_g.click(mock_g.node_by_testid("p-btn").unwrap())
  mock_g.click(mock_g.node_by_testid("p-sw").unwrap())
  let evs = reg.drain_events().map(fn(e) { e.name })
  assert_true(evs.contains("press"))
  assert_true(evs.contains("change"))
  root.dispose()
  reg.dispose()
  session.dispose()
}

///|
test "P4a/P4c: supported tags are the catalog registry names; guest agent actions share the command channel" {
  let names = @UiKitHost.host_catalog_registry().names()
  assert_eq(@UiKitHost.UiKitHostRegistry::supported_tags(), names)
  let spec_names = @UiKitSpec.all_component_specs().map(fn(s) { s.js_name })
  let sorted = names.copy()
  sorted.sort()
  spec_names.sort()
  assert_eq(sorted, spec_names)
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)
  let cb_id = reg.create("Checkbox").unwrap()
  ignore(reg.set_prop(cb_id, "label", Str("Notify")))
  ignore(reg.set_prop(cb_id, "testid", Str("kh-cb")))
  session.insert_before(session.root_id(), cb_id)
  session.flush()
  // Guest click: state patch + change event.
  mock.click(mock.node_by_testid("kh-cb").unwrap())
  assert_eq(reg.drain_events(), [
    { node: cb_id, name: "change", args: [Bool(true)], },
  ])
  // Agent action on the same instance: the shared interpreter, same events.
  let env = reg.kit_env().unwrap()
  let snap = env.agents.snapshot().filter(fn(s) { s.component == "Checkbox" })[0]
  assert_eq(snap.state.get("checked"), Some(Json::boolean(true)))
  assert_eq(env.agents.act(snap.id, "toggle"), Ok(Json::string("false")))
  assert_eq(reg.drain_events(), [
    { node: cb_id, name: "change", args: [Bool(false)], },
  ])
  // Guest command: same interpreter.
  assert_eq(reg.command(cb_id, "toggle", ""), Ok("true"))
  assert_eq(reg.drain_events(), [
    { node: cb_id, name: "change", args: [Bool(true)], },
  ])
  reg.dispose()
  session.dispose()
}

///|
test "P6 guest dispatch: Batch 1-3 typed entries handle create, set_prop, command, and click" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=640.0,
    viewport_h=480.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)

  // Batch 1: SegmentedControl + StepperControl
  let seg = reg.create("SegmentedControl").unwrap()
  ignore(reg.set_prop(seg, "testid", Str("g-seg")))
  ignore(
    reg.set_prop(seg, "segments", Str("[[\"a\",\"Alpha\"],[\"b\",\"Beta\"]]")),
  )
  ignore(reg.set_prop(seg, "selected", Str("a")))
  let step = reg.create("StepperControl").unwrap()
  ignore(reg.set_prop(step, "testid", Str("g-step")))
  ignore(reg.set_prop(step, "value", Num(2.0)))

  // Batch 2: DatePicker + ColorPicker
  let dp = reg.create("DatePicker").unwrap()
  ignore(reg.set_prop(dp, "testid", Str("g-dp")))
  ignore(reg.set_prop(dp, "selected", Str("2026-12-15")))
  let cp = reg.create("ColorPicker").unwrap()
  ignore(reg.set_prop(cp, "testid", Str("g-cp")))

  // Batch 3: AlertDialog + TerminalView + Carousel + MenuBar + Collapsible + NumberRoller
  let ad = reg.create("AlertDialog").unwrap()
  ignore(reg.set_prop(ad, "testid", Str("g-ad")))
  ignore(reg.set_prop(ad, "title", Str("Confirm?")))
  let term = reg.create("TerminalView").unwrap()
  ignore(reg.set_prop(term, "testid", Str("g-term")))
  let car = reg.create("Carousel").unwrap()
  ignore(reg.set_prop(car, "testid", Str("g-car")))
  let mb = reg.create("MenuBar").unwrap()
  ignore(reg.set_prop(mb, "testid", Str("g-mb")))
  ignore(
    reg.set_prop(
      mb,
      "menus",
      Str(
        "[{\"id\":\"file\",\"label\":\"File\",\"items\":[{\"id\":\"save\",\"label\":\"Save\"}]}]",
      ),
    ),
  )
  let coll = reg.create("Collapsible").unwrap()
  ignore(reg.set_prop(coll, "testid", Str("g-coll")))
  ignore(reg.set_prop(coll, "title", Str("More")))
  let roll = reg.create("NumberRoller").unwrap()
  ignore(reg.set_prop(roll, "testid", Str("g-roll")))
  ignore(reg.set_prop(roll, "value", Num(10.0)))

  for nid in [seg, step, dp, cp, ad, term, car, mb, coll, roll] {
    session.insert_before(session.root_id(), nid)
  }
  session.flush()

  assert_eq(reg.command(seg, "select", "b"), Ok("b"))
  assert_eq(reg.command(step, "increment", ""), Ok("3"))
  assert_eq(reg.command(dp, "select_day", "2026-12-20"), Ok("2026-12-20"))
  assert_eq(reg.command(cp, "set_value", "255"), Ok("255"))
  assert_eq(reg.command(ad, "open", ""), Ok("true"))
  assert_eq(reg.command(ad, "confirm", ""), Ok("false"))
  assert_eq(reg.command(term, "submit_command", "ls"), Ok("true"))
  assert_eq(reg.command(car, "next", ""), Ok("1"))
  assert_eq(reg.command(mb, "select", "save"), Ok("save"))
  assert_eq(reg.command(coll, "toggle", ""), Ok("true"))
  assert_eq(reg.command(roll, "set_value", "42"), Ok("42"))

  let evs = reg.drain_events().map(fn(e) { (e.node, e.name) })
  assert_true(evs.contains((seg, "change")))
  assert_true(evs.contains((step, "change")))
  assert_true(evs.contains((dp, "change")))
  assert_true(evs.contains((cp, "change")))
  assert_true(evs.contains((ad, "confirm")))
  assert_true(evs.contains((term, "command")))
  assert_true(evs.contains((car, "change")))
  assert_true(evs.contains((mb, "select")))
  assert_true(evs.contains((coll, "change")))

  reg.dispose()
  session.dispose()
}

///|
test "KitEnv.registry custom <ns>:<Name> ComponentDef mounts via UiKitHostRegistry and command_value supports Bytes" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)
  let spec : @UiKitSpec.ComponentSpec = {
    name: "acme:CounterCard",
    js_name: "acme:CounterCard",
    layer: @UiKitSpec.ComponentLayer::Widget,
    meta: @UiKitSpec.ComponentMeta::new(role="region"),
    slots: [],
    props: [
      @UiKitSpec.PropSpec::value("title", ty=@UiKitSpec.ValueType::Text),
      @UiKitSpec.PropSpec::value("testid", ty=@UiKitSpec.ValueType::Text),
    ],
    events: [],
    actions: [],
  }
  let def = @UiKitAuthoring.define_bag_component(
    spec,
    fn(bctx) {
      let title = bctx.str("title", default="Init")
      @Ui.ViewBuilder::make("ui:label")
      .prop_str("testid", bctx.str("testid", default="acme-card-lbl"))
      .prop_str("text", "Card:\{title}")
      .to_node()
    },
    command=fn(_tag, _bag, action, arg) {
      if action == "bump" {
        let next = "Bumped:\{arg}"
        Ok({
          result: next,
          patch: [("title", @UiKitSpec.PropValue::Str(next))],
          events: [("bumped", [@UiKitSpec.PropValue::Str(next)])],
        })
      } else {
        Err(@UiKitAuthoring.BagCommandError::UnsupportedCommand(action))
      }
    },
  )
  let typed_spec : @UiKitSpec.ComponentSpec = {
    name: "acme:TypedOnly",
    js_name: "acme:TypedOnly",
    layer: @UiKitSpec.ComponentLayer::Widget,
    meta: @UiKitSpec.ComponentMeta::new(role="region"),
    slots: [],
    props: [],
    events: [],
    actions: [],
  }
  let typed_def = @UiKitAuthoring.define_component(typed_spec, fn(
    _env,
    _props,
    _reg,
  ) {
    fn(_h, _env, _p : Unit) { @Ui.ViewNode::empty() }
  })
  let comp_reg = @UiKitHost.host_catalog_registry()
  comp_reg.add(def).unwrap()
  comp_reg.add(typed_def).unwrap()
  let custom_env = @UiKitAuthoring.KitEnv::new(
    @UiKitSkinCore.default_skin(),
    comp_reg,
    @UiKitSpec.AgentRegistry::new(),
  )
  reg.set_kit_env_before_mount(custom_env)
  assert_true(reg.has_tag("acme:CounterCard"))
  // Typed-only ComponentDef (non-bag) without KitComponentHandler must not crash via abort.
  assert_false(reg.has_tag("acme:TypedOnly"))
  assert_true(reg.create("acme:TypedOnly") is Err(UnknownTag(_)))

  let card = reg.create("acme:CounterCard").unwrap()
  ignore(reg.set_prop(card, "title", Str("Mode2")))
  ignore(reg.set_prop(card, "testid", Str("acme-card-lbl")))
  session.insert_before(session.root_id(), card)
  session.flush()
  let lbl = mock.node_by_testid("acme-card-lbl").unwrap()
  assert_true(mock.prop_of(lbl, "text") is Some(Text("Card:Mode2")))
  // Dynamic set_prop update re-renders the bag component cleanly.
  ignore(reg.set_prop(card, "title", Str("Updated")))
  session.flush()
  assert_true(
    mock.prop_of(mock.node_by_testid("acme-card-lbl").unwrap(), "text")
    is Some(Text("Card:Updated")),
  )
  // Custom define_bag_component(command=...) runs, patches state, emits events, and re-renders.
  assert_eq(reg.command(card, "bump", "5"), Ok("Bumped:5"))
  session.flush()
  assert_true(
    mock.prop_of(mock.node_by_testid("acme-card-lbl").unwrap(), "text")
    is Some(Text("Card:Bumped:5")),
  )
  assert_eq(reg.drain_events(), [
    { node: card, name: "bumped", args: [Str("Bumped:5")], },
  ])
  let specs_json = reg.command(card, "component_specs", "").unwrap()
  assert_true(specs_json.contains("\"acme:CounterCard\""))

  reg
  .register_component(
    "acme:ByteEcho",
    @UiKitHost.KitComponentHandler::make(
      render=fn(_) { @Ui.ViewBuilder::make("ui:vstack").to_node() },
      command_value=fn(_ctx, name, arg) {
        if name == "echo" {
          Ok(arg)
        } else {
          Err(@UiKitHost.KitHostError::UnsupportedAction(name))
        }
      },
    ),
  )
  .unwrap()
  let echo_id = reg.create("acme:ByteEcho").unwrap()
  session.insert_before(session.root_id(), echo_id)
  assert_eq(
    reg.command_value(echo_id, "echo", Bytes(b"\x10\x20\x30")),
    Ok(Bytes(b"\x10\x20\x30")),
  )
  reg.dispose()
  session.dispose()
}

///|
test "authoring_system_env checks session.has_native_view with strict/non-strict modes" {
  let mock = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  // Without "switch" registered on session:
  assert_true(
    @UiKitHost.authoring_system_env(session)
    is Err(@UiKitAuthoring.RegisterError::MissingImpl("Switch", System)),
  )
  let relaxed = @UiKitHost.authoring_system_env(session, strict=false).unwrap()
  assert_eq(relaxed.binding_of("Switch"), @UiKitAuthoring.Realization::Styled)

  // Register via @UiHost.define_native_component -> both host & session agree.
  @UiHost.define_native_component(
    mock,
    Some(session),
    "switch",
    @UiHostCore.HostCustomViewSpec::make(create=fn() {
      mock.alloc_custom_node("switch")
    }),
  )
  let strict_env = @UiKitHost.authoring_system_env(session).unwrap()
  assert_eq(
    strict_env.binding_of("Switch"),
    @UiKitAuthoring.Realization::System,
  )
  // Default registry covers the full catalog (not just the 15 pilot builtins).
  assert_true(
    strict_env.registry.names().length() >
    @UiKitAuthoring.builtin_registry().names().length(),
  )
  assert_eq(
    strict_env.registry.names().length(),
    @UiKitHost.host_catalog_registry().names().length(),
  )
  session.dispose()
}

///|
priv enum Mode3CameraMsg {
  ToggleHudClicked
}

///|
test "One CameraScanner define_bag_component projects BagCtx::slot across Mode 1/2 (UiKitHostRegistry) and Mode 3 (mount_bag_named_slots)" {
  let scanner_spec : @UiKitSpec.ComponentSpec = {
    name: "acme_camera_ai::CameraScanner",
    js_name: "acme_camera_ai:CameraScanner",
    layer: @UiKitSpec.ComponentLayer::Widget,
    meta: @UiKitSpec.ComponentMeta::new(role="region"),
    slots: [@UiKitSpec.SlotSpec::new("hud", part_key="dialog.panel")],
    props: [
      @UiKitSpec.PropSpec::value("show_hud", ty=@UiKitSpec.ValueType::Bool),
    ],
    events: [],
    actions: [],
  }
  let scanner_def = @UiKitAuthoring.define_bag_component(scanner_spec, fn(c) {
    let hud_nodes : Array[@Ui.ViewNode[@UiKitAuthoring.Silent, @Ui.NoEnv]] = if c.has_slot(
        "hud",
      ) &&
      c.bool("show_hud", default=true) {
      [
        @Ui.ViewBuilder::make("ui:vstack")
        .prop_str("testid", "scanner-hud-box")
        .children([c.slot_or_empty("hud")]),
      ]
    } else {
      []
    }
    let kids : Array[@Ui.ViewNode[@UiKitAuthoring.Silent, @Ui.NoEnv]] = [
      @Ui.ViewBuilder::make("ui:label")
      .prop_str("testid", "scanner-preview")
      .prop_str("text", "preview")
      .to_node(),
    ]
    kids.append(hud_nodes)
    @Ui.ViewBuilder::make("ui:zstack")
    .prop_str("testid", "scanner-zstack")
    .children(kids)
  })

  // Mode 1/2: UiKitHostRegistry projects guest `slot="hud"` child inside ZStack outlet and preserves it across show_hud toggles.
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)
  let comp_reg = @UiKitHost.host_catalog_registry()
  comp_reg.add(scanner_def).unwrap()
  reg.set_kit_env_before_mount(
    @UiKitAuthoring.KitEnv::new(
      @UiKitSkinCore.default_skin(),
      comp_reg,
      @UiKitSpec.AgentRegistry::new(),
    ),
  )

  let scanner_id = reg.create("acme_camera_ai:CameraScanner").unwrap()
  ignore(reg.set_prop(scanner_id, "show_hud", Bool(true)))
  session.insert_before(session.root_id(), scanner_id)
  let hud_child = session.create_node(@UiHostCore.NativeKind::Label)
  session.set_prop(hud_child, @UiHostCore.HostProp::TestId("guest-hud-badge"))
  session.set_prop(hud_child, @UiHostCore.HostProp::Text("LIVE"))
  ignore(reg.insert_child(scanner_id, hud_child, Some("hud"), None))
  session.flush()

  // Walk parent chain: guest-hud-badge -> slot_host -> __kit_slot outlet -> scanner-hud-box -> scanner-zstack -> render_host -> scanner_id
  let zstack_id = mock.node_by_testid("scanner-zstack").unwrap()
  let slot_host_id = session.parent_of(hud_child).unwrap()
  let outlet_id = session.parent_of(slot_host_id).unwrap()
  let hud_box_id = session.parent_of(outlet_id).unwrap()
  assert_eq(session.parent_of(hud_box_id), Some(zstack_id))

  // Hiding HUD detaches slot_host WITHOUT destroying guest hud_child.
  ignore(reg.set_prop(scanner_id, "show_hud", Bool(false)))
  session.flush()
  assert_eq(session.parent_of(slot_host_id), None)
  assert_eq(session.parent_of(hud_child), Some(slot_host_id))
  assert_true(session.get_node(hud_child) is Some(_))

  // Re-showing HUD re-projects the exact same live hud_child back inside scanner-zstack!
  ignore(reg.set_prop(scanner_id, "show_hud", Bool(true)))
  session.flush()
  let zstack_id2 = mock.node_by_testid("scanner-zstack").unwrap()
  let outlet_id2 = session.parent_of(slot_host_id).unwrap()
  let hud_box_id2 = session.parent_of(outlet_id2).unwrap()
  assert_eq(session.parent_of(hud_box_id2), Some(zstack_id2))

  // Removing component cleans up detached/projected nodes cleanly.
  reg.destroy(scanner_id)
  session.flush()
  assert_true(session.get_node(scanner_id) is None)
  assert_true(session.get_node(slot_host_id) is None)
  assert_true(session.get_node(hud_child) is None)
  reg.dispose()
  session.dispose()

  // Mode 3: Same ComponentDef renders `mount_bag_named_slots` inside ZStack and delivers clicks.
  let mock3 = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let env3_ref = @UiKitAuthoring.KitEnvRef::new(
    @UiKitAuthoring.KitEnv::new(
      @UiKitSkinCore.default_skin(),
      comp_reg,
      @UiKitSpec.AgentRegistry::new(),
    ),
  )
  let entry3 = comp_reg.get("acme_camera_ai:CameraScanner").unwrap()
  let m3_clicks = Ref(0)
  let app3 : @Ui.UiComp[Unit, Int32, Mode3CameraMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "Mode3CameraApp",
    shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(env3_ref) })],
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, _msg) {
      m3_clicks.val += 1
      ctx.set(m3_clicks.val)
    },
    view=fn(h, _count) {
      @UiKitAuthoring.mount_bag_named_slots(
        h,
        "acme_camera_ai:CameraScanner",
        entry3,
        @UiKitAuthoring.BagProps::new(
          @UiKitSpec.PropBag::of([("show_hud", Bool(true))]),
        ),
        [
          (
            "hud",
            @Ui.ViewBuilder::make("ui:button")
            .prop_str("testid", "m3-hud-btn")
            .on_click(ToggleHudClicked)
            .to_node(),
          ),
        ],
      )
    },
  )
  let root3 = @UiNativeReconciler.mount_root(mock3.host_ops(), app3, ())
  root3.flush()
  let btn3 = mock3.node_by_testid("m3-hud-btn").unwrap()
  let hud_box3 = mock3.node_by_testid("scanner-hud-box").unwrap()
  assert_true(mock3.children_of(hud_box3).contains(btn3))
  mock3.click(btn3)
  root3.flush()
  assert_eq(m3_clicks.val, 1)
  root3.dispose()
}

///|
test "slot edge cases: initially hidden short-circuit, role=dialog without open, nested KitButton cleanup, class forward, and KitComponentContext::slot_anchor" {
  // 1. Short-circuited `show_hud && has_slot("hud")` starting with show_hud=false,
  //    plus role="dialog" without an "open" prop, plus nested KitButton inside slot, plus class="flex-row gap-2".
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)
  let spec : @UiKitSpec.ComponentSpec = {
    name: "acme_cam::HudOverlay",
    js_name: "acme_cam:HudOverlay",
    layer: @UiKitSpec.ComponentLayer::Widget,
    meta: @UiKitSpec.ComponentMeta::new(role="dialog"),
    slots: [@UiKitSpec.SlotSpec::new("hud", part_key="dialog.panel")],
    props: [
      @UiKitSpec.PropSpec::value("show_hud", ty=@UiKitSpec.ValueType::Bool),
    ],
    events: [],
    actions: [],
  }
  let def = @UiKitAuthoring.define_bag_component(spec, fn(c) {
    // Short-circuit `c.bool` BEFORE `c.has_slot`: on initial show_hud=false, has_slot isn't even called!
    let hud : Array[@Ui.ViewNode[@UiKitAuthoring.Silent, @Ui.NoEnv]] = if c.bool(
        "show_hud",
        default=false,
      ) &&
      c.has_slot("hud") {
      [c.slot_or_empty("hud", class="flex-row gap-2")]
    } else {
      []
    }
    @Ui.ViewBuilder::make("ui:zstack")
    .prop_str("testid", "dlg-zstack")
    .children(hud)
  })
  let comp_reg = @UiKitHost.host_catalog_registry()
  comp_reg.add(def).unwrap()
  reg.set_kit_env_before_mount(
    @UiKitAuthoring.KitEnv::new(
      @UiKitSkinCore.default_skin(),
      comp_reg,
      @UiKitSpec.AgentRegistry::new(),
    ),
  )

  let ov_id = reg.create("acme_cam:HudOverlay").unwrap()
  ignore(reg.set_prop(ov_id, "show_hud", Bool(false)))
  session.insert_before(session.root_id(), ov_id)
  let nested_btn = reg.create("Button").unwrap()
  ignore(reg.set_prop(nested_btn, "label", Str("Snap")))
  ignore(reg.insert_child(ov_id, nested_btn, Some("hud"), None))
  session.flush()

  // Initially hidden: slot host MUST NOT leak under ov_id anchor!
  let sh_id = session.parent_of(nested_btn).unwrap()
  assert_eq(session.parent_of(sh_id), None)

  // Flipping show_hud=true projects slot_host into dlg-zstack with forwarded class (not hidden by role="dialog").
  ignore(reg.set_prop(ov_id, "show_hud", Bool(true)))
  session.flush()
  let outlet_id = session.parent_of(sh_id).unwrap()
  assert_eq(
    session.parent_of(outlet_id),
    Some(mock.node_by_testid("dlg-zstack").unwrap()),
  )
  assert_eq(session.get_node(sh_id).unwrap().class_name, "flex-row gap-2")

  // Destroying parent destroys nested Button's KitInstance cleanly (zero leak)!
  reg.destroy(ov_id)
  session.flush()
  assert_false(reg.is_component(ov_id))
  assert_false(reg.is_component(nested_btn))
  assert_true(session.get_node(nested_btn) is None)

  // 2. KitComponentHandler::make using ctx.slot_anchor("hud") + command_value(Bytes).
  reg
  .register_component(
    "acme_cam:BinarySlot",
    @UiKitHost.KitComponentHandler::make(
      render=fn(ctx) {
        @Ui.ViewBuilder::make("ui:zstack")
        .prop_str("testid", "bin-zstack")
        .children([ctx.slot_anchor("hud", class="flex-row")])
      },
      command_value=fn(_ctx, name, arg) {
        if name == "setMask" {
          Ok(arg)
        } else {
          Err(@UiKitHost.KitHostError::UnsupportedAction(name))
        }
      },
    ),
  )
  .unwrap()
  let bin_id = reg.create("acme_cam:BinarySlot").unwrap()
  session.insert_before(session.root_id(), bin_id)
  let lbl = session.create_node(@UiHostCore.NativeKind::Label)
  ignore(reg.insert_child(bin_id, lbl, Some("hud"), None))
  session.flush()
  let bin_sh = session.parent_of(lbl).unwrap()
  let bin_outlet = session.parent_of(bin_sh).unwrap()
  assert_eq(
    session.parent_of(bin_outlet),
    Some(mock.node_by_testid("bin-zstack").unwrap()),
  )
  assert_eq(
    reg.command_value(bin_id, "setMask", Bytes(b"\xaa\xbb")),
    Ok(Bytes(b"\xaa\xbb")),
  )
  reg.dispose()
  session.dispose()
}

///|
test "UiKitHostRegistry batches multiple set_prop updates into one reconcile per flush" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)
  let renders = Ref(0)
  reg
  .register_component(
    "acme_batch:Meter",
    @UiKitHost.KitComponentHandler::make(render=fn(ctx) {
      renders.val += 1
      let title = ctx.prop_str("title", default="init")
      let a = ctx.prop_num("a", default=0.0)
      let b = ctx.prop_num("b", default=0.0)
      @Ui.ViewBuilder::make("ui:label")
      .prop_str("testid", "meter-lbl")
      .prop_str("text", "\{title}:\{a}:\{b}")
      .to_node()
    }),
  )
  .unwrap()
  let id = reg.create("acme_batch:Meter").unwrap()
  session.insert_before(session.root_id(), id)
  session.flush()
  assert_eq(renders.val, 1)

  // Five consecutive set_prop calls batch into ZERO intermediate reconciles until flush().
  for i = 1; i <= 5; i = i + 1 {
    ignore(reg.set_prop(id, "title", Str("t\{i}")))
    ignore(reg.set_prop(id, "a", Num(i.to_double())))
    ignore(reg.set_prop(id, "b", Num((i * 2).to_double())))
  }
  assert_eq(renders.val, 1)
  session.flush()
  assert_eq(renders.val, 2)
  let lbl = mock.node_by_testid("meter-lbl").unwrap()
  assert_eq(mock.text_of(lbl), "t5:5:10")

  reg.dispose()
  // Disposed registry leaves no dangling flush hooks on the host session.
  session.flush()
  assert_eq(renders.val, 2)
  session.dispose()
}

///|
test "UiKitHostRegistry projects BagCtx::slot inside single before_flush pass with non-zero frame-1 layout" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let reg = @UiKitHost.UiKitHostRegistry::new(session)
  let spec : @UiKitSpec.ComponentSpec = {
    name: "acme_cam::SlotFrame1",
    js_name: "acme_cam:SlotFrame1",
    layer: @UiKitSpec.ComponentLayer::Widget,
    meta: @UiKitSpec.ComponentMeta::new(),
    slots: [@UiKitSpec.SlotSpec::unstyled("hud")],
    props: [
      @UiKitSpec.PropSpec::value("show_hud", ty=@UiKitSpec.ValueType::Bool),
    ],
    events: [],
    actions: [],
  }
  let def = @UiKitAuthoring.define_bag_component(spec, fn(ctx) {
    let hud : Array[@Ui.ViewNode[@UiKitAuthoring.Silent, @Ui.NoEnv]] = [
      ctx.slot_or_empty("hud", class="w-40 h-12"),
    ]
    @Ui.ViewBuilder::make("ui:vstack")
    .prop_str("testid", "frame1-root")
    .children(hud)
  })
  let comp_reg = @UiKitHost.host_catalog_registry()
  comp_reg.add(def).unwrap()
  reg.set_kit_env_before_mount(
    @UiKitAuthoring.KitEnv::new(
      @UiKitSkinCore.default_skin(),
      comp_reg,
      @UiKitSpec.AgentRegistry::new(),
    ),
  )

  let id = reg.create("acme_cam:SlotFrame1").unwrap()
  session.insert_before(session.root_id(), id)
  let child = session.create_node(Label)
  session.set_prop(child, TestId("frame1-child"))
  session.set_prop(child, Text("Overlay"))
  session.set_prop(child, ClassName("w-32 h-8"))
  // Trigger batched dirty update + child projection in the exact same single flush!
  ignore(reg.set_prop(id, "show_hud", Bool(true)))
  ignore(reg.insert_child(id, child, Some("hud"), None))
  session.flush()

  let sh_id = session.parent_of(child).unwrap()
  let sh_frame = mock.frame_of(sh_id).unwrap()
  let child_frame = mock.frame_of(child).unwrap()
  assert_true(sh_frame.width() > 0.0 && sh_frame.height() > 0.0)
  assert_true(child_frame.width() > 0.0 && child_frame.height() > 0.0)

  reg.dispose()
  session.dispose()
}
