///|
test "HostTesting 2D Canvas plugin supports full dual-target protocol" {
  let host = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(host.host_ops())
  @HostTesting.register_canvas_view(host, session)

  let events : Array[String] = []
  let _ = session.add_global_event_sink(fn(id, ev) {
    match ev {
      Custom(name, args) => events.push("\{id}:\{name}:\{args.length()}")
      _ => ()
    }
  })

  let batch = @UiCanvas.DrawBatchBuilder::new()
  batch.fill_rect(0.0, 0.0, 40.0, 40.0, 0.0, 0.0, 1.0, a=1.0)
  batch.fill_circle(20.0, 20.0, 8.0, 1.0, 0.0, 0.0, a=1.0)

  session.begin_batch()
  let root = session.root_node().id
  let canvas = session.create_node(Custom("canvas"))
  session.set_class(canvas, "w-[40px] h-[40px]")
  session.set_raw_prop(canvas, "batch", Bytes(batch.to_bytes()))
  session.set_node_events(canvas, true)
  session.insert_before(root, canvas)
  session.end_batch()

  assert_eq(events, ["\{canvas}:rendered:3"])
  match session.run_op("canvas:info") {
    Ok(Str(s)) => {
      assert_true(s.contains("testing-headless"))
      assert_true(s.contains("\"nodes\":1"))
    }
    _ => fail("unexpected canvas:info")
  }
  match session.run_op("readback_rgba", target_id=canvas) {
    Ok(Bytes(rgba)) => {
      assert_eq(rgba.length(), 40 * 40 * 4)
      let c_off = (20 * 40 + 20) * 4
      assert_eq(rgba[c_off].to_int(), 255)
      assert_eq(rgba[c_off + 2].to_int(), 0)
      let b_off = (2 * 40 + 2) * 4
      assert_eq(rgba[b_off].to_int(), 0)
      assert_eq(rgba[b_off + 2].to_int(), 255)
    }
    _ => fail("unexpected readback_rgba")
  }
  assert_eq(session.run_op("clear", target_id=canvas), Ok(Bool(true)))
  session.dispose()
}
