///|
test "AppKitFilmRecorder captures headless AppKit frames, computes RGBA diffs, and writes film_report.json" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=360.0,
    height=240.0,
  )
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    window_key=surface.window_key(),
  )
  session.begin_batch()
  let root = session.create_node(VStack)
  session.set_class(root, "flex flex-col w-full h-full p-4 gap-3 bg-white")
  let card = session.create_node(VStack)
  session.set_class(card, "p-3 rounded-lg bg-blue-600")
  let title = session.create_node(Label)
  session.set_prop(title, Text("Film Frame 0"))
  session.set_class(title, "text-white font-semibold")
  let btn = session.create_node(Button)
  session.set_prop(btn, Title("Toggle Theme"))
  session.set_prop(btn, TestId("film-toggle"))
  session.insert_before(session.root_id(), root)
  session.insert_before(root, card)
  session.insert_before(card, title)
  session.insert_before(root, btn)
  session.end_batch()

  let out_dir = "/tmp/host_appkit_film_test"
  let film = @HostAppKitTesting.AppKitFilmRecorder::new(
    surface,
    session,
    out_dir~,
  )

  let f0 = film.capture_frame("initial-light", dt_ms=0.0).unwrap()
  assert_eq(f0.index, 0)
  assert_eq(f0.parity_diffs, 0)
  assert_eq(f0.unseen_press, 0)
  assert_eq(f0.unnamed_press, 0)
  assert_true(f0.non_uniform_pixels > 500)
  assert_eq(f0.changed_pixels, 0)

  // Mutate theme & label text -> frame_001 should exhibit substantial RGBA change
  session.begin_batch()
  session.set_class(root, "flex flex-col w-full h-full p-4 gap-3 bg-slate-900")
  session.set_class(card, "p-3 rounded-lg bg-emerald-500")
  session.set_prop(title, Text("Film Frame 1 Dark"))
  session.end_batch()
  let f1 = film.capture_frame("dark-emerald", dt_ms=16.0).unwrap()
  assert_eq(f1.index, 1)
  assert_eq(f1.parity_diffs, 0)
  assert_true(f1.changed_pixels > 10000)

  // Resize headless surface -> frame_002
  film.resize(440.0, 280.0)
  let f2 = film.capture_frame("resized-440x280", dt_ms=16.0).unwrap()
  assert_eq(f2.index, 2)
  assert_eq(f2.width, 440.0)
  assert_eq(f2.height, 280.0)
  assert_eq(f2.parity_diffs, 0)
  assert_true(f2.changed_pixels > 10000)

  assert_true(film.write_report())
  let rep = film.report()
  assert_eq(rep.total_frames, 3)
  assert_eq(rep.total_parity_diffs, 0)
  assert_true(
    @Foundation.NSFileManager::default_manager().file_exists_at_path(
      "\{out_dir}/film_report.json",
    ),
  )
  assert_true(
    @Foundation.NSFileManager::default_manager().file_exists_at_path(
      "\{out_dir}/frame_000.png",
    ),
  )
  assert_true(
    @Foundation.NSFileManager::default_manager().file_exists_at_path(
      "\{out_dir}/frame_002.png",
    ),
  )

  session.dispose()
  surface.close()
}
