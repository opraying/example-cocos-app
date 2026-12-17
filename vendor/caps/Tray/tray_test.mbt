///|
test "tray menu validation, lookup, toggle-update, and JSON roundtrip" {
  let menu : Array[@tray.TrayMenuItem] = [
    @tray.TrayMenuItem::normal(
      "open",
      "Open Window",
      accelerator=Some("CmdOrCtrl+O"),
    ),
    @tray.TrayMenuItem::checkbox("autostart", "Launch on Login", checked=false),
    @tray.TrayMenuItem::separator(),
    @tray.TrayMenuItem::submenu("quality", "Audio Quality", [
      @tray.TrayMenuItem::radio("q_low", "Low", group=1, checked=false),
      @tray.TrayMenuItem::radio("q_high", "High", group=1, checked=true),
    ]),
  ]
  @tray.validate_tray_menu(menu)
  assert_eq(@tray.flatten_tray_item_ids(menu), [
    "open", "autostart", "quality", "q_low", "q_high",
  ])

  match @tray.find_tray_item(menu, "q_low") {
    Some(item) => assert_eq(item.label, "Low")
    None => fail("Expected to find q_low")
  }

  let (menu2, checked_state) = @tray.toggle_tray_item(menu, "autostart")
  assert_eq(checked_state, Some(true))
  match @tray.find_tray_item(menu2, "autostart") {
    Some(item) =>
      assert_eq(item.kind, @tray.TrayMenuItemKind::Checkbox(checked=true))
    None => fail("Expected autostart")
  }

  let (menu3, radio_state) = @tray.toggle_tray_item(menu2, "q_low")
  assert_eq(radio_state, Some(true))
  match @tray.find_tray_item(menu3, "q_low") {
    Some(item) =>
      assert_eq(item.kind, @tray.TrayMenuItemKind::Radio(checked=true, group=1))
    None => fail("Expected q_low")
  }
  match @tray.find_tray_item(menu3, "q_high") {
    Some(item) =>
      assert_eq(
        item.kind,
        @tray.TrayMenuItemKind::Radio(checked=false, group=1),
      )
    None => fail("Expected q_high")
  }

  let menu4 = @tray.set_tray_item_enabled(menu3, "q_high", false)
  match @tray.find_tray_item(menu4, "q_high") {
    Some(item) => assert_eq(item.enabled, false)
    None => fail("Expected q_high")
  }

  let wire = @tray.serialize_tray_menu_json(menu4)
  let reparsed = @tray.parse_tray_menu_json(wire)
  assert_eq(reparsed, menu4)

  let bad_acc = [
    @tray.TrayMenuItem::normal("bad", "Bad", accelerator=Some("Ctrl+")),
  ]
  let acc_rejected = try {
    @tray.validate_tray_menu(bad_acc)
    false
  } catch {
    InvalidAccelerator(_) => true
    _ => false
  }
  assert_true(acc_rejected)

  let dup_ids = [
    @tray.TrayMenuItem::normal("dup", "Top"),
    @tray.TrayMenuItem::submenu("sub", "Sub", [
      @tray.TrayMenuItem::normal("dup", "Nested"),
    ]),
  ]
  let dup_rejected = try {
    @tray.validate_tray_menu(dup_ids)
    false
  } catch {
    DuplicateItemId(id) => id == "dup"
    _ => false
  }
  assert_true(dup_rejected)

  let double_radio = [
    @tray.TrayMenuItem::radio("r1", "R1", group=0, checked=true),
    @tray.TrayMenuItem::radio("r2", "R2", group=0, checked=true),
  ]
  let radio_rejected = try {
    @tray.validate_tray_menu(double_radio)
    false
  } catch {
    InvalidRadioGroup(_) => true
    _ => false
  }
  assert_true(radio_rejected)
}

///|
test "tray events, status wire codec, and TrayHost lifecycle with auto-toggle + HMR cleanup" {
  assert_eq(
    @tray.TrayStatus::from_wire_string("Attention"),
    @tray.TrayStatus::Attention,
  )
  assert_eq(@tray.TrayStatus::Passive.to_wire_string(), "passive")

  let evs : Array[@tray.TrayEvent] = [
    @tray.TrayEvent::Click(item_id="autostart", checked=Some(true)),
    @tray.TrayEvent::TrayActivate(x=120.5, y=22.0),
    @tray.TrayEvent::TraySecondaryActivate(x=120.5, y=22.0),
    @tray.TrayEvent::ContextMenu(x=120.5, y=22.0),
  ]
  for ev in evs {
    let encoded = @tray.serialize_tray_event_json(ev)
    let decoded = @tray.parse_tray_event_json(encoded)
    assert_eq(decoded, ev)
  }

  let noop = @tray.TrayHost::new(@tray.NoopTrayDriver::new())
  assert_eq(noop.is_supported(), false)
  assert_true(noop.create("t0") is Err(_))

  let drv = @tray.MemoryTrayDriver::new()
  let host = @tray.TrayHost::new(drv)
  assert_eq(host.is_supported(), true)
  assert_eq(host.create("main", title="App", tooltip="App Tray"), Ok(()))
  assert_eq(
    host.set_menu("main", [
      @tray.TrayMenuItem::checkbox("sync", "Auto Sync", checked=false),
      @tray.TrayMenuItem::radio("r1", "Low", group=1, checked=false),
      @tray.TrayMenuItem::radio("r2", "High", group=1, checked=true),
    ]),
    Ok(()),
  )
  assert_eq(drv.simulate_item_click("main", "sync"), true)
  assert_eq(drv.simulate_item_click("main", "r1"), true)
  assert_eq(drv.simulate_activate("main", 10.0, 20.0), true)

  match host.get_spec("main") {
    Some(spec) => {
      assert_eq(
        @tray.find_tray_item(spec.menu, "sync").map(fn(it) { it.kind }),
        Some(@tray.TrayMenuItemKind::Checkbox(checked=true)),
      )
      assert_eq(
        @tray.find_tray_item(spec.menu, "r2").map(fn(it) { it.kind }),
        Some(@tray.TrayMenuItemKind::Radio(checked=false, group=1)),
      )
    }
    None => fail("Expected tray spec")
  }
  assert_eq(host.has_pending_events(), true)
  let polled = host.poll_events_json()
  assert_true(polled.contains("\"trayId\":\"main\""))
  assert_true(polled.contains("\"itemId\":\"sync\""))
  assert_eq(host.has_pending_events(), false)

  host.destroy_all()
  assert_eq(drv.active_count(), 0)
  assert_eq(host.list_ids().length(), 0)
}
