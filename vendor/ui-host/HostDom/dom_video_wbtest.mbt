///|
test "HostDom Video plugin + register_default_plugins drive <video> element" {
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
  register_default_plugins(surface, session)

  let events : Array[String] = []
  let _ = session.add_global_event_sink(fn(id, ev) {
    match ev {
      Custom(name, args) => events.push("\{id}:\{name}:\{args.length()}")
      _ => ()
    }
  })

  session.begin_batch()
  let root = session.root_node().id
  let vid = session.create_node(Custom("video"))
  session.set_raw_prop(vid, "width", Num(320.0))
  session.set_raw_prop(vid, "height", Num(180.0))
  session.set_raw_prop(vid, "src", Str("https://example.com/clip.mp4"))
  session.set_raw_prop(vid, "fit", Str("cover"))
  session.set_node_events(vid, true)
  session.insert_before(root, vid)
  session.end_batch()

  assert_true(events.contains("\{vid}:ready:1"))
  match session.run_op("video:info") {
    Ok(Str(s)) => {
      assert_true(s.contains("dom-video"))
      assert_true(s.contains("\"nodes\":1"))
    }
    _ => fail("unexpected video:info")
  }
  assert_eq(session.run_op("play", target_id=vid), Ok(Bool(true)))
  assert_eq(session.run_op("seek", target_id=vid, arg=Num(2.5)), Ok(Num(2.5)))
  assert_eq(session.run_op("pause", target_id=vid), Ok(Bool(true)))
  match session.run_op("info", target_id=vid) {
    Ok(Str(s)) => {
      assert_true(s.contains("\"fit\":\"cover\""))
      assert_true(s.contains("\"currentTime\":2.5"))
      assert_true(s.contains("\"state\":\"paused\""))
    }
    _ => fail("unexpected video info")
  }

  session.dispose()
  surface.close()
}
