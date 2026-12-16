///|
test "HostAppKit mount_session drives chrome, safe area, rich_text, drag, a11y, secure field, and cache trim" {
  let win = @HostAppKit.make_vibrant_window(
    title="HostAppKit Session Test",
    width=440.0,
    height=300.0,
    chromeless=true,
    fit_screen=false,
    material=@AppKit.NSVisualEffectMaterial::sidebar(),
    chrome={
      ..@HostAppKit.WindowChromeOptions::default(),
      window_level: Some(@HostAppKit.WindowLevel::Floating),
      exclude_from_capture: Some(true),
      traffic_light_offset: Some((20.0, 0.0)),
    },
  )
  assert_eq(win.level(), 3L)
  assert_eq(win.sharing_type(), @AppKit.NSWindowSharingType::none())

  let hub = @UiHostCore.HostDeviceHub::new()
  let (surface, session) = @HostAppKit.mount_session(win, device_hub=hub)
  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col p-3 gap-2 bg-white")

  let hdr = session.create_node(HStack)
  session.set_prop(hdr, TitlebarSafeArea(true))
  session.set_prop(hdr, Padding(@UiHostCore.Insets::all(6.0)))
  session.set_prop(hdr, CustomProp("__window_drag", Bool(true)))
  session.set_prop(hdr, TestId("host-hdr"))
  let hdr_lbl = session.create_node(Label)
  session.set_prop(hdr_lbl, Text("Studio Header"))
  session.set_prop(hdr_lbl, TestId("host-hdr-lbl"))

  let rt = session.create_node(Paragraph)
  session.set_class(rt, "text-sm text-slate-900")
  session.set_prop(rt, TestId("host-rt"))
  session.set_prop(
    rt,
    CustomProp(
      "__rich_runs",
      Str(
        @UiHostCore.encode_rich_runs([
          @UiHostCore.text_run("Pure "),
          @UiHostCore.text_run("UiHost", class="font-mono font-bold"),
        ]),
      ),
    ),
  )

  let sec = session.create_node(TextField)
  session.set_prop(sec, Value("token-123"))
  session.set_prop(sec, CustomProp("__secure", Bool(true)))
  session.set_prop(sec, TestId("host-sec"))

  session.insert_before(session.root_node().id, root_col)
  session.insert_before(root_col, hdr)
  session.insert_before(hdr, hdr_lbl)
  session.insert_before(root_col, rt)
  session.insert_before(root_col, sec)
  session.end_batch()

  assert_true(
    surface.is_window_drag(surface.node_by_testid("host-hdr").unwrap()),
  )
  assert_true(surface.frame_by_testid("host-hdr-lbl").unwrap().x >= 90.0)
  assert_true(surface.frame_by_testid("host-rt").unwrap().width() > 40.0)
  assert_eq(
    session.run_host_effect("accessibility_announce", "Host Ready"),
    "true",
  )
  assert_eq(surface.last_announcement(), "Host Ready")

  let sec_host = surface
    .view_of(surface.node_by_testid("host-sec").unwrap())
    .unwrap()
  let sec_sub : @AppKit.NSView = sec_host.subviews().get_as(0).unwrap()
  let tf = @AppKit.NSTextField::from_object(sec_sub.as_object())
  assert_true(@AppKit.NSSecureTextField::cast(tf.as_object()) is Some(_))
  assert_eq(tf.text(), "token-123")

  surface.trim_caches()
  session.relayout()
  session.dispose()
  surface.close()
}

///|
test "HostAppKit::new_headless runs layout, focus, and audit without an NSWindow" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=420.0,
    height=280.0,
  )
  assert_true(surface.is_headless())
  assert_eq(surface.root_nsview().bounds().size.width, 420.0)
  assert_eq(surface.root_nsview().bounds().size.height, 280.0)

  let session = @UiHost.UiHostSession::new(surface.host_ops())
  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col p-4 gap-3 bg-white")
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Headless AppKit"))
  session.set_prop(lbl, TestId("hl-lbl"))
  let tf = session.create_node(TextField)
  session.set_prop(tf, Value("hello"))
  session.set_prop(tf, TestId("hl-tf"))
  let btn = session.create_node(Button)
  session.set_prop(btn, Title("Continue"))
  session.set_prop(btn, TestId("hl-btn"))
  session.insert_before(session.root_node().id, root_col)
  session.insert_before(root_col, lbl)
  session.insert_before(root_col, tf)
  session.insert_before(root_col, btn)
  session.end_batch()

  let btn_frame = surface.frame_by_testid("hl-btn").unwrap()
  assert_true(btn_frame.w > 20.0 && btn_frame.h > 10.0)
  let audit = session.audit_layout_tree()
  assert_false(audit.has_issues())

  assert_eq(session.run_host_effect("native_focus", target_id=tf, ""), "true")
  assert_eq(session.run_host_effect("native_blur", target_id=tf, ""), "true")

  session.dispose()
  surface.close()
}

///|
test "HostAppKit::setup_standard_menus wires on_quit, on_reload, and on_open_urls" {
  let app = @AppKit.ns_app()
  let quit_calls = Ref(0)
  let reload_calls = Ref(0)
  let opened_urls : Ref[Array[String]] = Ref([])
  let subs = @HostAppKit.setup_standard_menus(
    app,
    app_name="HeadlessMenuTest",
    on_reload=fn() { reload_calls.val += 1 },
    on_quit=Some(fn() { quit_calls.val += 1 }),
    on_open_urls=Some(fn(urls) { opened_urls.val = urls }),
  )
  assert_true(subs.length() >= 6)

  let main_menu = app.main_menu().unwrap()
  let app_menu = main_menu.item_at_index(0L).unwrap().submenu().unwrap()
  app_menu.perform_action_for_item_at_index(0L)
  assert_eq(quit_calls.val, 1)

  let view_menu = main_menu.item_at_index(2L).unwrap().submenu().unwrap()
  view_menu.perform_action_for_item_at_index(0L)
  assert_eq(reload_calls.val, 1)

  let url = @Foundation.NSURL::url_with_string("https://example.com/open").unwrap()
  let arr = @Foundation.NSArray::from_objects([url.as_nsobject()])
  let url_arr : @Foundation.NSArrayOf[@Foundation.NSURL] = @Foundation.NSArrayOf::from_object(
    arr.as_object(),
  )
  app.delegate().unwrap().application_open_urls(app, url_arr)
  assert_eq(opened_urls.val, ["https://example.com/open"])

  for sub in subs {
    sub.cancel()
  }
  assert_true(app.delegate() is None)
}
