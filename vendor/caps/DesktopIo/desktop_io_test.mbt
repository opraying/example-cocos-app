///|
test "DialogHost + MemoryDialogDriver + NoopDialogDriver" {
  let noop = @desktop_io.NoopDialogDriver::new()
  let noop_host = @desktop_io.DialogHost::new(noop)
  assert_eq(
    noop_host.open_file({
      title: "Noop",
      default_path: None,
      button_label: None,
      filters: [],
      multi_select: false,
      can_choose_directories: false,
      can_choose_files: true,
    }),
    None,
  )

  let driver = @desktop_io.MemoryDialogDriver::new()
  driver.push_response(
    @desktop_io.DialogResult::Paths(["/tmp/a.png", "/tmp/b.png"]),
  )
  driver.push_response(
    @desktop_io.DialogResult::SavedPath(Some("/tmp/out.json")),
  )
  driver.push_response(@desktop_io.DialogResult::ButtonIndex(1))
  let host = @desktop_io.DialogHost::new(driver)

  let chosen = host.open_file({
    title: "Select Images",
    default_path: Some("/tmp"),
    button_label: Some("Open"),
    filters: [{ name: "Images", extensions: ["png", "jpg"], }],
    multi_select: true,
    can_choose_directories: false,
    can_choose_files: true,
  })
  assert_eq(chosen, Some(["/tmp/a.png", "/tmp/b.png"]))

  let saved = host.save_file({
    title: "Save Export",
    default_path: None,
    default_name: Some("export.json"),
    button_label: None,
    filters: [{ name: "JSON", extensions: ["json"], }],
  })
  assert_eq(saved, Some("/tmp/out.json"))

  let btn = host.message_box({
    kind: @desktop_io.MessageBoxKind::Question,
    title: "Confirm",
    message: "Overwrite existing file?",
    detail: None,
    buttons: ["Cancel", "Overwrite"],
    default_id: 1,
    cancel_id: 0,
  })
  assert_eq(btn, Some(1))
  assert_eq(host.call_count(), 3)

  // Queue empty -> Cancelled (None)
  assert_eq(
    host.open_file({
      title: "Any",
      default_path: None,
      button_label: None,
      filters: [],
      multi_select: false,
      can_choose_directories: false,
      can_choose_files: true,
    }),
    None,
  )

  // Invalid spec raises InvalidSpec
  let invalid_open = try {
    ignore(
      host.open_file({
        title: "Bad",
        default_path: None,
        button_label: None,
        filters: [],
        multi_select: false,
        can_choose_directories: false,
        can_choose_files: false,
      }),
    )
    false
  } catch {
    @desktop_io.DesktopIoError::InvalidSpec(_) => true
    _ => false
  }
  assert_true(invalid_open)
}

///|
test "NotificationHost + MemoryNotificationDriver + NoopNotificationDriver" {
  let noop_host = @desktop_io.NotificationHost::new(
    @desktop_io.NoopNotificationDriver::new(),
  )
  noop_host.show({
    id: "n0",
    title: "T",
    body: "",
    subtitle: None,
    silent: false,
    actions: [],
  })
  assert_eq(noop_host.active_count(), 1)
  noop_host.close_all()
  assert_eq(noop_host.active_count(), 0)

  let driver = @desktop_io.MemoryNotificationDriver::new()
  let host = @desktop_io.NotificationHost::new(driver)
  host.show({
    id: "n-1",
    title: "Build Finished",
    body: "Bundle ready",
    subtitle: Some("App CLI"),
    silent: true,
    actions: [
      { id: "open", label: "Open", },
      { id: "dismiss", label: "Dismiss", },
    ],
  })
  assert_eq(host.active_ids(), ["n-1"])
  host.push_event(@desktop_io.NotificationEvent::Clicked(id="n-1"))
  host.push_event(
    @desktop_io.NotificationEvent::Action(id="n-1", action_id="open"),
  )
  host.push_event(
    @desktop_io.NotificationEvent::Closed(id="n-1", reason="user"),
  )
  assert_eq(host.active_ids(), [])
  let drained = host.drain_events()
  assert_eq(drained.length(), 3)
  assert_eq(host.drain_events(), [])

  // close_all cleans up driver & host for HMR reload
  host.show({
    id: "n-2",
    title: "Another",
    body: "",
    subtitle: None,
    silent: false,
    actions: [],
  })
  assert_eq(driver.active_specs().length(), 1)
  host.close_all()
  assert_eq(driver.active_specs().length(), 0)
  assert_eq(host.active_ids(), [])
}

///|
test "DndHost Enter/Over/Drop/Leave + on_drop callback + reset_for_reload" {
  let dnd = @desktop_io.DndHost::new()
  let dropped_paths : Array[String] = []
  let sub = dnd.on_drop(fn(ev) {
    for p in ev.paths {
      dropped_paths.push(p)
    }
  })
  dnd.push_event({
    kind: @desktop_io.FileDropEventKind::Enter,
    x: 10.0,
    y: 20.0,
    paths: ["/tmp/drop.txt"],
    mime_types: ["text/plain"],
  })
  dnd.push_event({
    kind: @desktop_io.FileDropEventKind::Over,
    x: 15.0,
    y: 25.0,
    paths: ["/tmp/drop.txt"],
    mime_types: ["text/plain"],
  })
  assert_eq(dropped_paths, [])
  dnd.push_event({
    kind: @desktop_io.FileDropEventKind::Drop,
    x: 15.0,
    y: 25.0,
    paths: ["/tmp/drop.txt"],
    mime_types: ["text/plain"],
  })
  assert_eq(dropped_paths, ["/tmp/drop.txt"])
  dnd.push_event({
    kind: @desktop_io.FileDropEventKind::Leave,
    x: 0.0,
    y: 0.0,
    paths: [],
    mime_types: [],
  })
  assert_eq(dnd.pending_len(), 4)
  assert_eq(dnd.drain_events().length(), 4)
  assert_eq(dnd.pending_len(), 0)
  assert_true(dnd.off_drop(sub))
  dnd.reset_for_reload()
  assert_eq(dnd.listener_count(), 0)
}

///|
test "desktop_io JSON wire dispatch session" {
  @desktop_io.desktop_io_reset()
  assert_eq(
    @desktop_io.desktop_io_queue_dialog_response(
      "{\"paths\":[\"/docs/readme.md\"]}",
    ),
    0,
  )
  let res = @desktop_io.desktop_io_dispatch(
    "{\"op\":\"openFileDialog\",\"title\":\"Pick Doc\"}",
  )
  assert_true(res.contains("/docs/readme.md"))
  assert_eq(
    @desktop_io.desktop_io_dispatch(
      "{\"op\":\"showNotification\",\"id\":\"hi\",\"title\":\"Hi\",\"body\":\"World\"}",
    ),
    "{\"ok\":true}",
  )
  assert_eq(
    @desktop_io.desktop_io_push_notification_event(
      "{\"type\":\"action\",\"id\":\"hi\",\"actionId\":\"reply\"}",
    ),
    0,
  )
  let notif_evs = @desktop_io.desktop_io_dispatch(
    "{\"op\":\"drainNotificationEvents\"}",
  )
  assert_true(notif_evs.contains("reply"))
  assert_eq(
    @desktop_io.desktop_io_push_file_drop(
      "{\"kind\":\"drop\",\"x\":42,\"y\":84,\"paths\":[\"/a.bin\"],\"mimeTypes\":[\"application/octet-stream\"]}",
    ),
    0,
  )
  let drop_evs = @desktop_io.desktop_io_dispatch("{\"op\":\"drainDropEvents\"}")
  assert_true(drop_evs.contains("/a.bin"))
}

///|
test "EyedropperHost + ScreenColorSample sRGB hex & cancel" {
  let noop = @desktop_io.EyedropperHost::new(
    @desktop_io.NoopEyedropperProvider::new(),
  )
  assert_false(noop.is_supported())
  assert_true(noop.pick_color() is @desktop_io.EyedropperResult::Unavailable(_))

  let sample = @desktop_io.ScreenColorSample::new(
    1.0,
    0.5,
    0.0,
    a=0.5,
    x=120.0,
    y=240.0,
    color_space=@desktop_io.DisplayP3,
  )
  assert_eq(sample.to_srgb_hex(), "#ff8000")
  assert_eq(sample.to_srgb_hex(include_alpha=true), "#ff800080")
  assert_eq(sample.to_rgba_u8(), (255, 128, 0, 128))
  assert_eq(sample.to_argb_u32(), 0x80ff8000U)
  assert_true(sample.to_json().stringify().contains("display-p3"))

  let mem = @desktop_io.MemoryEyedropperProvider::new()
  mem.push_result(@desktop_io.EyedropperResult::Picked(sample))
  let host = @desktop_io.EyedropperHost::new(mem)
  assert_true(host.is_supported())
  assert_eq(host.pick_color(), @desktop_io.EyedropperResult::Picked(sample))
  assert_eq(host.last_sample(), Some(sample))
  assert_eq(host.pick_color(), @desktop_io.EyedropperResult::Cancelled)
  host.cancel()
  assert_false(host.is_active())
  assert_eq(mem.pick_count(), 2)
  assert_eq(mem.cancel_count(), 1)
}

///|
test "NotificationSession and DndSession isolate close_all and reload per session" {
  let ndrv = @desktop_io.MemoryNotificationDriver::new()
  let n1 = @desktop_io.NotificationSession::new(ndrv)
  let n2 = @desktop_io.NotificationSession::new(ndrv)
  n1.show({
    id: "alert",
    title: "S1",
    body: "one",
    subtitle: None,
    silent: true,
    actions: [],
  })
  n2.show({
    id: "alert",
    title: "S2",
    body: "two",
    subtitle: None,
    silent: true,
    actions: [],
  })
  assert_eq(ndrv.active_specs().length(), 2)
  assert_eq(n1.ids(), ["alert"])
  assert_eq(n2.ids(), ["alert"])
  n1.close_all()
  assert_eq(n1.ids(), [])
  assert_eq(ndrv.active_specs().length(), 1)
  assert_eq(ndrv.active_specs()[0].title, "S2")
  n2.close_all()
  assert_eq(ndrv.active_specs().length(), 0)

  let dnd_host = @desktop_io.DndHost::new()
  let d1 = @desktop_io.DndSession::new(dnd_host)
  let d2 = @desktop_io.DndSession::new(dnd_host)
  assert_eq(dnd_host.listener_count(), 2)
  dnd_host.push_event({
    kind: @desktop_io.FileDropEventKind::Drop,
    x: 10.0,
    y: 20.0,
    paths: ["/tmp/a.txt"],
    mime_types: ["text/plain"],
  })
  assert_eq(d1.drain_events().length(), 1)
  assert_eq(d2.drain_events().length(), 1)
  // Reloading/detaching d1 leaves d2 receiving events on dnd_host.
  d1.reset_for_reload()
  assert_false(d1.is_attached())
  assert_eq(dnd_host.listener_count(), 1)
  dnd_host.push_event({
    kind: @desktop_io.FileDropEventKind::Drop,
    x: 12.0,
    y: 24.0,
    paths: ["/tmp/b.txt"],
    mime_types: ["text/plain"],
  })
  assert_eq(d1.pending_len(), 0)
  assert_eq(d2.drain_events().length(), 1)
  d2.reset_for_reload()
  assert_eq(dnd_host.listener_count(), 0)

  // NotificationHost(prefix~) isolates close_all(), and DndSession forwards Enter/Over/Leave too.
  let ndrv2 = @desktop_io.MemoryNotificationDriver::new()
  let nh1 = @desktop_io.NotificationHost::new_dyn(ndrv2, prefix="sa:")
  let nh2 = @desktop_io.NotificationHost::new_dyn(ndrv2, prefix="sb:")
  nh1.show({
    id: "item",
    title: "A",
    body: "",
    subtitle: None,
    silent: true,
    actions: [],
  })
  nh2.show({
    id: "item",
    title: "B",
    body: "",
    subtitle: None,
    silent: true,
    actions: [],
  })
  assert_eq(ndrv2.active_specs().length(), 2)
  nh1.close_all()
  assert_eq(ndrv2.active_specs().length(), 1)
  assert_eq(ndrv2.active_specs()[0].title, "B")
  nh2.close_all()
  assert_eq(ndrv2.active_specs().length(), 0)

  let dnd2 = @desktop_io.DndHost::new()
  let ds1 = @desktop_io.DndSession::new(dnd2)
  let ds2 = @desktop_io.DndSession::new(dnd2)
  dnd2.push_event({
    kind: @desktop_io.FileDropEventKind::Enter,
    x: 1.0,
    y: 2.0,
    paths: ["/tmp/x"],
    mime_types: [],
  })
  ds1.clear_queue()
  assert_eq(ds1.pending_len(), 0)
  assert_true(ds1.is_attached())
  assert_eq(ds2.drain_events().length(), 1)
  ds1.clear_for_reload()
  assert_true(ds1.is_attached())
  assert_eq(ds1.pending_len(), 0)
  ds1.reset_for_reload()
  assert_false(ds1.is_attached())
  ds2.reset_for_reload()
}

///|
test "DesktopIo CapTables and mounts support dialog, notifications reload, dnd reload_host/detach, and to_dts" {
  let dlg_mount = @desktop_io.dialog_cap_mount()
  let dlg_live = dlg_mount.instance()
  assert_true(
    dlg_live.dispatch("openFile", [Str("{\"title\":\"Pick\"}")]) is Ok(Str(_)),
  )
  assert_true(
    dlg_live.dispatch("messageBox", [
      Str("{\"message\":\"Ok?\",\"buttons\":[\"OK\"]}"),
    ])
    is Ok(Str(_)),
  )
  dlg_live.close()

  let ndrv = @desktop_io.MemoryNotificationDriver::new()
  let n_mount = @desktop_io.notifications_cap_mount(
    driver=Some(ndrv),
    prefix="s1:",
  )
  let n_live = n_mount.instance()
  assert_eq(
    n_live.dispatch("show", [
      Str("{\"id\":\"n1\",\"title\":\"T1\",\"body\":\"B1\"}"),
    ]),
    Ok(Bool(true)),
  )
  assert_eq(n_live.dispatch("activeIds", []), Ok(Str("[\"n1\"]")))
  n_live.reload()
  assert_eq(ndrv.active_specs().length(), 0)
  n_live.close()

  let dnd_host = @desktop_io.DndHost::new()
  let dnd_mount = @desktop_io.dnd_cap_mount(dnd_host)
  let dnd_live = dnd_mount.instance()
  let sess = dnd_live.host()
  assert_true(sess.is_attached())
  dnd_host.push_event({
    kind: @desktop_io.FileDropEventKind::Drop,
    x: 1.0,
    y: 2.0,
    paths: ["/tmp/drop.txt"],
    mime_types: [],
  })
  assert_eq(dnd_live.dispatch_ordinal(1, []), Ok(Int(1))) // pendingLen
  dnd_live.reload()
  assert_true(sess.is_attached())
  assert_eq(dnd_live.dispatch_ordinal(1, []), Ok(Int(0)))
  dnd_live.close()
  assert_false(sess.is_attached())

  let dlg_dts = @desktop_io.dialog_cap_table().to_dts()
  assert_true(dlg_dts.contains("export declare namespace dialog {"))
  let notif_dts = @desktop_io.notifications_cap_table().to_dts()
  assert_true(notif_dts.contains("export declare namespace notifications {"))
  let dnd_dts = @desktop_io.dnd_cap_table().to_dts()
  assert_true(dnd_dts.contains("export declare namespace dnd {"))
}

///|
test "DialogHost::show_async validates and dispatches, PickedFile::from_bytes reads and writes bounded ranges" {
  let driver = @desktop_io.MemoryDialogDriver::new()
  driver.push_response(
    @desktop_io.DialogResult::SavedPath(Some("/sandbox/picked.bin")),
  )
  let host = @desktop_io.DialogHost::new(driver)
  let async_out : Ref[
    Result[@desktop_io.DialogResult, @desktop_io.DesktopIoError]?,
  ] = Ref(None)
  host.show_async(
    @desktop_io.DialogSpec::MessageBox({
      kind: Info,
      title: "Bad",
      message: "",
      detail: None,
      buttons: ["OK"],
      default_id: 0,
      cancel_id: 0,
    }),
    fn(r) { async_out.val = Some(r) },
  )
  assert_true(async_out.val is Some(Err(_)))
  assert_eq(host.call_count(), 0)

  host.show_async(
    @desktop_io.DialogSpec::SaveFile({
      title: "Export",
      default_path: None,
      default_name: Some("picked.bin"),
      button_label: None,
      filters: [],
    }),
    fn(r) { async_out.val = Some(r) },
  )
  assert_eq(
    async_out.val,
    Some(Ok(@desktop_io.DialogResult::SavedPath(Some("/sandbox/picked.bin")))),
  )
  assert_eq(host.call_count(), 1)

  let pf = @desktop_io.PickedFile::from_bytes(
    name="picked.bin",
    path="/sandbox/picked.bin",
    mime="application/octet-stream",
    b"abcdef",
  )
  assert_eq(pf.name, "picked.bin")
  assert_eq((pf.size)(), 6L)
  assert_eq((pf.read_bytes)(2L, 3), Ok(b"cde"))
  assert_eq((pf.read_bytes)(5L, 10), Ok(b"f"))
  assert_eq((pf.read_bytes)(99L, 4), Ok(b""))
  assert_true((pf.read_bytes)(-1L, 4) is Err(_))
  assert_eq((pf.write_bytes)(4L, b"XYZ"), Ok(3))
  assert_eq((pf.size)(), 7L)
  assert_eq((pf.read_bytes)(0L, 16), Ok(b"abcdXYZ"))
  assert_eq((pf.write_bytes)(0L, b"hi"), Ok(2))
  assert_eq((pf.size)(), 2L)
  assert_eq((pf.read_bytes)(0L, 16), Ok(b"hi"))
  assert_true((pf.write_bytes)(16L * 1024L * 1024L, b"overflow") is Err(_))
}
