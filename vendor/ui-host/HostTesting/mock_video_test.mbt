///|
test "HostTesting Video plugin + register_default_plugins drive playback and time advance" {
  let host = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(host.host_ops())
  @HostTesting.register_default_plugins(host, session)

  session.begin_batch()
  let root = session.root_node().id
  let vid = session.create_node(Custom("video"))
  session.set_class(vid, "w-[240px] h-[135px]")
  session.set_raw_prop(vid, "src", Str("https://example.com/demo.mp4"))
  session.set_raw_prop(vid, "autoplay", Bool(true))
  session.set_node_events(vid, true)
  session.insert_before(root, vid)
  session.end_batch()

  assert_eq(
    session.run_op("advance_time", target_id=vid, arg=Num(2.5)),
    Ok(Num(2.5)),
  )
  assert_eq(session.run_op("seek", target_id=vid, arg=Num(10.0)), Ok(Num(10.0)))
  assert_eq(session.run_op("pause", target_id=vid), Ok(Bool(true)))
  match session.run_op("info", target_id=vid) {
    Ok(Str(s)) => {
      assert_true(s.contains("testing-video"))
      assert_true(s.contains("\"currentTime\":10"))
      assert_true(s.contains("\"state\":\"paused\""))
    }
    _ => fail("unexpected video info")
  }
  match session.run_op("video:info") {
    Ok(Str(s)) => assert_true(s.contains("\"nodes\":1"))
    _ => fail("unexpected video:info")
  }
  session.dispose()
}
