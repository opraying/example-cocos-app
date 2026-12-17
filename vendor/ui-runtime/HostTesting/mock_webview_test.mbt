///|
test "HostTesting WebView plugin supports history navigation, eval_js, and URL policy" {
  let host = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(host.host_ops())
  @HostTesting.register_webview_view(host, session)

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
  session.set_raw_prop(web, "src", Str("https://example.com/1"))
  session.set_node_events(web, true)
  session.insert_before(root, web)
  session.end_batch()

  assert_true(events.contains("\{web}:ready:2"))
  assert_true(events.contains("\{web}:load_start:1"))
  assert_true(events.contains("\{web}:load_finish:1"))
  assert_eq(
    session.run_op("load_url", target_id=web, arg=Str("https://example.com/2")),
    Ok(Str("https://example.com/2")),
  )
  assert_eq(session.run_op("go_back", target_id=web), Ok(Bool(true)))
  assert_eq(session.run_op("go_forward", target_id=web), Ok(Bool(true)))
  assert_true(
    session.run_op("load_url", target_id=web, arg=Str("javascript:alert(1)"))
    is Err(_),
  )
  match session.run_op("webview:info") {
    Ok(Str(s)) => assert_true(s.contains("testing-webview"))
    _ => fail("unexpected webview:info")
  }
  session.dispose()
}
