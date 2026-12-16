///|
test "HostAppKit register_default_plugins mounts canvas, gpu, webview, and AVPlayerLayer video together" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=640.0,
    height=480.0,
  )
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  @HostAppKit.register_default_plugins(surface, session)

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
  session.set_class(vid, "w-[320px] h-[180px]")
  session.set_raw_prop(vid, "src", Str("https://example.com/demo.mp4"))
  session.set_raw_prop(vid, "muted", Bool(true))
  session.set_raw_prop(vid, "volume", Num(0.5))
  session.set_raw_prop(vid, "fit", Str("cover"))
  session.set_node_events(vid, true)
  session.insert_before(root, vid)

  let web = session.create_node(Custom("webview"))
  session.set_class(web, "w-[200px] h-[120px]")
  session.set_node_events(web, true)
  session.insert_before(root, web)
  session.end_batch()

  assert_true(events.contains("\{vid}:ready:1"))
  assert_true(events.contains("\{web}:ready:2"))

  match session.run_op("video:info") {
    Ok(Str(s)) => {
      assert_true(s.contains("appkit-avfoundation"))
      assert_true(s.contains("\"nodes\":1"))
    }
    _ => fail("unexpected video:info")
  }
  assert_eq(session.run_op("play", target_id=vid), Ok(Bool(true)))
  assert_eq(session.run_op("seek", target_id=vid, arg=Num(1.5)), Ok(Num(1.5)))
  assert_eq(session.run_op("pause", target_id=vid), Ok(Bool(true)))
  match session.run_op("info", target_id=vid) {
    Ok(Str(s)) => {
      assert_true(s.contains("\"backend\":\"appkit-avfoundation\""))
      assert_true(s.contains("\"fit\":\"cover\""))
      assert_true(s.contains("\"muted\":true"))
      assert_true(s.contains("\"state\":\"paused\""))
    }
    _ => fail("unexpected video info")
  }

  session.dispose()
  surface.close()
}
