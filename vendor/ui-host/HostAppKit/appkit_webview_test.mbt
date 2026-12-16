///|
test "HostAppKit WKWebView plugin mounts WKWebView, loads HTML/URL, and enforces URL policy" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=480.0,
    height=320.0,
  )
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let registry = @HostAppKit.register_webview_view(surface, session)

  let events : Array[String] = []
  let _ = session.add_global_event_sink(fn(id, ev) {
    match ev {
      Custom(name, args) => events.push("\{id}:\{name}:\{args.length()}")
      _ => ()
    }
  })

  session.begin_batch()
  let root = session.root_node().id
  let web = session.create_node(Custom("webview"))
  session.set_class(web, "w-[320px] h-[200px]")
  session.set_raw_prop(web, "allow_js", Bool(true))
  session.set_raw_prop(web, "html", Str("<h1>Hello WKWebView</h1>"))
  session.set_node_events(web, true)
  session.insert_before(root, web)
  session.end_batch()

  assert_eq(registry.node_count(), 1)
  let live_web = session.get_node(web).unwrap()
  assert_true(registry.webview_of(live_web.node) is Some(_))
  assert_true(events.contains("\{web}:ready:2"))
  assert_true(events.contains("\{web}:load_start:1"))

  match session.run_op("webview:info") {
    Ok(Str(s)) => {
      assert_true(s.contains("appkit-webkit"))
      assert_true(s.contains("\"nodes\":1"))
    }
    _ => fail("unexpected webview:info")
  }
  assert_true(
    session.run_op("load_url", target_id=web, arg=Str("javascript:alert(1)"))
    is Err(_),
  )
  assert_eq(
    session.run_op("load_url", target_id=web, arg=Str("about:blank")),
    Ok(Str("about:blank")),
  )
  match session.run_op("info", target_id=web) {
    Ok(Str(s)) => {
      assert_true(s.contains("\"backend\":\"appkit-webkit\""))
      assert_true(s.contains("\"width\":320"))
      assert_true(s.contains("\"height\":200"))
    }
    _ => fail("unexpected webview node info")
  }

  session.dispose()
  surface.close()
}
