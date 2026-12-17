///|
struct MinimalExtensionsDriver {
  id : Int32
}

///|
impl @extensions.ExtensionsDriver for MinimalExtensionsDriver

///|
test "ExtensionsHost widgets, live activities, and app shortcuts" {
  let drv = @extensions.MemoryExtensionsDriver::new()
  let host = @extensions.ExtensionsHost::new(drv)

  // Widgets timeline & reload
  let entries : Array[@extensions.WidgetTimelineEntry] = [
    { timestamp_ms: 1000L, payload_json: "{\"temp\":22}", },
    { timestamp_ms: 2000L, payload_json: "{\"temp\":23}", },
  ]
  assert_true(
    host.update_widget_timeline("", @extensions.WidgetFamily::Medium, entries)
    is Err(_),
  )
  assert_eq(
    host.update_widget_timeline(
      "weather.daily",
      @extensions.WidgetFamily::AccessoryRectangular,
      entries,
    ),
    Ok(()),
  )
  assert_eq(
    drv.widget_timeline(
      "weather.daily",
      @extensions.WidgetFamily::AccessoryRectangular,
    ),
    entries,
  )
  assert_eq(host.reload_widgets(Some("weather.daily")), Ok(()))
  assert_eq(host.reload_widgets(None), Ok(()))
  assert_eq(drv.widget_reload_count(), 2)

  // Live Activity lifecycle & token listener
  let received_tokens : Array[(String, String)] = []
  host.on_live_activity_token(fn(id, tok) { received_tokens.push((id, tok)) })

  let started = match
    host.start_live_activity(
      "delivery", "{\"orderId\":\"42\"}", "{\"etaMin\":15}",
    ) {
    Ok(st) => st
    Err(e) => fail("unexpected start_live_activity error: \{e}")
  }
  assert_eq(started.payload_json, "{\"etaMin\":15}")
  assert_eq(started.push_token, None)

  assert_true(
    drv.simulate_live_activity_token(started.activity_id, "apns-tok-xyz"),
  )
  assert_eq(received_tokens, [(started.activity_id, "apns-tok-xyz")])
  match drv.active_live_activity(started.activity_id) {
    Some(st) => assert_eq(st.push_token, Some("apns-tok-xyz"))
    None => fail("expected active live activity")
  }

  assert_eq(
    host.update_live_activity(
      started.activity_id,
      "{\"etaMin\":5}",
      Some("Arriving soon"),
      Some("Driver is 5 min away"),
    ),
    Ok(()),
  )
  match drv.active_live_activity(started.activity_id) {
    Some(st) => assert_eq(st.payload_json, "{\"etaMin\":5}")
    None => fail("expected updated live activity")
  }

  assert_eq(
    host.end_live_activity(
      started.activity_id,
      Some("{\"etaMin\":0}"),
      @extensions.LiveActivityDismissalPolicy::After(5000L),
    ),
    Ok(()),
  )
  assert_eq(drv.active_live_activity(started.activity_id), None)
  assert_eq(
    drv.ended_live_activity_policy(started.activity_id),
    Some(@extensions.LiveActivityDismissalPolicy::After(5000L)),
  )
  assert_true(
    host.update_live_activity(started.activity_id, "{}", None, None) is Err(_),
  )

  // App Shortcuts registration & dispatch
  let invoked : Array[String] = []
  host.on_shortcut(fn(item) { invoked.push(item.id) })
  let items : Array[@extensions.AppShortcutItem] = [
    {
      id: "compose",
      title: "New Note",
      subtitle: Some("Create a quick note"),
      icon_name: Some("square.and.pencil"),
      user_info_json: "{\"route\":\"/new\"}",
    },
  ]
  assert_eq(host.set_shortcuts(items), Ok(()))
  assert_eq(drv.shortcuts(), items)
  assert_true(drv.simulate_shortcut("compose"))
  assert_false(drv.simulate_shortcut("missing"))
  assert_eq(invoked, ["compose"])

  // Empty shortcut id/title rejected
  assert_true(
    host.set_shortcuts([
      {
        id: "",
        title: "Bad",
        subtitle: None,
        icon_name: None,
        user_info_json: "{}",
      },
    ])
    is Err(_),
  )
}

///|
test "ExtensionsHost store asset packs, path traversal guard, defaults, and JSON dispatch" {
  let drv = @extensions.MemoryExtensionsDriver::new()
  let files : Map[String, Bytes] = Map([])
  files.set("levels/world1.bin", b"W1DATA")
  drv.register_asset_pack("world-pack-1", "/assets/world-pack-1", files)

  let host = @extensions.ExtensionsHost::new(drv)
  assert_eq(
    host.asset_pack_state("world-pack-1"),
    @extensions.AssetPackState::NotInstalled,
  )
  // Reading before install fails
  assert_true(
    host.read_asset_pack_file("world-pack-1", "levels/world1.bin") is Err(_),
  )

  // Requesting installs the pack
  assert_eq(
    host.request_asset_pack("world-pack-1"),
    Ok(@extensions.AssetPackState::Installed("/assets/world-pack-1")),
  )
  assert_eq(
    host.read_asset_pack_file("world-pack-1", "levels/world1.bin"),
    Ok(b"W1DATA"),
  )
  // Path traversal and absolute paths rejected
  assert_true(
    host.read_asset_pack_file("world-pack-1", "../secret.txt") is Err(_),
  )
  assert_true(
    host.read_asset_pack_file("world-pack-1", "/etc/passwd") is Err(_),
  )
  assert_true(
    host.read_asset_pack_file("world-pack-1", "levels/missing.bin") is Err(_),
  )

  // Simulated downloading / failed states
  drv.set_asset_pack_state(
    "world-pack-1",
    @extensions.AssetPackState::Downloading(0.42),
  )
  assert_eq(
    host.asset_pack_state("world-pack-1"),
    @extensions.AssetPackState::Downloading(0.42),
  )

  // Default trait implementations on minimal driver
  let min_drv : MinimalExtensionsDriver = { id: 7, }
  let min_host = @extensions.ExtensionsHost::new_dyn(min_drv)
  assert_eq(min_drv.id, 7)
  assert_true(min_host.reload_widgets(None) is Err(_))
  assert_eq(
    min_host.asset_pack_state("any"),
    @extensions.AssetPackState::NotInstalled,
  )

  // JSON op dispatch roundtrip
  let w_res = host.dispatch_op(
    "{\"op\":\"updateWidgetTimeline\",\"kind\":\"stats\",\"family\":\"small\",\"entries\":[{\"timestamp_ms\":10,\"payload_json\":\"{}\"}]}",
  )
  assert_true(w_res.contains("\"ok\":true"))
  let la_res = host.dispatch_op(
    "{\"op\":\"startLiveActivity\",\"kind\":\"timer\",\"content_json\":\"{\\\"sec\\\":30}\"}",
  )
  assert_true(la_res.contains("\"ok\":true"))
  assert_true(la_res.contains("\"activity_id\""))
  let ap_res = host.dispatch_op(
    "{\"op\":\"assetPackState\",\"pack_id\":\"world-pack-1\"}",
  )
  assert_true(ap_res.contains("\"downloading\""))
}
