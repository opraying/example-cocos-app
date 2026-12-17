///|
test "CapBundle multi-window, tray, and hotkeys capability wrappers" {
  @bundle.reset_cap_bundle()
  assert_eq(@bundle.list_displays().length(), 1)
  let spec = @caps_window.SecondaryWindowSpec::new("app-sec", title="Aux")
  assert_eq(@bundle.open_secondary_window(spec), Ok("app-sec"))
  assert_true(@bundle.close_secondary_window("app-sec"))
  assert_true(@bundle.tray_create("t0") is Err(_))
  assert_true(@bundle.hotkey_register("h0", "CmdOrCtrl+K") is Err(_))
}

///|
test "CapBundle portable Web Audio wrappers work on native and js" {
  @bundle.reset_cap_bundle()
  let ctx = @bundle.audio_create_offline_context(1, 256, 48000.0)
  assert_true(ctx > 0)
  assert_eq(@bundle.audio_get_state(ctx), 0)
  let reg = @bundle.audio_host()
  let osc = reg.create_node(ctx, 2, 1000.0, 0.0, "sine")
  let gain = reg.create_node(ctx, 1, 0.5, 0.0 / 0.0, "")
  let dst = reg.destination_node_id(ctx)
  assert_eq(reg.connect_node(ctx, osc, gain, 0, 0), 0)
  assert_eq(reg.connect_node(ctx, gain, dst, 0, 0), 0)
  assert_eq(reg.start_node(ctx, osc, 0.0, 0.0, -1.0), 0)
  let pcm = @bundle.audio_render_offline(ctx, 256)
  assert_eq(pcm.length(), 256 * 4)
  assert_eq(@bundle.audio_get_state(ctx), 2)
  assert_eq(@bundle.audio_destroy_context(ctx), 0)
}

///|
test "CapBundle Crypto, Dialog, Notifications, and DnD portable wrappers" {
  @bundle.reset_cap_bundle()
  let r = @bundle.crypto_random_bytes(16)
  assert_eq(r.length(), 16)
  assert_eq(@bundle.crypto_random_uuid().length(), 36)
  assert_eq(
    @bundle.dialog_open_file({
      title: "Open",
      default_path: None,
      button_label: None,
      filters: [],
      multi_select: false,
      can_choose_directories: false,
      can_choose_files: true,
    }),
    Ok(None),
  )
  assert_eq(
    @bundle.notification_show({
      id: "app-n1",
      title: "App",
      body: "Body",
      subtitle: None,
      silent: true,
      actions: [],
    }),
    Ok(()),
  )
  @bundle.notification_close_all()
  assert_eq(@bundle.dnd_drain_events(), [])
}
