///|
test "HostDom WebView plugin drives iframe element and history ops" {
  let bundle = make_mock_canvas_dom_js()
  let doc : @Dom.Document = @JsRuntime.from_any(bundle.get_prop("doc"))
  let container : @Dom.Element = @JsRuntime.from_any(
    bundle.get_prop("container"),
  )
  let surface = DomNativeSurface::new(doc, container)
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
  )
  register_webview_view(surface, session)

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
  session.set_raw_prop(web, "width", Num(400.0))
  session.set_raw_prop(web, "height", Num(240.0))
  session.set_raw_prop(web, "src", Str("https://example.com/a"))
  session.set_node_events(web, true)
  session.insert_before(root, web)
  session.end_batch()

  assert_true(events.contains("\{web}:ready:2"))
  assert_true(events.contains("\{web}:load_start:1"))
  assert_true(events.contains("\{web}:load_finish:1"))

  match session.run_op("webview:info") {
    Ok(Str(s)) => {
      assert_true(s.contains("dom-iframe"))
      assert_true(s.contains("\"nodes\":1"))
    }
    _ => fail("unexpected webview:info")
  }
  assert_eq(
    session.run_op("load_url", target_id=web, arg=Str("https://example.com/b")),
    Ok(Str("https://example.com/b")),
  )
  assert_eq(session.run_op("go_back", target_id=web), Ok(Bool(true)))
  assert_eq(session.run_op("go_forward", target_id=web), Ok(Bool(true)))
  assert_true(
    session.run_op("load_url", target_id=web, arg=Str("javascript:alert(1)"))
    is Err(_),
  )

  session.dispose()
  surface.close()
}
